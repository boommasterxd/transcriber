'use strict';

const assert = require('node:assert/strict');
const { spawnSync, execFileSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');

const scripts = path.resolve(__dirname, '../../../tool/package');

test('APK build, signing and publication jobs require the owner on dispatch and reruns', () => {
  for (const file of ['release.yml', 'build-apk.yml']) {
    const workflow = fs.readFileSync(path.join(__dirname, '../../../.github/workflows', file), 'utf8');
    const entry = file === 'release.yml' ? 'prepare' : 'android';
    const [entryJob] = workflow.split(`\n  ${entry}:\n`)[1].split(/^ {2}\S/m);
    const condition = entryJob.match(/^ {4}if: (?:&owner_dispatch )?>-\n(?<condition>(?: {6}.+\n)+)/m)?.groups
      .condition;
    assert.equal(
      condition?.trim().split(/\n\s+/).join(' '),
      [
        "github.repository == 'boommasterxd/transcriber'",
        "github.actor_id == '62777283'",
        "github.triggering_actor == 'boommasterxd'",
      ].join(' && '),
      file,
    );
    if (file === 'build-apk.yml') {
      const [, signer] = workflow.split('\n  sign:\n');
      assert.doesNotMatch(entryJob, /secrets\.|release-signing/);
      assert.ok(
        entryJob.includes("inputs.sign_47677ed && '47677edcd7f40f547da7a8f75d5a2ddafd29a38c' || github.sha"),
      );
      assert.ok(signer.includes(condition));
      assert.match(
        signer,
        /inputs\.sign_47677ed &&\s+github\.ref == 'refs\/heads\/main' && github\.ref_protected &&/,
      );
      assert.match(signer, /^ {4}environment: release-signing$/m);
    }
    if (file === 'release.yml') {
      assert.match(entryJob, /^ {4}if: &owner_dispatch >-$/m);
      for (const job of ['android', 'desktop', 'sign', 'release']) {
        const [jobSource] = workflow.split(`\n  ${job}:\n`)[1].split(/^ {2}\S/m);
        assert.match(jobSource, /^ {4}if: \*owner_dispatch$/m, job);
      }
    }
  }
});

test('beta builds pin the reviewed source and isolate production signing on main', () => {
  const workflow = fs.readFileSync(path.join(__dirname, '../../../.github/workflows/beta.yml'), 'utf8');
  const job = (name) => workflow.split(`\n  ${name}:\n`)[1].split(/^ {2}\S/m)[0];
  const prepare = job('prepare');
  assert.match(prepare, /if: &owner_dispatch >-/);
  assert.match(prepare, /github\.ref_type == 'branch'/);
  assert.match(prepare, /github\.actor_id == '62777283' &&\s+github\.triggering_actor == 'boommasterxd'/);
  assert.ok(prepare.includes('test "$GITHUB_SHA" = "$SHA"'));
  for (const name of ['android', 'linux', 'windows']) {
    assert.match(job(name), /^ {4}if: \*owner_dispatch$/m);
  }
  assert.doesNotMatch(workflow, /secrets\.|release-signing|^\s+ref:/m);
  const signer = fs.readFileSync(path.join(__dirname, '../../../.github/workflows/beta-sign.yml'), 'utf8');
  assert.match(signer, /workflows: \[Beta Release\]/);
  assert.match(signer, /github\.ref == 'refs\/heads\/main' && github\.ref_protected/);
  assert.ok(signer.includes("github.event.workflow_run.event == 'workflow_dispatch'"));
  assert.ok(signer.includes('github.event.workflow_run.head_repository.full_name == github.repository'));
  assert.ok(signer.includes('github.event.workflow_run.actor.id == 62777283'));
  assert.ok(signer.includes('github.event.workflow_run.triggering_actor.id == 62777283'));
  assert.ok(signer.includes('git rev-parse HEAD:.github/workflows/beta.yml'));
  assert.equal(signer.split('run-id: ${{ github.event.workflow_run.id }}').length - 1, 2);
  assert.match(signer, /^ {4}environment: release-signing$/m);
  assert.doesNotMatch(signer, /^\s+ref:|uses: \.\/|: write|gh release/m);
  assert.doesNotMatch(workflow, /: write|gh release/);
});

function runScript(name, args = [], options = {}) {
  return spawnSync('bash', [path.join(scripts, name), ...args], {
    encoding: 'utf8',
    timeout: 10000,
    ...options,
  });
}

function releaseRepository(context) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'transcriber-release-'));
  context.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const git = (...args) =>
    execFileSync('git', args, {
      cwd: root,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
      timeout: 10000,
    }).trim();
  git('init', '--initial-branch=main');
  git('config', 'user.name', 'Release Test');
  git('config', 'user.email', 'release@example.invalid');
  git('commit', '--allow-empty', '-m', 'Built commit');
  const built = git('rev-parse', 'HEAD');
  git('commit', '--allow-empty', '-m', 'Default branch advanced');
  const current = git('rev-parse', 'HEAD');
  // A local remote exercises Git's real ref/peeled-tag protocol without writes
  // to GitHub or use of credentials.
  git('remote', 'add', 'origin', root);
  return { root, git, built, current };
}

