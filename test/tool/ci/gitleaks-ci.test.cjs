'use strict';

const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

test('the proposed Gitleaks check reuses the required regression only with identical inputs', (context) => {
  const workflow = fs.readFileSync(path.join(__dirname, '../../../.github/workflows/ci.yml'), 'utf8');
  const [, step] = workflow.split('      - name: Verify the proposed Gitleaks integration inputs\n');
  const [, body] = step.split('        run: |\n');
  const [run] = body.split('\n      - name:');
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'gitleaks-ci-'));
  context.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const inputs = [
    '.github/workflows/ci.yml',
    '.github/workflows/gitleaks.yml',
    '.gitleaks-version',
    'tool/ci/run_gitleaks_integration.sh',
    '.gitleaks.toml',
    '.gitleaksignore',
    'test/tool/ci/gitleaks.integration.cjs',
  ];
  for (const input of inputs) {
    const file = path.join(root, input);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, 'echo proposed fixture\nexit 42\n');
  }
  const git = (...args) => execFileSync('git', args, { cwd: root, encoding: 'utf8', timeout: 5000 }).trim();
  git('init', '-q', '--initial-branch=main');
  git('add', '.');
  git(
    '-c',
    'user.name=Test',
    '-c',
    'user.email=test@example.com',
    'commit',
    '-qm',
    'Fixture',
    '--no-gpg-sign',
  );
  const base = git('rev-parse', 'HEAD');
  function verify(event = 'pull_request', pin = base) {
    return spawnSync('bash', ['-euo', 'pipefail', '-c', run], {
      cwd: root,
      encoding: 'utf8',
      timeout: 5000,
      env: { ...process.env, GITHUB_EVENT_NAME: event, GITLEAKS_PIN_SHA: pin },
    });
  }
  const unchanged = verify();
  assert.equal(unchanged.status, 0, unchanged.stderr);
  assert.match(unchanged.stdout, /required gitleaks job tests the same scanner pin/);
  for (const input of inputs) {
    const file = path.join(root, input);
    const original = fs.readFileSync(file);
    fs.appendFileSync(file, '\n# modified\n');
    const changed = verify();
    assert.equal(changed.status, 42, input);
    assert.match(changed.stdout, /proposed fixture/);
    fs.writeFileSync(file, original);
  }
  assert.equal(verify('workflow_dispatch').status, 42);
  assert.equal(verify('pull_request', 'f'.repeat(40)).status, 42);
});
