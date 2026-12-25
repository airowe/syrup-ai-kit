import fs from 'fs';
import path from 'path';

import { answerFunction, declarationNotes, declarationProblems, parseSiriTools } from '../siriTools/declaration';

const SOURCE = 'siri-tools.json';
const SAMPLE = path.join(__dirname, 'fixtures', 'siri-tools', 'siri-tools.json');

type Entry = Record<string, any>;

/** Answers from an API: has both `request` and `reply`. */
function requestTool(name = 'GetOrderStatus'): Entry {
  return {
    name,
    title: 'Get Order Status',
    description: 'Tells the person where an order is.',
    parameters: [{ name: 'orderNumber', type: 'string', title: 'Order Number' }],
    request: { method: 'GET', url: 'https://api.example.com/orders/{orderNumber}' },
    reply: 'Order {id} is {status}.',
  };
}

/** Answers from a function the developer writes: has neither `request` nor `reply`. */
function interfaceOnlyTool(name = 'GetUnreadNotifications'): Entry {
  return {
    name,
    title: 'Get Unread Notifications',
    description: 'Says how many unread notifications the person has.',
    parameters: [],
  };
}

/** The developer writes the whole tool in Swift. */
function handWrittenTool(name = 'MarkAllRead'): Entry {
  return {
    name,
    title: 'Mark All Read',
    description: 'Marks every notification as read and says how many were marked.',
    parameters: [],
    handWritten: true,
  };
}

const KINDS: [string, (name?: string) => Entry][] = [
  ['a request tool', requestTool],
  ['an interface-only entry', interfaceOnlyTool],
  ['a hand-written entry', handWrittenTool],
];
const WITHOUT_A_REQUEST = KINDS.slice(1);

const changed = (make: (name?: string) => Entry, change: (tool: Entry) => void): Entry => {
  const tool = make();
  change(tool);
  return tool;
};

const problemsOf = (...tools: Entry[]) => declarationProblems({ tools });

const EVERY_PARAMETER_TYPE = [
  { name: 'city', type: 'string', title: 'City' },
  { name: 'nights', type: 'int', title: 'Nights' },
  { name: 'budget', type: 'double', title: 'Budget' },
  { name: 'refundable', type: 'bool', title: 'Refundable' },
  { name: 'departure', type: 'date', title: 'Departure' },
  { name: 'cabin', type: 'enum', title: 'Cabin', cases: { economy: 'Economy', business: 'Business' } },
];

const upperFirst = (name: string) => name.charAt(0).toUpperCase() + name.slice(1);

/** Every keyword that swiftc 6.4 refuses as `static func <name>()`, checked one by one against the iOS 27.3 SDK. */
const NOT_A_FUNCTION_NAME = (
  'as associatedtype break case catch class continue default defer deinit do else enum extension fallthrough ' +
  'false fileprivate for func guard if import in init inout internal is let nil operator precedencegroup private ' +
  'protocol public repeat rethrows return self static struct subscript super switch throw throws true try ' +
  'typealias var where while'
).split(' ');

/** In the validator's reserved set, though swiftc accepts each as a function name. */
const RESERVED_ALL_THE_SAME = ['open', 'await', 'title', 'description', 'perform'];

/** Words Swift gives a meaning only in some places; swiftc accepts each as a function name. */
const FINE_AS_A_FUNCTION_NAME = ['a', 'getURL', 'importContacts', 'async', 'get', 'set', 'some', 'type', 'actor', 'macro'];

/** Tool names that are a keyword only once every letter is lowercased, with the function each really gets. */
const KEYWORD_ONLY_IN_LOWERCASE = [
  ['FilePrivate', 'filePrivate'],
  ['TypeAlias', 'typeAlias'],
  ['InOut', 'inOut'],
  ['FallThrough', 'fallThrough'],
  ['ReThrows', 'reThrows'],
];

const keywordProblem = (name: string, index = 0) =>
  `tools[${index}].name: its function would be "${name}", a Swift keyword; rename the tool or mark it "handWritten"`;

