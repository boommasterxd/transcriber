'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const childProcess = require('node:child_process');
const test = require('node:test');

const root = path.resolve(__dirname, '../../../..');
const policy = JSON.parse(fs.readFileSync(path.join(root, 'tool/ci/cache-lifecycle/policy.json'), 'utf8'));
const covered = (file) =>
  policy.producerInputs.some((input) => (input.endsWith('/') ? file.startsWith(input) : file === input));

test('only the unprivileged PR close signal schedules reconciliation', () => {
  const directory = path.join(root, '.github/workflows');
  const source = fs.readFileSync(path.join(directory, 'cache-lifecycle.yml'), 'utf8');
  const signal = fs.readFileSync(path.join(directory, 'pr-closed.yml'), 'utf8');
  assert.match(signal, /^name: Pull request closed$/m);
  assert.match(signal, /on:\n {2}pull_request:\n {4}types: \[closed\]\n\npermissions: \{\}/);
  assert.doesNotMatch(signal, /uses:|secrets\.|github\.token/);
  assert.equal(
    source.split('on:\n')[1].split('permissions:')[0].trim(),
    'workflow_run:\n    workflows: [Pull request closed]\n    types: [completed]',
  );
  assert.match(source, /group: cache-lifecycle\n {6}cancel-in-progress: false/);
  assert.doesNotMatch(source.split('    runs-on:')[0], /conclusion/);
});

test('producer ancestry proof covers native hash inputs and setup entrypoints', () => {
  const action = fs.readFileSync(path.join(root, '.github/actions/dependency-cache/action.yml'), 'utf8');
  const patterns = [...action.matchAll(/hashFiles\((?<args>[^)]+)\)/g)].flatMap((match) =>
    [...match.groups.args.matchAll(/'(?<path>[^']+)'/g)].map((part) => part.groups.path),
  );
  const files = childProcess
    .execFileSync(
      'git',
      [
        'ls-files',
        '--cached',
        '--others',
        '--exclude-standard',
        '-z',
        '--',
        ...patterns.map((pattern) => `:(glob)${pattern}`),
      ],
      { cwd: root, encoding: 'utf8', timeout: 5000 },
    )
    .split('\0')
    .filter((file) => file && fs.existsSync(path.join(root, file)));
  assert.ok(files.length > 0);
  for (const file of [
    ...files,
    '.github/actions/setup-node-tools/action.yml',
    '.github/workflows/dependency-cache.yml',
    'tool/ci/setup_android_ndk.sh',
    'tool/ci/warm-gradle-cache.init.gradle',
    'android/gradlew',
  ]) {
    assert.ok(covered(file), `Unprotected producer input: ${file}`);
  }
  assert.equal(covered('lib/main.dart'), false);
  assert.equal(covered('android/app/src/main/kotlin/com/transcriber/app/MainActivity.kt'), false);
});

test('every protected producer input refreshes the trusted warmup', () => {
  const workflow = fs.readFileSync(path.join(root, '.github/workflows/dependency-cache.yml'), 'utf8');
  const [trigger] = workflow.split('    paths:\n')[1].split('  workflow_dispatch:');
  const patterns = [...trigger.matchAll(/^ {6}- (?<value>.+)$/gm)].map((match) => match.groups.value);
  const bot = JSON.parse(fs.readFileSync(path.join(root, '.github/dependabot-policy.json'), 'utf8'));
  assert.deepEqual(bot.files.github_actions, ['.github/workflows/commit-style-check.yml']);
  for (const input of policy.producerInputs) {
    const candidate = input.endsWith('/') ? `${input}file` : input;
    const matched = patterns.some((pattern) => {
      const expression = pattern
        .split('**/')
        .map((segment) =>
          segment
            .split('**')
            .map((part) =>
              part
                .split('*')
                .map((literal) => literal.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
                .join('[^/]*'),
            )
            .join('.*'),
        )
        .join('(?:.*/)?');
      return new RegExp(`^${expression}$`).test(candidate);
    });
    assert.ok(matched, `Producer input does not refresh its cache: ${input}`);
  }
});

test('cleanup alone can delete caches and read private pull-request state', () => {
  for (const file of ['cache-lifecycle.yml', 'dependency-cache.yml']) {
    const source = fs.readFileSync(path.join(root, '.github/workflows', file), 'utf8');
    const [, cleanup] = source.split('\n  cleanup:\n');
    assert.ok(cleanup.includes('ref: ${{ github.sha }}'));
    if (file === 'cache-lifecycle.yml') {
      assert.match(cleanup, /git\/ref\/heads\/main[\s\S]*"\$head" == "\$GITHUB_SHA"/);
      assert.equal(cleanup.split("if: steps.revision.outputs.current == 'true'").length, 4);
    } else {
      assert.ok(source.includes('replacements: ${{ steps.confirm.outputs.json }}'));
      assert.ok(cleanup.includes("needs.warm.result == 'success' && needs.warm.outputs.replacements != ''"));
      assert.ok(cleanup.includes('CACHE_REPLACEMENTS: ${{ needs.warm.outputs.replacements }}'));
    }
    assert.ok(cleanup.includes('persist-credentials: false'));
    assert.ok(cleanup.includes('uses: ./tool/ci/cache-lifecycle'));
    assert.ok(cleanup.includes('CACHE_POLICY: tool/ci/cache-lifecycle/policy.json'));
    const setup = cleanup.split('uses: actions/setup-node@');
    assert.equal(setup.length, 2);
    assert.match(setup[1], /^[a-f0-9]{40} # v[\d.]+\n/);
    assert.match(
      setup[1].split('      - name:')[0],
      /node-version: "26\.x"\n +check-latest: true\n +package-manager-cache: false/,
    );
    assert.ok(setup[1].includes('uses: ./tool/ci/cache-lifecycle'));
    const [permissions] = cleanup.split('    permissions:\n')[1].split('    steps:');
    const entries = [...permissions.matchAll(/^ {6}(?<name>[a-z-]+): (?<access>read|write)$/gm)].map(
      (match) => [match.groups.name, match.groups.access],
    );
    assert.deepEqual(Object.fromEntries(entries), {
      contents: 'read',
      actions: 'write',
      'pull-requests': 'read',
    });
    assert.doesNotMatch(source.split('\n  cleanup:\n')[0], /actions: write/);
  }
  for (const file of ['ci.yml', 'codeql.yml', 'build-apk.yml']) {
    const source = fs.readFileSync(path.join(root, '.github/workflows', file), 'utf8');
    assert.doesNotMatch(source, /actions: write/, `${file} must not gain cache deletion access`);
  }
  const release = fs.readFileSync(path.join(root, '.github/workflows/release.yml'), 'utf8');
  assert.doesNotMatch(release.split('\n  release:\n')[0], /actions: write/);
});
