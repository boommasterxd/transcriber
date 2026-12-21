'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { requireCiSuccess: validateCiSuccess } = require('../../../tool/ci/require-ci-success.cjs');

const jobs = [
  'workflow-lint',
  'dart-quality',
  'jvm-quality',
  'kotlin-quality',
  'desktop',
  'dependency-audit',
];
const flags = [
  'workflow',
  'dart',
  'jvm',
  'native',
  'build',
  'editions',
  'dependency_audit',
  'gitleaks_updater_only',
];
const revisions = { base_sha: 'a'.repeat(40), head_sha: 'b'.repeat(40), merge_sha: 'c'.repeat(40) };

function requireCiSuccess(needs, expectedRevisions) {
  return validateCiSuccess(needs, expectedRevisions, () => needs?.changes?.outputs);
}

function workflowOutcomes(regular, updater) {
  return {
    node_quality: regular,
    node_updater_quality: updater,
    native_file_lengths: regular,
    ci_helper_tests: regular,
    gitleaks_updater_tests: updater,
    gitleaks_integration: regular,
    workflow_lint: regular,
    shell_lint: regular,
    apk_signing: regular,
  };
}

function prerequisites(docsOnly = 'false') {
  const result = docsOnly === 'true' ? 'skipped' : 'success';
  const stepOutputs = {
    desktop: { linux: result, windows: result },
    'dart-quality': { bundle: result, dart_tests: result, edition_updates: result },
    'kotlin-quality': { bundle: result, native_tests: result },
    'workflow-lint': workflowOutcomes(result, 'skipped'),
    'jvm-quality': { jvm_tests: 'skipped', jvm_fixtures: result },
  };
  return {
    changes: {
      result: 'success',
      outputs: {
        ...revisions,
        docs_only: docsOnly,
        ...Object.fromEntries(
          flags.map((flag) => [
            flag,
            flag === 'gitleaks_updater_only' || docsOnly === 'true' ? 'false' : 'true',
          ]),
        ),
      },
    },
    ...Object.fromEntries(jobs.map((job) => [job, { result, outputs: stepOutputs[job] }])),
  };
}

function scopedPrerequisites(selected, required) {
  const needs = prerequisites('true');
  needs.changes.outputs.docs_only = 'false';
  for (const flag of selected) {
    needs.changes.outputs[flag] = 'true';
  }
  needs.changes.outputs.dependency_audit = 'true';
  needs['dependency-audit'].result = 'success';
  needs['kotlin-quality'].outputs.native_tests = selected.includes('native') ? 'success' : 'skipped';
  needs['dart-quality'].outputs.dart_tests = selected.includes('dart') ? 'success' : 'skipped';
  if (selected.includes('build')) {
    needs.desktop.outputs = { linux: 'success', windows: 'success' };
    const bundleJob = selected.includes('native') ? 'kotlin-quality' : 'dart-quality';
    needs[bundleJob].outputs.bundle = 'success';
  }
  if (selected.includes('editions')) {
    needs['dart-quality'].outputs.edition_updates = 'success';
  }
  if (selected.includes('gitleaks_updater_only')) {
    needs['workflow-lint'].outputs = workflowOutcomes('skipped', 'success');
  } else if (selected.includes('workflow')) {
    needs['workflow-lint'].outputs = workflowOutcomes('success', 'skipped');
  }
  if (required.includes('jvm-quality')) {
    needs['jvm-quality'].outputs = {
      jvm_tests: selected.includes('native') ? 'skipped' : 'success',
      jvm_fixtures: selected.includes('workflow') ? 'success' : 'skipped',
    };
  }
  for (const job of required) {
    needs[job].result = 'success';
  }
  return needs;
}

function assertInvalidStepOutcomes(needs, job, steps) {
  const { outputs } = needs[job];
  for (const [step, label] of steps) {
    const expected = outputs[step];
    const unexpected = expected === 'success' ? 'skipped' : 'success';
    for (const result of ['failure', 'cancelled', unexpected, '', undefined]) {
      outputs[step] = result;
      assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(`${label} must be ${expected}`));
    }
    outputs[step] = expected;
  }
}

test('full CI requires all quality, build and security jobs', () => {
  assert.doesNotThrow(() => requireCiSuccess(prerequisites(), revisions));
  for (const job of jobs) {
    const expected = prerequisites()[job].result;
    for (const result of ['failure', 'cancelled', 'skipped', 'success', 'pending', undefined].filter(
      (candidate) => candidate !== expected,
    )) {
      const needs = prerequisites();
      needs[job].result = result;
      assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(job));
    }
    const needs = prerequisites();
    delete needs[job];
    assert.throws(() => requireCiSuccess(needs, revisions));
  }
});

