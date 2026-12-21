'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const { ciRun, current, merge } = require('../../../tool/ci/dependabot/run.cjs');
const { eligible } = require('../../../tool/ci/dependabot/policy.cjs');
const test = require('node:test');

const policy = require('../../../.github/dependabot-policy.json');
const patch = 'dependency-name: lib\n  dependency-version: 1.2.3\n  update-type: version-update:semver-patch';
const minor = patch.replace('patch', 'minor');

/** @param {string} block @param {string|string[]} [path] */
function allowed(block, path = 'tool/quality/node/package.json', ecosystem = 'npm_and_yarn', rules = policy) {
  const message =
    'bump\n---\nupdated-dependencies:\n- ' +
    block +
    '\n...\n\nSigned-off-by: dependabot[bot] <support@github.com>';
  return eligible(
    rules,
    `dependabot/${ecosystem}/lib`,
    message,
    [path].flat().map((filename) => ({ filename, status: 'modified' })),
    () => '',
  );
}

void test('all group members and files must be eligible', () => {
  assert.ok(allowed(patch + '\n- ' + minor));
  assert.ok(allowed(patch.replace('1.2.3', '0.2.3')));
  for (const bad of [
    minor.replace('1.2.3', '0.2.3'),
    patch.replace('patch', 'major'),
    patch.replace('lib', 'typescript'),
    patch.replace('1.2.3', '1.2.3-beta'),
    'unknown',
  ]) {
    assert.equal(allowed(patch + '\n- ' + bad), false);
  }
  assert.equal(allowed(patch, 'ci.yml'), false);
  assert.ok(allowed(minor.replace('lib', 'junit:junit'), 'tool/ci/jvm/build.gradle.kts', 'gradle'));
  for (const name of [
    'jvm',
    'org.jetbrains.kotlin.android',
    'com.android.application',
    'com.android.tools.build:gradle',
    'gradle-wrapper',
    'flutter',
  ]) {
    assert.equal(allowed(patch.replace('lib', name), 'tool/ci/jvm/build.gradle.kts', 'gradle'), false);
  }
  assert.equal(allowed(patch, '.fvmrc', 'pub'), false);
});

test('app manifests and locks require review even for signed patch and mixed-root updates', () => {
  for (const path of ['pubspec.yaml', 'pubspec.lock']) {
    for (const name of ['http', 'flutter_secure_storage', 'future_package']) {
      assert.equal(allowed(patch.replace('lib', name), path, 'pub'), false);
    }
  }
  for (const path of ['android/app/build.gradle.kts', 'android/app/gradle.lockfile']) {
    assert.equal(allowed(minor, path, 'gradle'), false);
    assert.equal(
      allowed(patch.replace('lib', 'junit:junit'), ['tool/ci/jvm/gradle.lockfile', path], 'gradle'),
      false,
    );
  }
});

test('literal exclusions preserve exact package and Android namespace boundaries', () => {
  for (const name of [
    'jvm',
    'typescript',
    'com.android',
    'com.android.application',
    'com.android:tools',
    'com.google.guava:guava',
    'flutter',
    'flutter_test',
    'flutter_localizations',
    'intl',
    'build_runner',
    'drift_dev',
    'analyzer',
    'dart_code_linter',
    'flutter_lints',
  ]) {
    assert.equal(allowed(patch.replace('lib', name.toUpperCase())), false, name);
  }
  for (const name of [
    'jvmx',
    'typescript-eslint',
    'com.androidx',
    'comXandroid',
    'com.android-tools',
    'com.google.guava:guava-testlib',
    'flutter_riverpod',
    'intl_utils',
    'my_analyzer',
  ]) {
    assert.ok(allowed(patch.replace('lib', name)), name);
  }
});

test('scopes, prefixes and metacharacters are literal and case insensitive', () => {
  const rules = { ...policy, exclude: ['@Scope/', 'a.b', 'foo['], excludePrefixes: ['Example:'] };
  const accepts = (name, config = rules) => allowed(patch.replace('lib', name), undefined, undefined, config);
  for (const name of ['@SCOPE/pkg', 'a.B', 'foo[', 'example:tool']) {
    assert.equal(accepts(name), false, name);
  }
  for (const name of ['@scopex/pkg', 'axb', 'foo', 'example-other', 'other:example:tool']) {
    assert.ok(accepts(name), name);
  }
  assert.ok(accepts('example:tool', { ...rules, excludePrefixes: undefined }));
});

void test('a stale run, fork or added commit cannot authorize a merge', () => {
  const repo = { full_name: policy.repository, fork: false };
  const head = { repo, ref: 'dependabot/npm_and_yarn/lib', sha: 'new' };
  const base = { repo, ref: 'main', sha: 'base' };
  const run = { pull_requests: [{ head, base }], head_branch: head.ref, head_sha: head.sha };
  const pr = {
    user: { type: 'Bot', login: 'dependabot[bot]', id: 49699333 },
    state: 'open',
    draft: false,
    commits: 1,
    head,
    base,
  };
  assert.ok(current(policy.repository, run, pr));
  for (const change of [
    { commits: 2 },
    { head: { ...head, sha: 'later' } },
    { base: { ...base, sha: 'moved' } },
    { head: { ...head, repo: { ...repo, fork: true } } },
  ]) {
    assert.equal(current(policy.repository, run, { ...pr, ...change }), false);
  }
});