describe('declarationProblems, by the way an entry answers', () => {
  it.each<[string, Entry[]]>([
    ['an interface-only entry', [interfaceOnlyTool()]],
    ['a hand-written entry', [handWrittenTool()]],
    ['one entry of each kind', [requestTool(), interfaceOnlyTool(), handWrittenTool()]],
    ['only interface-only entries', [interfaceOnlyTool('GetUnreadNotifications'), interfaceOnlyTool('GetLatestPost')]],
    ['only hand-written entries', [handWrittenTool('MarkAllRead'), handWrittenTool('AddToCart')]],
    ['handWritten false on an interface-only entry', [changed(interfaceOnlyTool, (tool) => (tool.handWritten = false))]],
    ['handWritten false on a request tool', [changed(requestTool, (tool) => (tool.handWritten = false))]],
    [
      'a javascript handler on an interface-only entry',
      [changed(interfaceOnlyTool, (tool) => (tool.javascript = 'unread-notifications'))],
    ],
    ['a javascript handler on a hand-written entry', [changed(handWrittenTool, (tool) => (tool.javascript = 'mark-all-read'))]],
    ['an interface-only entry that leaves parameters out', [changed(interfaceOnlyTool, (tool) => delete tool.parameters)]],
    ['returns "value" on an interface-only entry', [changed(interfaceOnlyTool, (tool) => (tool.returns = 'value'))]],
  ])('accepts %s', (_label, tools) => {
    expect(problemsOf(...tools)).toEqual([]);
  });

  it.each(WITHOUT_A_REQUEST)('does not ask %s to use its parameters in a request', (_label, make) => {
    expect(problemsOf(changed(make, (tool) => (tool.parameters = EVERY_PARAMETER_TYPE)))).toEqual([]);
  });

  it.each<[string, Entry, string[]]>([
    ['a request without a reply', changed(requestTool, (tool) => delete tool.reply), ['tools[0].reply: must be a non-empty string']],
    [
      'a reply without a request',
      changed(requestTool, (tool) => delete tool.request),
      [
        'tools[0].request: must be an object',
        'tools[0].parameters[0]: "orderNumber" is not used in request.url or request.body',
      ],
    ],
    [
      'a hand-written entry that also has a request and a reply',
      changed(requestTool, (tool) => (tool.handWritten = true)),
      [
        'tools[0]: has "handWritten" and "request"; an entry answers one way',
        'tools[0]: has "handWritten" and "reply"; an entry answers one way',
      ],
    ],
    [
      'a hand-written entry that also has a reply',
      changed(handWrittenTool, (tool) => (tool.reply = 'Marked {count} as read.')),
      ['tools[0]: has "handWritten" and "reply"; an entry answers one way', 'tools[0].request: must be an object'],
    ],
    [
      'a javascript handler on an entry that also has a request and a reply',
      changed(requestTool, (tool) => (tool.javascript = 'order-status')),
      [
        'tools[0]: has "javascript" and "request"; an entry answers one way',
        'tools[0]: has "javascript" and "reply"; an entry answers one way',
      ],
    ],
    [
      'a javascript handler on an entry that also has a request',
      changed(interfaceOnlyTool, (tool) => {
        tool.javascript = 'unread-notifications';
        tool.request = { method: 'GET', url: 'https://api.example.com/notifications' };
      }),
      ['tools[0]: has "javascript" and "request"; an entry answers one way', 'tools[0].reply: must be a non-empty string'],
    ],
    [
      'an unknown field on an interface-only entry',
      changed(interfaceOnlyTool, (tool) => (tool.swift = 'unreadNotifications')),
      ['tools[0]: unknown field "swift"'],
    ],
    [
      'handWritten spelt another way, which would otherwise generate the tool',
      changed(interfaceOnlyTool, (tool) => (tool.handwritten = true)),
      ['tools[0]: unknown field "handwritten"; did you mean "handWritten"?'],
    ],
  ])('reports %s', (_label, tool, problems) => {
    expect(problemsOf(tool)).toEqual(problems);
  });

  it.each(['yes', 'true', 1, 0, null, {}])('reports handWritten %j, which is not true or false', (handWritten) => {
    expect(problemsOf(changed(interfaceOnlyTool, (tool) => (tool.handWritten = handWritten)))).toEqual([
      'tools[0].handWritten: must be true or false',
    ]);
  });

  it.each(['', '  ', 3, true, null, ['unread-notifications']])('reports javascript %j, which is not a name', (javascript) => {
    expect(problemsOf(changed(interfaceOnlyTool, (tool) => (tool.javascript = javascript)))).toEqual([
      'tools[0].javascript: must be a non-empty string',
    ]);
  });

  describe.each(WITHOUT_A_REQUEST)('still checks the rest of %s:', (_label, make) => {
    it.each<[string, (tool: Entry) => void, string[]]>([
      ['a missing title', (tool) => delete tool.title, ['tools[0].title: must be a non-empty string']],
      ['a blank description', (tool) => (tool.description = ' '), ['tools[0].description: must be a non-empty string']],
      ['a lowercase name', (tool) => (tool.name = 'markAllRead'), ['tools[0].name: must be a Swift type name like GetOrderStatus']],
      [
        'a name ending in Intent',
        (tool) => (tool.name = 'MarkAllReadIntent'),
        ['tools[0].name: leave off "Intent"; it is added for you'],
      ],
      ['parameters that are not an array', (tool) => (tool.parameters = {}), ['tools[0].parameters: must be an array']],
      [
        'an unknown parameter type',
        (tool) => (tool.parameters = [{ name: 'link', type: 'url', title: 'Link' }]),
        ['tools[0].parameters[0].type: must be one of string, int, double, bool, date, enum'],
      ],
      [
        'a parameter named with a Swift keyword',
        (tool) => (tool.parameters = [{ name: 'default', type: 'string', title: 'Default' }]),
        ['tools[0].parameters[0].name: "default" is a Swift keyword'],
      ],
      [
        'a duplicate parameter',
        (tool) =>
          (tool.parameters = [
            { name: 'city', type: 'string', title: 'City' },
            { name: 'city', type: 'int', title: 'Again' },
          ]),
        ['tools[0].parameters[1].name: "city" is declared twice'],
      ],
      [
        'an enum without cases',
        (tool) => (tool.parameters = [{ name: 'cabin', type: 'enum', title: 'Cabin' }]),
        ['tools[0].parameters[0].cases: must map case names to titles, like {"economy": "Economy"}'],
      ],
      ['an unknown returns', (tool) => (tool.returns = 'speech'), ['tools[0].returns: must be "dialog" or "value"']],
    ])('%s', (_rule, change, problems) => {
      expect(problemsOf(changed(make, change))).toEqual(problems);
    });
  });
});

