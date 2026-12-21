'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const test = require('node:test');

const workflow = readFileSync(join(__dirname, '../../../.github/workflows/codeql.yml'), 'utf8');
const [, gateJob] = workflow.split('  gate:\n');
const [, gate] = gateJob.split('        run: |\n');
const markers = ['ACTIONS_RESULT', 'JS_RESULT', 'JVM_RESULT', 'LINUX_RESULT', 'WINDOWS_RESULT'];

function passes(overrides) {
  const env = {
    GITHUB_EVENT_NAME: 'pull_request',
    SCOPE: 'success',
    DOCS_ONLY: 'false',
    ANALYSIS: 'success',
    ...Object.fromEntries(markers.map((key) => [key, 'passed'])),
    ...overrides,
  };
  return spawnSync('bash', ['-eu', '-c', gate], { env, timeout: 5000 }).status === 0;
}

test('CodeQL requires successful classification and every applicable analysis', () => {
  assert.ok(passes({}));
  assert.ok(passes({ GITHUB_EVENT_NAME: 'push' }));
  assert.ok(passes({ GITHUB_EVENT_NAME: 'schedule', SCOPE: 'skipped', DOCS_ONLY: '' }));
  for (const result of ['failure', 'cancelled', 'skipped', '']) {
    assert.equal(passes({ ANALYSIS: result }), false);
    assert.equal(passes({ SCOPE: result }), false);
  }
  for (const marker of markers) {
    assert.equal(passes({ [marker]: '' }), false);
  }
});

test('only proven documentation changes can skip the CodeQL matrix', () => {
  const docs = { DOCS_ONLY: 'true', ANALYSIS: 'skipped' };
  assert.ok(passes(docs));
  assert.ok(passes({ ...docs, GITHUB_EVENT_NAME: 'push' }));
  assert.equal(passes({ ...docs, GITHUB_EVENT_NAME: 'schedule' }), false);
  assert.equal(passes({ ...docs, SCOPE: 'failure' }), false);
  assert.equal(passes({ ...docs, DOCS_ONLY: '' }), false);
  assert.equal(passes({ ...docs, ANALYSIS: 'cancelled' }), false);
});
