'use strict';

const { createChangePlan } = require('./detect-change-scope.cjs');

const FLAGS = [
  'docs_only',
  'workflow',
  'dart',
  'jvm',
  'native',
  'build',
  'editions',
  'dependency_audit',
  'gitleaks_updater_only',
];
const REVISIONS = ['base_sha', 'head_sha', 'merge_sha'];

function validateRevisionBinding(outputs, revisions) {
  for (const key of REVISIONS) {
    const value = outputs?.[key];
    if (
      typeof value !== 'string' ||
      !/^(?:[a-f0-9]{40}|[a-f0-9]{64})$/.test(value) ||
      /^0+$/.test(value) ||
      value !== revisions?.[key]
    ) {
      throw new Error(`CI plan revision ${key} must match the current workflow.`);
    }
  }
}

function jobPlan(outputs) {
  if (
    !outputs ||
    Object.keys(outputs).length !== FLAGS.length + REVISIONS.length ||
    FLAGS.some((flag) => !['true', 'false'].includes(outputs[flag]))
  ) {
    throw new Error('Change classification must produce a complete boolean plan.');
  }
  const flags = Object.fromEntries(FLAGS.map((flag) => [flag, outputs[flag] === 'true']));
  if (flags.docs_only !== !FLAGS.slice(1).some((flag) => flags[flag])) {
    throw new Error('Documentation-only classification contradicts the job plan.');
  }
  if (!flags.docs_only && !flags.dependency_audit) {
    throw new Error('Non-documentation changes require a fresh dependency audit.');
  }
  if (flags.native && !flags.jvm) {
    throw new Error('Android checks must include the JVM test scope.');
  }
  if (flags.editions && (!flags.dart || !flags.native || !flags.build)) {
    throw new Error('Edition checks require Dart, Android and bundle verification.');
  }
  if (
    flags.gitleaks_updater_only &&
    (!flags.workflow || ['dart', 'jvm', 'native', 'build', 'editions'].some((flag) => flags[flag]))
  ) {
    throw new Error('The Gitleaks updater test-only plan requires only workflow lint and dependency audit.');
  }
  return {
    'workflow-lint': flags.workflow,
    'dart-quality': flags.dart || (flags.build && !flags.native),
    'jvm-quality': flags.jvm && (!flags.native || flags.workflow),
    'kotlin-quality': flags.native,
    desktop: flags.build,
    'dependency-audit': flags.dependency_audit,
  };
}

/** Validate each prerequisite, including intentional documentation-only skips. */
function requireCiSuccess(needs, revisions, recompute) {
  if (needs?.changes?.result !== 'success') {
    throw new Error('Change classification must succeed.');
  }
  const { outputs } = needs.changes;
  validateRevisionBinding(outputs, revisions);
  const plan = jobPlan(outputs);
  if (Object.keys(needs).length !== Object.keys(plan).length + 1) {
    throw new Error('CI prerequisites must match the complete expected job set.');
  }
  const recomputed = recompute();
  validateRevisionBinding(recomputed, revisions);
  for (const flag of FLAGS) {
    if (outputs[flag] !== String(recomputed[flag])) {
      throw new Error(`CI plan flag ${flag} differs from the recomputed change scope.`);
    }
  }
  for (const job of Object.keys(plan)) {
    const expected = plan[job] ? 'success' : 'skipped';
    if (needs[job]?.result !== expected) {
      throw new Error(`Required job ${job} must be ${expected}.`);
    }
  }
  if (plan['workflow-lint']) {
    requireWorkflowChecks(needs['workflow-lint'].outputs, outputs.gitleaks_updater_only === 'true');
  }
  if (plan['jvm-quality']) {
    requireJvmTests(needs['jvm-quality'].outputs, outputs);
  }
  if (plan['kotlin-quality'] && needs['kotlin-quality'].outputs?.native_tests !== 'success') {
    throw new Error('Android unit tests must succeed.');
  }
  if (outputs.dart === 'true' && needs['dart-quality'].outputs?.dart_tests !== 'success') {
    throw new Error('The Dart test plan step must succeed.');
  }
  requireBuildAndEditionChecks(needs, outputs);
}

function requireWorkflowChecks(outputs, updaterOnly) {
  for (const [step, label] of [
    ['node_quality', 'Node quality check'],
    ['native_file_lengths', 'Native file length check'],
    ['ci_helper_tests', 'CI helper test step'],
    ['gitleaks_integration', 'The proposed Gitleaks integration test step'],
    ['workflow_lint', 'Workflow lint step'],
    ['shell_lint', 'Shell lint step'],
    ['apk_signing', 'APK signing test step'],
  ]) {
    requireStepOutcome(outputs?.[step], !updaterOnly, label);
  }
  requireStepOutcome(
    outputs?.node_updater_quality,
    updaterOnly,
    'Node quality check for the Gitleaks updater',
  );
  requireStepOutcome(
    outputs?.gitleaks_updater_tests,
    updaterOnly,
    'The dedicated Gitleaks updater test step',
  );
}

function requireJvmTests(outputs, planOutputs) {
  requireStepOutcome(outputs?.jvm_tests, planOutputs.native !== 'true', 'Pure JVM unit test step');
  requireStepOutcome(outputs?.jvm_fixtures, planOutputs.workflow === 'true', 'JVM fixture test step');
}

function requireStepOutcome(actual, required, label) {
  const expected = required ? 'success' : 'skipped';
  if (actual !== expected) {
    throw new Error(`${label} must be ${expected}.`);
  }
}

function requireBuildAndEditionChecks(needs, outputs) {
  if (outputs.build === 'true') {
    for (const platform of ['linux', 'windows']) {
      if (needs.desktop.outputs?.[platform] !== 'success') {
        throw new Error(`Desktop package verification must succeed for ${platform}.`);
      }
    }
    const bundleJob = outputs.native === 'true' ? 'kotlin-quality' : 'dart-quality';
    if (needs[bundleJob].outputs?.bundle !== 'success') {
      throw new Error('Flutter bundle verification must succeed.');
    }
  }
  if (outputs.editions === 'true') {
    if (needs['dart-quality'].outputs?.edition_updates !== 'success') {
      throw new Error('Both update-selection edition checks must succeed.');
    }
  }
}

module.exports = { requireCiSuccess, jobPlan };

if (require.main === module) {
  try {
    const revisions = {
      base_sha: process.env.CI_BASE_SHA,
      head_sha: process.env.CI_HEAD_SHA,
      merge_sha: process.env.CI_MERGE_SHA,
    };
    requireCiSuccess(JSON.parse(process.env.CI_NEEDS ?? 'null'), revisions, () =>
      createChangePlan(process.env.CI_EVENT, revisions.base_sha, revisions.head_sha),
    );
    console.log('Every applicable CI job succeeded.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