describe('declarationProblems, tool names', () => {
  it.each([
    ['GetUnreadNotifications', 'getUnreadNotifications'],
    ['GetURL', 'getURL'],
    ['URLFor', 'uRLFor'],
    ['A', 'a'],
    ['Import', 'import'],
  ])('names the function of %s %s: only the first character is lowercased', (toolName, functionName) => {
    expect(answerFunction(toolName)).toBe(functionName);
  });

  it.each(NOT_A_FUNCTION_NAME.filter((name) => name !== 'self'))(
    'reports an interface-only entry whose function would be the keyword "%s"',
    (name) => {
      expect(problemsOf(interfaceOnlyTool(upperFirst(name)))).toEqual([keywordProblem(name)]);
    }
  );

  it.each(RESERVED_ALL_THE_SAME)('accepts an interface-only entry whose function would be "%s"', (name) => {
    expect(problemsOf(interfaceOnlyTool(upperFirst(name)))).toEqual([]);
  });

  it('reports a name that is itself a keyword once', () => {
    expect(problemsOf(interfaceOnlyTool('Self'))).toEqual(['tools[0].name: "Self" is a Swift keyword']);
  });

  it.each(FINE_AS_A_FUNCTION_NAME)('accepts an interface-only entry whose function would be "%s"', (name) => {
    expect(problemsOf(interfaceOnlyTool(upperFirst(name)))).toEqual([]);
  });

  it.each(KEYWORD_ONLY_IN_LOWERCASE)(
    'accepts the interface-only entry %s, whose function is %s and no keyword',
    (name, functionName) => {
      expect(answerFunction(name)).toBe(functionName);
      expect(problemsOf(interfaceOnlyTool(name))).toEqual([]);
    }
  );

  it.each([...NOT_A_FUNCTION_NAME.filter((name) => name !== 'self'), ...RESERVED_ALL_THE_SAME])(
    'accepts a request tool and a hand-written entry named after "%s", which need no such function',
    (name) => {
      expect(problemsOf(requestTool(upperFirst(name)))).toEqual([]);
      expect(problemsOf(handWrittenTool(upperFirst(name)))).toEqual([]);
    }
  );

  it('reports the keyword at the entry that has it', () => {
    expect(problemsOf(requestTool(), handWrittenTool('Repeat'), interfaceOnlyTool('Repeats'), interfaceOnlyTool('Return'))).toEqual([
      keywordProblem('return', 3),
    ]);
  });

  describe.each(KINDS)('%s whose name differs only by case', (_first, makeFirst) => {
    it.each(KINDS)('from the name of %s is reported: the two would share one file', (_second, makeSecond) => {
      expect(problemsOf(makeFirst('GetURL'), makeSecond('GetUrl'))).toEqual([
        'tools[1].name: "GetUrl" differs from "GetURL" only by case; the two would share one file',
      ]);
    });
  });

  it('reports each later name against the first one it matches', () => {
    const tools = [interfaceOnlyTool('GetURL'), requestTool('GetOrderStatus'), handWrittenTool('GetUrl'), requestTool('Geturl')];
    expect(problemsOf(...tools)).toEqual([
      'tools[2].name: "GetUrl" differs from "GetURL" only by case; the two would share one file',
      'tools[3].name: "Geturl" differs from "GetURL" only by case; the two would share one file',
    ]);
  });

  it('says a repeated name is declared twice, and nothing about its case', () => {
    expect(problemsOf(interfaceOnlyTool('GetURL'), handWrittenTool('GetURL'))).toEqual([
      'tools[1].name: "GetURL" is declared twice',
    ]);
    expect(problemsOf(interfaceOnlyTool('GetURL'), handWrittenTool('GetUrl'), requestTool('GetURL'))).toEqual([
      'tools[2].name: "GetURL" is declared twice',
      'tools[1].name: "GetUrl" differs from "GetURL" only by case; the two would share one file',
    ]);
  });
});

