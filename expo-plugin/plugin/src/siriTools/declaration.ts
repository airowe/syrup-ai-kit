import { didYouMean } from '../suggestion';

export const SCALAR_TYPES = ['string', 'int', 'double', 'bool', 'date'] as const;
export type ScalarType = (typeof SCALAR_TYPES)[number];
const PARAMETER_TYPES = [...SCALAR_TYPES, 'enum'] as const;

/** What other languages call these types, which no spelling check would connect to them. */
const TYPE_ALIASES = {
  number: ['int', 'double'],
  num: ['int', 'double'],
  integer: ['int'],
  boolean: ['bool'],
  float: ['double'],
  text: ['string'],
};

const METHODS = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] as const;
export type HttpMethod = (typeof METHODS)[number];

export type ToolParameter =
  | { name: string; type: ScalarType; title: string; description?: string }
  | { name: string; type: 'enum'; title: string; description?: string; cases: Record<string, string> };

export type ToolRequest = { method: HttpMethod; url: string; body: string[] };

/** `dialog`: Siri speaks the reply and ends the turn. `value`: Siri gets the reply to use, so it can chain tools. */
const RETURNS = ['dialog', 'value'] as const;
export type ToolReturns = (typeof RETURNS)[number];

/** What Siri sees of a tool, whichever way it answers. */
type ToolInterface = {
  name: string;
  title: string;
  description: string;
  parameters: ToolParameter[];
  returns: ToolReturns;
};

/** Answers from an API: the generated tool sends the request and fills the reply template from the response. */
export type RequestTool = ToolInterface & { request: ToolRequest; reply: string };

/** Interface-only: answers from `SiriToolAnswers.<function>`, which the developer writes in Swift. */
export type InterfaceOnlyTool = ToolInterface & { request?: undefined; reply?: undefined };

/** A tool the plugin generates. An entry marked `handWritten` is the developer's to write, so it is not one. */
export type ToolDeclaration = RequestTool | InterfaceOnlyTool;

export type SiriToolsDeclaration = { appName?: string; tools: ToolDeclaration[] };

const TYPE_NAME = /^[A-Z][A-Za-z0-9]*$/;
const PROPERTY_NAME = /^[a-z][A-Za-z0-9]*$/;
const FIELD_PATH = /^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)*$/;
const URL_PLACEHOLDER = /\{([^{}]*)\}/g;

/** Keywords that can't be a bare property or case name, plus names the generated intent already uses. */
const RESERVED = new Set(
  (
    'associatedtype class deinit enum extension fileprivate func import init inout internal let open operator ' +
    'private precedencegroup protocol public rethrows static struct subscript typealias var break case catch ' +
    'continue default defer do else fallthrough for guard if in repeat return throw switch where while as Any ' +
    'await false is nil self Self super throws true try title description perform'
  ).split(' ')
);

/** Reserved for parameters, though Swift accepts each as the name of a function. */
const FINE_AS_A_FUNCTION = new Set(['open', 'await', 'title', 'description', 'perform']);

/**
 * The module-level names the generated Swift uses or declares, apart from the types it names after a tool or an
 * enum parameter. A type of the app with one of these names hides it from every generated file.
 */
const USED_NAMES = new Set(
  (
    'AppEnum AppIntent AppIntents Array Bool CFBooleanGetTypeID CFGetTypeID CharacterSet Date Dictionary ' +
    'DisplayRepresentation Double EvalSwitch Foundation HTTPURLResponse Int IntentDescription IntentResult ' +
    'JSONSerialization LocalizedStringResource NSNull NSNumber Parameter ProvidesDialog ReturnsValue Sendable ' +
    'SiriTool SiriToolAnswers SiriToolsGenerated String Substring SyrupAIKit ToolFailure ' +
    'TypeDisplayRepresentation URL URLRequest URLSession'
  ).split(' ')
);

/**
 * Swift looks each of these up in the app for the type of a literal that is given no other. An enum of the name
 * stops such literals compiling, or changes their type: the generated Swift's for the first two, and the app's own
 * for all six.
 */
const LITERAL_TYPE_NAMES = new Set([
  'StringLiteralType',
  'IntegerLiteralType',
  'FloatLiteralType',
  'BooleanLiteralType',
  'UnicodeScalarType',
  'ExtendedGraphemeClusterType',
]);

/** What every `enum <Name>: String, AppEnum` has already, so that a case of the same name does not compile. */
const ENUM_MEMBERS = new Set([
  'allCases',
  'typeDisplayRepresentation',
  'caseDisplayRepresentations',
  'defaultResolverSpecification',
]);

