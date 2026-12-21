'use strict';

const childProcess = require('node:child_process');
const fs = require('node:fs');
const nodePath = require('node:path');

/** @param {string | undefined} value */
function isCommitSha(value) {
  return typeof value === 'string' && /^(?:[a-f0-9]{40}|[a-f0-9]{64})$/i.test(value) && !/^0+$/.test(value);
}

const CHECKS = ['workflow', 'dart', 'jvm', 'native', 'build', 'editions', 'dependency_audit'];
const GITLEAKS_UPDATER_TEST = 'test/tool/ci/gitleaks-release.test.cjs';
const WORKFLOW_ONLY = new Set([
  '.github/workflows/cache-lifecycle.yml',
  '.github/workflows/commit-style-check.yml',
  '.github/workflows/pr-closed.yml',
  'tool/ci/cache-lifecycle/action.yml',
  'tool/ci/cache-lifecycle/core.cjs',
  'tool/ci/cache-lifecycle/github.cjs',
  'tool/ci/cache-lifecycle/planner.cjs',
  'tool/ci/cache-lifecycle/policy.json',
  'tool/ci/cache-lifecycle/recovery.cjs',
  'tool/ci/cache-lifecycle/run.cjs',
  'tool/ci/cache-lifecycle/types.d.ts',
  'test/tool/ci/cache-lifecycle/action-identity.test.cjs',
  'test/tool/ci/cache-lifecycle/config.test.cjs',
  'test/tool/ci/cache-lifecycle/io.cjs',
  'test/tool/ci/cache-lifecycle/lifecycle.test.cjs',
  'test/tool/ci/cache-lifecycle/recovery.cjs',
  'test/tool/ci/cache-lifecycle/register.cjs',
  'tool/ci/check-native-file-length.cjs',
  'tool/ci/check-osv-npm-scope.cjs',
  'tool/ci/report-runner-timing.cjs',
  'test/tool/ci/check-native-file-length.test.cjs',
  'test/tool/ci/check-osv-npm-scope.test.cjs',
  'test/tool/ci/report-runner-timing.test.cjs',
  'test/tool/ci/parallel-checks.test.cjs',
  'test/tool/ci/setup-android-ndk.test.cjs',
  'test/tool/ci/release-package.test.cjs',
  'test/tool/ci/apk-signing.integration.cjs',
  'test/tool/ci/dependabot-actions.test.cjs',
  'test/tool/ci/dependabot.test.cjs',
  GITLEAKS_UPDATER_TEST,
]);

function parseJvmClasses(source) {
  const names = source.split(/\r?\n/).filter((name) => name.length > 0);
  if (
    !names.length ||
    new Set(names).size !== names.length ||
    names.some((name) => !/^com\.transcriber\.app\.[A-Z][A-Za-z0-9]*$/.test(name))
  ) {
    throw new Error('The JVM source manifest must contain distinct qualified class names.');
  }
  return names;
}

const JVM_CLASSES = parseJvmClasses(fs.readFileSync(nodePath.join(__dirname, 'jvm/sources.txt'), 'utf8'));

function fullScope() {
  return {
    docs_only: false,
    gitleaks_updater_only: false,
    ...Object.fromEntries(CHECKS.map((name) => [name, true])),
  };
}

function isBundledPolicy(path) {
  return path === 'docs/privacy-policy.md' || path === 'docs/privacy-policy-en.md';
}

function isDocsPath(path) {
  return path.startsWith('docs/') && path.length > 5 && !isBundledPolicy(path);
}

/** A deliberately closed allowlist: new, unrecognized paths run every check. */
function checksForPath(path) {
  if (isDocsPath(path)) {
    return [];
  }
  if (path.endsWith('/flutter_test_config.dart')) {
    return CHECKS;
  }
  // Selection, execution and quality gates control the complete CI contract.
  if (/^(?:tool|test\/tool)\/(?:ci|quality)\/[^/]+\.dart$/.test(path)) {
    return CHECKS;
  }
  if (
    [
      'pubspec.yaml',
      'pubspec.lock',
      'android/app/gradle.lockfile',
      '.fvmrc',
      'analysis_options.yaml',
      '.github/workflows/ci.yml',
      '.github/workflows/gitleaks.yml',
      '.github/workflows/update-gitleaks.yml',
      '.github/workflows/dependency-audit.yml',
      'tool/ci/detect-change-scope.cjs',
      'test/tool/ci/detect-change-scope.test.cjs',
      'tool/ci/require-ci-success.cjs',
      'test/tool/ci/require-ci-success.test.cjs',
      'tool/package/verify_apk_edition.sh',
      'tool/ci/run_gitleaks_integration.sh',
      'test/tool/ci/gitleaks.integration.cjs',
      '.github/actions/setup-flutter/action.yml',
    ].includes(path)
  ) {
    return CHECKS;
  }
  if (WORKFLOW_ONLY.has(path)) {
    return ['workflow'];
  }
  // Other workflows can change project gates or the artifact pipeline.
  if (
    /^\.github\/workflows\/[^/]+\.ya?ml$/.test(path) ||
    ['.github/dependabot.yml', '.github/release.yml'].includes(path)
  ) {
    return CHECKS;
  }
  if (
    [
      'test/tool/ci/jvm-test-failure.integration.cjs',
      'test/tool/ci/gradle-cache.integration.cjs',
      'test/tool/ci/jvm_fixture.cjs',
      'test/tool/ci/kotlin-quality.integration.cjs',
    ].includes(path)
  ) {
    return ['workflow', 'jvm'];
  }
  if (path === 'test/tool/ci/android-picker-device.integration.cjs') {
    return ['workflow', 'native'];
  }
  if (affectsEditionChecks(path)) {
    return ['dart', 'native', 'build', 'editions'];
  }
  const native = nativeChecksForPath(path);
  if (native) {
    return native;
  }
  if (path === 'tool/quality/check_kotlin_quality.sh') {
    return ['workflow', 'native'];
  }
  if (/^tool\/package\/.*\.sh$/.test(path)) {
    return ['workflow', 'dart', 'build'];
  }
  return appChecksForPath(path);
}

