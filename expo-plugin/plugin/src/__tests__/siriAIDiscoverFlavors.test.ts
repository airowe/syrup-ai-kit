import fs from 'fs';
import path from 'path';

import { declarationProblems } from '../siriTools/declaration';

const SKILL_DIR = path.join(__dirname, '..', '..', '..', 'skills', 'siri-ai-discover');
const FLAVORS_DIR = path.join(SKILL_DIR, 'flavors');
const FLAVORS = ['shopping', 'social'];

type Tool = { name: string; description: string; parameters: { name: string; description?: string }[]; handWritten?: boolean };

const read = (flavor: string) => fs.readFileSync(path.join(FLAVORS_DIR, `${flavor}.md`), 'utf8');

function toolsOf(markdown: string): Tool[] {
  const block = /```json\n([\s\S]*?)\n```/.exec(markdown);
  if (!block) throw new Error('no json block');
  return JSON.parse(block[1]).tools;
}

/** The tool named in the first column of each row of the requests table, with the rest of its row. */
function requestRows(markdown: string): Map<string, string> {
  const rows = markdown.split('\n').flatMap((line) => {
    const row = /^\| `([A-Za-z]+)` \|(.*)\|$/.exec(line);
    return row ? [[row[1], row[2]] as const] : [];
  });
  return new Map(rows);
}

it('has a file for each flavor, and the skill points at every one', () => {
  expect(fs.readdirSync(FLAVORS_DIR).sort()).toEqual(FLAVORS.map((flavor) => `${flavor}.md`));
  const skill = fs.readFileSync(path.join(SKILL_DIR, 'SKILL.md'), 'utf8');
  for (const flavor of FLAVORS) expect(skill).toContain(`flavors/${flavor}.md`);
});

describe.each(FLAVORS)('the %s flavor', (flavor) => {
  const markdown = read(flavor);
  const tools = toolsOf(markdown);

  it('declares tools the plugin accepts', () => {
    expect(declarationProblems({ tools })).toEqual([]);
  });

  it('has 5 to 8 requests, each with a declared tool and a filled-in row', () => {
    expect(tools.length).toBeGreaterThanOrEqual(5);
    expect(tools.length).toBeLessThanOrEqual(8);
    const rows = requestRows(markdown);
    expect([...rows.keys()]).toEqual(tools.map((tool) => tool.name));
    for (const row of rows.values()) expect(row.split(' | ').every((cell) => cell.trim() !== '')).toBe(true);
  });

  it('asks before every action, and only then', () => {
    const rows = requestRows(markdown);
    for (const tool of tools) {
      expect([tool.name, /Siri confirms first/.test(rows.get(tool.name) ?? '')]).toEqual([tool.name, tool.handWritten === true]);
    }
  });

  it('gives every parameter an example value', () => {
    for (const parameter of tools.flatMap((tool) => tool.parameters)) expect(parameter.description).toMatch(/like (\d|')/);
  });
});
