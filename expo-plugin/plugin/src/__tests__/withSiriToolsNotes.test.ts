import fs from 'fs';
import os from 'os';
import path from 'path';
import type { ExportedConfig, ExportedConfigWithProps } from 'expo/config-plugins';

import withSyrupAIKit from '../index';
import { SUPPORT_FILE } from '../siriTools/swift';
import { siriToolFilesFrom, siriToolsFrom, withSiriToolFiles } from '../withSiriTools';

const FIXTURES = path.join(__dirname, 'fixtures');
const INTERFACE_FIXTURE = path.join(FIXTURES, 'siri-tools-interface', 'siri-tools.json');
const REQUEST_SAMPLE = path.join(FIXTURES, 'siri-tools', 'siri-tools.json');
const DECLARATION = 'siri-tools.json';
const APP_NAME = 'Siri Spike';
const PROJECT_NAME = 'SiriSpike';

const HANDLERS = '3 entries name a "javascript" handler, which the plugin ignores: Swift answers Siri, not JavaScript';
const HAND_WRITTEN = '1 entry is hand-written and was not generated: MarkAllRead';
const AS_PREBUILD_PRINTS = (note: string) => `» ios: expo-syrup-ai-kit: ${note}`;

const INTERFACE_FILES = [
  SUPPORT_FILE,
  'GetUnreadNotificationsIntent.swift',
  'SearchMessagesIntent.swift',
  'GetOrdersIntent.swift',
  'PlanTripIntent.swift',
  'GetOrderStatusIntent.swift',
];

const expoConfig = () => ({ name: APP_NAME, slug: 'siri-spike' });

describe('the Siri tools prebuild notes', () => {
  let projectRoot: string;
  let warn: jest.SpyInstance;

  /** What reached `console.warn`, without the colors Expo may add. */
  const warnings = () => warn.mock.calls.map(([text]) => String(text).replace(/\u001b\[[0-9;]*m/g, ''));

  /** Runs the dangerous mod as prebuild does, and returns the folder the tools were written to. */
  async function prebuild(): Promise<string> {
    const evaluated: ExportedConfig = withSiriToolFiles(expoConfig(), { declarationPath: DECLARATION, appName: APP_NAME });
    const platformProjectRoot = path.join(projectRoot, 'ios');
    const request: ExportedConfigWithProps<unknown> = {
      ...evaluated,
      modResults: null,
      modRawConfig: expoConfig(),
      modRequest: {
        projectRoot,
        platformProjectRoot,
        projectName: PROJECT_NAME,
        platform: 'ios',
        modName: 'dangerous',
        introspect: false,
      },
    };
    await evaluated.mods!.ios!.dangerous!(request);
    return path.join(platformProjectRoot, PROJECT_NAME, 'SiriTools');
  }

  const declare = (fixture: string) => fs.copyFileSync(fixture, path.join(projectRoot, DECLARATION));
  const declareTools = (tools: Record<string, unknown>[]) =>
    fs.writeFileSync(path.join(projectRoot, DECLARATION), JSON.stringify({ tools }));

  beforeEach(() => {
    projectRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'siri-tools-notes-'));
    warn = jest.spyOn(console, 'warn').mockImplementation(() => {});
  });

  afterEach(() => {
    warn.mockRestore();
    fs.rmSync(projectRoot, { recursive: true, force: true });
  });

  it('are not printed while the plugin is only evaluated', () => {
    declare(INTERFACE_FIXTURE);
    const files: ExportedConfig = withSiriToolFiles(expoConfig(), { declarationPath: DECLARATION, appName: APP_NAME });
    const plugin: ExportedConfig = withSyrupAIKit(expoConfig(), { tools: DECLARATION });

    expect(typeof files.mods?.ios?.dangerous).toBe('function');
    expect(typeof plugin.mods?.ios?.dangerous).toBe('function');
    expect(warn).not.toHaveBeenCalled();
  });

  it('are printed once each when prebuild runs the mod', async () => {
    declare(INTERFACE_FIXTURE);
    const folder = await prebuild();

    expect(warnings()).toEqual([AS_PREBUILD_PRINTS(HANDLERS), AS_PREBUILD_PRINTS(HAND_WRITTEN)]);
    expect(fs.readdirSync(folder).sort()).toEqual([...INTERFACE_FILES].sort());
  });

  it('are printed once each on every prebuild', async () => {
    declare(INTERFACE_FIXTURE);
    await prebuild();
    await prebuild();

    expect(warnings()).toEqual([
      AS_PREBUILD_PRINTS(HANDLERS),
      AS_PREBUILD_PRINTS(HAND_WRITTEN),
      AS_PREBUILD_PRINTS(HANDLERS),
      AS_PREBUILD_PRINTS(HAND_WRITTEN),
    ]);
  });

  it('are not printed for a declaration that has only request tools', async () => {
    declare(REQUEST_SAMPLE);
    const folder = await prebuild();

    expect(warn).not.toHaveBeenCalled();
    expect(fs.readdirSync(folder)).toHaveLength(4);
  });

  it('name the entries left to the developer when every entry is hand-written, and only the support file is written', async () => {
    const handWritten = (name: string) => ({ name, title: name, description: 'Changes something.', handWritten: true });
    declareTools([handWritten('MarkAllRead'), handWritten('AddToCart')]);
    const folder = await prebuild();

    expect(warnings()).toEqual([AS_PREBUILD_PRINTS('2 entries are hand-written and were not generated: MarkAllRead, AddToCart')]);
    expect(fs.readdirSync(folder)).toEqual([SUPPORT_FILE]);
  });

  it('follow an entry that becomes hand-written, whose generated tool is removed', async () => {
    const BECOMES_HAND_WRITTEN = 'GetOrders';
    const { tools } = JSON.parse(fs.readFileSync(INTERFACE_FIXTURE, 'utf8')) as { tools: Record<string, unknown>[] };
    declareTools(tools);
    const folder = await prebuild();
    expect(fs.readdirSync(folder)).toContain(`${BECOMES_HAND_WRITTEN}Intent.swift`);

    declareTools(tools.map((tool) => (tool.name === BECOMES_HAND_WRITTEN ? { ...tool, handWritten: true } : tool)));
    warn.mockClear();
    await prebuild();

    expect(warnings()).toEqual([
      AS_PREBUILD_PRINTS(HANDLERS),
      AS_PREBUILD_PRINTS(`2 entries are hand-written and were not generated: ${BECOMES_HAND_WRITTEN}, MarkAllRead`),
    ]);
    expect(fs.readdirSync(folder).sort()).toEqual(
      INTERFACE_FILES.filter((name) => name !== `${BECOMES_HAND_WRITTEN}Intent.swift`).sort()
    );
  });

  it('come with the generated files, from one reading of the declaration', () => {
    declare(INTERFACE_FIXTURE);
    const { files, notes } = siriToolsFrom(projectRoot, DECLARATION, 'Expo Name');

    expect(files.map((file) => file.fileName)).toEqual(INTERFACE_FILES);
    expect(notes).toEqual([HANDLERS, HAND_WRITTEN]);
    expect(siriToolFilesFrom(projectRoot, DECLARATION, 'Expo Name')).toEqual(files);
  });
});