function affectsEditionChecks(path) {
  if (
    [
      'lib/core/edition.dart',
      'lib/data/models/app_release.dart',
      'lib/state/update_controller.dart',
      'test/state/update_controller_test.dart',
      'android/gradlew',
      'android/gradlew.bat',
      'android/gradle/wrapper/gradle-wrapper.jar',
    ].includes(path) ||
    /^(?:lib|test)\/services\/updates\/[^/]+\.dart$/.test(path)
  ) {
    return true;
  }
  return (
    /^android\/(?:[^/]+\/)*(?:[^/]+\.gradle(?:\.kts)?|gradle(?:-wrapper)?\.properties|libs\.versions\.toml)$/.test(
      path,
    ) ||
    /^android\/app\/src\/(?:main|standard|debug|profile|release)\/AndroidManifest\.xml$/.test(path) ||
    /^android\/app\/src\/(?:main|test)\/kotlin\/com\/transcriber\/app\/(?:Update\w*|DictationPillService)\.kt$/.test(
      path,
    )
  );
}

function appChecksForPath(path) {
  if (path.startsWith('test/desktop/') || path.startsWith('tool/desktop/')) {
    return ['dart', 'build'];
  }
  if (isDesktopNativePath(path)) {
    return ['dart', 'build'];
  }
  // Native entrypoints, channel payloads, and picker and dictation journeys require Android.
  if (
    /^lib\/ui\/(?:keyboard|screens\/share)\/.+\.dart$/.test(path) ||
    [
      'lib/main.dart',
      'lib/app.dart',
      'lib/app_bootstrap.dart',
      'lib/share_entrypoint.dart',
      'lib/keyboard_entrypoint.dart',
      'lib/services/dictation/dictation_platform.dart',
      'lib/data/models/audio_import_selection.dart',
      'lib/services/audio/audio_import_picker.dart',
      'lib/ui/screens/home/home_screen.dart',
      'lib/ui/screens/home/audio_import.dart',
      'lib/ui/screens/home/audio_import_recovery_gate.dart',
      'lib/ui/screens/settings/widgets/pill_setup.dart',
      'lib/ui/widgets/buttons.dart',
      'lib/ui/widgets/keyboard_action_target.dart',
      'lib/ui/widgets/pill_face.dart',
      'lib/ui/widgets/recording_controls.dart',
      'lib/services/audio/audio_recorder_service.dart',
    ].includes(path)
  ) {
    return ['dart', 'native', 'build'];
  }
  if (/^lib\/.*\.dart$/.test(path)) {
    return ['dart', 'build'];
  }
  if (/^(?:test|tool)\/.*\.dart$/.test(path)) {
    return ['dart'];
  }
  if (path.startsWith('assets/') || isBundledPolicy(path)) {
    return ['dart', 'build'];
  }
  return CHECKS;
}

function isDesktopNativePath(path) {
  return (
    /^(?:(?:linux|windows)\/runner|desktop|test\/(?:linux|windows))\/[\w.-]+\.(?:cc|cpp|h)$/.test(path) ||
    /^(?:(?:linux|windows)(?:\/runner)?|test\/windows)\/CMakeLists\.txt$/.test(path) ||
    /^windows\/runner\/(?:Runner\.rc|runner\.exe\.manifest|resources\/[\w.-]+\.ico)$/.test(path) ||
    path === 'linux/com.transcriber.app.desktop' ||
    path === 'test/linux/editor_session.sh'
  );
}

