import fs from 'fs';
import path from 'path';

import { declarationProblems } from '../siriTools/declaration';

const SKILL = path.join(__dirname, '..', '..', '..', 'skills', 'siri-ai-discover', 'SKILL.md');
const HEADING = '### `siri-tools.json`';
const FENCE = '```';

/** The first json block under `heading`, which must come before the next heading. */
function jsonBlockUnder(markdown: string, heading: string): string {
  const lines = markdown.split('\n');
  const start = lines.indexOf(heading);
  if (start === -1) throw new Error(`no heading ${heading}`);
  const section = lines.slice(start + 1);
  const open = section.indexOf(`${FENCE}json`);
  const nextHeading = section.findIndex((line) => /^#{1,6} /.test(line));
  if (open === -1 || (nextHeading !== -1 && nextHeading < open)) throw new Error(`no json block under ${heading}`);
  const close = section.indexOf(FENCE, open + 1);
  if (close === -1) throw new Error(`the json block under ${heading} is never closed`);
  return section.slice(open + 1, close).join('\n');
}

/** A skill with a json block above the heading and one under it, which holds `block`. */
const markdown = (block: string) =>
  [
    '# Skill',
    '',
    `${FENCE}json`,
    '{ "tools": [] }',
    FENCE,
    '',
    HEADING,
    '',
    'One entry per kept tool:',
    '',
    `${FENCE}json`,
    block,
    FENCE,
    '',
    '### Next',
    '',
  ].join('\n');

describe("the discover skill's siri-tools.json", () => {
  it('is a declaration the plugin accepts as written', () => {
    const declaration = JSON.parse(jsonBlockUnder(fs.readFileSync(SKILL, 'utf8'), HEADING));
    expect(declarationProblems(declaration)).toEqual([]);
  });

  it('is read from the block under its heading, and a single entry there is not a declaration', () => {
    const entry = '{ "name": "GetUnreadNotifications", "title": "Get Unread Notifications", "description": "Says.", "parameters": [] }';
    expect(jsonBlockUnder(markdown(entry), HEADING)).toBe(entry);
    expect(declarationProblems(JSON.parse(jsonBlockUnder(markdown(entry), HEADING)))).not.toEqual([]);
    expect(declarationProblems(JSON.parse(jsonBlockUnder(markdown(`{ "tools": [${entry}] }`), HEADING)))).toEqual([]);
  });

  it.each([
    ['the heading is missing', '# Skill\n', 'no heading ### `siri-tools.json`'],
    [
      'the block sits under a later heading',
      `${HEADING}\n\n### Next\n\n${FENCE}json\n{}\n${FENCE}\n`,
      'no json block under ### `siri-tools.json`',
    ],
    ['the block is never closed', `${HEADING}\n\n${FENCE}json\n{}\n`, 'the json block under ### `siri-tools.json` is never closed'],
  ])('is not found when %s', (_label, text, message) => {
    expect(() => jsonBlockUnder(text, HEADING)).toThrow(message);
  });
});
