import fs from 'fs';
import path from 'path';

import { declarationProblems, enumName, intentName, parseSiriTools } from '../siriTools/declaration';
import { siriToolFiles } from '../siriTools/swift';

const SOURCE = 'siri-tools.json';
const SAMPLES = ['siri-tools', 'siri-tools-interface'].map((folder) =>
  path.join(__dirname, 'fixtures', folder, SOURCE)
);

type Entry = Record<string, any>;
type MakeTool = (name: string, ...parameters: Entry[]) => Entry;

const CASES = { pending: 'Pending', shipped: 'Shipped' };

const enumParameter = (name: string, cases: Record<string, string> = CASES): Entry => ({
  name,
  type: 'enum',
  title: 'Choice',
  cases,
});
const stringParameter = (name: string): Entry => ({ name, type: 'string', title: 'Text' });

const described = (name: string, parameters: Entry[]): Entry => ({
  name,
  title: 'A Tool',
  description: 'Says something the person asked for.',
  parameters,
});

/** Answers from a function the developer writes. */
const interfaceOnlyTool: MakeTool = (name, ...parameters) => described(name, parameters);

/** Answers from an API, and sends every parameter in the URL. */
const requestTool: MakeTool = (name, ...parameters) => ({
  ...described(name, parameters),
  request: {
    method: 'GET',
    url: `https://api.example.com/things?${parameters.map(({ name: sent }) => `${sent}={${sent}}`).join('&')}`,
  },
  reply: 'It is {status}.',
});

/** The developer writes the whole tool in Swift, so prebuild generates nothing for it. */
const handWrittenTool: MakeTool = (name, ...parameters) => ({ ...described(name, parameters), handWritten: true });

const GENERATED: [string, MakeTool][] = [
  ['a request tool', requestTool],
  ['an interface-only entry', interfaceOnlyTool],
];
const EVERY_KIND: [string, MakeTool][] = [...GENERATED, ['a hand-written entry', handWrittenTool]];

const problemsOf = (...tools: Entry[]) => declarationProblems({ tools });

const typeProblem = (tool: number, parameter: number, type: string, owner: string) =>
  `tools[${tool}].parameters[${parameter}].name: its type would be "${type}", ${owner}; rename the parameter`;
const USED_BY_THE_GENERATED_SWIFT = 'a name the generated Swift already uses';
const LOOKED_UP_FOR_A_LITERAL = 'the name Swift looks up for the type of a literal';
const typeOfTheTool = (name: string) => `the type of the tool "${name}"`;
const typeOfTheParameter = (parameter: string, tool: string) =>
  `the type of the parameter "${parameter}" of the tool "${tool}"`;

const memberProblem = (name: string) =>
  `tools[0].parameters[0].cases: "${name}" is a name the Swift enum already has; rename the case`;

/**
 * Each of these, as the name of a generated enum, stops swiftc on the generated files with SIRI_AI_PREVIEW on, or
 * (`NSNull`) compiles and changes what the reply code does. Checked one declaration at a time against the iOS 27.3
 * SDK and SyrupAIKit 0.4.0.
 */
const ENUMS_NAMED_LIKE_WHAT_THE_SWIFT_USES: [string, string, string][] = [
  ['SiriTool', 'answers', 'SiriToolAnswers'],
  ['Siri', 'toolAnswers', 'SiriToolAnswers'],
  ['SiriTools', 'generated', 'SiriToolsGenerated'],
  ['Siri', 'toolsGenerated', 'SiriToolsGenerated'],
  ['Siri', 'tool', 'SiriTool'],
  ['Tool', 'failure', 'ToolFailure'],
  ['Localized', 'stringResource', 'LocalizedStringResource'],
  ['LocalizedString', 'resource', 'LocalizedStringResource'],
  ['Display', 'representation', 'DisplayRepresentation'],
  ['TypeDisplay', 'representation', 'TypeDisplayRepresentation'],
  ['Returns', 'value', 'ReturnsValue'],
  ['Provides', 'dialog', 'ProvidesDialog'],
  ['Character', 'set', 'CharacterSet'],
  ['URL', 'session', 'URLSession'],
  ['URL', 'request', 'URLRequest'],
  ['UR', 'l', 'URL'],
  ['HTTPURL', 'response', 'HTTPURLResponse'],
  ['JSON', 'serialization', 'JSONSerialization'],
  ['NS', 'number', 'NSNumber'],
  ['NS', 'null', 'NSNull'],
  ['CFGet', 'typeID', 'CFGetTypeID'],
  ['CFBooleanGet', 'typeID', 'CFBooleanGetTypeID'],
];

