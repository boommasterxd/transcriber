'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

const repository = path.resolve(__dirname, '../../..');
const quality = path.join(repository, 'tool/quality/node');

function check(context, source, tool = 'oxlint', extension = 'cjs') {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'node-quality-'));
  context.after(() => fs.rmSync(cwd, { recursive: true, force: true }));
  fs.mkdirSync(path.join(cwd, 'tool'));
  const file = 'tool/fixture.' + extension;
  fs.writeFileSync(path.join(cwd, file), source);
  const bin = path.join(quality, 'node_modules/.bin');
  const options = {
    cwd,
    encoding: 'utf8',
    timeout: 10000,
    env: { ...process.env, PATH: bin + path.delimiter + process.env.PATH },
  };
  if (tool === 'directives') {
    return childProcess.spawnSync(process.execPath, [path.join(quality, 'check-directives.cjs')], options);
  }
  const flags = tool === 'oxlint' ? ['--format', 'json'] : ['--check'];
  return childProcess.spawnSync(
    path.join(bin, tool),
    ['-c', path.join(quality, '.' + tool + 'rc.json'), ...flags, file],
    options,
  );
}

function branches(count, body = '') {
  return Array.from(Array(count).keys(), (index) => 'if (input === ' + index + ') { ' + body + ' }\n').join(
    '',
  );
}

function fixture(body) {
  return 'module.exports = (input) => {\n' + body + 'return input;\n};\n';
}

test('Oxlint accepts both module formats and exact complexity limits', (context) => {
  for (const [source, extension] of [
    ['export default (value) => value;\n', 'mjs'],
    [fixture(branches(19, 'return input;')), 'cjs'],
    [fixture(branches(8, 'if (input) { return input; }') + branches(1, 'return input;')), 'cjs'],
  ]) {
    const result = check(context, source, 'oxlint', extension);
    assert.equal(result.status, 0, result.stdout + result.stderr);
  }
});

const violations = [
  ['max-lines', 'module.exports = 1;\n' + '\n'.repeat(500)],
  ['max-lines-per-function', fixture('\n'.repeat(98))],
  ['complexity', fixture(branches(20, 'return input;'))],
  [
    'complexity(complexity)',
    fixture(branches(8, 'if (input) { return input; }') + branches(2, 'return input;')),
  ],
  ['max-params', 'module.exports = (a,b,c,d,e,f,g) => [a,b,c,d,e,f,g];'],
  ['max-depth', fixture('if (input) {\n'.repeat(5) + 'return input;\n' + '}\n'.repeat(5))],
  ['no-unused-vars', 'const unused = 1;\n'],
  ['curly', fixture('if (input) return input;')],
  [
    'no-map-spread',
    'module.exports = (items) => [...Array(19).keys()].map((i) => ({ ...items[0], id: 100 + i, name: "Other" }));',
  ],
  ['no-floating-promises', 'Promise.resolve(1);\n'],
];

for (const [rule, source] of violations) {
  test('Oxlint blocks ' + rule, (context) => {
    const result = check(context, source);
    assert.equal(result.status, 1, result.stdout + result.stderr);
    const { diagnostics } = JSON.parse(result.stdout);
    assert.ok(
      diagnostics.some(
        ({ code, severity }) =>
          (code === rule ||
            code === 'eslint(' + rule + ')' ||
            code === 'oxc(' + rule + ')' ||
            code === 'typescript(' + rule + ')') &&
          severity === 'error',
      ),
      result.stdout,
    );
  });
}

test('formatting and suppression checks reject invalid sources', (context) => {
  for (const source of ['module.exports = "double quotes";\n', 'module.exports = 1\n']) {
    const result = check(context, source, 'oxfmt');
    assert.equal(result.status, 1, result.stdout + result.stderr);
    assert.match(result.stdout + result.stderr, /fixture.cjs/);
  }
  const linter = 'oxlint';
  const result = check(context, '/* ' + linter + '-disable */\nconst unused = 1;\n', 'directives');
  assert.equal(result.status, 1);
  assert.match(result.stderr, /inline suppression is forbidden/);
});