describe('parseSiriTools, by the way an entry answers', () => {
  it('keeps an interface-only entry as its interface, with the defaults filled in', () => {
    const declaration = parseSiriTools(
      { tools: [changed(interfaceOnlyTool, (tool) => (tool.parameters = EVERY_PARAMETER_TYPE.slice(0, 2)))] },
      SOURCE
    );
    expect(declaration.tools).toStrictEqual([
      {
        name: 'GetUnreadNotifications',
        title: 'Get Unread Notifications',
        description: 'Says how many unread notifications the person has.',
        parameters: EVERY_PARAMETER_TYPE.slice(0, 2),
        returns: 'dialog',
      },
    ]);
  });

  it('treats missing parameters as none and keeps returns "value"', () => {
    const tool = changed(interfaceOnlyTool, (entry) => {
      delete entry.parameters;
      entry.returns = 'value';
    });
    const [parsed] = parseSiriTools({ tools: [tool] }, SOURCE).tools;
    expect(parsed).toMatchObject({ parameters: [], returns: 'value' });
  });

  it('leaves out the javascript handler, which the plugin ignores', () => {
    const tool = changed(interfaceOnlyTool, (entry) => (entry.javascript = 'unread-notifications'));
    expect(parseSiriTools({ tools: [tool] }, SOURCE).tools[0]).not.toHaveProperty('javascript');
  });

  it('leaves hand-written entries out of the tools to generate, and keeps the order of the rest', () => {
    const declaration = parseSiriTools(
      { tools: [handWrittenTool('AddToCart'), interfaceOnlyTool(), handWrittenTool(), requestTool()] },
      SOURCE
    );
    expect(declaration.tools.map((tool) => tool.name)).toEqual(['GetUnreadNotifications', 'GetOrderStatus']);
    expect(declaration.tools[1]).toMatchObject({ request: { method: 'GET', body: [] }, reply: 'Order {id} is {status}.' });
  });

  it('has nothing to generate when every entry is hand-written', () => {
    expect(parseSiriTools({ appName: 'Shop', tools: [handWrittenTool(), handWrittenTool('AddToCart')] }, SOURCE)).toEqual({
      appName: 'Shop',
      tools: [],
    });
  });

  it('throws one error naming the file and every problem', () => {
    const tool = changed(requestTool, (entry) => {
      entry.javascript = 'order-status';
      delete entry.reply;
    });
    expect(() => parseSiriTools({ tools: [tool, interfaceOnlyTool('Import')] }, SOURCE)).toThrow(
      'expo-syrup-ai-kit: siri-tools.json has problems:\n' +
        '  - tools[0]: has "javascript" and "request"; an entry answers one way\n' +
        '  - tools[0].reply: must be a non-empty string\n' +
        `  - ${keywordProblem('import', 1)}`
    );
  });
});