test('manual release retains the built commit after the default branch advances', (context) => {
  const { root, git, built, current } = releaseRepository(context);
  assert.notEqual(built, current);
  const result = runScript('verify_release_tag.sh', ['1.2.3', built], { cwd: root });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stdout, 'v1.2.3\n');
  assert.equal(git('tag', '--list'), '');
});

test('workflow changes on main require a new dispatch before publishing', (context) => {
  const { root, git, built } = releaseRepository(context);
  const workflows = path.join(root, '.github', 'workflows');
  fs.mkdirSync(workflows, { recursive: true });
  fs.writeFileSync(path.join(workflows, 'release.yml'), 'name: Release\n');
  git('add', '.github/workflows/release.yml');
  git('commit', '-m', 'Change release workflow');

  const stale = runScript('verify_release_tag.sh', ['1.2.3', built], { cwd: root });
  assert.notEqual(stale.status, 0);
  assert.equal(stale.stdout, '');
  assert.match(stale.stderr, /Start a new release from current main/);

  const current = runScript('verify_release_tag.sh', ['1.2.3', git('rev-parse', 'HEAD')], {
    cwd: root,
  });
  assert.equal(current.status, 0, current.stderr);
  assert.equal(current.stdout, 'v1.2.3\n');
});

test('existing lightweight and annotated tags must resolve to the built commit', (context) => {
  const { root, git, built, current } = releaseRepository(context);
  git('tag', 'v1.2.3', built);
  git('tag', '-a', 'v1.2.4', built, '-m', 'Matching annotation');
  git('tag', 'v1.2.5', current);
  git('tag', '-a', 'v1.2.6', current, '-m', 'Mismatched annotation');
  for (const version of ['1.2.3', '1.2.4']) {
    const result = runScript('verify_release_tag.sh', [version, built], { cwd: root });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout, `v${version}\n`);
  }
  for (const version of ['1.2.5', '1.2.6']) {
    const result = runScript('verify_release_tag.sh', [version, built], { cwd: root });
    assert.notEqual(result.status, 0);
    assert.equal(result.stdout, '');
    assert.match(result.stderr, /does not match/);
  }
});

test('unavailable authoritative remote refuses publication', (context) => {
  const { root, git, built } = releaseRepository(context);
  git('remote', 'set-url', 'origin', path.join(root, 'missing-remote'));
  const result = runScript('verify_release_tag.sh', ['1.2.3', built], { cwd: root });
  assert.notEqual(result.status, 0);
  assert.equal(result.stdout, '');
});

test('untrusted version and build inputs fail without output or pubspec changes', () => {
  const pubspecPath = path.join(scripts, '../../pubspec.yaml');
  const before = fs.readFileSync(pubspecPath, 'utf8');
  for (const invalid of [
    '1.2.3\nname=other',
    '$(touch /tmp/injected)',
    '1.2.3;false',
    '1.2.3/other',
    '01.2.3',
    '1.2.3-01',
    '1.2.3+4',
    '1. 2.3',
  ]) {
    const result = runScript('version.sh', [], {
      env: { ...process.env, RELEASE_VERSION: invalid },
    });
    assert.notEqual(result.status, 0, invalid);
    assert.equal(result.stdout, '');
    assert.notEqual(runScript('stamp_version.sh', [invalid, '42']).status, 0);
  }
  assert.notEqual(runScript('stamp_version.sh', ['1.2.3', '42\nother: value']).status, 0);
  assert.notEqual(runScript('verify_release_tag.sh', ['1.2.3', 'main']).status, 0);
  assert.equal(fs.readFileSync(pubspecPath, 'utf8'), before);
});

test('release source requires a manual dispatch from protected main with reachable code', (context) => {
  const { root, git, built, current } = releaseRepository(context);
  const verify = (...args) => runScript('verify_release_source.sh', args, { cwd: root });
  git('update-ref', 'refs/remotes/origin/main', built);
  assert.match(verify('workflow_dispatch', 'refs/heads/main', 'true').stderr, /reachable from main/);

  git('update-ref', 'refs/remotes/origin/main', current);
  const approved = verify('workflow_dispatch', 'refs/heads/main', 'true');
  assert.equal(approved.status, 0, approved.stderr);
  for (const args of [
    ['workflow_dispatch', 'refs/heads/main', 'false'],
    ['workflow_dispatch', 'refs/heads/feature', 'true'],
    ['workflow_dispatch', 'refs/tags/v2.0.0', 'true'],
    ['push', 'refs/tags/v2.0.0', 'true'],
  ]) {
    const rejected = verify(...args);
    assert.notEqual(rejected.status, 0);
    assert.match(rejected.stderr, /manual dispatch from protected main/);
  }
});

