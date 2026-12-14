'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

const script = path.resolve(__dirname, '../../../tool/ci/run_parallel_checks.sh');

function fixture(context) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'parallel-checks-'));
  context.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'android'));
  fs.mkdirSync(path.join(root, 'tool/quality'), { recursive: true });
  for (const file of ['dart', 'android/gradlew', 'tool/quality/check_kotlin_quality.sh']) {
    fs.writeFileSync(
      path.join(root, file),
      `#!/usr/bin/env bash
case "$0 $*" in
  *check_code_quality.dart*) name=thresholds ;;
  *check-unused-code*--analyze-private-members*) name=unused-code ;;
  *check-unused-files*) name=unused-files ;;
  *check_kotlin_quality.sh*) name=detekt ;;
  *:app:verifyAuditedAndroidDependencies*:app:testDebugUnitTest*) name=native-tests ;;
  *) exit 99 ;;
esac
echo "$name" >> "$RUNNER_TEMP/calls"
if [[ "$name" == "$FAIL" ]]; then exit 42; fi
`,
      { mode: 0o700 },
    );
  }
  return root;
}

for (const [mode, checks] of Object.entries({
  dart: ['thresholds', 'unused-code', 'unused-files'],
  android: ['detekt', 'native-tests'],
})) {
  test(`${mode} fails for each broken check and still runs every sibling`, (context) => {
    const root = fixture(context);
    for (const failure of ['', ...checks]) {
      const calls = path.join(root, 'calls');
      fs.writeFileSync(calls, '');
      const result = childProcess.spawnSync('bash', [script, mode], {
        cwd: root,
        encoding: 'utf8',
        timeout: 10000,
        env: {
          PATH: `${root}:${process.env.PATH}`,
          RUNNER_TEMP: root,
          METRICS_OUTCOME: failure === 'thresholds' ? 'failure' : 'success',
          FAIL: failure,
        },
      });
      assert.equal(result.status, failure ? 1 : 0, result.stderr);
      assert.deepEqual(fs.readFileSync(calls, 'utf8').trim().split('\n').toSorted(), checks);
      if (failure) {
        assert.ok(result.stdout.includes(`${failure} exited with status 42`));
      }
    }
  });
}