const TOOL_FIELDS = [
  'name',
  'title',
  'description',
  'parameters',
  'request',
  'reply',
  'returns',
  'javascript',
  'handWritten',
];
const PARAMETER_FIELDS = ['name', 'type', 'title', 'description', 'cases'];
const REQUEST_FIELDS = ['method', 'url', 'body'];

type Json = Record<string, unknown>;

const isObject = (value: unknown): value is Json => typeof value === 'object' && value !== null && !Array.isArray(value);
const isText = (value: unknown): value is string => typeof value === 'string' && value.trim() !== '';

function textProblem(value: unknown, path: string): string[] {
  return isText(value) ? [] : [`${path}: must be a non-empty string`];
}

function unknownFields(value: Json, allowed: string[], path: string): string[] {
  return Object.keys(value)
    .filter((key) => !allowed.includes(key))
    .map((key) => `${path}: unknown field "${key}"${didYouMean(key, allowed)}`);
}

function duplicates(names: unknown[], path: (index: number) => string): string[] {
  return names.flatMap((name, index) =>
    typeof name === 'string' && names.indexOf(name) !== index ? [`${path(index)}: "${name}" is declared twice`] : []
  );
}

/** Each tool is written to a file named after it, and a Mac's disk takes names that differ only by case as one. */
function caseTwins(names: unknown[], path: (index: number) => string): string[] {
  return names.flatMap((name, index) => {
    if (typeof name !== 'string') return [];
    const earlier = names.slice(0, index).filter((other): other is string => typeof other === 'string');
    const twin = earlier.find((other) => other.toLowerCase() === name.toLowerCase());
    return twin === undefined || earlier.includes(name)
      ? []
      : [`${path(index)}: "${name}" differs from "${twin}" only by case; the two would share one file`];
  });
}

const isIdentifier = (name: unknown, pattern: RegExp): name is string =>
  typeof name === 'string' && pattern.test(name) && !RESERVED.has(name);

function identifierProblems(name: unknown, pattern: RegExp, path: string, example: string): string[] {
  if (typeof name !== 'string' || !pattern.test(name)) return [`${path}: must be a ${example}`];
  return RESERVED.has(name) ? [`${path}: "${name}" is a Swift keyword`] : [];
}

function caseNameProblems(name: string, path: string): string[] {
  if (ENUM_MEMBERS.has(name)) return [`${path}: "${name}" is a name the Swift enum already has; rename the case`];
  return isIdentifier(name, PROPERTY_NAME) ? [] : [`${path}: "${name}" must be a Swift case name like firstClass`];
}

function casesProblems(parameter: Json, path: string): string[] {
  const { cases } = parameter;
  if (parameter.type !== 'enum') return cases === undefined ? [] : [`${path}.cases: only enum parameters have cases`];
  if (!isObject(cases) || Object.keys(cases).length === 0 || !Object.values(cases).every(isText)) {
    return [`${path}.cases: must map case names to titles, like {"economy": "Economy"}`];
  }
  return Object.keys(cases).flatMap((name) => caseNameProblems(name, `${path}.cases`));
}

/** Optional, and one line: Siri reads it to know what to fill the parameter with. */
function parameterDescriptionProblems(description: unknown, path: string): string[] {
  if (description === undefined) return [];
  if (!isText(description)) return [`${path}: must be a non-empty string`];
  return /[\r\n]/.test(description) ? [`${path}: must be one line`] : [];
}

function typeProblems(type: unknown, path: string): string[] {
  if ((PARAMETER_TYPES as readonly unknown[]).includes(type)) return [];
  return [`${path}: must be one of ${PARAMETER_TYPES.join(', ')}${didYouMean(type, PARAMETER_TYPES, TYPE_ALIASES)}`];
}

function parameterProblems(parameter: unknown, path: string): string[] {
  if (!isObject(parameter)) return [`${path}: must be an object`];
  return [
    ...unknownFields(parameter, PARAMETER_FIELDS, path),
    ...identifierProblems(parameter.name, PROPERTY_NAME, `${path}.name`, 'Swift property name like orderNumber'),
    ...typeProblems(parameter.type, `${path}.type`),
    ...textProblem(parameter.title, `${path}.title`),
    ...parameterDescriptionProblems(parameter.description, `${path}.description`),
    ...casesProblems(parameter, path),
  ];
}

