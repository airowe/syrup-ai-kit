import { type ConfigPlugin, WarningAggregator, withRunOnce, withXcodeProject } from 'expo/config-plugins';

import { hasOptions, isSet, optionProblems, previewProblem } from './options';
import { type EvalsOptions, addSiriAIEvals } from './withSiriAIEvals';
import { type PackageRequirement, addSyrupAIKitPackage } from './withSyrupAIKitPackage';
import { enableSiriAIPreview, previewFromEnvironment } from './withSiriAIPreview';
import { type SiriSkillsOptions, addSkillsBundle, skillsBundlePath, withSiriSkillsBundle } from './withSiriSkills';
import {
  type SiriToolsOptions,
  addSiriToolsGroup,
  declarationName,
  generatesTools,
  siriToolsFolder,
  withSiriToolFiles,
} from './withSiriTools';

const pkg = require('../../package.json');

/** The SyrupAIKit release this plugin version was tested with. */
const DEFAULT_VERSION = '0.5.0';

/** Leaves an option unset, as leaving it out does, so `condition && value` works in app.config.js. */
type Unset = false | null;

export type SyrupAIKitPluginProps = {
  /**
   * SyrupAIKit version to use, up to the next minor: `0.4`, `0.4.2` or `0.5.0-beta.1`. Defaults to the release this
   * plugin was tested with.
   */
  version?: string | number | Unset;
  /** Follow a SyrupAIKit branch instead of a release, for trying unreleased changes. */
  branch?: string | Unset;
  /**
   * Turn on the Siri AI Developer Preview code. Defaults to `SIRI_AI_PREVIEW` in the environment, where `1`, `true`
   * and `yes` turn it on.
   */
  preview?: boolean | null;
  /** Add a UI test target for Siri Evaluations, built from Swift files kept outside `ios/`. */
  evals?: EvalsOptions | Unset;
  /**
   * Path to a Siri tools declaration, relative to the project root. Generates a Swift tool for each entry that is not
   * marked hand-written.
   */
  tools?: string | Unset;
  /** Apple App Skills: a folder, relative to the project root, with one folder per skill holding its `SKILL.md`. */
  skills?: SiriSkillsOptions | Unset;
};

export function requirementFrom(props: SyrupAIKitPluginProps): PackageRequirement {
  if (props.version && props.branch) {
    throw new Error('expo-syrup-ai-kit: pass either `version` or `branch`, not both');
  }
  if (props.branch) return { kind: 'branch', branch: props.branch };
  return { kind: 'version', version: isSet(props.version) ? String(props.version) : DEFAULT_VERSION };
}

export function previewEnabled(props: SyrupAIKitPluginProps, env: NodeJS.ProcessEnv): boolean {
  return props.preview ?? previewFromEnvironment(env) === true;
}

/**
 * What to tell the developer at prebuild when the preview is off, or nothing when the options add no Siri code. The
 * options win over `SIRI_AI_PREVIEW`, so when they turn the preview off the variable is no advice on its own.
 */
export function previewOffWarning(props: SyrupAIKitPluginProps, toolsGenerated: boolean): string | undefined {
  const turnedOff = props.preview === false;
  if (props.tools && toolsGenerated) {
    const [reason, advice] = turnedOff
      ? ['the plugin options set "preview" to false', 'remove "preview" from the options and prebuild']
      : ['the preview is off', 'prebuild'];
    return (
      `the Siri tools in ${declarationName(props.tools)} were generated but are compiled out, because ${reason}. ` +
      `Expected for an App Store build; to test them, ${advice} with SIRI_AI_PREVIEW=1`
    );
  }
  if (!isSet(props.evals) && !isSet(props.skills)) return undefined;
  const reason = turnedOff ? 'the plugin options set "preview" to false' : 'the preview is off';
  return `${reason}, so the app's tools are compiled out and the evaluations and skills have nothing to call`;
}

