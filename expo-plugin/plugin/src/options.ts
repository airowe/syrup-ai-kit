import { didYouMean } from './suggestion';
import { PREVIEW_FLAG, previewFromEnvironment } from './withSiriAIPreview';

const OPTIONS = ['version', 'branch', 'preview', 'evals', 'tools', 'skills'];

/** The options that hold options of their own, with the names each one takes. */
const INNER_OPTIONS = { evals: ['sourceDir', 'targetName'], skills: ['sourceDir'] };

/** `0.4`, `0.4.2` or `0.5.0-beta.1`. Xcode stops with a fatal error on other shapes, such as `v0.4.2`. */
const VERSION = /^\d+\.\d+(\.\d+(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?)?$/;

type Options = Record<string, unknown>;

function isObject(value: unknown): value is Options {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** `undefined`, `null` and `false` each leave an option unset, so `condition && value` works in app.config.js. */
export function isSet<Value>(value: Value): value is Exclude<Value, undefined | null | false> {
  return value !== undefined && value !== null && value !== false;
}

/** `, not "false"`: the wrong value as the person wrote it, when it is short enough to show. */
function not(value: unknown): string {
  if (typeof value === 'string') return `, not ${JSON.stringify(value)}`;
  return typeof value === 'number' || typeof value === 'boolean' ? `, not ${value}` : '';
}

function unknownOptions(options: Options, known: string[], path = ''): string[] {
  return Object.keys(options)
    .filter((name) => !known.includes(name))
    .map((name) => `${path}unknown option "${name}"${didYouMean(name, known)}`);
}

function toolsProblems(tools: unknown): string[] {
  if (!isSet(tools) || typeof tools === 'string') return [];
  return [`tools: must be the path of a Siri tools declaration${not(tools)}`];
}

function previewProblems(preview: unknown): string[] {
  return !isSet(preview) || preview === true ? [] : [`preview: must be true or false${not(preview)}`];
}

/** A number is read as it prints, so `0.4` is a version and `1` is not. */
function versionProblems(version: unknown): string[] {
  const text = typeof version === 'string' || typeof version === 'number' ? String(version) : undefined;
  if (!isSet(version) || (text !== undefined && VERSION.test(text))) return [];
  return [`version: must look like 0.4, 0.4.2 or 0.5.0-beta.1${not(version)}`];
}

function branchProblems(branch: unknown): string[] {
  if (!isSet(branch) || typeof branch === 'string') return [];
  return [`branch: must be the name of a branch${not(branch)}`];
}

function innerProblems(options: Options, name: keyof typeof INNER_OPTIONS): string[] {
  const inner = options[name];
  return isObject(inner) ? unknownOptions(inner, INNER_OPTIONS[name], `${name}: `) : [];
}

/** Whether an entry in `plugins` gives the plugin anything to act on. No options at all and `{}` do not. */
export function hasOptions(props: unknown): boolean {
  return isSet(props) && (!isObject(props) || Object.keys(props).length > 0);
}

/** Every problem with the options the plugin was given, in a form a person can fix from; empty when they are valid. */
export function optionProblems(props: unknown): string[] {
  if (!isSet(props)) return [];
  if (!isObject(props)) return ['the plugin options must be an object'];
  return [
    ...unknownOptions(props, OPTIONS),
    ...toolsProblems(props.tools),
    ...previewProblems(props.preview),
    ...versionProblems(props.version),
    ...branchProblems(props.branch),
    ...innerProblems(props, 'evals'),
    ...innerProblems(props, 'skills'),
  ];
}

/**
 * What is wrong with `SIRI_AI_PREVIEW`, when it is the one that decides: the options win when they set `preview`.
 * Only an iOS prebuild uses the answer, so only the Xcode project mod stops on this.
 */
export function previewProblem(props: { preview?: boolean | null }, env: NodeJS.ProcessEnv): string | undefined {
  if (typeof props.preview === 'boolean' || previewFromEnvironment(env) !== undefined) return undefined;
  const value = JSON.stringify(env[PREVIEW_FLAG]);
  return (
    `${PREVIEW_FLAG} is ${value}; ` +
    'set it to 1, true or yes to turn the preview on, or to 0, false or no to leave it off'
  );
}
