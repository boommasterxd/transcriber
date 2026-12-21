'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const childProcess = require('node:child_process');
const test = require('node:test');
const {
  detectDocsOnly,
  detectChangeScope,
  classifyPaths,
  parseJvmClasses,
  createChangePlan,
} = require('../../../tool/ci/detect-change-scope.cjs');

function scope(...checks) {
  return {
    docs_only: checks.length === 0,
    gitleaks_updater_only: checks.includes('gitleaks_updater_only'),
    ...Object.fromEntries(
      ['workflow', 'dart', 'jvm', 'native', 'build', 'editions', 'dependency_audit'].map((name) => [
        name,
        checks.includes(name) ||
          (name === 'jvm' && checks.includes('native')) ||
          (name === 'dependency_audit' && checks.length > 0),
      ]),
    ),
  };
}

test('JVM mappings accept only a nonempty manifest of unique qualified classes', () => {
  assert.deepEqual(parseJvmClasses('com.transcriber.app.EditorSessionGate\r\n'), [
    'com.transcriber.app.EditorSessionGate',
  ]);
  for (const text of [
    '',
    '\n',
    'android.foo.Class',
    '../outside',
    'com.transcriber.app.Bad_Class',
    'com.transcriber.app.BoundedWaveWriter\ncom.transcriber.app.BoundedWaveWriter',
  ]) {
    assert.throws(() => parseJvmClasses(text));
  }
});

