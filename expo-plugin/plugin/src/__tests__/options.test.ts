import { hasOptions, optionProblems, previewProblem } from '../options';

const TOOLS = './siri-tools.json';
const EVALS = { sourceDir: 'siri-evals', targetName: 'SiriEvals' };
const SKILLS = { sourceDir: 'siri-skills' };

const NOT_AN_OBJECT = 'the plugin options must be an object';
const TOOLS_PROBLEM = 'tools: must be the path of a Siri tools declaration';
const PREVIEW_PROBLEM = 'preview: must be true or false';
const BRANCH_PROBLEM = 'branch: must be the name of a branch';
const VERSION_PROBLEM = 'version: must look like 0.4, 0.4.2 or 0.5.0-beta.1';

describe('optionProblems', () => {
  describe('finds no problem with', () => {
    it.each<[string, unknown]>([
      ['{}', {}],
      ['{ tools: false }', { tools: false }],
      ['{ tools: null }', { tools: null }],
      ['{ tools: "" }', { tools: '' }],
      ['{ branch: "" }', { branch: '' }],
      ['{ preview: null }', { preview: null }],
      ['{ evals: false }', { evals: false }],
      ['{ evals: null }', { evals: null }],
      ['{ skills: false }', { skills: false }],
      ['{ version: 0.4 }', { version: 0.4 }],
      ['{ branch: "main", version: undefined }', { branch: 'main', version: undefined }],
    ])('%s, which the design lists as no problem', (_label, props) => {
      expect(optionProblems(props)).toEqual([]);
    });

    it.each<[string, unknown]>([
      ['no options, as a bare entry in plugins gives', undefined],
      ['null for the options', null],
      ['false for the options', false],
      ['only the path of a declaration', { tools: TOOLS }],
      ['every option but branch', { version: '0.4.2', preview: true, evals: EVALS, tools: TOOLS, skills: SKILLS }],
      ['a branch', { branch: 'main' }],
      ['evals without a target name', { evals: { sourceDir: 'siri-evals' } }],
    ])('%s', (_label, props) => {
      expect(optionProblems(props)).toEqual([]);
    });

    it.each(['version', 'branch', 'preview', 'evals', 'tools', 'skills'])(
      '%s set to undefined, null or false, each of which means it is not set',
      (name) => {
        expect(optionProblems({ [name]: undefined })).toEqual([]);
        expect(optionProblems({ [name]: null })).toEqual([]);
        expect(optionProblems({ [name]: false })).toEqual([]);
      }
    );

    it.each([true, false])('preview %j', (preview) => {
      expect(optionProblems({ preview })).toEqual([]);
    });

    it.each(['0.4', '0.4.2', '0.5.0-beta.1', '1.0.0-rc1', '10.20.30', 0.4, 0.42, 12.5])('version %j', (version) => {
      expect(optionProblems({ version })).toEqual([]);
    });

    it.each(['siri-evals', true, 3, ['siri-evals']])(
      'evals or skills set to %j: the checks that name sourceDir report those',
      (value) => {
        expect(optionProblems({ evals: value })).toEqual([]);
        expect(optionProblems({ skills: value })).toEqual([]);
      }
    );
  });

  it.each<[string, unknown, string[]]>([
    ['"0.4.2" as the options', '0.4.2', [NOT_AN_OBJECT]],
    ['{ tools: true }', { tools: true }, [`${TOOLS_PROBLEM}, not true`]],
    ['{ preview: "false" }', { preview: 'false' }, [`${PREVIEW_PROBLEM}, not "false"`]],
    ['{ version: "v0.4.2" }', { version: 'v0.4.2' }, [`${VERSION_PROBLEM}, not "v0.4.2"`]],
  ])('reports %s, which the design lists as a problem', (_label, props, problems) => {
    expect(optionProblems(props)).toEqual(problems);
  });

  it.each<[string, unknown]>([
    ['an empty string', ''],
    ['a number', 3],
    ['true', true],
    ['an empty array', []],
    ['an array of names', ['tools']],
    ['a function', () => ({})],
  ])('reports options that are %s, and nothing about what is inside', (_label, props) => {
    expect(optionProblems(props)).toEqual([NOT_AN_OBJECT]);
  });

  it.each([
    ['tool', 'tools'],
    ['eval', 'evals'],
    ['skill', 'skills'],
    ['previews', 'preview'],
    ['Version', 'version'],
    ['brach', 'branch'],
  ])('reports the unknown option "%s" and suggests "%s"', (name, suggested) => {
    expect(optionProblems({ [name]: TOOLS })).toEqual([`unknown option "${name}"; did you mean "${suggested}"?`]);
  });

  it.each(['tag', 'ref', 'name', 'target', 'TOOLS', 'sourceDir'])(
    'reports the unknown option "%s" with no suggestion, since no option is close to it',
    (name) => {
      expect(optionProblems({ [name]: TOOLS })).toEqual([`unknown option "${name}"`]);
    }
  );

  it.each<[string, unknown, string[]]>([
    [
      'a misspelt name inside evals',
      { evals: { sourcedir: 'siri-evals' } },
      ['evals: unknown option "sourcedir"; did you mean "sourceDir"?'],
    ],
    [
      'a second misspelt name inside evals',
      { evals: { sourceDir: 'siri-evals', targetname: 'SiriEvals' } },
      ['evals: unknown option "targetname"; did you mean "targetName"?'],
    ],
    [
      'a name inside evals that is close to nothing',
      { evals: { sourceDir: 'siri-evals', target: 'SiriEvals' } },
      ['evals: unknown option "target"'],
    ],
    [
      'a misspelt name inside skills',
      { skills: { sourceDirs: 'siri-skills' } },
      ['skills: unknown option "sourceDirs"; did you mean "sourceDir"?'],
    ],
    [
      'a name inside skills that only evals has',
      { skills: { sourceDir: 'siri-skills', targetName: 'SiriSkills' } },
      ['skills: unknown option "targetName"'],
    ],
  ])('reports %s', (_label, props, problems) => {
    expect(optionProblems(props)).toEqual(problems);
  });

  it.each<[string, unknown, string]>([
    ['a number', 123, `${TOOLS_PROBLEM}, not 123`],
    ['an object', { path: TOOLS }, TOOLS_PROBLEM],
    ['an array', [TOOLS], TOOLS_PROBLEM],
  ])('reports tools set to %s', (_label, tools, problem) => {
    expect(optionProblems({ tools })).toEqual([problem]);
  });

  it.each<[string, unknown, string]>([
    ['the string "true"', 'true', `${PREVIEW_PROBLEM}, not "true"`],
    ['the string "yes"', 'yes', `${PREVIEW_PROBLEM}, not "yes"`],
    ['an empty string', '', `${PREVIEW_PROBLEM}, not ""`],
    ['1', 1, `${PREVIEW_PROBLEM}, not 1`],
    ['0', 0, `${PREVIEW_PROBLEM}, not 0`],
    ['an object', {}, PREVIEW_PROBLEM],
  ])('reports preview set to %s', (_label, preview, problem) => {
    expect(optionProblems({ preview })).toEqual([problem]);
  });

  it.each<[string, unknown, string]>([
    ['a range', '^0.4.2', `${VERSION_PROBLEM}, not "^0.4.2"`],
    ['a tag name', 'latest', `${VERSION_PROBLEM}, not "latest"`],
    ['one part', '1', `${VERSION_PROBLEM}, not "1"`],
    ['four parts', '0.4.2.1', `${VERSION_PROBLEM}, not "0.4.2.1"`],
    ['a wildcard', '0.4.x', `${VERSION_PROBLEM}, not "0.4.x"`],
    ['a pre-release on two parts', '0.5-beta.1', `${VERSION_PROBLEM}, not "0.5-beta.1"`],
    ['build metadata', '0.5.0+build.5', `${VERSION_PROBLEM}, not "0.5.0+build.5"`],
    ['a space before it', ' 0.4.2', `${VERSION_PROBLEM}, not " 0.4.2"`],
    ['an empty string', '', `${VERSION_PROBLEM}, not ""`],
    ['a number that prints as one part', 1, `${VERSION_PROBLEM}, not 1`],
    ['a number that is not one', NaN, `${VERSION_PROBLEM}, not NaN`],
    ['true', true, `${VERSION_PROBLEM}, not true`],
    ['an array', ['0.4.2'], VERSION_PROBLEM],
  ])('reports a version that is %s', (_label, version, problem) => {
    expect(optionProblems({ version })).toEqual([problem]);
  });

  it.each<[string, unknown, string]>([
    ['a number', 5, `${BRANCH_PROBLEM}, not 5`],
    ['0', 0, `${BRANCH_PROBLEM}, not 0`],
    ['true', true, `${BRANCH_PROBLEM}, not true`],
    ['an object', { name: 'main' }, BRANCH_PROBLEM],
    ['an array', ['main'], BRANCH_PROBLEM],
  ])('reports a branch that is %s', (_label, branch, problem) => {
    expect(optionProblems({ branch })).toEqual([problem]);
  });

  it('reports every problem at once: unknown names as written, then tools, preview, version, branch, evals and skills', () => {
    const props = {
      skills: { source: 'siri-skills' },
      evals: { sourceDir: 'siri-evals', targetname: 'SiriEvals' },
      branch: 5,
      version: 'latest',
      preview: 'false',
      tools: true,
      tool: TOOLS,
      tag: '0.4.2',
    };
    expect(optionProblems(props)).toEqual([
      'unknown option "tool"; did you mean "tools"?',
      'unknown option "tag"',
      `${TOOLS_PROBLEM}, not true`,
      `${PREVIEW_PROBLEM}, not "false"`,
      `${VERSION_PROBLEM}, not "latest"`,
      `${BRANCH_PROBLEM}, not 5`,
      'evals: unknown option "targetname"; did you mean "targetName"?',
      'skills: unknown option "source"',
    ]);
  });

  it('does not change what it is given', () => {
    const props = { tool: TOOLS, evals: { sourcedir: 'siri-evals' }, version: 0.4 };
    const before = JSON.stringify(props);
    optionProblems(props);
    expect(JSON.stringify(props)).toBe(before);
  });
});

