import { didYouMean, editDistance, suggestions } from '../suggestion';

const OPTIONS = ['version', 'branch', 'preview', 'evals', 'tools', 'skills'];
const PARAMETER_FIELDS = ['name', 'type', 'title', 'description', 'cases'];
const REQUEST_FIELDS = ['method', 'url', 'body'];
const TYPES = ['string', 'int', 'double', 'bool', 'date', 'enum'];
const TYPE_ALIASES = { number: ['int', 'double'], num: ['int', 'double'], integer: ['int'], boolean: ['bool'] };

describe('editDistance', () => {
  it.each([
    ['the same word', 'tools', 'tools', 0],
    ['one letter missing', 'tool', 'tools', 1],
    ['one letter too many', 'toolss', 'tools', 1],
    ['one letter changed', 'tolls', 'tools', 1],
    ['a letter missing in the middle', 'desciption', 'description', 1],
    ['a capital, which counts as a change', 'handwritten', 'handWritten', 1],
    ['two letters swapped, which is two changes', 'titel', 'title', 2],
    ['a word in the other case', 'get', 'GET', 3],
    ['an empty word', '', 'url', 3],
    ['kitten and sitting', 'kitten', 'sitting', 3],
    ['flaw and lawn', 'flaw', 'lawn', 2],
    ['saturday and sunday', 'saturday', 'sunday', 3],
    ['intention and execution', 'intention', 'execution', 5],
  ])('counts the changes for %s', (_label, from, to, changes) => {
    expect(editDistance(from, to)).toBe(changes);
    expect(editDistance(to, from)).toBe(changes);
  });
});

describe('suggestions', () => {
  it.each([
    ['tool', OPTIONS, 'tools'],
    ['eval', OPTIONS, 'evals'],
    ['skill', OPTIONS, 'skills'],
    ['previews', OPTIONS, 'preview'],
    ['Tools', OPTIONS, 'tools'],
    ['titel', PARAMETER_FIELDS, 'title'],
    ['uri', REQUEST_FIELDS, 'url'],
  ])('suggests the one known name within two changes of "%s"', (name, known, suggested) => {
    expect(suggestions(name, known)).toEqual([suggested]);
  });

  it.each([
    ['tag', OPTIONS],
    ['ref', OPTIONS],
    ['name', OPTIONS],
    ['target', OPTIONS],
    ['TOOLS', OPTIONS],
    ['auth', REQUEST_FIELDS],
    ['url', TYPES],
  ])('suggests nothing for "%s", which is more than two changes from every known name', (name, known) => {
    expect(suggestions(name, known)).toEqual([]);
  });

  it.each([
    ['sourcName', ['sourceName', 'sourName'], ['sourceName', 'sourName']],
    ['GUT', ['GET', 'PUT'], ['GET', 'PUT']],
  ])('suggests nothing for "%s", which is within two changes of more than one known name', (name, known, within) => {
    expect(within.map((candidate) => editDistance(name, candidate) <= 2)).toEqual(within.map(() => true));
    expect(suggestions(name, known)).toEqual([]);
  });

  it.each([
    ['any', TYPES],
    ['set', TYPES],
    ['list', TYPES],
    ['tols', ['tool']],
  ])('suggests nothing for "%s": a name of four letters or fewer must be within one change', (name, known) => {
    expect(Math.min(...known.map((candidate) => editDistance(name, candidate)))).toBe(2);
    expect(suggestions(name, known)).toEqual([]);
  });

  it.each([
    ['tite', PARAMETER_FIELDS, 'title'],
    ['toosl', OPTIONS, 'tools'],
  ])('suggests one name for "%s", which is as close as its length asks', (name, known, suggested) => {
    expect(suggestions(name, known)).toEqual([suggested]);
  });

  it('suggests nothing when there are no known names', () => {
    expect(suggestions('tool', [])).toEqual([]);
  });

  it.each([undefined, null, 3, true, ['tool'], { name: 'tool' }])('suggests nothing for %j, which is not a name', (name) => {
    expect(suggestions(name, OPTIONS, TYPE_ALIASES)).toEqual([]);
  });

  it.each([
    ['number', ['int', 'double']],
    ['num', ['int', 'double']],
    ['integer', ['int']],
    ['boolean', ['bool']],
    ['Boolean', ['bool']],
    ['INTEGER', ['int']],
  ])('suggests what the alias "%s" stands for, whatever its case', (name, suggested) => {
    expect(suggestions(name, TYPES, TYPE_ALIASES)).toEqual(suggested);
  });

  it('falls back to the known names for a name that is no alias', () => {
    expect(suggestions('strng', TYPES, TYPE_ALIASES)).toEqual(['string']);
    expect(suggestions('url', TYPES, TYPE_ALIASES)).toEqual([]);
  });

  it.each(['constructor', 'toString', '__proto__', 'hasOwnProperty'])(
    'does not take "%s", which every object has, for an alias',
    (name) => {
      expect(suggestions(name, TYPES, TYPE_ALIASES)).toEqual([]);
    }
  );
});

describe('didYouMean', () => {
  it.each([
    ['one suggestion', 'tool', OPTIONS, {}, '; did you mean "tools"?'],
    ['two suggestions from an alias', 'number', TYPES, TYPE_ALIASES, '; did you mean "int" or "double"?'],
    ['nothing to suggest', 'tag', OPTIONS, {}, ''],
    ['a value that is not a name', 3, TYPES, TYPE_ALIASES, ''],
  ])('ends a message with %s', (_label, name, known, aliases, ending) => {
    expect(didYouMean(name, known, aliases)).toBe(ending);
  });

  it('takes no aliases unless they are given', () => {
    expect(didYouMean('number', TYPES)).toBe('');
  });
});