export function siriToolsOptionsFrom(props: SyrupAIKitPluginProps, expoName: string): SiriToolsOptions | undefined {
  return props.tools ? { declarationPath: props.tools, appName: expoName } : undefined;
}

export function siriSkillsOptionsFrom(props: SyrupAIKitPluginProps): SiriSkillsOptions | undefined {
  if (!isSet(props.skills)) return undefined;
  const { sourceDir } = props.skills as Partial<SiriSkillsOptions>;
  if (typeof sourceDir !== 'string' || sourceDir.length === 0) {
    throw new Error('expo-syrup-ai-kit: skills.sourceDir must name a folder of App Skills');
  }
  return { sourceDir };
}

function stopOnOptionProblems(props: unknown): void {
  const problems = optionProblems(props);
  if (problems.length === 0) return;
  const listed = problems.map((problem) => `  - ${problem}`).join('\n');
  throw new Error(`expo-syrup-ai-kit: the plugin options have problems:\n${listed}`);
}

/** Whether the preview is on for this prebuild. Stops on a `SIRI_AI_PREVIEW` value that says neither on nor off. */
function previewAtPrebuild(props: SyrupAIKitPluginProps, env: NodeJS.ProcessEnv): boolean {
  const problem = previewProblem(props, env);
  if (problem) throw new Error(`expo-syrup-ai-kit: ${problem}`);
  return previewEnabled(props, env);
}

/**
 * One Xcode project mod, so the steps run in this order: the evals target links a product from the package
 * reference, and the preview settings then cover the evals target as well as the app.
 *
 * `SIRI_AI_PREVIEW` is read in the mod and not here, where every Expo command evaluates the app config: a value
 * that cannot be read then stops an iOS prebuild only, and the warning is printed once for each prebuild.
 */
const withSyrupAIKit: ConfigPlugin<SyrupAIKitPluginProps | void> = (config, props) => {
  stopOnOptionProblems(props);
  const options: SyrupAIKitPluginProps = props || {};
  const requirement = requirementFrom(options);
  const tools = siriToolsOptionsFrom(options, config.name);
  const skills = siriSkillsOptionsFrom(options);
  if (tools) config = withSiriToolFiles(config, tools);
  if (skills) config = withSiriSkillsBundle(config, skills);
  return withXcodeProject(config, (next) => {
    const preview = previewAtPrebuild(options, process.env);
    addSyrupAIKitPackage(next.modResults, requirement);
    if (tools) addSiriToolsGroup(next.modResults, siriToolsFolder(next.modRequest.projectName!));
    if (skills) addSkillsBundle(next.modResults, skillsBundlePath(next.modRequest.projectName!));
    if (isSet(options.evals)) addSiriAIEvals(next.modResults, options.evals, next.modRequest);
    if (preview) enableSiriAIPreview(next.modResults);
    const toolsGenerated = tools !== undefined && generatesTools(next.modRequest.projectRoot, tools.declarationPath);
    const warning = preview ? undefined : previewOffWarning(options, toolsGenerated);
    if (warning) WarningAggregator.addWarningIOS('expo-syrup-ai-kit', warning);
    return next;
  });
};

/**
 * Expo runs the plugin for its first entry in `plugins` and skips every later one without a word, so the options of
 * a second entry would do nothing. Expo records only that the plugin ran, not with which options, so a second entry
 * that repeats the first one's options stops as well.
 */
const withSyrupAIKitOnce: ConfigPlugin<SyrupAIKitPluginProps | void> = (config, props) => {
  if (config._internal?.pluginHistory?.[pkg.name] && hasOptions(props)) {
    throw new Error(
      "expo-syrup-ai-kit is listed twice in plugins, and the second entry's options would be ignored; keep one entry"
    );
  }
  return withRunOnce(config, { plugin: (next) => withSyrupAIKit(next, props), name: pkg.name, version: pkg.version });
};

export default withSyrupAIKitOnce;
