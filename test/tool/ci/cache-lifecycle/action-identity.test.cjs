'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { publishSavedStores } = require('../../../../tool/ci/cache-lifecycle/confirm-saves.cjs');

const root = path.resolve(__dirname, '../../../..');

function runBlock(file, heading) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  const step = source.slice(source.indexOf(`- name: ${heading}`));
  const match = step.match(/\n(?<indent> +)run: \|\n/);
  const indent = ' '.repeat(match.groups.indent.length + 2);
  const body = step.slice(match.index + match[0].length);
  const lines = [];
  for (const line of body.split('\n')) {
    if (line && !line.startsWith(indent)) {
      break;
    }
    lines.push(line.slice(indent.length));
  }
  return lines.join('\n');
}

function fixture(context) {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'transcriber-cache-identity-'));
  context.after(() => fs.rmSync(directory, { recursive: true, force: true }));
  fs.writeFileSync(path.join(directory, '.fvmrc'), JSON.stringify({ flutter: '3.35.0' }));
  return { directory, output: path.join(directory, 'outputs') };
}

function identity(setup, store, mode, runnerOS = 'Linux') {
  const result = childProcess.spawnSync(
    'bash',
    [
      '-euo',
      'pipefail',
      '-c',
      runBlock('.github/actions/dependency-cache/action.yml', 'Resolve compatible store identity'),
    ],
    {
      cwd: setup.directory,
      encoding: 'utf8',
      timeout: 5000,
      env: {
        ...process.env,
        BASH_ENV: '',
        STORE: store,
        MODE: mode,
        RUNNER_OS: runnerOS,
        RUNNER_ARCH: 'X64',
        RUNNER_TOOL_CACHE: '/tool-cache',
        RUNNER_TEMP: '/runner-temp',
        HOME: '/test-home',
        FLUTTER_INPUTS: 'flutter-digest',
        PUB_INPUTS: 'pub-digest',
        NPM_INPUTS: 'npm-digest',
        DETEKT_INPUTS: 'detekt-digest',
        GRADLE_RUNTIME: 'gradle-runtime',
        GRADLE_INPUTS: 'gradle-digest',
        GITHUB_OUTPUT: setup.output,
      },
    },
  );
  assert.equal(result.status, 0, result.stderr);
  const assignments = fs.readFileSync(setup.output, 'utf8');
  fs.rmSync(setup.output);
  return assignments;
}

test('native dependency outputs preserve exact producer and consumer identities', (context) => {
  const setup = fixture(context);
  for (const store of ['flutter-sdk', 'pub', 'npm', 'gradle', 'detekt']) {
    const restore = identity(setup, store, 'restore');
    assert.equal(identity(setup, store, 'save'), restore);
    assert.equal(identity(setup, store, 'identity'), restore);
    assert.equal(identity(setup, store, 'lookup'), restore);
    const { key } = restore.match(/^key=(?<key>.+)$/m).groups;
    const { prefix } = restore.match(/^prefix=(?<prefix>.+)$/m).groups;
    assert.ok(key.startsWith(prefix), `${store} must preserve compatibility prefix`);
    assert.ok(prefix.startsWith('deps-v1-Linux-X64-'));
    assert.match(restore, /^paths<<CACHE_PATHS\n.+\nCACHE_PATHS$/ms);
  }
});

test('Windows SDK lookup, restore and save share an isolated native identity', (context) => {
  const setup = fixture(context);
  const restore = identity(setup, 'flutter-sdk-windows', 'restore', 'Windows');
  for (const mode of ['lookup', 'save']) {
    assert.equal(identity(setup, 'flutter-sdk-windows', mode, 'Windows'), restore);
  }
  assert.match(restore, /^key=deps-v1-Windows-X64-flutter-flutter-digest-windows$/m);
  assert.match(restore, /^\/tool-cache\/flutter\/3\.35\.0\/stable$/m);
  assert.notEqual(restore, identity(setup, 'flutter-sdk', 'restore'));
});

test('warmup publishes native outputs without recomputing cache identities', (context) => {
  const setup = fixture(context);
  const env = { ...process.env, BASH_ENV: '', GITHUB_OUTPUT: setup.output, RUNNER_TEMP: setup.directory };
  for (const store of ['NPM', 'PUB', 'GRADLE', 'FLUTTER', 'WINDOWS_FLUTTER', 'NDK', 'DETEKT']) {
    env[`${store}_KEY`] = `native-${store}-key`;
    env[`${store}_PREFIX`] = `native-${store}-`;
  }
  const result = childProcess.spawnSync(
    'bash',
    [
      '-euo',
      'pipefail',
      '-c',
      runBlock('.github/workflows/dependency-cache.yml', 'Publish native replacement identities'),
    ],
    { cwd: setup.directory, env, encoding: 'utf8', timeout: 5000 },
  );
  assert.equal(result.status, 0, result.stderr);
  const replacements = JSON.parse(fs.readFileSync(path.join(setup.directory, 'replacements.json'), 'utf8'));
  assert.deepEqual(
    replacements.map(({ family }) => family),
    ['npm', 'pub', 'gradle', 'flutter-sdk', 'ndk', 'detekt', 'flutter-sdk-windows'],
  );
  const flutter = { 'flutter-sdk': 'FLUTTER', 'flutter-sdk-windows': 'WINDOWS_FLUTTER' };
  for (const { family, key, prefix } of replacements) {
    const name = flutter[family] ?? family.toUpperCase();
    assert.equal(key, env[`${name}_KEY`]);
    assert.equal(prefix, env[`${name}_PREFIX`]);
  }
});