describe('declarationNotes', () => {
  const withHandler = (make: (name?: string) => Entry, name: string, javascript: string) =>
    changed(() => make(name), (tool) => (tool.javascript = javascript));

  const ONE_HANDLER = '1 entry names a "javascript" handler, which the plugin ignores: Swift answers Siri, not JavaScript';
  const TWO_HANDLERS = '2 entries name a "javascript" handler, which the plugin ignores: Swift answers Siri, not JavaScript';

  it.each<[string, Entry[], string[]]>([
    ['nothing about request tools', [requestTool()], []],
    ['nothing about an interface-only entry without a handler', [interfaceOnlyTool()], []],
    [
      'one entry that names a javascript handler',
      [withHandler(interfaceOnlyTool, 'GetUnreadNotifications', 'unread-notifications'), requestTool()],
      [ONE_HANDLER],
    ],
    [
      'how many entries name a javascript handler',
      [
        withHandler(interfaceOnlyTool, 'GetUnreadNotifications', 'unread-notifications'),
        requestTool(),
        withHandler(interfaceOnlyTool, 'GetLatestPost', 'latest-post'),
      ],
      [TWO_HANDLERS],
    ],
    ['one hand-written entry', [requestTool(), handWrittenTool()], ['1 entry is hand-written and was not generated: MarkAllRead']],
    [
      'the hand-written entries, in the order they are declared',
      [handWrittenTool(), interfaceOnlyTool(), handWrittenTool('AddToCart')],
      ['2 entries are hand-written and were not generated: MarkAllRead, AddToCart'],
    ],
    [
      'the handlers first, then the hand-written entries',
      [
        withHandler(interfaceOnlyTool, 'GetUnreadNotifications', 'unread-notifications'),
        withHandler(handWrittenTool, 'MarkAllRead', 'mark-all-read'),
      ],
      [TWO_HANDLERS, '1 entry is hand-written and was not generated: MarkAllRead'],
    ],
    ['nothing about handWritten false', [changed(interfaceOnlyTool, (tool) => (tool.handWritten = false))], []],
  ])('says %s', (_label, tools, notes) => {
    expect(declarationNotes({ tools })).toEqual(notes);
  });

  it('never says more than two lines', () => {
    const tools = Array.from({ length: 12 }, (_unused, index) =>
      withHandler(index % 2 === 0 ? interfaceOnlyTool : handWrittenTool, `Tool${index}`, `tool-${index}`)
    );
    const notes = declarationNotes({ tools });
    expect(notes).toHaveLength(2);
    expect(notes.every((note) => !note.includes('\n'))).toBe(true);
    expect(notes[0]).toMatch(/^12 entries name /);
    expect(notes[1]).toBe('6 entries are hand-written and were not generated: Tool1, Tool3, Tool5, Tool7, Tool9, Tool11');
  });

  it('has nothing to say about the approved request-tool sample', () => {
    expect(declarationNotes(JSON.parse(fs.readFileSync(SAMPLE, 'utf8')))).toEqual([]);
  });

  it.each([undefined, null, 'tools', 3, [], {}, { tools: 'none' }, { tools: [null, 3, 'tool', []] }])(
    'says nothing, and does not throw, for %j',
    (input) => {
      expect(declarationNotes(input)).toEqual([]);
    }
  );

  it('does not change what it is given', () => {
    const input = { tools: [withHandler(handWrittenTool, 'MarkAllRead', 'mark-all-read')] };
    const before = JSON.stringify(input);
    declarationNotes(input);
    expect(JSON.stringify(input)).toBe(before);
  });
});
