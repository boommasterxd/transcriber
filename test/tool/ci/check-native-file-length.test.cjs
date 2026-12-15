'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { checkNativeFileLengths } = require('../../../tool/ci/check-native-file-length.cjs');

function fixture(context) {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'native-file-length-'));
  context.after(() => fs.rmSync(cwd, { recursive: true, force: true }));
  childProcess.execFileSync('git', ['init', '-q'], { cwd });
  return cwd;
}

test('the native gate covers tracked and untracked Kotlin, Gradle and shell files', (context) => {
  const cwd = fixture(context);
  fs.writeFileSync(path.join(cwd, 'tracked.kt'), 'line\n'.repeat(500));
  childProcess.execFileSync('git', ['add', '.'], { cwd });
  assert.deepEqual(checkNativeFileLengths(cwd), []);
  fs.writeFileSync(path.join(cwd, 'build.gradle.kts'), 'line\r\n'.repeat(501));
  fs.writeFileSync(path.join(cwd, 'script "quoted"\nname.sh'), 'line\n'.repeat(501));
  fs.writeFileSync(path.join(cwd, 'outside.dart'), 'line\n'.repeat(501));
  assert.deepEqual(checkNativeFileLengths(cwd), [
    'build.gradle.kts has 501 lines (limit 500).',
    'script "quoted"\nname.sh has 501 lines (limit 500).',
  ]);
  fs.unlinkSync(path.join(cwd, 'tracked.kt'));
  assert.equal(checkNativeFileLengths(cwd).length, 2);
});

test('the native gate rejects an empty or entirely missing source list', (context) => {
  const cwd = fixture(context);
  const source = path.join(cwd, 'tracked.kt');
  assert.throws(() => checkNativeFileLengths(cwd), /No native or shell source files were checked/);
  fs.writeFileSync(source, 'line\n');
  childProcess.execFileSync('git', ['add', 'tracked.kt'], { cwd });
  fs.unlinkSync(source);
  assert.throws(() => checkNativeFileLengths(cwd), /No native or shell source files were checked/);
});

test('CLI rejects over-limit files and unavailable source enumeration', (context) => {
  const repository = fixture(context);
  const script = path.join(__dirname, '../../../tool/ci/check-native-file-length.cjs');
  const run = (cwd) =>
    childProcess.spawnSync(process.execPath, [script], {
      cwd,
      env: { ...process.env, GIT_CEILING_DIRECTORIES: path.dirname(fs.realpathSync(cwd)) },
      encoding: 'utf8',
      timeout: 5000,
    });
  const empty = run(repository);
  assert.equal(empty.status, 1);
  assert.match(empty.stderr, /Cannot reliably check/);

  const nested = path.join(repository, 'outside-local-repo');
  fs.mkdirSync(nested);
  fs.writeFileSync(path.join(nested, 'valid.kts'), 'line\n');
  assert.equal(run(repository).status, 0);
  const unavailable = run(nested);
  assert.equal(unavailable.status, 1);
  assert.match(unavailable.stderr, /Cannot reliably check/);

  fs.writeFileSync(path.join(repository, 'oversized.kt'), 'line\n'.repeat(501));
  fs.writeFileSync(path.join(repository, 'fixture.java'), 'line\n'.repeat(501));
  const oversized = run(repository);
  assert.equal(oversized.status, 1);
  assert.match(oversized.stderr, /oversized.kt has 501 lines/);
  assert.match(oversized.stderr, /fixture.java has 501 lines/);
});