test('known paths request precisely their relevant checks', () => {
  /** @type {[string, string[]][]} */
  const cases = [
    ['docs/nested/guide.md', []],
    ['.github/workflows/cache-lifecycle.yml', ['workflow']],
    ['.github/workflows/commit-style-check.yml', ['workflow']],
    ['.github/workflows/pr-closed.yml', ['workflow']],
    ['tool/ci/cache-lifecycle/action.yml', ['workflow']],
    ['tool/ci/cache-lifecycle/planner.cjs', ['workflow']],
    ['test/tool/ci/cache-lifecycle/config.test.cjs', ['workflow']],
    ['.github/workflows/release.yml', ['workflow', 'dart', 'jvm', 'native', 'build', 'editions']],
    ['.github/workflows/build-apk.yml', ['workflow', 'dart', 'jvm', 'native', 'build', 'editions']],
    ['.github/workflows/codeql.yml', ['workflow', 'dart', 'jvm', 'native', 'build', 'editions']],
    ['.github/dependabot.yml', ['workflow', 'dart', 'jvm', 'native', 'build', 'editions']],
    ['tool/ci/check-native-file-length.cjs', ['workflow']],
    ['test/tool/ci/check-native-file-length.test.cjs', ['workflow']],
    ['tool/ci/check-osv-npm-scope.cjs', ['workflow']],
    ['test/tool/ci/check-osv-npm-scope.test.cjs', ['workflow']],
    ['test/tool/ci/jvm-test-failure.integration.cjs', ['workflow', 'jvm']],
    ['test/tool/ci/gradle-cache.integration.cjs', ['workflow', 'jvm']],
    ['test/tool/ci/jvm_fixture.cjs', ['workflow', 'jvm']],
    ['test/tool/ci/kotlin-quality.integration.cjs', ['workflow', 'jvm']],
    ['test/tool/ci/android-picker-device.integration.cjs', ['workflow', 'native']],
    ['android/app/src/main/kotlin/Example.kt', ['dart', 'native']],
    ['android/app/src/main/AndroidManifest.xml', ['dart', 'native', 'build', 'editions']],
    ['android/app/src/standard/AndroidManifest.xml', ['dart', 'native', 'build', 'editions']],
    ['android/app/src/main/res/values/strings.xml', ['dart', 'native']],
    ['android/app/build.gradle.kts', ['dart', 'native', 'build', 'editions']],
    ['android/gradle.properties', ['dart', 'native', 'build', 'editions']],
    ['android/gradle/wrapper/gradle-wrapper.properties', ['dart', 'native', 'build', 'editions']],
    ['android/app/src/test/kotlin/ExampleTest.kt', ['native']],
    ['android/app/src/androidTest/kotlin/ExampleTest.kt', ['native']],
    ['android/app/src/main/kotlin/com/transcriber/app/EditorFieldPolicy.kt', ['native']],
    ['android/app/src/main/kotlin/com/transcriber/app/EditorSessionGate.kt', ['jvm', 'native']],
    ['android/app/src/main/kotlin/com/transcriber/app/ImeNavigationBarAppearance.kt', ['native']],
    ['android/app/src/main/kotlin/com/transcriber/app/BoundedWaveWriter.kt', ['jvm', 'native']],
    ['android/app/src/test/kotlin/com/transcriber/app/EditorSessionGateTest.kt', ['jvm']],
    ['android/app/src/test/kotlin/com/transcriber/app/ReleaseAssetsTest.kt', ['jvm']],
    ['android/app/src/main/kotlin/com/transcriber/app/ReleaseAssets.kt', ['dart', 'native']],
    ['android/app/src/test/kotlin/com/transcriber/app/BoundedWaveWriterTest.kt', ['jvm']],
    ['android/app/src/test/kotlin/com/transcriber/app/NavigationBarAppearanceTest.kt', ['native']],
    ['android/app/src/test/kotlin/com/transcriber/app/EditorFieldPolicyTest.kt', ['native']],
    ['android/app/src/main/kotlin/com/transcriber/app/ShareFileNamePolicy.kt', ['jvm', 'native']],
    ['android/app/src/main/kotlin/com/transcriber/app/PcmAudioRecorder.kt', ['dart', 'native']],
    ['android/app/src/main/kotlin/com/transcriber/app/ImeMethodHandler.kt', ['dart', 'native']],
    ['android/app/src/main/kotlin/com/transcriber/app/ShareActivity.kt', ['dart', 'native']],
    [
      'android/app/src/main/kotlin/com/transcriber/app/UpdateCache.kt',
      ['dart', 'native', 'build', 'editions'],
    ],
    ['config/detekt.yml', ['native']],
    ['tool/quality/check_kotlin_quality.sh', ['workflow', 'native']],
    ['test/linux/editor_session.sh', ['workflow', 'dart', 'build']],
    ['tool/package/version.sh', ['workflow', 'dart', 'build']],
    ['lib/main.dart', ['dart', 'native', 'build']],
    ['lib/app.dart', ['dart', 'native', 'build']],
    ['lib/app_bootstrap.dart', ['dart', 'native', 'build']],
    ['lib/share_entrypoint.dart', ['dart', 'native', 'build']],
    ['lib/keyboard_entrypoint.dart', ['dart', 'native', 'build']],
    ['lib/services/dictation/dictation_platform.dart', ['dart', 'native', 'build']],
    ['lib/services/audio/audio_recorder_service.dart', ['dart', 'native', 'build']],
    ['lib/data/models/audio_import_selection.dart', ['dart', 'native', 'build']],
    ['lib/services/audio/audio_import_picker.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/home/home_screen.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/home/audio_import.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/home/audio_import_recovery_gate.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/share/share_overlay_sheet.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/share/widgets/share_result_body.dart', ['dart', 'native', 'build']],
    ['lib/ui/keyboard/keyboard_components.dart', ['dart', 'native', 'build']],
    ['lib/ui/keyboard/pill_surface.dart', ['dart', 'native', 'build']],
    ['lib/ui/screens/settings/widgets/pill_setup.dart', ['dart', 'native', 'build']],
    ['lib/ui/widgets/keyboard_action_target.dart', ['dart', 'native', 'build']],
    ['lib/ui/widgets/pill_face.dart', ['dart', 'native', 'build']],
    ['lib/services/example.dart', ['dart', 'build']],
    ['lib/core/edition.dart', ['dart', 'native', 'build', 'editions']],
    ['lib/data/models/app_release.dart', ['dart', 'native', 'build', 'editions']],
    ['test/services/updates/github_releases_test.dart', ['dart', 'native', 'build', 'editions']],
    ['test/services/example_test.dart', ['dart']],
    ['test/desktop/audio_handoff_app.dart', ['dart', 'build']],
    ['tool/desktop/check_audio_handoff.dart', ['dart', 'build']],
    ['assets/images/example.png', ['dart', 'build']],
    ['docs/privacy-policy.md', ['dart', 'build']],
    ['docs/privacy-policy-en.md', ['dart', 'build']],
  ];
  for (const [name, checks] of cases) {
    assert.deepEqual(classifyPaths([name]), scope(...checks), name);
  }
  const cache = 'tool/ci/cache-lifecycle/policy.json';
  assert.deepEqual(classifyPaths([cache, 'docs/guide.md']), scope('workflow'));
  assert.deepEqual(classifyPaths([cache, 'lib/main.dart']), scope('workflow', 'dart', 'native', 'build'));
});