test('release version code supersedes old APKs and stays within Android bounds', () => {
  const first = runScript('android_release_version_code.sh', ['1']);
  assert.equal(first.status, 0, first.stderr);
  assert.equal(first.stdout, '1001\n');
  const last = runScript('android_release_version_code.sh', ['2099999000']);
  assert.equal(last.status, 0, last.stderr);
  assert.equal(last.stdout, '2100000000\n');
  for (const input of ['0', '08', '2099999001', '9223372036854775808']) {
    assert.notEqual(runScript('android_release_version_code.sh', [input]).status, 0);
  }
});

test('publisher accepts both editions with their own verified checksums', (context) => {
  const artifact = fs.mkdtempSync(path.join(os.tmpdir(), 'transcriber-artifact-'));
  context.after(() => fs.rmSync(artifact, { recursive: true, force: true }));
  const apk = 'transcriber-2.0.0-standard-android.apk';
  const contents = 'APK fixture bytes';
  const checksum = createHash('sha256').update(contents).digest('hex');
  const verify = () => runScript('verify_release_assets.sh', ['2.0.0', artifact]);
  fs.writeFileSync(path.join(artifact, 'SHA256SUMS-standard'), `${checksum}  ${apk}\n`);
  assert.notEqual(verify().status, 0, 'reject checksum-only artifact');

  fs.writeFileSync(path.join(artifact, apk), 'different bytes');
  assert.notEqual(verify().status, 0, 'reject checksum mismatch');
  fs.writeFileSync(path.join(artifact, apk), contents);
  assert.notEqual(verify().status, 0, 'reject missing Full edition');
  const full = 'transcriber-2.0.0-android.apk';
  const fullChecksum = createHash('sha256').update('Full').digest('hex');
  fs.writeFileSync(path.join(artifact, 'SHA256SUMS'), `${fullChecksum}  ${full}\n`);
  fs.writeFileSync(path.join(artifact, full), contents);
  assert.notEqual(verify().status, 0, 'reject swapped editions');
  fs.writeFileSync(path.join(artifact, full), 'Full');
  const correct = verify();
  assert.equal(correct.status, 0, correct.stderr);

  fs.writeFileSync(path.join(artifact, 'unexpected.apk'), contents);
  assert.notEqual(verify().status, 0, 'reject extra APKs');
});

test('the Windows package gate requires registered native tests to succeed', () => {
  const workflow = fs.readFileSync(path.join(__dirname, '../../../.github/workflows/desktop.yml'), 'utf8');
  assert.match(
    workflow,
    /ctest --test-dir \$build -C Release --output-on-failure --no-tests=error\n\s+if \(\$LASTEXITCODE\) \{ exit \$LASTEXITCODE \}/,
  );
});

test('publication binds desktop checksums to every required artifact and version', (context) => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'transcriber-desktop-'));
  context.after(() => fs.rmSync(root, { force: true, recursive: true }));
  for (const [platform, expected] of [
    [
      'linux',
      [
        'linux-x86_64.deb',
        'linux-x86_64.rpm',
        'linux-x86_64.AppImage',
        'linux-x86_64.AppImage.zsync',
        'linux-x86_64.AppImage.blocks',
      ],
    ],
    ['windows', ['windows-x64.exe']],
  ]) {
    const dir = path.join(root, platform);
    fs.mkdirSync(dir);
    const run = (...args) => runScript('desktop_assets.sh', ['2.0.0-rc.1', platform, dir, ...args]);
    const files = expected.map((suffix) => path.join(dir, `transcriber-2.0.0-rc.1-${suffix}`));
    for (const file of files) {
      assert.notEqual(run('create').status, 0);
      fs.writeFileSync(file, path.basename(file));
    }
    const created = run('create');
    assert.equal(created.status, 0, created.stderr);
    assert.equal(run().status, 0);
    assert.notEqual(runScript('desktop_assets.sh', ['2.0.0', platform, dir]).status, 0);
    for (const file of files) {
      fs.appendFileSync(file, 'changed');
      assert.notEqual(run().status, 0);
      fs.unlinkSync(file);
      assert.notEqual(run().status, 0);
      fs.writeFileSync(file, path.basename(file));
    }
    assert.equal(run().status, 0);
    fs.writeFileSync(path.join(dir, '.unexpected'), 'extra');
    assert.notEqual(run().status, 0);
  }
});