/**
 * Swift looks each of these names up in the app for the type of a literal that is given no other. An enum named
 * `StringLiteralType` or `IntegerLiteralType` stops swiftc on the generated files with SIRI_AI_PREVIEW on. One of
 * the other four stops an untyped literal in the app's own Swift: `0.5`, `true`, `"a"`, or one character made of
 * two code points, such as a flag. Checked one declaration at a time against the iOS 27.3 SDK and SyrupAIKit 0.4.0.
 */
const ENUMS_NAMED_LIKE_THE_TYPE_OF_A_LITERAL: [string, string, string][] = [
  ['StringLiteral', 'type', 'StringLiteralType'],
  ['String', 'literalType', 'StringLiteralType'],
  ['IntegerLiteral', 'type', 'IntegerLiteralType'],
  ['Integer', 'literalType', 'IntegerLiteralType'],
  ['FloatLiteral', 'type', 'FloatLiteralType'],
  ['Float', 'literalType', 'FloatLiteralType'],
  ['BooleanLiteral', 'type', 'BooleanLiteralType'],
  ['Boolean', 'literalType', 'BooleanLiteralType'],
  ['UnicodeScalar', 'type', 'UnicodeScalarType'],
  ['Unicode', 'scalarType', 'UnicodeScalarType'],
  ['ExtendedGraphemeCluster', 'type', 'ExtendedGraphemeClusterType'],
  ['ExtendedGrapheme', 'clusterType', 'ExtendedGraphemeClusterType'],
  ['Extended', 'graphemeClusterType', 'ExtendedGraphemeClusterType'],
];