test('known desktop runner and fixture paths retain Dart, audit and both desktop builds', () => {
  for (const file of [
    'desktop/pill_motion.h',
    'linux/runner/shortcut_portal.cc',
    'linux/com.transcriber.app.desktop',
    'test/linux/editor_focus_test.cc',
    'test/windows/CMakeLists.txt',
    'test/windows/editor_test.cpp',
    'windows/runner/pill_accessibility.cpp',
    'windows/runner/resources/app_icon.ico',
  ]) {
    assert.deepEqual(classifyPaths([file]), scope('dart', 'build'), file);
  }
  assert.deepEqual(
    classifyPaths(['desktop/pill_motion.h', 'lib/services/dictation/dictation_platform.dart']),
    scope('dart', 'native', 'build'),
  );
});

test('shared foundations, unknown paths and incomplete inputs require every check', () => {
  const full = scope('workflow', 'dart', 'jvm', 'native', 'build', 'editions');
  for (const name of [
    'tool/ci/unknown.cjs',
    'tool/ci/action.cjs',
    'tool/ci/action.yml',
    'tool/ci/cache-lifecycle/unknown.cjs',
    '.github/actions/dependency-cache/action.yml',
    '.github/workflows/dependency-cache.yml',
    'pubspec.yaml',
    'pubspec.lock',
    'android/app/gradle.lockfile',
    '.fvmrc',
    'analysis_options.yaml',
    'test/flutter_test_config.dart',
    'test/nested/flutter_test_config.dart',
    '.github/workflows/ci.yml',
    '.github/workflows/gitleaks.yml',
    '.github/workflows/update-gitleaks.yml',
    '.github/workflows/dependency-audit.yml',
    '.gitleaks.toml',
    'tool/quality/node/osv-scanner.toml',
    'tool/ci/detect-change-scope.cjs',
    'test/tool/ci/detect-change-scope.test.cjs',
    'tool/ci/require-ci-success.cjs',
    'test/tool/ci/require-ci-success.test.cjs',
    'tool/ci/run_edition_update_test.dart',
    'tool/package/verify_apk_edition.sh',
    'tool/ci/run_gitleaks_integration.sh',
    'test/tool/ci/gitleaks.integration.cjs',
    '.github/actions/setup-flutter/action.yml',
    '.github/actions/new/action.yml',
    '.github/new-config.toml',
    'tool/ci/jvm/build.gradle.kts',
    'tool/ci/jvm/sources.txt',
    'README.md',
    'new/config.toml',
    'desktop/new-config.toml',
    'linux/flutter/generated_plugins.cmake',
    'windows/unknown.cmake',
    '',
  ]) {
    assert.deepEqual(classifyPaths([name]), full, name);
  }
  assert.deepEqual(classifyPaths([]), full);
  assert.deepEqual(classifyPaths(['docs/a.md', 'test/a_test.dart', 'android/a.kt']), scope('dart', 'native'));
});

/** @param {string} cwd @param {string[]} args */
function git(cwd, args) {
  return childProcess.execFileSync('git', args, { cwd, encoding: 'utf8', timeout: 5000 }).trim();
}

/** @param {string} cwd @param {string} name @param {string} content */
function write(cwd, name, content) {
  const file = path.join(cwd, name);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, content);
}

