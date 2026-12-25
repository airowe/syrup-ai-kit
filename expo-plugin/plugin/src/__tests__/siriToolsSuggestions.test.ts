import { declarationProblems, parseSiriTools } from '../siriTools/declaration';

const SOURCE = 'siri-tools.json';
const TYPE_PROBLEM = 'tools[0].parameters[0].type: must be one of string, int, double, bool, date, enum';

function validTool(): Record<string, any> {
  return {
    name: 'GetOrderStatus',
    title: 'Get Order Status',
    description: 'Tells the person where an order is.',
    parameters: [{ name: 'orderNumber', type: 'string', title: 'Order Number' }],
    request: { method: 'GET', url: 'https://api.example.com/orders/{orderNumber}' },
    reply: 'Order {id} is {status}.',
  };
}

function withTool(change: (tool: Record<string, any>) => void): unknown {
  const tool = validTool();
  change(tool);
  return { tools: [tool] };
}

const withType = (type: unknown) => withTool((tool) => (tool.parameters[0].type = type));

describe('a suggestion in a declaration problem', () => {
  it('names the field a misspelt one was meant to be, next to the problem that the field is missing', () => {
    const declaration = withTool((tool) => {
      tool.desciption = tool.description;
      delete tool.description;
    });
    expect(declarationProblems(declaration)).toEqual([
      'tools[0]: unknown field "desciption"; did you mean "description"?',
      'tools[0].description: must be a non-empty string',
    ]);
  });

  it.each([
    ['parameter', 'parameters'],
    ['requests', 'request'],
    ['replay', 'reply'],
    ['return', 'returns'],
    ['javaScript', 'javascript'],
    ['handwritten', 'handWritten'],
    ['titel', 'title'],
  ])('follows the unknown tool field "%s" with "%s"', (field, suggested) => {
    expect(declarationProblems(withTool((tool) => (tool[field] = true)))).toEqual([
      `tools[0]: unknown field "${field}"; did you mean "${suggested}"?`,
    ]);
  });

  it.each(['icon', 'swift', 'url', 'type', 'handler'])(
    'follows the unknown tool field "%s" with nothing, since no field is close to it',
    (field) => {
      expect(declarationProblems(withTool((tool) => (tool[field] = true)))).toEqual([
        `tools[0]: unknown field "${field}"`,
      ]);
    }
  );

  it.each([
    ['nam', 'name'],
    ['types', 'type'],
    ['titel', 'title'],
    ['descripton', 'description'],
    ['casess', 'cases'],
    ['tite', 'title'],
    ['case', 'cases'],
  ])('follows the unknown parameter field "%s" with "%s"', (field, suggested) => {
    expect(declarationProblems(withTool((tool) => (tool.parameters[0][field] = 'Order')))).toEqual([
      `tools[0].parameters[0]: unknown field "${field}"; did you mean "${suggested}"?`,
    ]);
  });

  it.each(['required', 'tag', 'kind'])('follows the unknown parameter field "%s" with nothing, since no field is close to it', (field) => {
    expect(declarationProblems(withTool((tool) => (tool.parameters[0][field] = 'Order')))).toEqual([
      `tools[0].parameters[0]: unknown field "${field}"`,
    ]);
  });

  it.each([
    ['uri', 'url'],
    ['methods', 'method'],
    ['bodi', 'body'],
  ])('follows the unknown request field "%s" with "%s"', (field, suggested) => {
    expect(declarationProblems(withTool((tool) => (tool.request[field] = 'x')))).toEqual([
      `tools[0].request: unknown field "${field}"; did you mean "${suggested}"?`,
    ]);
  });

  it.each(['auth', 'headers', 'query'])(
    'follows the unknown request field "%s" with nothing, since no field is close to it',
    (field) => {
      expect(declarationProblems(withTool((tool) => (tool.request[field] = 'x')))).toEqual([
        `tools[0].request: unknown field "${field}"`,
      ]);
    }
  );

  it.each([
    ['appname', 'appName'],
    ['schema', '$schema'],
    ['toolz', 'tools'],
  ])('follows the unknown top-level field "%s" with "%s"', (field, suggested) => {
    expect(declarationProblems({ tools: [validTool()], [field]: 'x' })).toEqual([
      `declaration: unknown field "${field}"; did you mean "${suggested}"?`,
    ]);
  });

  it('names tools when the list is under another name', () => {
    expect(declarationProblems({ tool: [validTool()] })).toEqual([
      'declaration: unknown field "tool"; did you mean "tools"?',
      'tools: must be a non-empty array',
    ]);
  });

  it.each(['version', 'name', 'plugins'])(
    'follows the unknown top-level field "%s" with nothing, since no field is close to it',
    (field) => {
      expect(declarationProblems({ tools: [validTool()], [field]: 'x' })).toEqual([
        `declaration: unknown field "${field}"`,
      ]);
    }
  );

  it.each([
    ['number', '"int" or "double"'],
    ['integer', '"int"'],
    ['boolean', '"bool"'],
    ['float', '"double"'],
    ['text', '"string"'],
  ])('follows the type "%s", which other languages use, with %s', (type, suggested) => {
    expect(declarationProblems(withType(type))).toEqual([`${TYPE_PROBLEM}; did you mean ${suggested}?`]);
  });

  it.each([
    ['Number', '"int" or "double"'],
    ['Boolean', '"bool"'],
    ['INTEGER', '"int"'],
    ['Text', '"string"'],
  ])('reads the type "%s" without its case', (type, suggested) => {
    expect(declarationProblems(withType(type))).toEqual([`${TYPE_PROBLEM}; did you mean ${suggested}?`]);
  });

  it.each([
    ['String', 'string'],
    ['Int', 'int'],
    ['Double', 'double'],
    ['Bool', 'bool'],
    ['dates', 'date'],
    ['strng', 'string'],
  ])('follows the misspelt type "%s" with "%s"', (type, suggested) => {
    expect(declarationProblems(withType(type))).toEqual([`${TYPE_PROBLEM}; did you mean "${suggested}"?`]);
  });

  it.each<[string, unknown]>([
    ['"url"', 'url'],
    ['"array"', 'array'],
    ['"object"', 'object'],
    ['"datetime"', 'datetime'],
    ['an empty string', ''],
    ['a number', 3],
    ['null', null],
    ['nothing', undefined],
    ['"any"', 'any'],
    ['"list"', 'list'],
    ['a list', ['string']],
  ])('follows the type %s with nothing', (_label, type) => {
    expect(declarationProblems(withType(type))).toEqual([TYPE_PROBLEM]);
  });

  it('reaches the developer in the message that stops prebuild', () => {
    const declaration = withTool((tool) => {
      tool.desciption = tool.description;
      delete tool.description;
      tool.parameters[0].type = 'number';
    });
    expect(() => parseSiriTools(declaration, SOURCE)).toThrow(
      new Error(
        `expo-syrup-ai-kit: ${SOURCE} has problems:\n` +
          '  - tools[0]: unknown field "desciption"; did you mean "description"?\n' +
          '  - tools[0].description: must be a non-empty string\n' +
          `  - ${TYPE_PROBLEM}; did you mean "int" or "double"?`
      )
    );
  });

  it('is not added to a declaration with no problems', () => {
    expect(declarationProblems({ $schema: './schema.json', appName: 'Orders', tools: [validTool()] })).toEqual([]);
  });
});
