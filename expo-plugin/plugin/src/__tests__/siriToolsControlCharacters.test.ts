import { parseSiriTools } from '../siriTools/declaration';
import { siriToolFiles, swiftString } from '../siriTools/swift';

const SOURCE = 'siri-tools.json';

const character = (codePoint: number) => String.fromCharCode(codePoint);

/** Every code point below U+0020, then U+007F. */
const CONTROL_CHARACTERS = [...Array.from({ length: 0x20 }, (_, codePoint) => codePoint), 0x7f].map(character);
const RAW_CONTROL_CHARACTER = /[\u0000-\u001f\u007f]/;
const RAW_CONTROL_CHARACTER_IN_A_LINE = /[\u0000-\u0009\u000b-\u001f\u007f]/;

/** Text a JSON declaration can hold: `"\f"`, `"\u0007"` and `"\u007f"` are ordinary JSON escapes. */
const CONTROLS = 'Form\ffeed, bell\u0007 and delete\u007f';
const CONTROLS_IN_SWIFT = 'Form\\u{C}feed, bell\\u{7} and delete\\u{7F}';

describe('swiftString, given control characters', () => {
  /**
   * swiftc stops at each of these, raw, with "unprintable ASCII character found in source file", in a string
   * literal and with SIRI_AI_PREVIEW off as well; a raw U+0000 gets a warning. Checked for each code point up to
   * U+00FF against the iOS 27.3 SDK.
   */
  it.each([
    ['\u0000', '"\\u{0}"'],
    ['\u0001', '"\\u{1}"'],
    ['\b', '"\\u{8}"'],
    ['\v', '"\\u{B}"'],
    ['\f', '"\\u{C}"'],
    ['\u000e', '"\\u{E}"'],
    ['\u001b', '"\\u{1B}"'],
    ['\u001f', '"\\u{1F}"'],
    ['\u007f', '"\\u{7F}"'],
    [CONTROLS, `"${CONTROLS_IN_SWIFT}"`],
  ])('writes %j as a Unicode escape', (value, expected) => {
    expect(swiftString(value)).toBe(expected);
  });

  it.each(CONTROL_CHARACTERS)('leaves no raw control character for %j', (control) => {
    expect(swiftString(`before${control}after`)).not.toMatch(RAW_CONTROL_CHARACTER);
  });

  it.each([
    ['\n', '"\\n"'],
    ['\r', '"\\r"'],
    ['\t', '"\\t"'],
  ])('keeps the short escape for %j', (value, expected) => {
    expect(swiftString(value)).toBe(expected);
  });

  it.each([' ', '~', '\u0080', '\u009f', '\u00a0', 'café', '\u2028', '\u2029', '\ufeff', '😀'])(
    'writes %j as it is: swiftc reads it in a string literal',
    (value) => {
      expect(swiftString(value)).toBe(`"${value}"`);
    }
  );
});

describe('siriToolFiles, given control characters in every text of a declaration', () => {
  const declaration = parseSiriTools(
    {
      appName: CONTROLS,
      tools: [
        {
          name: 'GetOrders',
          title: CONTROLS,
          description: CONTROLS,
          parameters: [
            {
              name: 'status',
              type: 'enum',
              title: CONTROLS,
              description: CONTROLS,
              cases: { pending: CONTROLS },
            },
          ],
          request: { method: 'GET', url: `https://api.example.com/orders?status={status}&note=${CONTROLS}` },
          reply: `${CONTROLS} {count}`,
        },
        { name: 'GetUnreadNotifications', title: CONTROLS, description: CONTROLS },
      ],
    },
    SOURCE
  );
  const files = siriToolFiles(declaration, CONTROLS);

  it.each(files.map((file) => [file.fileName, file.contents]))(
    'writes no raw control character into %s',
    (_name, contents) => {
      expect(contents).not.toMatch(RAW_CONTROL_CHARACTER_IN_A_LINE);
    }
  );

  it.each([
    ['the app name', 'SiriToolsGenerated.swift', `static let tool = SiriTool(appName: "${CONTROLS_IN_SWIFT}")`],
    ['a title', 'GetOrdersIntent.swift', `static let title: LocalizedStringResource = "${CONTROLS_IN_SWIFT}"`],
    ['a description', 'GetOrdersIntent.swift', `static let description = IntentDescription("${CONTROLS_IN_SWIFT}")`],
    [
      'a parameter title and description',
      'GetOrdersIntent.swift',
      `@Parameter(title: "${CONTROLS_IN_SWIFT}", description: "${CONTROLS_IN_SWIFT}")`,
    ],
    ['a case title', 'GetOrdersIntent.swift', `.pending: "${CONTROLS_IN_SWIFT}",`],
    [
      'a URL',
      'GetOrdersIntent.swift',
      `url: "https://api.example.com/orders?status={status}&note=${CONTROLS_IN_SWIFT}",`,
    ],
    ['a reply', 'GetOrdersIntent.swift', `SiriToolsGenerated.reply("${CONTROLS_IN_SWIFT} {count}", from:`],
    [
      'the title of an interface-only tool',
      'GetUnreadNotificationsIntent.swift',
      `static let title: LocalizedStringResource = "${CONTROLS_IN_SWIFT}"`,
    ],
  ])('escapes %s', (_label, fileName, swift) => {
    expect(files.find((file) => file.fileName === fileName)?.contents).toContain(swift);
  });
});
