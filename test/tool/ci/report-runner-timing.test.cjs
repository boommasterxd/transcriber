'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const { timingRows } = require('../../../tool/ci/report-runner-timing.cjs');

test('reports separate queue and execution times without publishing raw job metadata', () => {
  const completed = {
    name: 'Change scope',
    status: 'completed',
    conclusion: 'success',
    created_at: '2026-01-01T10:00:00Z',
    started_at: '2026-01-01T10:00:04Z',
    completed_at: '2026-01-01T10:00:12Z',
  };
  assert.deepEqual(
    timingRows([
      completed,
      { ...completed, name: 'Workflow lint', created_at: undefined },
      { ...completed, name: 'JVM quality and tests', started_at: '2026-01-01T10:00:20Z' },
      { ...completed, name: 'Dart quality, tests and bundle', conclusion: 'skipped' },
      { ...completed, name: 'CI', status: 'in_progress' },
      { ...completed, name: '| Untrusted job name |' },
    ]),
    [
      '| Change scope | 4 s | 8 s |',
      '| Workflow lint | unavailable | 8 s |',
      '| JVM quality and tests | 20 s | unavailable |',
    ],
  );
});