describe('declarationProblems, given an enum parameter whose Swift type is taken', () => {
  describe.each(GENERATED)('in %s', (_kind, make) => {
    it.each(ENUMS_NAMED_LIKE_WHAT_THE_SWIFT_USES)(
      'reports "%s" with the enum parameter "%s": the generated Swift uses %s',
      (tool, parameter, type) => {
        expect(problemsOf(make(tool, enumParameter(parameter)))).toEqual([
          typeProblem(0, 0, type, USED_BY_THE_GENERATED_SWIFT),
        ]);
      }
    );

    it.each(ENUMS_NAMED_LIKE_THE_TYPE_OF_A_LITERAL)(
      'reports "%s" with the enum parameter "%s": Swift looks up %s for a literal',
      (tool, parameter, type) => {
        expect(problemsOf(make(tool, enumParameter(parameter)))).toEqual([
          typeProblem(0, 0, type, LOOKED_UP_FOR_A_LITERAL),
        ]);
      }
    );

    it('reports an enum parameter named "intent": its type would be the tool\'s own', () => {
      expect(problemsOf(make('GetOrders', enumParameter('intent')))).toEqual([
        typeProblem(0, 0, 'GetOrdersIntent', typeOfTheTool('GetOrders')),
      ]);
    });

    it.each<[string, Entry[], string[]]>([
      [
        'a tool declared after it',
        [make('Get', enumParameter('ordersIntent')), interfaceOnlyTool('GetOrders')],
        [typeProblem(0, 0, 'GetOrdersIntent', typeOfTheTool('GetOrders'))],
      ],
      [
        'a tool declared before it',
        [requestTool('GetOrders'), make('Get', enumParameter('ordersIntent'))],
        [typeProblem(1, 0, 'GetOrdersIntent', typeOfTheTool('GetOrders'))],
      ],
      [
        'a hand-written tool, whose type the developer writes',
        [handWrittenTool('MarkAllRead'), make('MarkAll', stringParameter('scope'), enumParameter('readIntent'))],
        [typeProblem(1, 1, 'MarkAllReadIntent', typeOfTheTool('MarkAllRead'))],
      ],
    ])('reports an enum parameter with the type of %s', (_label, tools, problems) => {
      expect(problemsOf(...tools)).toEqual(problems);
    });

    it.each<[string, Entry[], string[]]>([
      [
        'an interface-only entry',
        [interfaceOnlyTool('Get', enumParameter('ordersRoom')), make('GetOrders', enumParameter('room'))],
        [typeProblem(1, 0, 'GetOrdersRoom', typeOfTheParameter('ordersRoom', 'Get'))],
      ],
      [
        'a request tool',
        [
          requestTool('GetOrders', enumParameter('room')),
          make('Get', stringParameter('city'), enumParameter('ordersRoom')),
        ],
        [typeProblem(1, 1, 'GetOrdersRoom', typeOfTheParameter('room', 'GetOrders'))],
      ],
    ])('reports the later of two enum parameters with one type, the earlier in %s', (_label, tools, problems) => {
      expect(problemsOf(...tools)).toEqual(problems);
    });

    it('reports every enum parameter that shares a type, each against the first', () => {
      expect(
        problemsOf(
          make('A', enumParameter('bCD')),
          make('AB', enumParameter('cD')),
          make('ABC', enumParameter('d'), enumParameter('intent'))
        )
      ).toEqual([
        typeProblem(1, 0, 'ABCD', typeOfTheParameter('bCD', 'A')),
        typeProblem(2, 0, 'ABCD', typeOfTheParameter('bCD', 'A')),
        typeProblem(2, 1, 'ABCIntent', typeOfTheTool('ABC')),
      ]);
    });

    it.each<[string, Entry[]]>([
      [
        'one enum parameter name in two tools',
        [make('GetOrders', enumParameter('status')), make('GetTrips', enumParameter('status'))],
      ],
      ['two enum parameters in one tool', [make('PlanTrip', enumParameter('room'), enumParameter('cabin'))]],
      ['a text parameter named "intent"', [make('GetOrders', stringParameter('intent'))]],
      ['a text parameter whose name would spell a type in use', [make('SiriTool', stringParameter('answers'))]],
      ['an enum parameter that only starts like a type in use', [make('SiriTool', enumParameter('answersNow'))]],
      ['a tool that only starts like a type in use', [make('URLSessions', enumParameter('kind'))]],
      ['a text parameter that would spell the type of a literal', [make('StringLiteral', stringParameter('type'))]],
      ['an enum parameter that only starts like such a type', [make('String', enumParameter('literalTypes'))]],
    ])('accepts %s', (_label, tools) => {
      expect(problemsOf(...tools)).toEqual([]);
    });

    it.each<[string, Entry[], string[]]>([
      [
        'a tool declared twice',
        [make('GetOrders', enumParameter('status')), make('GetOrders', enumParameter('status'))],
        ['tools[1].name: "GetOrders" is declared twice'],
      ],
      [
        'a parameter declared twice',
        [make('GetOrders', enumParameter('status'), enumParameter('status'))],
        ['tools[0].parameters[1].name: "status" is declared twice'],
      ],
      [
        'a tool name that has a problem of its own',
        [make('GetOrdersIntent', enumParameter('intent'))],
        ['tools[0].name: leave off "Intent"; it is added for you'],
      ],
      [
        'a parameter name that has a problem of its own',
        [interfaceOnlyTool('GetOrders', enumParameter('status')), make('Get', enumParameter('OrdersStatus'))],
        ['tools[1].parameters[0].name: must be a Swift property name like orderNumber'],
      ],
    ])('says nothing more about %s', (_label, tools, problems) => {
      expect(problemsOf(...tools)).toEqual(problems);
    });
  });

  it.each<[string, Entry[]]>([
    ['named "intent"', [handWrittenTool('GetOrders', enumParameter('intent'))]],
    ['whose name would spell a type in use', [handWrittenTool('SiriTool', enumParameter('answers'))]],
    ['whose name would spell the type of a literal', [handWrittenTool('StringLiteral', enumParameter('type'))]],
    [
      'whose name would spell another parameter\'s type',
      [handWrittenTool('Get', enumParameter('ordersRoom')), interfaceOnlyTool('GetOrders', enumParameter('room'))],
    ],
    [
      'after a generated parameter of the same spelling',
      [interfaceOnlyTool('GetOrders', enumParameter('room')), handWrittenTool('Get', enumParameter('ordersRoom'))],
    ],
  ])('accepts a hand-written entry with an enum parameter %s: no enum is generated for it', (_label, tools) => {
    expect(problemsOf(...tools)).toEqual([]);
  });

  it('stops parseSiriTools with the problem', () => {
    const problem = typeProblem(0, 0, 'SiriToolAnswers', USED_BY_THE_GENERATED_SWIFT);
    expect(() => parseSiriTools({ tools: [interfaceOnlyTool('SiriTool', enumParameter('answers'))] }, SOURCE)).toThrow(
      new Error(`expo-syrup-ai-kit: ${SOURCE} has problems:\n  - ${problem}`)
    );
  });
});