function candidate() {
  const repo = { full_name: policy.repository, fork: false };
  const head = { repo, ref: 'dependabot/npm_and_yarn/routine', sha: 'a'.repeat(40) };
  const base = { repo, ref: 'main', sha: 'b'.repeat(40) };
  const user = { type: 'Bot', login: 'dependabot[bot]', id: 49699333 };
  const run = {
    id: 17,
    path: policy.ci,
    actor: user,
    event: 'pull_request',
    conclusion: 'success',
    head_repository: repo,
    head_branch: head.ref,
    head_sha: head.sha,
    pull_requests: [{ number: 8, head, base }],
  };
  const pr = {
    state: 'open',
    draft: false,
    commits: 1,
    changed_files: 1,
    user,
    head,
    base,
    mergeable: true,
    mergeable_state: 'clean',
    requested_reviewers: [],
    requested_teams: [],
  };
  const commit = {
    author: user,
    committer: { login: 'web-flow' },
    sha: head.sha,
    parents: [base],
    commit: {
      verification: { verified: true, reason: 'valid' },
      message:
        'bump\n---\nupdated-dependencies:\n- ' +
        patch +
        '\n...\n\nSigned-off-by: dependabot[bot] <support@github.com>',
    },
  };
  const checks = policy.required.map((name) => ({
    name,
    head_sha: head.sha,
    status: 'completed',
    app: { slug: 'github-actions' },
    conclusion: name === 'Validate PR Title' ? 'skipped' : 'success',
    details_url: `https://github.com/${policy.repository}/actions/runs/17/job/123`,
  }));
  return { run, pr, commit, checks };
}

test('a later CodeQL completion can only resume the matching CI run', (t) => {
  const { run } = candidate();
  const trigger = { ...run, path: '.github/workflows/codeql.yml', id: 18 };
  const page = { total_count: 1, workflow_runs: [run] };
  t.mock.method(childProcess, 'execFileSync', () => JSON.stringify(page));
  assert.equal(ciRun(policy, run), run);
  assert.deepEqual(ciRun(policy, trigger), run);
  assert.equal(ciRun(policy, { ...trigger, head_sha: 'f'.repeat(40) }), null);
  assert.equal(ciRun(policy, { ...trigger, conclusion: 'failure' }), null);
  page.total_count = 2;
  assert.equal(ciRun(policy, trigger), null);
});

test('only an untouched, protected and passing head can be squashed and signal warmup', (t) => {
  const { run, pr, commit, checks } = candidate();
  const sha = 'c'.repeat(40);
  const parameters = {
    strict_required_status_checks_policy: true,
    required_status_checks: policy.required.map((context) => ({ context })),
  };
  const routes = {
    'pulls/8': pr,
    'pulls/8/commits': [commit],
    'pulls/8/files': [{ filename: 'tool/quality/node/package-lock.json', status: 'modified' }],
    'rules/branches/main': [{ type: 'pull_request' }, { type: 'required_status_checks', parameters }],
    [`commits/${run.head_sha}/check-runs`]: { total_count: checks.length, check_runs: checks },
    'git/ref/heads/main': { object: { sha: pr.base.sha } },
    'pulls/8/reviews': [],
    'pulls/8/comments': [],
    'issues/8/comments': [],
    'issues/8/reactions': [],
  };
  let writes = 0;
  t.mock.method(childProcess, 'execFileSync', (command, args) => {
    assert.equal(command, 'gh');
    const route = args[1].split('?')[0].slice(`repos/${policy.repository}/`.length);
    if (route === 'pulls/8/merge') {
      assert.deepEqual(args.slice(2), [
        '-X',
        'PUT',
        '-f',
        'merge_method=squash',
        '-f',
        'sha=' + run.head_sha,
      ]);
      writes += 1;
      pr.merge_commit_sha = sha;
      return JSON.stringify({ merged: true, sha });
    }
    assert.ok(Object.hasOwn(routes, route));
    return JSON.stringify(routes[route]);
  });
  const output = t.mock.method(process.stdout, 'write', () => true);
  checks[0].conclusion = 'failure';
  merge(policy, run);
  checks[0].conclusion = 'success';
  const gate = checks.find((check) => check.name === 'CodeQL gate');
  assert.ok(gate);
  gate.conclusion = 'skipped';
  merge(policy, run);
  gate.conclusion = 'success';
  parameters.strict_required_status_checks_policy = false;
  merge(policy, run);
  parameters.strict_required_status_checks_policy = true;
  routes['issues/8/reactions'] = [{}];
  merge(policy, run);
  assert.equal(writes, 0);
  assert.equal(output.mock.callCount(), 0);
  routes['issues/8/reactions'] = [];
  merge(policy, run);
  assert.equal(writes, 1);
  assert.equal(output.mock.calls[0].arguments[0], 'merged=true\n');
});