describe('hasOptions', () => {
  it.each<[string, unknown]>([
    ['no options, as a bare entry in plugins gives', undefined],
    ['null', null],
    ['false', false],
    ['an empty object', {}],
  ])('finds none in %s', (_label, props) => {
    expect(hasOptions(props)).toBe(false);
  });

  it.each<[string, unknown]>([
    ['one option', { tools: TOOLS }],
    ['an option that is not set', { tools: false }],
    ['the preview turned off, which says something', { preview: false }],
    ['an option the plugin does not know', { tool: TOOLS }],
    ['a string', '0.4.2'],
    ['true', true],
    ['a number', 3],
    ['an empty array', []],
  ])('finds some in %s', (_label, props) => {
    expect(hasOptions(props)).toBe(true);
  });
});

describe('previewProblem', () => {
  const FLAG = 'SIRI_AI_PREVIEW';
  const problem = (value: string) =>
    `${FLAG} is ${JSON.stringify(value)}; ` +
    'set it to 1, true or yes to turn the preview on, or to 0, false or no to leave it off';

  it('finds no problem when SIRI_AI_PREVIEW is not set', () => {
    expect(previewProblem({}, {})).toBeUndefined();
  });

  it.each(['1', 'true', 'yes', 'TRUE', 'Yes', 'YES', ' 1', '1 ', ' true\n'])(
    'finds no problem with %j, which turns the preview on',
    (value) => {
      expect(previewProblem({}, { [FLAG]: value })).toBeUndefined();
    }
  );

  it.each(['', '   ', '0', 'false', 'no', 'FALSE', 'No', ' 0 '])(
    'finds no problem with %j, which leaves the preview off',
    (value) => {
      expect(previewProblem({}, { [FLAG]: value })).toBeUndefined();
    }
  );

  it.each(['maybe', 'on', 'off', '2', 'enabled', 'y', 'n', 'truee', '1 1', '"1"'])(
    'reports %j, which says neither on nor off',
    (value) => {
      expect(previewProblem({}, { [FLAG]: value })).toBe(problem(value));
    }
  );

  it('shows the value as it was written', () => {
    expect(previewProblem({}, { [FLAG]: ' On ' })).toBe(problem(' On '));
  });

  it.each([true, false])('does not look at SIRI_AI_PREVIEW when the options set preview to %j', (preview) => {
    expect(previewProblem({ preview }, { [FLAG]: 'maybe' })).toBeUndefined();
  });

  it.each([undefined, null])('looks at SIRI_AI_PREVIEW when preview is %j, which means it is not set', (preview) => {
    expect(previewProblem({ preview }, { [FLAG]: 'maybe' })).toBe(problem('maybe'));
    expect(previewProblem({ preview }, { [FLAG]: 'yes' })).toBeUndefined();
  });

  it('looks at no other variable', () => {
    expect(previewProblem({}, { SIRI_AI_EVAL_SWITCHES: 'maybe', siri_ai_preview: 'maybe' })).toBeUndefined();
  });
});