describe('declarationProblems, given a tool whose Swift type is taken', () => {
  /** `struct AppIntent` hides the App Intents protocol of that name from every tool in the app. */
  it.each(EVERY_KIND)('reports %s named "App"', (_kind, make) => {
    expect(problemsOf(make('App'))).toEqual([
      'tools[0].name: its type would be "AppIntent", a name the generated Swift already uses; rename the tool',
    ]);
  });

  it.each(GENERATED)('says nothing more about the enum parameters of %s named "App"', (_kind, make) => {
    expect(problemsOf(make('App', enumParameter('intents')))).toEqual([
      'tools[0].name: its type would be "AppIntent", a name the generated Swift already uses; rename the tool',
    ]);
  });

  /** swiftc compiles a tool of each of these names; `ToolIntent` is a protocol the tool macro names with its module. */
  it.each(EVERY_KIND)('accepts %s named Tool, Apps, OpenApp or Siri', (_kind, make) => {
    expect(problemsOf(make('Tool'), make('Apps'), make('OpenApp'), make('Siri'))).toEqual([]);
  });
});

describe('declarationProblems, given an enum case named like a member of the enum', () => {
  /**
   * `enum <Name>: String, AppEnum` has these already: the two display properties prebuild writes, the `allCases`
   * Swift adds, and `defaultResolverSpecification` from App Intents, on which swiftc 6.4 crashes.
   */
  const MEMBERS = [
    'allCases',
    'typeDisplayRepresentation',
    'caseDisplayRepresentations',
    'defaultResolverSpecification',
  ];

  describe.each(EVERY_KIND)('in %s', (_kind, make) => {
    it.each(MEMBERS)('reports the case %s', (name) => {
      expect(problemsOf(make('GetOrders', enumParameter('status', { pending: 'Pending', [name]: 'Other' })))).toEqual([
        memberProblem(name),
      ]);
    });

    it('reports each such case, and a keyword as before', () => {
      const cases = { allCases: 'All', pending: 'Pending', default: 'Default', typeDisplayRepresentation: 'Type' };
      expect(problemsOf(make('GetOrders', enumParameter('status', cases)))).toEqual([
        memberProblem('allCases'),
        'tools[0].parameters[0].cases: "default" must be a Swift case name like firstClass',
        memberProblem('typeDisplayRepresentation'),
      ]);
    });

    /** swiftc compiles an enum with each of these as a case. */
    it('accepts cases named like members that a case does not clash with', () => {
      const cases = {
        all: 'All',
        allCase: 'All',
        rawValue: 'Raw',
        hashValue: 'Hash',
        persistentIdentifier: 'Identifier',
        displayRepresentation: 'Display',
        localizedStringResource: 'Text',
      };
      expect(problemsOf(make('GetOrders', enumParameter('status', cases)))).toEqual([]);
    });
  });
});