/** @param {string} cwd */
function commit(cwd) {
  git(cwd, ['add', '.']);
  git(cwd, ['commit', '-qm', 'test: update fixture']);
  return git(cwd, ['rev-parse', 'HEAD']);
}

function merge(cwd, base, head) {
  git(cwd, ['checkout', '--detach', base]);
  git(cwd, ['merge', '--no-edit', '--no-ff', head]);
  return git(cwd, ['rev-parse', 'HEAD']);
}

/** @param {import('node:test').TestContext} context */
function fixture(context) {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'ci-change-scope-'));
  context.after(() => fs.rmSync(cwd, { recursive: true, force: true }));
  git(cwd, ['init', '-q', '--initial-branch=main']);
  git(cwd, ['config', 'user.email', 'test@example.com']);
  git(cwd, ['config', 'user.name', 'Test']);
  git(cwd, ['config', 'commit.gpgsign', 'false']);
  write(cwd, 'docs/guide.md', 'Guide\n');
  write(cwd, 'src/index.js', 'module.exports = 1;\n');
  return { cwd, base: commit(cwd) };
}

test('the complete Git range distinguishes pure JVM tests from production consumers', (context) => {
  const { cwd, base } = fixture(context);
  const source = 'android/app/src/main/kotlin/com/transcriber/app/BoundedWaveWriter.kt';
  const target = 'android/app/src/test/kotlin/com/transcriber/app/BoundedWaveWriterTest.kt';
  write(cwd, target, '// Updated pure test\n');
  const testHead = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', base, testHead, cwd), scope('jvm'));
  write(cwd, source, '// Updated helper API\n');
  const head = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', base, head, cwd), scope('jvm', 'native'));
  write(cwd, 'docs/dirty-local.md', 'An uncommitted file cannot hide the PR changes.\n');
  assert.deepEqual(detectChangeScope('pull_request', base, head, cwd), scope('jvm', 'native'));
  for (const candidate of ['', 'f'.repeat(40), head]) {
    assert.deepEqual(
      detectChangeScope('pull_request', candidate, head, cwd),
      scope('workflow', 'dart', 'jvm', 'native', 'build', 'editions'),
    );
  }
});

test('documentation additions, modifications and deletions skip full CI', (context) => {
  const { cwd, base } = fixture(context);
  write(cwd, 'docs/nested/notes.md', 'Notes\n');
  write(cwd, 'docs/guide.md', 'Updated guide\n');
  const added = commit(cwd);
  assert.equal(detectDocsOnly('pull_request', base, added, cwd), true);
  assert.equal(detectDocsOnly('push', base, added, cwd), true);
  fs.rmSync(path.join(cwd, 'docs/guide.md'));
  assert.equal(detectDocsOnly('push', added, commit(cwd), cwd), true);
});

/** @type {[string, string, boolean][]} */
const renames = [
  ['src/index.js', 'docs/index.js', false],
  ['docs/guide.md', 'src/guide.md', false],
  ['docs/guide.md', 'docs/new-guide.md', true],
];
for (const [source, destination, expected] of renames) {
  test(`rename ${source} to ${destination} preserves both endpoints`, (context) => {
    const { cwd, base } = fixture(context);
    fs.renameSync(path.join(cwd, source), path.join(cwd, destination));
    assert.equal(detectDocsOnly('pull_request', base, commit(cwd), cwd), expected);
  });
}

test('the full multi-commit range includes earlier code changes', (context) => {
  const { cwd, base } = fixture(context);
  write(cwd, 'src/index.js', 'module.exports = 2;\n');
  const code = commit(cwd);
  write(cwd, 'docs/guide.md', 'Updated\n');
  const head = commit(cwd);
  assert.equal(detectDocsOnly('push', code, head, cwd), true);
  assert.equal(detectDocsOnly('push', base, head, cwd), false);
  assert.equal(detectDocsOnly('pull_request', base, head, cwd), false);
});

