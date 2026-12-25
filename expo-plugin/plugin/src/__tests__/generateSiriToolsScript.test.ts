import fs from 'fs';
import os from 'os';
import path from 'path';

import { SUPPORT_FILE } from '../siriTools/swift';

// The script loads the built plugin. Mapping the two modules it loads to their sources lets this run without a build.
jest.mock('../../build/siriTools/declaration', () => jest.requireActual('../siriTools/declaration'), { virtual: true });
jest.mock('../../build/siriTools/swift', () => jest.requireActual('../siriTools/swift'), { virtual: true });

const SCRIPT = path.join(__dirname, '..', '..', '..', 'scripts', 'generate-siri-tools.js');
const FIXTURES = path.join(__dirname, 'fixtures');
const INTERFACE_FIXTURE = path.join(FIXTURES, 'siri-tools-interface');
const REQUEST_SAMPLE = path.join(FIXTURES, 'siri-tools');
const DECLARATION = 'siri-tools.json';

const INTERFACE_FILES = [
  SUPPORT_FILE,
  'GetUnreadNotificationsIntent.swift',
  'SearchMessagesIntent.swift',
  'GetOrdersIntent.swift',
  'PlanTripIntent.swift',
  'GetOrderStatusIntent.swift',
];

describe('scripts/generate-siri-tools.js', () => {
  let outputDir: string;

  /** Runs the script in this process with `args`, and returns what it printed. */
  function run(...args: string[]): { stdout: string[]; stderr: string[] } {
    const argv = process.argv;
    const log = jest.spyOn(console, 'log').mockImplementation(() => {});
    const error = jest.spyOn(console, 'error').mockImplementation(() => {});
    process.argv = ['node', SCRIPT, ...args];
    try {
      jest.isolateModules(() => require(SCRIPT));
      return { stdout: log.mock.calls.map(([line]) => String(line)), stderr: error.mock.calls.map(([line]) => String(line)) };
    } finally {
      process.argv = argv;
      log.mockRestore();
      error.mockRestore();
    }
  }

  beforeEach(() => {
    outputDir = fs.mkdtempSync(path.join(os.tmpdir(), 'siri-tools-script-'));
  });

  afterEach(() => {
    fs.rmSync(outputDir, { recursive: true, force: true });
  });

  it('writes the interface-only fixture byte for byte as approved, and names each file on stdout', () => {
    const { stdout } = run(path.join(INTERFACE_FIXTURE, DECLARATION), outputDir);

    expect(stdout).toEqual(INTERFACE_FILES.map((name) => path.join(outputDir, name)));
    expect(fs.readdirSync(outputDir).sort()).toEqual([...INTERFACE_FILES].sort());
    for (const name of INTERFACE_FILES) {
      const written = fs.readFileSync(path.join(outputDir, name));
      expect([name, written.equals(fs.readFileSync(path.join(INTERFACE_FIXTURE, name)))]).toEqual([name, true]);
    }
  });

  it('says on stderr what the plugin ignored and what it did not generate', () => {
    const { stderr } = run(path.join(INTERFACE_FIXTURE, DECLARATION), outputDir);

    expect(stderr).toEqual([
      '3 entries name a "javascript" handler, which the plugin ignores: Swift answers Siri, not JavaScript',
      '1 entry is hand-written and was not generated: MarkAllRead',
    ]);
  });

  it('says nothing on stderr for a declaration that has only request tools', () => {
    const { stdout, stderr } = run(path.join(REQUEST_SAMPLE, DECLARATION), outputDir);

    expect(stderr).toEqual([]);
    expect(stdout).toHaveLength(4);
    for (const name of fs.readdirSync(outputDir)) {
      const written = fs.readFileSync(path.join(outputDir, name));
      expect([name, written.equals(fs.readFileSync(path.join(REQUEST_SAMPLE, name)))]).toEqual([name, true]);
    }
  });
});
