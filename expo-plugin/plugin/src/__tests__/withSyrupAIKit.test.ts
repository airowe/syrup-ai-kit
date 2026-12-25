import fs from 'fs';
import os from 'os';
import path from 'path';
import { type ExportedConfig, compileModsAsync, withPlugins } from 'expo/config-plugins';

import withSyrupAIKit, {
  type SyrupAIKitPluginProps,
  previewOffWarning,
  requirementFrom,
  siriSkillsOptionsFrom,
} from '../index';
import type { PackageRequirement } from '../withSyrupAIKitPackage';

const pkg = require('../../../package.json');

const FIXTURES = path.join(__dirname, 'fixtures');
const FLAG = 'SIRI_AI_PREVIEW';
const TESTED_VERSION = '0.4.0';

/** What the Xcode project holds once each step has run. */
const PACKAGE = 'https://github.com/airowe/syrup-ai-kit';
const PREVIEW_CONDITION = `$(inherited) ${FLAG} `;
const PREVIEW_DEPLOYMENT_TARGET = 'IPHONEOS_DEPLOYMENT_TARGET = 27.3;';
const EVALS_TARGET = 'HelloWorldEvals';

/** The Swift the request-tool sample in fixtures/siri-tools generates: the support file and one file for each tool. */
const SAMPLE_FILES = [
  'BookTripIntent.swift',
  'GetRecipesIntent.swift',
  'SearchProductsIntent.swift',
  'SiriToolsGenerated.swift',
];
const ANOTHER_PLUGIN = { name: 'expo-app-intents', version: '1.0.0' };
const SKILL = `---\nname: cart-checkout\ndescription: Guides a purchase to checkout.\n---\nSearch, add to cart, then check out.\n`;

const TOOLS = { tools: './siri-tools.json' };
const EVALS = { evals: { sourceDir: 'siri-evals' } };
const SKILLS = { skills: { sourceDir: 'siri-skills' } };

const TOOLS_COMPILED_OUT =
  'the Siri tools in siri-tools.json were generated but are compiled out, because the preview is off. ' +
  'Expected for an App Store build; to test them, prebuild with SIRI_AI_PREVIEW=1';
const NOTHING_TO_CALL =
  "the preview is off, so the app's tools are compiled out and the evaluations and skills have nothing to call";
const TOOLS_TURNED_OFF =
  'the Siri tools in siri-tools.json were generated but are compiled out, because the plugin options set "preview" to ' +
  'false. Expected for an App Store build; to test them, remove "preview" from the options and prebuild with ' +
  'SIRI_AI_PREVIEW=1';
const NOTHING_TO_CALL_TURNED_OFF =
  'the plugin options set "preview" to false, so the app\'s tools are compiled out and the evaluations and skills ' +
  'have nothing to call';
const HAND_WRITTEN_NOTE = '1 entry is hand-written and was not generated: AddToCart';
const EVALS_WITHOUT_A_FOLDER = 'expo-syrup-ai-kit: evals.sourceDir must name a folder of Swift evaluation tests';
const LISTED_TWICE =
  "expo-syrup-ai-kit is listed twice in plugins, and the second entry's options would be ignored; keep one entry";
const CANNOT_READ = (value: string) =>
  `expo-syrup-ai-kit: ${FLAG} is ${JSON.stringify(value)}; ` +
  'set it to 1, true or yes to turn the preview on, or to 0, false or no to leave it off';
const AS_PREBUILD_PRINTS = (warning: string) => `» ios: expo-syrup-ai-kit: ${warning}`;
const FROM_THE_XCODE_PROJECT_MOD = (message: string) => `[ios.xcodeproj]: withIosXcodeprojBaseMod: ${message}`;

type Listing = typeof withSyrupAIKit | [typeof withSyrupAIKit] | [typeof withSyrupAIKit, unknown];