test('scoped plans require only their exact jobs, and every other job must be skipped', () => {
  const cases = [
    [['workflow'], ['workflow-lint']],
    [['workflow', 'gitleaks_updater_only'], ['workflow-lint']],
    [['dart'], ['dart-quality']],
    [['jvm'], ['jvm-quality']],
    [['jvm', 'native'], ['kotlin-quality']],
    [
      ['workflow', 'jvm', 'native'],
      ['workflow-lint', 'jvm-quality', 'kotlin-quality'],
    ],
    [['build'], ['dart-quality', 'desktop']],
    [
      ['build', 'jvm', 'native'],
      ['kotlin-quality', 'desktop'],
    ],
    [
      ['dart', 'build', 'jvm', 'native', 'editions'],
      ['dart-quality', 'kotlin-quality', 'desktop'],
    ],
    [['dependency_audit'], ['dependency-audit']],
    [
      ['workflow', 'dart', 'build'],
      ['workflow-lint', 'dart-quality', 'desktop'],
    ],
  ];
  for (const [selected, required] of cases) {
    const needs = scopedPrerequisites(selected, required);
    assert.doesNotThrow(() => requireCiSuccess(needs, revisions));
    for (const job of jobs) {
      const expected = needs[job].result;
      for (const wrong of [
        'failure',
        'cancelled',
        'pending',
        undefined,
        expected === 'success' ? 'skipped' : 'success',
      ]) {
        needs[job].result = wrong;
        assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(job));
      }
      needs[job].result = expected;
    }
  }
});

test('selected builds and edition checks need successful steps even when their jobs succeeded', () => {
  for (const [job, step, error] of [
    ['desktop', 'linux', /package verification must succeed for linux/],
    ['desktop', 'windows', /package verification must succeed for windows/],
    ['kotlin-quality', 'bundle', /bundle verification must succeed/],
    ['dart-quality', 'edition_updates', /update-selection edition checks must succeed/],
  ]) {
    for (const result of ['failure', 'cancelled', 'skipped', '', undefined]) {
      const needs = prerequisites();
      needs[job].outputs[step] = result;
      assert.throws(() => requireCiSuccess(needs, revisions), error);
    }
  }
});

test('workflow checks require the exact step outcomes for regular and updater-only scopes', () => {
  const steps = [
    ['node_quality', 'Node quality check'],
    ['node_updater_quality', 'Node quality check for the Gitleaks updater'],
    ['native_file_lengths', 'Native file length check'],
    ['ci_helper_tests', 'CI helper test step'],
    ['gitleaks_updater_tests', 'Gitleaks updater test step'],
    ['gitleaks_integration', 'Gitleaks integration test step'],
    ['workflow_lint', 'Workflow lint step'],
    ['shell_lint', 'Shell lint step'],
    ['apk_signing', 'APK signing test step'],
  ];
  for (const selected of [['workflow'], ['workflow', 'gitleaks_updater_only']]) {
    const needs = scopedPrerequisites(selected, ['workflow-lint']);
    assert.doesNotThrow(() => requireCiSuccess(needs, revisions));
    assertInvalidStepOutcomes(needs, 'workflow-lint', steps);
  }
});

test('JVM checks require the exact test and fixture outcomes for each selected scope', () => {
  const cases = [
    [['jvm'], ['jvm-quality']],
    [
      ['workflow', 'jvm'],
      ['workflow-lint', 'jvm-quality'],
    ],
    [
      ['workflow', 'jvm', 'native'],
      ['workflow-lint', 'jvm-quality', 'kotlin-quality'],
    ],
  ];
  for (const [selected, required] of cases) {
    const needs = scopedPrerequisites(selected, required);
    assert.doesNotThrow(() => requireCiSuccess(needs, revisions));
    assertInvalidStepOutcomes(needs, 'jvm-quality', [
      ['jvm_tests', 'Pure JVM unit test step'],
      ['jvm_fixtures', 'JVM fixture test step'],
    ]);
  }
});

test('selected Android unit tests need an actual successful step result', () => {
  for (const result of ['failure', 'skipped', 'cancelled', '', undefined]) {
    const needs = prerequisites();
    needs['kotlin-quality'].outputs.native_tests = result;
    assert.throws(() => requireCiSuccess(needs, revisions), /unit tests must succeed/);
  }
  const stale = prerequisites();
  stale.changes.outputs.device = 'true';
  assert.throws(() => requireCiSuccess(stale, revisions), /complete boolean plan/);
});