/** A line of generated Swift without its comment and the text of its string literals, none of which spans lines. */
function codeOf(line: string): string {
  let code = '';
  let inString = false;
  for (let index = 0; index < line.length; index += 1) {
    const character = line[index];
    if (inString) {
      if (character === '\\') index += 1;
      else if (character === '"') inString = false;
    } else if (character === '"') inString = true;
    else if (line.startsWith('//', index)) break;
    else code += character;
  }
  return code;
}

/** The capitalised names in `swift`, leaving out the compilation conditions on its `#if` lines. */
function capitalisedNames(swift: string): string[] {
  return swift
    .split('\n')
    .filter((line) => !line.trim().startsWith('#'))
    .flatMap((line) => codeOf(line).match(/\b[A-Z][A-Za-z0-9_]*\b/g) ?? []);
}

/** Every tool and enum parameter name that gives a generated enum the type `name`. */
function enumsNamed(name: string): [string, string][] {
  return Array.from({ length: name.length - 1 }, (_, index) => index + 1)
    .filter((split) => /[A-Z]/.test(name.charAt(split)))
    .map((split) => [name.slice(0, split), name.charAt(split).toLowerCase() + name.slice(split + 1)]);
}

describe('the names the generated Swift uses', () => {
  const samples = SAMPLES.map((file) => JSON.parse(fs.readFileSync(file, 'utf8')));
  const declarations = samples.map((sample) => parseSiriTools(sample, SOURCE));
  const namedAfterTheDeclaration = new Set(
    declarations.flatMap(({ tools }) =>
      tools.flatMap((tool) => [
        intentName(tool.name),
        ...tool.parameters.filter(({ type }) => type === 'enum').map(({ name }) => enumName(tool.name, name)),
      ])
    )
  );
  const used = [
    ...new Set(
      declarations
        .flatMap((declaration) => siriToolFiles(declaration, 'Siri Spike'))
        .flatMap((file) => capitalisedNames(file.contents))
        .filter((name) => !namedAfterTheDeclaration.has(name))
    ),
  ].sort();
  const possibleEnums = used.filter((name) => enumsNamed(name).length > 0);
  const tools = used.filter((name) => name.endsWith('Intent')).map((name) => name.slice(0, -'Intent'.length));

  it('are found in what the two samples generate', () => {
    expect(used).toEqual(
      expect.arrayContaining([
        'AppEnum',
        'AppIntent',
        'EvalSwitch',
        'LocalizedStringResource',
        'SiriTool',
        'SiriToolAnswers',
        'SiriToolsGenerated',
        'String',
        'ToolFailure',
        'URLSession',
      ])
    );
    expect(possibleEnums).toEqual(expect.arrayContaining(['SiriToolAnswers', 'ToolFailure', 'URL', 'URLSession']));
    expect(possibleEnums).not.toContain('String');
    expect(tools).toEqual(['App']);
  });

  it('leave out the types named after the samples\' own tools and parameters', () => {
    expect(used).not.toContain('GetOrdersIntent');
    expect(used).not.toContain('GetOrdersStatus');
    expect(used).not.toContain('BookTripIntent');
  });

  it.each(possibleEnums.flatMap((name) => enumsNamed(name).map(([tool, parameter]) => [name, tool, parameter])))(
    'cannot be the type of a generated enum: %s, from the tool "%s" and the enum parameter "%s"',
    (_name, tool, parameter) => {
      expect(problemsOf(interfaceOnlyTool(tool, enumParameter(parameter)))).not.toEqual([]);
    }
  );

  it.each(tools.flatMap((tool) => EVERY_KIND.map(([kind, make]): [string, string, MakeTool] => [tool, kind, make])))(
    'cannot be the type of a tool: %s, as %s',
    (tool, _kind, make) => {
      expect(problemsOf(make(tool))).not.toEqual([]);
    }
  );
});