describe('previewOffWarning', () => {
  it.each<[string, SyrupAIKitPluginProps, string | undefined]>([
    ['tools', TOOLS, TOOLS_COMPILED_OUT],
    ['tools, evals and skills', { ...TOOLS, ...EVALS, ...SKILLS }, TOOLS_COMPILED_OUT],
    ['evals', EVALS, NOTHING_TO_CALL],
    ['skills', SKILLS, NOTHING_TO_CALL],
    ['evals and skills', { ...EVALS, ...SKILLS }, NOTHING_TO_CALL],
    ['evals, and tools that are not set', { ...EVALS, tools: false }, NOTHING_TO_CALL],
    ['skills, and an empty tools path', { ...SKILLS, tools: '' }, NOTHING_TO_CALL],
    ['no options', {}, undefined],
    ['only a version', { version: '0.4.2' }, undefined],
    ['tools, evals and skills that are not set', { tools: null, evals: false, skills: null }, undefined],
    ['tools, with preview set to null', { ...TOOLS, preview: null }, TOOLS_COMPILED_OUT],
    ['tools, with preview set to false', { ...TOOLS, preview: false }, TOOLS_TURNED_OFF],
    ['evals, with preview set to false', { ...EVALS, preview: false }, NOTHING_TO_CALL_TURNED_OFF],
    ['skills, with preview set to false', { ...SKILLS, preview: false }, NOTHING_TO_CALL_TURNED_OFF],
    ['only preview set to false', { preview: false }, undefined],
  ])('for %s', (_label, props, warning) => {
    expect(previewOffWarning(props, true)).toBe(warning);
  });

  it.each<[string, SyrupAIKitPluginProps, string | undefined]>([
    ['nothing else', TOOLS, undefined],
    ['evals', { ...TOOLS, ...EVALS }, NOTHING_TO_CALL],
    ['skills, and preview set to false', { ...TOOLS, ...SKILLS, preview: false }, NOTHING_TO_CALL_TURNED_OFF],
  ])('for a declaration that generates no tool, and %s', (_label, props, warning) => {
    expect(previewOffWarning(props, false)).toBe(warning);
  });

  it('names the declaration the way the other messages about it do', () => {
    expect(previewOffWarning({ tools: './config//tools.json' }, true)).toBe(
      TOOLS_COMPILED_OUT.replace('siri-tools.json', 'config/tools.json')
    );
  });
});