test('a Dart plan needs a successful test step even when the job succeeded', () => {
  const needs = scopedPrerequisites(['dart'], ['dart-quality']);
  assert.doesNotThrow(() => requireCiSuccess(needs, revisions));
  for (const result of ['failure', 'skipped', 'cancelled', '', undefined]) {
    needs['dart-quality'].outputs.dart_tests = result;
    assert.throws(() => requireCiSuccess(needs, revisions), /Dart test plan step must succeed/);
  }
});

test('a non-documentation plan cannot intentionally skip fresh dependency advisories', () => {
  const needs = prerequisites();
  needs.changes.outputs.dependency_audit = 'false';
  needs['dependency-audit'].result = 'skipped';
  assert.throws(() => requireCiSuccess(needs, revisions), /fresh dependency audit/);
});

test('invalid, contradictory, additional and incomplete plans cannot pass', () => {
  for (const flag of ['docs_only', ...flags]) {
    for (const value of [undefined, '', true, false, 'TRUE', 'false\n']) {
      const needs = prerequisites();
      needs.changes.outputs[flag] = value;
      assert.throws(() => requireCiSuccess(needs, revisions));
    }
    const needs = prerequisites();
    delete needs.changes.outputs[flag];
    assert.throws(() => requireCiSuccess(needs, revisions));
  }
  const contradiction = prerequisites('true');
  contradiction.changes.outputs.dart = 'true';
  assert.throws(() => requireCiSuccess(contradiction, revisions));
  const empty = prerequisites('true');
  empty.changes.outputs.docs_only = 'false';
  assert.throws(() => requireCiSuccess(empty, revisions));
  const contradictoryUpdater = prerequisites();
  contradictoryUpdater.changes.outputs.gitleaks_updater_only = 'true';
  assert.throws(() => requireCiSuccess(contradictoryUpdater, revisions), /Gitleaks updater test-only plan/);
  const extraOutput = prerequisites();
  extraOutput.changes.outputs.unknown = 'true';
  assert.throws(() => requireCiSuccess(extraOutput, revisions));
  const extraJob = prerequisites();
  extraJob.unknown = { result: 'success' };
  assert.throws(() => requireCiSuccess(extraJob, revisions));
});

test('documentation-only CI requires deliberate skips for every expensive job', () => {
  assert.doesNotThrow(() => requireCiSuccess(prerequisites('true'), revisions));
  for (const job of jobs) {
    for (const result of ['failure', 'cancelled', 'success', undefined]) {
      const needs = prerequisites('true');
      needs[job].result = result;
      assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(job));
    }
  }
});

test('failed, cancelled, absent or malformed classification cannot pass', () => {
  for (const needs of [null, {}, undefined]) {
    assert.throws(() => requireCiSuccess(needs, revisions));
  }
  for (const result of ['failure', 'cancelled', 'skipped', undefined]) {
    const needs = prerequisites();
    needs.changes.result = result;
    assert.throws(() => requireCiSuccess(needs, revisions));
  }
  for (const output of [undefined, '', true, false, 'TRUE', 'false\n']) {
    const needs = prerequisites();
    needs.changes.outputs.docs_only = output;
    assert.throws(() => requireCiSuccess(needs, revisions));
  }
  const needs = prerequisites();
  delete needs.changes.outputs;
  assert.throws(() => requireCiSuccess(needs, revisions));
});

test('old and malformed revision bindings cannot approve even a docs-only plan', () => {
  for (const key of Object.keys(revisions)) {
    for (const value of [undefined, '', 'HEAD', '0'.repeat(40), 'f'.repeat(40)]) {
      const needs = prerequisites('true');
      needs.changes.outputs[key] = value;
      assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(key));
    }
    const needs = prerequisites('true');
    delete needs.changes.outputs[key];
    assert.throws(() => requireCiSuccess(needs, revisions), new RegExp(key));
    assert.throws(
      () =>
        requireCiSuccess(prerequisites(), {
          ...revisions,
          [key]: 'd'.repeat(40),
        }),
      new RegExp(key),
    );
  }
  assert.throws(() => requireCiSuccess(prerequisites()));
});

test('CLI rejects a complete successful plan from a different workflow revision', () => {
  const script = path.join(__dirname, '../../../tool/ci/require-ci-success.cjs');
  const result = childProcess.spawnSync(process.execPath, [script], {
    cwd: os.tmpdir(),
    encoding: 'utf8',
    timeout: 5000,
    env: {
      ...process.env,
      CI_NEEDS: JSON.stringify(prerequisites('true')),
      CI_EVENT: 'pull_request',
      CI_BASE_SHA: revisions.base_sha,
      CI_HEAD_SHA: revisions.head_sha,
      CI_MERGE_SHA: 'd'.repeat(40),
    },
  });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /merge_sha/);
});