const npmReceipt = {
  family: 'npm',
  key: 'deps-v1-Linux-X64-npm-node26-new',
  prefix: 'deps-v1-Linux-X64-npm-node26-',
};

function inventoryEntry(receipt) {
  return {
    id: 1,
    ref: 'refs/heads/main',
    key: receipt.key,
    version: 'v1',
    size_in_bytes: 10,
    created_at: '2026-11-16T10:00:00Z',
    last_accessed_at: '2026-11-16T10:00:00Z',
  };
}

async function confirm(setup, receipts, outcomes, readInventory) {
  fs.writeFileSync(path.join(setup.directory, 'replacements.json'), JSON.stringify(receipts));
  fs.writeFileSync(setup.output, '');
  const summary = path.join(setup.directory, 'summary');
  fs.writeFileSync(summary, '');
  const env = {
    GITHUB_OUTPUT: setup.output,
    GITHUB_STEP_SUMMARY: summary,
    RUNNER_TEMP: setup.directory,
    SAVE_START: '2026-11-16T09:59:00Z',
    ...outcomes,
  };
  await publishSavedStores(env, readInventory, () => Promise.resolve());
  return {
    output: fs.readFileSync(setup.output, 'utf8').trim(),
    summary: fs.readFileSync(summary, 'utf8'),
  };
}

test('only fresh main entries with a successful save schedule producer cleanup', async (context) => {
  const entry = inventoryEntry(npmReceipt);
  let unexpectedReads = 0;
  const unexpectedInventory = () => {
    unexpectedReads += 1;
    return [entry];
  };
  const invalidInventories = [
    [],
    [entry, entry],
    [{ ...entry, ref: 'refs/pull/7/merge' }],
    [{ ...entry, size_in_bytes: 0 }],
    [{ ...entry, created_at: '2026-11-16T09:58:00Z' }],
  ];
  const windows = {
    family: 'flutter-sdk-windows',
    key: 'deps-v1-Windows-X64-flutter-pin-windows',
    prefix: 'deps-v1-Windows-X64-flutter-pin-',
  };
  const results = await Promise.all([
    ...['skipped', 'failure', ''].map((outcome) =>
      confirm(fixture(context), [npmReceipt], { NPM: outcome }, unexpectedInventory),
    ),
    ...invalidInventories.map((rows) =>
      confirm(fixture(context), [npmReceipt], { NPM: 'success' }, () => rows),
    ),
    confirm(fixture(context), [windows], { WINDOWS_FLUTTER: 'success' }, unexpectedInventory),
  ]);
  for (const { output } of results) {
    assert.equal(output, '');
  }
  assert.equal(unexpectedReads, 0);
});

test('confirmation retries and publishes only visible saves', async (context) => {
  const setup = fixture(context);
  const pub = {
    family: 'pub',
    key: 'deps-v1-Linux-X64-pub-pin-new',
    prefix: 'deps-v1-Linux-X64-pub-pin-',
  };
  let attempts = 0;
  const result = await confirm(setup, [npmReceipt, pub], { NPM: 'success', PUB: 'success' }, () => {
    attempts += 1;
    if (attempts === 1) {
      throw new Error('Temporary inventory failure');
    }
    return attempts === 2 ? [] : [inventoryEntry(npmReceipt)];
  });
  assert.equal(attempts, 3);
  assert.equal(result.output, `json=${JSON.stringify([npmReceipt])}`);
  assert.match(result.summary, /pub: missing from main inventory/);
  assert.match(result.summary, /Published 1 of 2 reported saves/);
});

test('confirmation stops reading after the first complete inventory', async (context) => {
  let attempts = 0;
  const result = await confirm(fixture(context), [npmReceipt], { NPM: 'success' }, () => {
    attempts += 1;
    return [inventoryEntry(npmReceipt)];
  });
  assert.equal(attempts, 1);
  assert.equal(result.output, `json=${JSON.stringify([npmReceipt])}`);
});

test('NDK identity exposes its exact replacement without installing SDK packages', (context) => {
  const setup = fixture(context);
  const result = childProcess.spawnSync(
    'bash',
    [
      '-euo',
      'pipefail',
      '-c',
      runBlock(
        '.github/actions/setup-android-ndk/action.yml',
        'Validate cache writer and locate Android SDK',
      ),
    ],
    {
      cwd: setup.directory,
      encoding: 'utf8',
      timeout: 5000,
      env: {
        ...process.env,
        BASH_ENV: '',
        MODE: 'prepare',
        SAVE_CACHE: 'true',
        CURRENT_REF: 'refs/heads/main',
        CURRENT_EVENT: 'push',
        CURRENT_WORKFLOW: 'Dependency cache warmup',
        CACHE_KEY: 'native-ndk-key',
        CACHE_PREFIX: 'native-ndk-',
        ANDROID_SDK_ROOT: setup.directory,
        GITHUB_OUTPUT: setup.output,
      },
    },
  );
  assert.equal(result.status, 0, result.stderr);
  assert.equal(
    fs.readFileSync(setup.output, 'utf8'),
    `sdk-root=${setup.directory}\nkey=native-ndk-key\nprefix=native-ndk-\n`,
  );
});