export function urlPlaceholders(url: string): string[] {
  return [...url.matchAll(URL_PLACEHOLDER)].flatMap(([, name]) => (name === undefined ? [] : [name]));
}

function requestProblems(request: unknown, parameterNames: string[], path: string): string[] {
  if (!isObject(request)) return [`${path}: must be an object`];
  const problems = unknownFields(request, REQUEST_FIELDS, path);
  if (!(METHODS as readonly unknown[]).includes(request.method)) {
    problems.push(`${path}.method: must be one of ${METHODS.join(', ')}`);
  }
  if (typeof request.url !== 'string' || !request.url.startsWith('https://')) {
    problems.push(`${path}.url: must start with https://`);
  } else {
    for (const name of urlPlaceholders(request.url)) {
      if (!parameterNames.includes(name)) problems.push(`${path}.url: {${name}} is not a parameter`);
    }
  }
  const { body } = request;
  if (body !== undefined) {
    if (!Array.isArray(body) || !body.every((name) => typeof name === 'string')) {
      problems.push(`${path}.body: must be an array of parameter names`);
    } else if (request.method === 'GET') {
      problems.push(`${path}.body: GET requests have no body`);
    } else {
      for (const name of body) {
        if (!parameterNames.includes(name)) problems.push(`${path}.body: "${name}" is not a parameter`);
      }
    }
  }
  return problems;
}

/** Placeholders in a reply, or `undefined` if a `{` is never closed. */
export function replyPlaceholders(reply: string): string[] | undefined {
  const placeholders: string[] = [];
  let rest = reply;
  for (let open = rest.indexOf('{'); open !== -1; open = rest.indexOf('{')) {
    const close = rest.indexOf('}', open);
    if (close === -1) return undefined;
    placeholders.push(rest.slice(open + 1, close));
    rest = rest.slice(close + 1);
  }
  return placeholders;
}

function replyProblems(reply: unknown, path: string): string[] {
  if (!isText(reply)) return [`${path}: must be a non-empty string`];
  const placeholders = replyPlaceholders(reply);
  if (!placeholders) return [`${path}: has a { without a matching }`];
  return placeholders
    .filter((placeholder) => !FIELD_PATH.test(placeholder))
    .map((placeholder) => `${path}: {${placeholder}} must be a response field path like {order.status}`);
}

/** Parameters that never reach the API would make Siri ask the person for something that does nothing. */
function unusedParameterProblems(tool: Json, parameters: unknown[], path: string): string[] {
  const request = isObject(tool.request) ? tool.request : {};
  const used = new Set([
    ...(typeof request.url === 'string' ? urlPlaceholders(request.url) : []),
    ...(Array.isArray(request.body) ? request.body : []),
  ]);
  return parameters.flatMap((parameter, index) =>
    isObject(parameter) && typeof parameter.name === 'string' && !used.has(parameter.name)
      ? [`${path}.parameters[${index}]: "${parameter.name}" is not used in request.url or request.body`]
      : []
  );
}

type EntryKind = 'request' | 'interfaceOnly' | 'handWritten';

/** How an entry answers. Either of `request` and `reply` makes it a request tool, so that a missing one is reported. */
function entryKind(tool: Json): EntryKind {
  if (tool.request !== undefined || tool.reply !== undefined) return 'request';
  return tool.handWritten === true ? 'handWritten' : 'interfaceOnly';
}

/** The function an interface-only tool answers from: the tool's name with its first character lowercased. */
export function answerFunction(toolName: string): string {
  return toolName.charAt(0).toLowerCase() + toolName.slice(1);
}

/** The Swift type of a tool: the one prebuild generates, or the one the developer writes for a hand-written entry. */
export function intentName(toolName: string): string {
  return `${toolName}Intent`;
}

/** The Swift type prebuild generates for an enum parameter: the tool's name, then the parameter's, capitalised. */
export function enumName(toolName: string, parameterName: string): string {
  return toolName + parameterName.charAt(0).toUpperCase() + parameterName.slice(1);
}

const USED_BY_THE_SWIFT = 'a name the generated Swift already uses';
const LOOKED_UP_FOR_A_LITERAL = 'the name Swift looks up for the type of a literal';

