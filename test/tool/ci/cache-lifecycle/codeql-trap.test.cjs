'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { runLifecycle } = require('../../../../tool/ci/cache-lifecycle/core.cjs');
const { cache, fixture, run } = require('./register.cjs');

const prefix = 'codeql-trap-1-2.27.7-javascript';

function trapFixture() {
  const { state, options } = fixture(true);
  state.caches = [
    cache(1, `${prefix}-${'b'.repeat(40)}`),
    cache(2, `${prefix}-${options.sha}`, { created_at: '2026-11-16T10:00:00.422Z' }),
    cache(3, `codeql-trap-1-2.27.6-javascript-${'b'.repeat(40)}`),
    cache(4, `${prefix}-${'b'.repeat(40)}`, { version: 'format-2' }),
  ];
  const producer = run(10, {
    name: 'CodeQL',
    path: '.github/workflows/codeql.yml',
    status: 'completed',
    conclusion: 'success',
  });
  const step = {
    name: 'Analyze',
    status: 'completed',
    conclusion: 'success',
    started_at: '2026-11-16T09:59:30Z',
    completed_at: '2026-11-16T10:00:00Z',
  };
  const job = { ...step, name: 'Analyze (javascript-typescript)' };
  const { api } = options;
  options.api = { ...api, list: listTrapProof };
  /** @param {string} route */
  function listTrapProof(route) {
    if (route.includes(`/actions/runs?branch=main&head_sha=${options.sha}&status=success`)) {
      return [producer];
    }
    if (route.includes('/actions/runs/10/attempts/1/jobs?')) {
      return [{ ...job, steps: [step] }];
    }
    return api.list(route);
  }
  return { state, options, producer, job, step };
}

test('TRAP rotation requires a compatible current-main cache from the successful analysis window', () => {
  const { state, options } = trapFixture();
  runLifecycle(options);
  assert.deepEqual(state.removed, [1]);
});

test('a different analysis job or an unverified TRAP cache cannot authorize deletion', () => {
  for (const reason of ['other-job', 'failed-step', 'outside-window', 'untrusted-workflow']) {
    const { state, options, producer, job, step } = trapFixture();
    if (reason === 'other-job') {
      job.name = 'Analyze (actions)';
    } else if (reason === 'failed-step') {
      step.conclusion = 'failure';
    } else if (reason === 'outside-window') {
      state.caches[1].created_at = '2026-11-16T09:00:00Z';
    } else {
      producer.path = '.github/workflows/other.yml';
    }
    runLifecycle(options);
    assert.deepEqual(state.removed, [], reason);
  }
});

test('quiet runs are diagnosed and continue blocking verified cache rotation', () => {
  const { state, options } = trapFixture();
  const stale = new Date(Date.now() - 2 * 60 * 60 * 1000).toISOString();
  state.active.push(run(12, { updated_at: stale }), run(13, { updated_at: new Date().toISOString() }));
  const result = runLifecycle(options);
  assert.deepEqual(result.quietRunIds, [12]);
  assert.equal(result.deferred, 1);
  assert.deepEqual(state.removed, []);
});