describe('the expo-syrup-ai-kit plugin', () => {
  const ambientFlag = process.env[FLAG];
  let projectRoot: string;
  let warn: jest.SpyInstance;

  const projectFile = () => path.join(projectRoot, 'ios', 'HelloWorld.xcodeproj', 'project.pbxproj');
  const project = () => fs.readFileSync(projectFile(), 'utf8');
  const untouchedProject = fs.readFileSync(path.join(FIXTURES, 'project.pbxproj'), 'utf8');

  /** What reached `console.warn`, without the colors Expo adds. */
  const warnings = () => warn.mock.calls.map(([text]) => String(text).replace(/\u001b\[[0-9;]*m/g, ''));

  const expoConfig = (): ExportedConfig => ({ name: 'My App', slug: 'my-app', _internal: { projectRoot } });

  /** Reads the app config the way every Expo command does: the plugin bodies run and no mod does. */
  const evaluate = (...plugins: Listing[]): ExportedConfig => withPlugins(expoConfig(), plugins as any);

  const iosMods = (config: ExportedConfig) => Object.keys(config.mods?.ios ?? {}).sort();

  /** Runs the mods as `expo prebuild` does for one platform, and returns the Xcode project as it was left. */
  async function prebuild(props?: unknown, platform: 'ios' | 'android' = 'ios'): Promise<string> {
    await compileModsAsync(evaluate([withSyrupAIKit, props]), { projectRoot, platforms: [platform] });
    return project();
  }

  function messageFrom(action: () => unknown): string {
    try {
      action();
    } catch (error) {
      return (error as Error).message;
    }
    throw new Error('nothing was thrown');
  }

  beforeEach(() => {
    projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'syrup-ai-kit-plugin-'));
    fs.mkdirSync(path.dirname(projectFile()), { recursive: true });
    fs.copyFileSync(path.join(FIXTURES, 'project.pbxproj'), projectFile());
    fs.copyFileSync(path.join(FIXTURES, 'siri-tools', 'siri-tools.json'), path.join(projectRoot, 'siri-tools.json'));
    fs.cpSync(path.join(FIXTURES, 'siri-evals'), path.join(projectRoot, 'siri-evals'), { recursive: true });
    fs.mkdirSync(path.join(projectRoot, 'siri-skills', 'cart-checkout'), { recursive: true });
    fs.writeFileSync(path.join(projectRoot, 'siri-skills', 'cart-checkout', 'SKILL.md'), SKILL);
    warn = jest.spyOn(console, 'warn').mockImplementation(() => {});
    delete process.env[FLAG];
  });

  afterEach(() => {
    warn.mockRestore();
    if (ambientFlag === undefined) delete process.env[FLAG];
    else process.env[FLAG] = ambientFlag;
    fs.rmSync(projectRoot, { recursive: true, force: true });
  });

  describe('given wrong options', () => {
    it('stops where the app config is read, and lists every problem', () => {
      const props = { tool: './siri-tools.json', preview: 'false', version: 'v0.4.2' };
      expect(messageFrom(() => evaluate([withSyrupAIKit, props]))).toBe(
        'expo-syrup-ai-kit: the plugin options have problems:\n' +
          '  - unknown option "tool"; did you mean "tools"?\n' +
          '  - preview: must be true or false, not "false"\n' +
          '  - version: must look like 0.4, 0.4.2 or 0.5.0-beta.1, not "v0.4.2"'
      );
    });

    it('stops on options that are not an object', () => {
      expect(messageFrom(() => evaluate([withSyrupAIKit, '0.4.2']))).toBe(
        'expo-syrup-ai-kit: the plugin options have problems:\n  - the plugin options must be an object'
      );
    });

    it('stops on a name inside evals that it does not know, before prebuild reaches the evaluations', () => {
      expect(messageFrom(() => evaluate([withSyrupAIKit, { evals: { sourcedir: 'siri-evals' } }]))).toBe(
        'expo-syrup-ai-kit: the plugin options have problems:\n' +
          '  - evals: unknown option "sourcedir"; did you mean "sourceDir"?'
      );
    });

    it.each<[string, unknown, string]>([
      [
        'a version and a branch together',
        { version: '0.4.2', branch: 'main' },
        'expo-syrup-ai-kit: pass either `version` or `branch`, not both',
      ],
      ['skills without a folder', { skills: {} }, 'expo-syrup-ai-kit: skills.sourceDir must name a folder of App Skills'],
      ['skills as a path', { skills: 'siri-skills' }, 'expo-syrup-ai-kit: skills.sourceDir must name a folder of App Skills'],
    ])('still stops on %s, with the message it had', (_label, props, message) => {
      expect(messageFrom(() => evaluate([withSyrupAIKit, props]))).toBe(message);
    });

    it('still stops prebuild on evals without a folder, with the message it had', async () => {
      await expect(prebuild({ evals: 'siri-evals' })).rejects.toThrow(
        new Error(FROM_THE_XCODE_PROJECT_MOD(EVALS_WITHOUT_A_FOLDER))
      );
    });

    it.each([0, '', NaN])('stops prebuild on evals set to %p instead of ignoring it', async (evals) => {
      await expect(prebuild({ evals })).rejects.toThrow(new Error(FROM_THE_XCODE_PROJECT_MOD(EVALS_WITHOUT_A_FOLDER)));
    });

    it.each([0, '', NaN])('stops on skills set to %p instead of ignoring it', (skills) => {
      expect(messageFrom(() => evaluate([withSyrupAIKit, { skills }]))).toBe(
        'expo-syrup-ai-kit: skills.sourceDir must name a folder of App Skills'
      );
    });
  });

  describe('given options that are not set', () => {
    it.each<[string, unknown, string[]]>([
      ['no options', undefined, ['xcodeproj']],
      ['null for the options', null, ['xcodeproj']],
      ['false for the options', false, ['xcodeproj']],
      ['{ tools: false }', { tools: false }, ['xcodeproj']],
      ['{ tools: null }', { tools: null }, ['xcodeproj']],
      ['{ tools: "" }', { tools: '' }, ['xcodeproj']],
      ['{ skills: false }', { skills: false }, ['xcodeproj']],
      ['{ skills: null }', { skills: null }, ['xcodeproj']],
      ['{ evals: false }', { evals: false }, ['xcodeproj']],
      ['{ evals: null }', { evals: null }, ['xcodeproj']],
      ['{ preview: null }', { preview: null }, ['xcodeproj']],
      ['tools that are set, for comparison', TOOLS, ['dangerous', 'xcodeproj']],
      ['skills that are set, for comparison', SKILLS, ['dangerous', 'xcodeproj']],
    ])('reads %s and adds only the steps that are asked for', (_label, props, mods) => {
      expect(iosMods(evaluate([withSyrupAIKit, props]))).toEqual(mods);
    });

    it.each<[string, unknown]>([
      ['{ evals: false }', { evals: false }],
      ['{ evals: null }', { evals: null }],
    ])('adds no evaluations target for %s', async (_label, props) => {
      expect(await prebuild(props)).not.toContain(EVALS_TARGET);
      expect(await prebuild(EVALS)).toContain(EVALS_TARGET);
    });

    it.each<[SyrupAIKitPluginProps, PackageRequirement]>([
      [{ version: false }, { kind: 'version', version: TESTED_VERSION }],
      [{ version: null }, { kind: 'version', version: TESTED_VERSION }],
      [{ version: 0.4 }, { kind: 'version', version: '0.4' }],
      [{ version: '0.4.2', branch: false }, { kind: 'version', version: '0.4.2' }],
      [{ version: '0.4.2', branch: null }, { kind: 'version', version: '0.4.2' }],
      [{ branch: '' }, { kind: 'version', version: TESTED_VERSION }],
      [{ version: '0.4.2', branch: '' }, { kind: 'version', version: '0.4.2' }],
      [{ branch: 'main', version: false }, { kind: 'branch', branch: 'main' }],
      [{ branch: 'main', version: null }, { kind: 'branch', branch: 'main' }],
      [{ branch: 'main', version: undefined }, { kind: 'branch', branch: 'main' }],
    ])('requirementFrom %j gives %j', (props, requirement) => {
      expect(requirementFrom(props)).toEqual(requirement);
    });

    it.each<SyrupAIKitPluginProps>([{ skills: false }, { skills: null }])(
      'siriSkillsOptionsFrom %j gives no skills',
      (props) => {
        expect(siriSkillsOptionsFrom(props)).toBeUndefined();
      }
    );

    it('writes a version given as a number the way it prints', async () => {
      expect(await prebuild({ version: 0.4 })).toContain('minimumVersion = 0.4;');
    });

    it.each([false, null])('uses the tested release when version is %j', async (version) => {
      expect(await prebuild({ version })).toContain(`minimumVersion = ${TESTED_VERSION};`);
    });
  });

  describe('listed twice in plugins', () => {
    it.each<[string, Listing[], string[]]>([
      ['once, with options', [[withSyrupAIKit, TOOLS]], ['dangerous', 'xcodeproj']],
      ['with options and then bare', [[withSyrupAIKit, TOOLS], withSyrupAIKit], ['dangerous', 'xcodeproj']],
      ['bare and then with empty options', [withSyrupAIKit, [withSyrupAIKit, {}]], ['xcodeproj']],
      ['bare twice', [withSyrupAIKit, withSyrupAIKit], ['xcodeproj']],
    ])('passes when it is listed %s', (_label, plugins, mods) => {
      expect(iosMods(evaluate(...plugins))).toEqual(mods);
    });

    it.each<[string, Listing[]]>([
      ['bare and then with options', [withSyrupAIKit, [withSyrupAIKit, TOOLS]]],
      ['twice with the same options', [[withSyrupAIKit, TOOLS], [withSyrupAIKit, TOOLS]]],
    ])('stops when it is listed %s', (_label, plugins) => {
      expect(messageFrom(() => evaluate(...plugins))).toBe(LISTED_TWICE);
    });

    it.each<[string, Listing]>([
      ['an entry in brackets with no options', [withSyrupAIKit]],
      ['null for its options', [withSyrupAIKit, null]],
      ['false for its options', [withSyrupAIKit, false]],
    ])('passes when the second entry has %s', (_label, second) => {
      expect(iosMods(evaluate([withSyrupAIKit, TOOLS], second))).toEqual(['dangerous', 'xcodeproj']);
    });

    it.each<[string, unknown]>([
      ['an option that is not set', { tools: false }],
      ['an option the plugin does not know', { tool: './siri-tools.json' }],
      ['options that are not an object', '0.4.2'],
    ])('stops when the second entry has %s, which would be ignored all the same', (_label, props) => {
      expect(messageFrom(() => evaluate(withSyrupAIKit, [withSyrupAIKit, props]))).toBe(LISTED_TWICE);
    });

    it('records itself under its package name and version, as before', () => {
      expect(evaluate([withSyrupAIKit, TOOLS])._internal?.pluginHistory).toEqual({
        [pkg.name]: { name: pkg.name, version: pkg.version },
      });
    });

    it('does not take another plugin that ran for itself', () => {
      const config = expoConfig();
      config._internal!.pluginHistory = { [ANOTHER_PLUGIN.name]: ANOTHER_PLUGIN };
      expect(iosMods(withPlugins(config, [[withSyrupAIKit, TOOLS]] as any))).toEqual(['dangerous', 'xcodeproj']);
    });

    it('passes on every read of the app config, since each read starts from a config with no history', () => {
      const READS = 3;
      const mods = Array.from({ length: READS }, () => iosMods(evaluate([withSyrupAIKit, TOOLS])));
      expect(mods).toEqual(Array.from({ length: READS }, () => ['dangerous', 'xcodeproj']));
    });
  });

  describe('reading SIRI_AI_PREVIEW at prebuild', () => {
    it.each(['1', 'true', 'yes', 'YES', 'True', ' 1'])('turns the preview on for %j', async (value) => {
      process.env[FLAG] = value;
      const written = await prebuild(TOOLS);

      expect(written).toContain(PREVIEW_CONDITION);
      expect(written).toContain(PREVIEW_DEPLOYMENT_TARGET);
      expect(warn).not.toHaveBeenCalled();
    });

    it.each([undefined, '', '0', 'false', 'no', 'NO'])('leaves the preview off for %j', async (value) => {
      if (value !== undefined) process.env[FLAG] = value;
      const written = await prebuild();

      expect(written).toContain(PACKAGE);
      expect(written).not.toContain(FLAG);
      expect(written).not.toContain(PREVIEW_DEPLOYMENT_TARGET);
    });

    it.each(['maybe', 'on', '2'])('does not stop where the app config is read for %j', (value) => {
      process.env[FLAG] = value;
      expect(iosMods(evaluate([withSyrupAIKit, TOOLS]))).toEqual(['dangerous', 'xcodeproj']);
      expect(warn).not.toHaveBeenCalled();
    });

    it.each(['maybe', 'on', '2'])('stops an iOS prebuild inside the Xcode project mod for %j', async (value) => {
      process.env[FLAG] = value;

      await expect(prebuild(TOOLS)).rejects.toThrow(new Error(FROM_THE_XCODE_PROJECT_MOD(CANNOT_READ(value))));
      expect(project()).toBe(untouchedProject);
      expect(warn).not.toHaveBeenCalled();
    });

    it('stops an iOS prebuild for a value it cannot read even when the plugin has no options', async () => {
      process.env[FLAG] = 'maybe';
      await expect(prebuild()).rejects.toThrow(new Error(FROM_THE_XCODE_PROJECT_MOD(CANNOT_READ('maybe'))));
    });

    it('does not stop an Android prebuild', async () => {
      process.env[FLAG] = 'maybe';

      expect(await prebuild(TOOLS, 'android')).toBe(untouchedProject);
      expect(warn).not.toHaveBeenCalled();
    });

    it('is not read when the options turn the preview off', async () => {
      process.env[FLAG] = 'maybe';
      expect(await prebuild({ preview: false })).not.toContain(FLAG);

      process.env[FLAG] = '1';
      expect(await prebuild({ preview: false })).not.toContain(FLAG);
    });

    it('is not read when the options turn the preview on', async () => {
      process.env[FLAG] = 'maybe';
      expect(await prebuild({ preview: true })).toContain(PREVIEW_CONDITION);
    });
  });

  describe('with the preview off', () => {
    it.each<[string, unknown]>([
      ['tools', TOOLS],
      ['evals', EVALS],
      ['skills', SKILLS],
      ['tools, evals and skills', { ...TOOLS, ...EVALS, ...SKILLS }],
    ])('warns nothing where the app config is read, with %s', (_label, props) => {
      evaluate([withSyrupAIKit, props]);
      expect(warn).not.toHaveBeenCalled();
    });

    it('warns once at prebuild that the generated tools are compiled out', async () => {
      await prebuild(TOOLS);
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT)]);
    });

    it('warns once on each prebuild', async () => {
      await prebuild(TOOLS);
      await prebuild(TOOLS);
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT), AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT)]);
    });

    it.each<[string, unknown]>([
      ['evals', EVALS],
      ['skills', SKILLS],
      ['evals and skills', { ...EVALS, ...SKILLS }],
    ])('warns once at prebuild that %s have nothing to call, when there are no tools', async (_label, props) => {
      await prebuild(props);
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(NOTHING_TO_CALL)]);
    });

    it('says only that the tools are compiled out when there are tools, evals and skills', async () => {
      await prebuild({ ...TOOLS, ...EVALS, ...SKILLS });
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT)]);
    });

    it('names the declaration the way the other messages about it do', async () => {
      fs.mkdirSync(path.join(projectRoot, 'config'));
      fs.renameSync(path.join(projectRoot, 'siri-tools.json'), path.join(projectRoot, 'config', 'tools.json'));
      await prebuild({ tools: './config//tools.json' });

      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT.replace('siri-tools.json', 'config/tools.json'))]);
    });

    it('warns the same when the options leave it to SIRI_AI_PREVIEW, which says no', async () => {
      process.env[FLAG] = 'no';
      await prebuild({ ...TOOLS, preview: null });
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(TOOLS_COMPILED_OUT)]);
    });

    it.each<[string, unknown, string]>([
      ['tools', { ...TOOLS, preview: false }, TOOLS_TURNED_OFF],
      ['evals', { ...EVALS, preview: false }, NOTHING_TO_CALL_TURNED_OFF],
    ])('names the option that keeps %s off, since SIRI_AI_PREVIEW would not help', async (_label, props, warning) => {
      process.env[FLAG] = '1';
      await prebuild(props);
      expect(warnings()).toEqual([AS_PREBUILD_PRINTS(warning)]);
    });

    it.each<[string, unknown, string[]]>([
      ['nothing else', TOOLS, []],
      ['evals', { ...TOOLS, ...EVALS }, [NOTHING_TO_CALL]],
    ])('does not say tools were generated when every entry is hand-written, with %s', async (_label, props, expected) => {
      const entry = { name: 'AddToCart', title: 'Add To Cart', description: 'Adds a product.', handWritten: true };
      fs.writeFileSync(path.join(projectRoot, 'siri-tools.json'), JSON.stringify({ tools: [entry] }));
      await prebuild(props);
      expect(warnings()).toEqual([HAND_WRITTEN_NOTE, ...expected].map(AS_PREBUILD_PRINTS));
    });

    it.each<[string, unknown]>([
      ['no options', undefined],
      ['only a version', { version: '0.4.2' }],
      ['tools, evals and skills that are not set', { tools: '', evals: false, skills: null }],
    ])('warns nothing at prebuild with %s: there is nothing to compile out', async (_label, props) => {
      await prebuild(props);
      expect(warn).not.toHaveBeenCalled();
    });

    it('is not a failure: the tools are written and the package is added', async () => {
      const written = await prebuild(TOOLS);

      expect(written).toContain(PACKAGE);
      expect(fs.readdirSync(path.join(projectRoot, 'ios', 'MyApp', 'SiriTools')).sort()).toEqual(SAMPLE_FILES);
    });
  });

  describe('with the preview on', () => {
    it.each<[string, unknown, string | undefined]>([
      ['the options', { ...TOOLS, ...EVALS, ...SKILLS, preview: true }, undefined],
      ['SIRI_AI_PREVIEW', { ...TOOLS, ...EVALS, ...SKILLS }, 'yes'],
    ])('warns nothing at prebuild when %s turned it on', async (_label, props, value) => {
      if (value !== undefined) process.env[FLAG] = value;
      const written = await prebuild(props);

      expect(warn).not.toHaveBeenCalled();
      expect(written).toContain(PREVIEW_CONDITION);
    });
  });
});