/** `javascript` and `handWritten` each put the answer somewhere other than `request` and `reply`. */
function oneWayProblems(tool: Json, path: string): string[] {
  const elsewhere = [
    ...(tool.javascript === undefined ? [] : ['javascript']),
    ...(tool.handWritten === true ? ['handWritten'] : []),
  ];
  const requestFields = ['request', 'reply'].filter((field) => tool[field] !== undefined);
  return elsewhere.flatMap((field) =>
    requestFields.map((requestField) => `${path}: has "${field}" and "${requestField}"; an entry answers one way`)
  );
}

function toolNameProblems(tool: Json, path: string): string[] {
  const { name } = tool;
  if (typeof name === 'string' && name.endsWith('Intent')) return [`${path}: leave off "Intent"; it is added for you`];
  const problems = identifierProblems(name, TYPE_NAME, path, 'Swift type name like GetOrderStatus');
  if (typeof name !== 'string' || problems.length > 0) return problems;
  const type = intentName(name);
  if (USED_NAMES.has(type)) return [`${path}: its type would be "${type}", ${USED_BY_THE_SWIFT}; rename the tool`];
  const answers = answerFunction(name);
  return entryKind(tool) === 'interfaceOnly' && RESERVED.has(answers) && !FINE_AS_A_FUNCTION.has(answers)
    ? [`${path}: its function would be "${answers}", a Swift keyword; rename the tool or mark it "handWritten"`]
    : [];
}

/** The checks only a request tool has: its request, that the request uses every parameter, and its reply. */
function requestToolProblems(tool: Json, parameters: unknown[], names: unknown[], path: string): string[] {
  return [
    ...requestProblems(tool.request, names.filter((name): name is string => typeof name === 'string'), `${path}.request`),
    ...unusedParameterProblems(tool, parameters, path),
    ...replyProblems(tool.reply, `${path}.reply`),
  ];
}

function toolProblems(tool: unknown, path: string): string[] {
  if (!isObject(tool)) return [`${path}: must be an object`];
  const parameters = tool.parameters ?? [];
  if (!Array.isArray(parameters)) return [`${path}.parameters: must be an array`];
  const names = parameters.map((parameter) => (isObject(parameter) ? parameter.name : undefined));
  return [
    ...unknownFields(tool, TOOL_FIELDS, path),
    ...oneWayProblems(tool, path),
    ...toolNameProblems(tool, `${path}.name`),
    ...textProblem(tool.title, `${path}.title`),
    ...textProblem(tool.description, `${path}.description`),
    ...parameters.flatMap((parameter, index) => parameterProblems(parameter, `${path}.parameters[${index}]`)),
    ...duplicates(names, (index) => `${path}.parameters[${index}].name`),
    ...(entryKind(tool) === 'request' ? requestToolProblems(tool, parameters, names, path) : []),
    ...(tool.returns === undefined || (RETURNS as readonly unknown[]).includes(tool.returns)
      ? []
      : [`${path}.returns: must be "dialog" or "value"`]),
    ...(tool.javascript === undefined ? [] : textProblem(tool.javascript, `${path}.javascript`)),
    ...(tool.handWritten === undefined || typeof tool.handWritten === 'boolean'
      ? []
      : [`${path}.handWritten: must be true or false`]),
  ];
}

type EnumType = { type: string; tool: string; parameter: string; path: string };

/**
 * The enum prebuild generates for each enum parameter of `tool`. None for a hand-written entry, for which it
 * generates nothing, and none under a tool or parameter name that has a problem already: the fix renames the enum.
 */
function enumTypes(tool: unknown, path: string): EnumType[] {
  if (!isObject(tool) || entryKind(tool) === 'handWritten' || !Array.isArray(tool.parameters)) return [];
  const { name } = tool;
  if (typeof name !== 'string' || toolNameProblems(tool, path).length > 0) return [];
  return tool.parameters.flatMap((parameter, index) =>
    isObject(parameter) && parameter.type === 'enum' && isIdentifier(parameter.name, PROPERTY_NAME)
      ? [
          {
            type: enumName(name, parameter.name),
            tool: name,
            parameter: parameter.name,
            path: `${path}.parameters[${index}].name`,
          },
        ]
      : []
  );
}

/** What has the type of `current` already, in words; `undefined` when the type is free. */
function enumTypeOwner(current: EnumType, earlier: EnumType[], intents: Map<string, string>): string | undefined {
  if (USED_NAMES.has(current.type)) return USED_BY_THE_SWIFT;
  if (LITERAL_TYPE_NAMES.has(current.type)) return LOOKED_UP_FOR_A_LITERAL;
  const tool = intents.get(current.type);
  if (tool !== undefined) return `the type of the tool "${tool}"`;
  // Two of one type under one tool name are a parameter or a tool that is declared twice, which is reported as that.
  const first = earlier.find((other) => other.type === current.type && other.tool !== current.tool);
  return first && `the type of the parameter "${first.parameter}" of the tool "${first.tool}"`;
}

