'use strict';

const assert = require('node:assert/strict');
const { eligible } = require('../../../tool/ci/dependabot/policy.cjs');
const test = require('node:test');
const policy = require('../../../.github/dependabot-policy.json');

test('only the read-only title action can advance without human review', () => {
  const title = 'amannn/action-semantic-pull-request';
  const workflow = '.github/workflows/commit-style-check.yml';
  assert.deepEqual(policy.actions, [title]);
  assert.deepEqual(policy.files.github_actions, [workflow]);
  const pins = { '6.1.4': 'a'.repeat(40), '6.1.5': 'b'.repeat(40) };
  const file = (filename, action) => ({
    filename,
    status: 'modified',
    additions: 1,
    deletions: 1,
    patch: `-  uses: ${action}@${pins['6.1.4']} # v6.1.4\n+  uses: ${action}@${pins['6.1.5']} # v6.1.5`,
  });
  const check = (files) =>
    eligible(policy, 'dependabot/github_actions/routine', '', files, (repo, tag) =>
      repo === title ? pins[tag] : '',
    );
  const approved = file(workflow, title);
  const privileged = '.github/workflows/dependabot-auto-merge.yml';
  assert.ok(check([approved]));
  assert.equal(check([file(privileged, title)]), false);
  assert.equal(check([file(workflow, 'actions/checkout')]), false);
  assert.equal(check([approved, file(privileged, 'actions/checkout')]), false);
});

void test('actions require both upstream pins and an isolated version change', () => {
  const fixture = {
    ...policy,
    files: { github_actions: ['fixture.yml'] },
    actions: ['example/first', 'example/second'],
  };
  const before = 'a'.repeat(40);
  const after = 'b'.repeat(40);
  const resolve = (repo, tag) => {
    assert.ok(fixture.actions.includes(repo));
    return tag === '4.0.0' ? before : after;
  };
  const change =
    '-  uses: example/first@' + before + ' # v4.0.0\n+  uses: example/first@' + after + ' # v4.1.0';
  /** @param {string} diff */
  const check = (diff) =>
    eligible(
      fixture,
      'dependabot/github_actions/first',
      '',
      [{ filename: 'fixture.yml', status: 'modified', patch: diff, additions: 1, deletions: 1 }],
      resolve,
    );
  assert.ok(check(change));
  const other = change.replaceAll('first', 'second');
  const [oldA, newA] = change.split('\n');
  const [oldB, newB] = other.split('\n');
  /** @param {string[]} lines */
  const group = (lines) =>
    eligible(
      fixture,
      'dependabot/github_actions/routine',
      '',
      [
        {
          filename: 'fixture.yml',
          status: 'modified',
          patch: lines.join('\n'),
          additions: 2,
          deletions: 2,
        },
      ],
      resolve,
    );
  const block = [oldA, oldB, newA, newB];
  assert.ok(group(block));
  assert.ok(group([oldA, newA, '@@ -8 +8 @@', oldB, newB]));
  assert.equal(group([oldA, oldB, newB, newA]), false);
  assert.equal(group([oldA, ' context', oldB, newA, newB]), false);
  assert.equal(group([oldA, oldB, newA, newB.replace('  uses', '    uses')]), false);
  assert.equal(group(block.map((line) => line.replace('second', 'unlisted'))), false);
  assert.equal(group([oldA, oldB, newA, newB.replace('4.1.0', '5.0.0')]), false);
  assert.equal(check(change + '\n+  run: example'), false);
  assert.equal(check(change.replace(after, before)), false);
  assert.equal(check(change.replace('4.1.0', '5.0.0')), false);
});