function nativeChecksForPath(path) {
  for (const name of JVM_CLASSES) {
    const classPath = name.replaceAll('.', '/');
    if (path === `android/app/src/test/kotlin/${classPath}Test.kt`) {
      return ['jvm'];
    }
    if (path === `android/app/src/main/kotlin/${classPath}.kt`) {
      // The update service also has Dart consumers.
      if (name === 'com.transcriber.app.ReleaseAssets') {
        return ['dart', 'jvm', 'native'];
      }
      return ['jvm', 'native'];
    }
  }
  if (path.startsWith('android/app/src/androidTest/')) {
    return ['native'];
  }
  if (path.startsWith('android/app/src/test/') || path === 'config/detekt.yml') {
    return ['native'];
  }
  if (
    /^android\/app\/src\/main\/kotlin\/com\/transcriber\/app\/(?:EditorFieldPolicy|ImeNavigationBarAppearance|ShareFileNamePolicy)\.kt$/.test(
      path,
    )
  ) {
    return ['native'];
  }
  if (path.startsWith('android/')) {
    return ['dart', 'native'];
  }
  return null;
}

function classifyPaths(paths, updaterTestModified = false) {
  if (paths.length === 0 || paths.some((path) => !path)) {
    return fullScope();
  }
  const includesUpdaterTest = paths.includes(GITLEAKS_UPDATER_TEST);
  const updaterOnly =
    updaterTestModified &&
    includesUpdaterTest &&
    paths.every((path) => isDocsPath(path) || path === GITLEAKS_UPDATER_TEST);
  if (includesUpdaterTest && !updaterOnly) {
    return fullScope();
  }
  const required = new Set(paths.flatMap(checksForPath));
  // Advisory databases change independently of the lockfile and import graph.
  if (required.size !== 0) {
    required.add('dependency_audit');
  }
  // The complete Android test task also fulfills the pure JVM test scope.
  if (required.has('native')) {
    required.add('jvm');
  }
  return {
    docs_only: required.size === 0,
    gitleaks_updater_only: updaterOnly,
    ...Object.fromEntries(CHECKS.map((name) => [name, required.has(name)])),
  };
}

function classifyGitDiff(output, event) {
  if (!output.endsWith('\0')) {
    return fullScope();
  }
  const fields = output.slice(0, -1).split('\0');
  if (fields.length % 2 !== 0) {
    return fullScope();
  }
  const paths = [];
  let updaterTestModified = false;
  for (let index = 0; index < fields.length; index += 2) {
    const [status, path] = fields.slice(index, index + 2);
    if (!/^[ADMT]$/.test(status) || !path) {
      return fullScope();
    }
    paths.push(path);
    if (event === 'pull_request' && status === 'M' && path === GITLEAKS_UPDATER_TEST) {
      updaterTestModified = true;
    }
  }
  return classifyPaths(paths, updaterTestModified);
}

/** Unknown or incomplete scope must run full CI, never an optimistic partial plan. */
function detectChangeScope(event, baseSha, headSha, cwd = process.cwd()) {
  if (!['pull_request', 'push'].includes(event ?? '') || !isCommitSha(baseSha) || !isCommitSha(headSha)) {
    return fullScope();
  }
  const separator = event === 'pull_request' ? '...' : '..';
  try {
    // Disabling rename detection keeps both endpoints visible at directory boundaries.
    const output = childProcess.execFileSync(
      'git',
      ['diff', '--name-status', '--no-renames', '-z', `${baseSha}${separator}${headSha}`, '--'],
      { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 5000, maxBuffer: 256 * 1024 },
    );
    return classifyGitDiff(output, event);
  } catch {
    return fullScope();
  }
}

function detectDocsOnly(...arguments_) {
  return detectChangeScope(...arguments_).docs_only;
}

function createChangePlan(event, baseSha, headSha, cwd = process.cwd()) {
  const [mergeSha, parents = ''] = childProcess
    .execFileSync('git', ['show', '-s', '--no-show-signature', '--format=%H%n%P', 'HEAD'], {
      cwd,
      encoding: 'utf8',
      timeout: 5000,
      maxBuffer: 1024,
      stdio: ['ignore', 'pipe', 'pipe'],
    })
    .trim()
    .split('\n');
  const base = event === 'workflow_dispatch' ? mergeSha : baseSha;
  const head = event === 'workflow_dispatch' ? mergeSha : headSha;
  if (![base, head, mergeSha].every(isCommitSha)) {
    throw new Error('The CI plan requires valid base, head and checkout revisions.');
  }
  if (event === 'pull_request' && parents !== `${base} ${head}`) {
    throw new Error('The pull request checkout must be the merge of the event base and head in that order.');
  }
  return {
    ...detectChangeScope(event, base, head, cwd),
    base_sha: base,
    head_sha: head,
    merge_sha: mergeSha,
  };
}

module.exports = { detectChangeScope, detectDocsOnly, classifyPaths, parseJvmClasses, createChangePlan };

if (require.main === module) {
  const { CHANGE_EVENT, CHANGE_BASE_SHA, CHANGE_HEAD_SHA } = process.env;
  try {
    const plan = createChangePlan(CHANGE_EVENT, CHANGE_BASE_SHA, CHANGE_HEAD_SHA);
    for (const [name, value] of Object.entries(plan)) {
      console.log(`${name}=${value}`);
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