test('pull requests compare from the merge base while pushes compare exact endpoints', (context) => {
  const { cwd, base } = fixture(context);
  git(cwd, ['checkout', '-qb', 'feature']);
  write(cwd, 'docs/guide.md', 'Feature docs\n');
  const head = commit(cwd);
  git(cwd, ['checkout', '-q', 'main']);
  write(cwd, 'src/index.js', 'module.exports = 2;\n');
  const advancedBase = commit(cwd);
  assert.equal(detectDocsOnly('pull_request', advancedBase, head, cwd), true);
  assert.equal(detectDocsOnly('push', advancedBase, head, cwd), false);
  assert.equal(detectDocsOnly('push', base, head, cwd), true);
});

test('empty ranges and invalid, missing or unavailable commit inputs run full CI', (context) => {
  const { cwd, base } = fixture(context);
  assert.equal(detectDocsOnly('push', base, base, cwd), false);
  assert.equal(detectDocsOnly('workflow_dispatch', base, base, cwd), false);
  assert.equal(detectDocsOnly(undefined, base, base, cwd), false);
  for (const invalid of [
    undefined,
    '',
    'HEAD',
    '--help',
    'a'.repeat(39),
    'z'.repeat(40),
    '0'.repeat(40),
    '0'.repeat(64),
  ]) {
    assert.equal(detectDocsOnly('push', invalid, base, cwd), false);
    assert.equal(detectDocsOnly('push', base, invalid, cwd), false);
  }
  assert.equal(detectDocsOnly('push', 'f'.repeat(40), base, cwd), false);
  assert.equal(detectDocsOnly('push', 'f'.repeat(64), base, cwd), false);
  assert.equal(detectDocsOnly('push', base, base, path.join(cwd, 'missing')), false);
});

test('Git overflow, timeout, cancellation, failure and incomplete output never skip CI', (context) => {
  const sha = 'a'.repeat(40);
  const errors = ['ENOBUFS', 'ETIMEDOUT', 'ENOENT', 'SIGTERM', 'SIGKILL'];
  for (const code of errors) {
    const mock = context.mock.method(childProcess, 'execFileSync', () => {
      throw Object.assign(new Error(code), { code });
    });
    assert.equal(detectDocsOnly('push', sha, sha), false);
    mock.mock.restore();
  }
  const mock = context.mock.method(childProcess, 'execFileSync', () => 'docs/guide.md');
  assert.equal(detectDocsOnly('push', sha, sha), false);
  mock.mock.restore();
});

test('real deletions and cross-category renames include both affected check sets', (context) => {
  const { cwd, base } = fixture(context);
  write(cwd, 'lib/example.dart', 'void main() {}\n');
  const source = commit(cwd);
  fs.mkdirSync(path.join(cwd, 'test'), { recursive: true });
  fs.renameSync(path.join(cwd, 'lib/example.dart'), path.join(cwd, 'test/example_test.dart'));
  const moved = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', source, moved, cwd), scope('dart', 'build'));
  fs.rmSync(path.join(cwd, 'test/example_test.dart'));
  assert.deepEqual(detectChangeScope('pull_request', moved, commit(cwd), cwd), scope('dart'));
  assert.equal(detectChangeScope('push', base, moved, cwd).docs_only, false);
});

