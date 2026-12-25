import fs from 'fs';
import path from 'path';
import { type ConfigPlugin, type XcodeProject, WarningAggregator, withDangerousMod } from 'expo/config-plugins';

import { declarationNotes, parseSiriTools } from './siriTools/declaration';
import { type GeneratedFile, siriToolFiles } from './siriTools/swift';
import { appTargetEntry } from './withSyrupAIKitPackage';

const FOLDER = 'SiriTools';
const PLUGIN = 'expo-syrup-ai-kit';
const SYNCHRONIZED_GROUP = 'PBXFileSystemSynchronizedRootGroup';

export type SiriToolsOptions = { declarationPath: string; appName: string };

type Section = Record<string, any>;

function section(project: XcodeProject, isa: string): Section {
  const objects = project.hash.project.objects;
  objects[isa] = objects[isa] ?? {};
  return objects[isa];
}

/**
 * Compiles `groupPath` (relative to `ios/`) into the app target as a synchronized folder, the way Expo adds
 * inline modules, so every Swift file the plugin writes there builds without listing each one in the project.
 */
export function addSiriToolsGroup(project: XcodeProject, groupPath: string): void {
  const groups = section(project, SYNCHRONIZED_GROUP);
  const quoted = `"${groupPath}"`;
  if (Object.values(groups).some((group) => group?.path === quoted)) return;

  const id = project.generateUuid();
  groups[id] = {
    isa: SYNCHRONIZED_GROUP,
    explicitFileTypes: {},
    explicitFolders: [],
    name: FOLDER,
    path: quoted,
    sourceTree: 'SOURCE_ROOT',
  };
  groups[`${id}_comment`] = FOLDER;

  const [, target] = appTargetEntry(project);
  target.fileSystemSynchronizedGroups = [...(target.fileSystemSynchronizedGroups ?? []), { value: id, comment: FOLDER }];
  const mainGroup = project.getPBXGroupByKey(project.getFirstProject().firstProject.mainGroup);
  mainGroup?.children.push({ value: id, comment: FOLDER });
}

/** Replaces the folder's Swift files with `files`, so a tool removed from the declaration stops compiling. */
export function writeSiriToolFiles(directory: string, files: GeneratedFile[]): void {
  fs.mkdirSync(directory, { recursive: true });
  for (const name of fs.readdirSync(directory)) {
    if (name.endsWith('.swift')) fs.rmSync(path.join(directory, name));
  }
  for (const file of files) fs.writeFileSync(path.join(directory, file.fileName), file.contents);
}

function readJson(file: string, declarationPath: string): unknown {
  let text: string;
  try {
    text = fs.readFileSync(file, 'utf8');
  } catch {
    throw new Error(`expo-syrup-ai-kit: can't read the Siri tools declaration at ${file}`);
  }
  try {
    return JSON.parse(text);
  } catch (error) {
    throw new Error(`expo-syrup-ai-kit: ${declarationPath} is not valid JSON: ${(error as Error).message}`);
  }
}

/** What the messages call the declaration: its path as written in the options, tidied. */
export const declarationName = (declarationPath: string) => path.normalize(declarationPath);

function declarationFrom(projectRoot: string, declarationPath: string) {
  const source = declarationName(declarationPath);
  const input = readJson(path.resolve(projectRoot, declarationPath), source);
  return { input, declaration: parseSiriTools(input, source) };
}

/** Whether prebuild writes a tool for the declaration. It writes none when every entry is hand-written. */
export function generatesTools(projectRoot: string, declarationPath: string): boolean {
  return declarationFrom(projectRoot, declarationPath).declaration.tools.length > 0;
}

export type SiriTools = { files: GeneratedFile[]; notes: string[] };

/**
 * The generated Swift for the declaration at `declarationPath`, relative to the project root, and what to tell the
 * developer about the entries the plugin ignored or did not generate.
 */
export function siriToolsFrom(projectRoot: string, declarationPath: string, fallbackAppName: string): SiriTools {
  const { input, declaration } = declarationFrom(projectRoot, declarationPath);
  return { files: siriToolFiles(declaration, declaration.appName ?? fallbackAppName), notes: declarationNotes(input) };
}

/** The generated Swift for the declaration at `declarationPath`, relative to the project root. */
export function siriToolFilesFrom(projectRoot: string, declarationPath: string, fallbackAppName: string): GeneratedFile[] {
  return siriToolsFrom(projectRoot, declarationPath, fallbackAppName).files;
}

/** Where the generated tools live, relative to `ios/`. */
export const siriToolsFolder = (projectName: string) => `${projectName}/${FOLDER}`;

/**
 * Writes a Swift tool for each entry that is not hand-written into `ios/<App>/SiriTools`. `addSiriToolsGroup` then
 * compiles that folder into the app target from the plugin's single Xcode project mod. The notes are printed here,
 * in the mod, so they appear once for each prebuild and not each time the app config is evaluated.
 */
export const withSiriToolFiles: ConfigPlugin<SiriToolsOptions> = (config, { declarationPath, appName }) =>
  withDangerousMod(config, [
    'ios',
    (next) => {
      const { projectRoot, platformProjectRoot, projectName } = next.modRequest;
      const { files, notes } = siriToolsFrom(projectRoot, declarationPath, appName);
      writeSiriToolFiles(path.join(platformProjectRoot, siriToolsFolder(projectName!)), files);
      for (const note of notes) WarningAggregator.addWarningIOS(PLUGIN, note);
      return next;
    },
  ]);