/**
 * Every tool and every generated enum is a Swift type of the app. An enum with the type of a tool, of an earlier
 * enum or of something the generated Swift uses is declared twice, or hides that name from the generated files; one
 * named like the type of a literal becomes that type.
 */
function enumTypeProblems(tools: unknown[]): string[] {
  const intents = new Map(
    tools.flatMap((tool): [string, string][] =>
      isObject(tool) && typeof tool.name === 'string' ? [[intentName(tool.name), tool.name]] : []
    )
  );
  const enums = tools.flatMap((tool, index) => enumTypes(tool, `tools[${index}]`));
  return enums.flatMap((current, index) => {
    const owner = enumTypeOwner(current, enums.slice(0, index), intents);
    return owner === undefined
      ? []
      : [`${current.path}: its type would be "${current.type}", ${owner}; rename the parameter`];
  });
}

/** Every problem with a declaration, in a form a person can fix from; empty when it's valid. */
export function declarationProblems(input: unknown): string[] {
  if (!isObject(input)) return ['the declaration must be a JSON object'];
  const problems = unknownFields(input, ['appName', 'tools', '$schema'], 'declaration');
  if (input.appName !== undefined) problems.push(...textProblem(input.appName, 'appName'));
  const { tools } = input;
  if (!Array.isArray(tools) || tools.length === 0) return [...problems, 'tools: must be a non-empty array'];
  const names = tools.map((tool) => (isObject(tool) ? tool.name : undefined));
  return [
    ...problems,
    ...tools.flatMap((tool, index) => toolProblems(tool, `tools[${index}]`)),
    ...duplicates(names, (index) => `tools[${index}].name`),
    ...caseTwins(names, (index) => `tools[${index}].name`),
    ...enumTypeProblems(tools),
  ];
}

function ignoredHandlersNote(count: number): string[] {
  if (count === 0) return [];
  const entries = count === 1 ? '1 entry names' : `${count} entries name`;
  return [`${entries} a "javascript" handler, which the plugin ignores: Swift answers Siri, not JavaScript`];
}

function handWrittenNote(names: unknown[]): string[] {
  const count = names.length;
  if (count === 0) return [];
  const entries = count === 1 ? '1 entry is hand-written and was' : `${count} entries are hand-written and were`;
  return [`${entries} not generated: ${names.join(', ')}`];
}

/**
 * What prebuild tells the developer about a declaration it accepted, in at most two lines: how many entries name a
 * `javascript` handler, which is ignored, and which entries are hand-written, so nothing was generated for them.
 */
export function declarationNotes(input: unknown): string[] {
  const tools = isObject(input) && Array.isArray(input.tools) ? input.tools.filter(isObject) : [];
  return [
    ...ignoredHandlersNote(tools.filter((tool) => isText(tool.javascript)).length),
    ...handWrittenNote(tools.filter((tool) => tool.handWritten === true).map((tool) => tool.name)),
  ];
}

function withDefaults(tool: Json): ToolDeclaration {
  const { request } = tool;
  const requestAndReply = isObject(request)
    ? {
        request: {
          method: request.method as HttpMethod,
          url: request.url as string,
          body: (request.body ?? []) as string[],
        },
        reply: tool.reply as string,
      }
    : {};
  return {
    name: tool.name as string,
    title: tool.title as string,
    description: tool.description as string,
    parameters: (tool.parameters ?? []) as ToolParameter[],
    ...requestAndReply,
    returns: (tool.returns ?? 'dialog') as ToolReturns,
  };
}

/**
 * The tools to generate, with defaults filled in, or an error listing every problem in `source`. Hand-written
 * entries are checked like the rest and then left out.
 */
export function parseSiriTools(input: unknown, source: string): SiriToolsDeclaration {
  const problems = declarationProblems(input);
  if (problems.length > 0) {
    throw new Error(
      `expo-syrup-ai-kit: ${source} has problems:\n${problems.map((problem) => `  - ${problem}`).join('\n')}`
    );
  }
  const { appName, tools } = input as Json;
  return {
    ...(typeof appName === 'string' && { appName }),
    tools: (tools as Json[]).filter((tool) => tool.handWritten !== true).map(withDefaults),
  };
}