test('architecture gate requires modules and rejects reverse imports and cycles', (context) => {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'node-architecture-'));
  const tool = path.join(cwd, 'tool');
  const tests = path.join(cwd, 'test/tool');
  const source = path.join(tool, 'module.ts');
  const testSource = path.join(tests, 'fixture.ts');
  const run = () =>
    childProcess.spawnSync(process.execPath, [path.join(quality, 'check-architecture.mjs')], {
      cwd,
      encoding: 'utf8',
      timeout: 10000,
    });
  context.after(() => {
    for (const file of [source, testSource]) {
      if (fs.existsSync(file)) {
        fs.unlinkSync(file);
      }
    }
    for (const directory of [tool, tests, path.join(cwd, 'test'), cwd]) {
      if (fs.existsSync(directory)) {
        fs.rmdirSync(directory);
      }
    }
  });

  const empty = run();
  assert.equal(empty.status, 1, empty.stderr);
  assert.match(empty.stderr, /No maintained Node modules found/);

  fs.mkdirSync(tool);
  fs.mkdirSync(tests, { recursive: true });
  fs.writeFileSync(source, 'export interface Fixture { enabled: boolean }\n');
  fs.writeFileSync(
    testSource,
    "import type { Fixture } from '../../tool/module.ts';\nexport type Value = Fixture;\n",
  );
  const clean = run();
  assert.equal(clean.status, 0, clean.stderr);

  fs.writeFileSync(
    source,
    "import type { Value } from '../test/tool/fixture.ts';\nexport interface Fixture { value?: Value }\n",
  );
  const invalid = run();
  assert.equal(invalid.status, 1, invalid.stderr);
  assert.match(invalid.stderr, /tool-must-not-import-tests: tool\/module\.ts -> test\/tool\/fixture\.ts/);
  assert.match(invalid.stderr, /no-circular-imports/);
});

for (const [language, extension, config, source] of [
  [
    'JavaScript',
    'cjs',
    'jscpd.json',
    [...Array(12).keys()]
      .map((index) => `console.log('distinct operation ${index}', process.cwd());\n`)
      .join(''),
  ],
  [
    'Dart',
    'dart',
    'jscpd-dart.json',
    'void main() {\n' +
      [...Array(20).keys()].map((index) => `  print('distinct operation ${index}');\n`).join('') +
      '}\n',
  ],
]) {
  test(`the real duplication CLI rejects empty scope and repeated maintained ${language}`, (context) => {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'node-duplication-'));
    context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    const dart = language === 'Dart';
    const scope = dart ? 'lib' : '.';
    const sources = path.join(directory, scope);
    fs.mkdirSync(sources, { recursive: true });
    const scan = () =>
      childProcess.spawnSync(
        path.join(quality, 'node_modules/.bin/jscpd'),
        ['--config', path.join(quality, config), '--fail-on-empty', scope],
        { cwd: directory, encoding: 'utf8', timeout: 10000 },
      );
    const empty = scan();
    assert.equal(empty.status, 1, empty.stdout + empty.stderr);
    fs.writeFileSync(path.join(sources, `first.${extension}`), source);
    if (dart) {
      const database = path.join(sources, 'data/database');
      fs.mkdirSync(database, { recursive: true });
      fs.writeFileSync(path.join(database, 'app_database.g.dart'), source);
    }
    const clean = scan();
    assert.equal(clean.status, 0, clean.stdout + clean.stderr);
    fs.writeFileSync(path.join(sources, dart ? 'app_database.g.dart' : 'second.cjs'), source);
    const duplicated = scan();
    assert.equal(duplicated.status, 1, duplicated.stdout + duplicated.stderr);
    assert.match(duplicated.stdout + duplicated.stderr, /too many duplicates/);
  });
}