test('plans bind the checkout and narrow only a modified updater test with optional docs', (context) => {
  const { cwd, base } = fixture(context);
  write(cwd, 'docs/guide.md', 'Updated\n');
  const head = commit(cwd);
  assert.throws(() => createChangePlan('pull_request', base, head, cwd), /merge of the event base and head/);
  const merged = merge(cwd, base, head);
  const plan = createChangePlan('pull_request', base, head, cwd);
  assert.deepEqual(plan, { ...scope(), base_sha: base, head_sha: head, merge_sha: merged });
  assert.throws(() => createChangePlan('pull_request', head, base, cwd), /in that order/);
  assert.throws(() => createChangePlan('pull_request', base, 'f'.repeat(40), cwd), /merge of the event/);
  const manual = createChangePlan('workflow_dispatch', undefined, undefined, cwd);
  assert.deepEqual(manual, {
    ...scope('workflow', 'dart', 'jvm', 'native', 'build', 'editions'),
    base_sha: merged,
    head_sha: merged,
    merge_sha: merged,
  });
  assert.throws(() => createChangePlan('pull_request', '', head, cwd), /valid.*revisions/);
  assert.throws(() => createChangePlan('pull_request', base, head, path.join(cwd, 'missing')));

  const updaterTest = 'test/tool/ci/gitleaks-release.test.cjs';
  const full = scope('workflow', 'dart', 'jvm', 'native', 'build', 'editions');
  git(cwd, ['checkout', 'main']);
  write(cwd, updaterTest, '// New test\n');
  const added = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', head, added, cwd), full);
  write(cwd, updaterTest, '// Updated test\n');
  const modified = commit(cwd);
  const narrow = scope('workflow', 'gitleaks_updater_only');
  assert.deepEqual(detectChangeScope('pull_request', added, modified, cwd), narrow);
  write(cwd, 'docs/guide.md', 'Documented the change\n');
  const documented = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', added, documented, cwd), narrow);
  write(cwd, 'lib/example.dart', 'void main() {}\n');
  const mixed = commit(cwd);
  assert.deepEqual(detectChangeScope('pull_request', added, mixed, cwd), full);
  fs.unlinkSync(path.join(cwd, updaterTest));
  assert.deepEqual(detectChangeScope('pull_request', mixed, commit(cwd), cwd), full);
});

test('the scope action cannot emit an unbound plan when comparison revisions are missing', (context) => {
  const { cwd } = fixture(context);
  const script = path.join(__dirname, '../../../tool/ci/action.cjs');
  const output = path.join(cwd, 'output');
  const result = childProcess.spawnSync(process.execPath, [script], {
    cwd,
    encoding: 'utf8',
    timeout: 5000,
    env: {
      ...process.env,
      INPUT_OPERATION: 'scope',
      GITHUB_OUTPUT: output,
      CHANGE_EVENT: 'pull_request',
      CHANGE_BASE_SHA: '',
      CHANGE_HEAD_SHA: '',
    },
  });
  assert.equal(result.status, 1);
  assert.equal(result.stdout, '');
  assert.equal(fs.readFileSync(output, 'utf8'), '');
});

test('final CI independently proves docs-only from every commit in the PR', (context) => {
  const { cwd, base } = fixture(context);
  const script = path.join(__dirname, '../../../tool/ci/action.cjs');
  const skippedJobs = Object.fromEntries(
    ['workflow-lint', 'dart-quality', 'jvm-quality', 'kotlin-quality', 'desktop', 'dependency-audit'].map(
      (name) => [name, { result: 'skipped' }],
    ),
  );
  function run(head, merged) {
    const outputs = Object.fromEntries(Object.entries(scope()).map(([key, value]) => [key, String(value)]));
    return childProcess.spawnSync(process.execPath, [script], {
      cwd,
      encoding: 'utf8',
      timeout: 5000,
      env: {
        ...process.env,
        INPUT_OPERATION: 'gate',
        CI_EVENT: 'pull_request',
        CI_BASE_SHA: base,
        CI_HEAD_SHA: head,
        CI_MERGE_SHA: merged,
        CI_NEEDS: JSON.stringify({
          changes: {
            result: 'success',
            outputs: { ...outputs, base_sha: base, head_sha: head, merge_sha: merged },
          },
          ...skippedJobs,
        }),
      },
    });
  }
  write(cwd, 'docs/guide.md', 'First documentation change\n');
  const docsHead = commit(cwd);
  assert.match(run(docsHead, docsHead).stderr, /merge of the event base and head/);
  assert.equal(run(docsHead, merge(cwd, base, docsHead)).status, 0);
  git(cwd, ['checkout', 'main']);
  write(cwd, 'android/app/build.gradle.kts', '// Changes Android build configuration\n');
  commit(cwd);
  write(cwd, 'docs/guide.md', 'Only docs in the last PR commit\n');
  const mixedHead = commit(cwd);
  const forged = run(mixedHead, merge(cwd, base, mixedHead));
  assert.equal(forged.status, 1);
  assert.match(forged.stderr, /docs_only differs from the recomputed change scope/);
});
