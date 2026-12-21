'use strict';

const { appendFileSync, readFileSync } = require('node:fs');
const { join } = require('node:path');
const { setTimeout: delay } = require('node:timers/promises');
const { createGhApi } = require('./github.cjs');
const { cache, replacements } = require('./planner.cjs');
const policy = require('./policy.json');

/** @typedef {import('./types').Cache} Cache */
/** @typedef {import('./types').Replacement} Replacement */

const mainRef = `refs/heads/${policy.defaultBranch}`;
const retryDelaysMs = [0, 3_000, 10_000];

/** @param {Cache[]} rows @param {string} key @param {number} start */
function inventoryStatus(rows, key, start) {
  const matches = rows.filter((row) => row.ref === mainRef && row.key === key);
  if (!matches.length) {
    return 'missing from main inventory';
  }
  if (matches.length > 1) {
    return 'ambiguous main inventory entry';
  }
  const [entry] = matches;
  if (entry.size_in_bytes === 0) {
    return 'empty archive';
  }
  if (Date.parse(entry.created_at) < start) {
    return 'entry predates this save window';
  }
  return 'confirmed';
}

function readInventory() {
  const route = `repos/${policy.repository}/actions/caches?ref=${encodeURIComponent(mainRef)}&per_page=100`;
  return createGhApi(policy.repository).list(route, 'actions_caches');
}

/**
 * @param {Replacement[]} saved
 * @param {number} start
 * @param {() => unknown[]} loadInventory
 * @param {(ms: number) => Promise<void>} wait
 */
function confirmSavedStores(saved, start, loadInventory, wait) {
  /** @param {number} attempt */
  async function check(attempt) {
    await wait(retryDelaysMs[attempt]);
    let results;
    try {
      const rows = loadInventory().map(cache);
      results = saved.map((receipt) => ({ receipt, status: inventoryStatus(rows, receipt.key, start) }));
    } catch {
      results = saved.map((receipt) => ({ receipt, status: 'inventory request failed or was invalid' }));
    }
    if (attempt === retryDelaysMs.length - 1 || results.every(({ status }) => status === 'confirmed')) {
      return results;
    }
    return check(attempt + 1);
  }

  return check(0);
}

/** @param {string} family @param {NodeJS.ProcessEnv} env */
function saveStatus(family, env) {
  const outcome = env[family === 'flutter-sdk' ? 'FLUTTER' : family.toUpperCase()];
  switch (outcome) {
    case 'success':
      return 'success';
    case 'failure':
      return 'save failed';
    case 'skipped':
      return 'save skipped';
    case 'cancelled':
      return 'save cancelled';
    default:
      return 'no save outcome reported';
  }
}

/**
 * @param {NodeJS.ProcessEnv} env
 * @param {() => unknown[]} [loadInventory]
 * @param {(ms: number) => Promise<void>} [wait]
 */
async function publishSavedStores(env, loadInventory = readInventory, wait = delay) {
  const receipts = JSON.parse(readFileSync(join(env.RUNNER_TEMP, 'replacements.json'), 'utf8'));
  replacements([], receipts, policy);
  const saved = [];
  const summary = ['### Dependency cache confirmation', ''];
  for (const receipt of receipts) {
    if (receipt.family === 'flutter-sdk-windows') {
      continue;
    }
    const status = saveStatus(receipt.family, env);
    if (status === 'success') {
      saved.push(receipt);
    } else {
      summary.push(`- ${receipt.family}: ${status}`);
    }
  }

  const fresh = [];
  if (saved.length) {
    const start = Date.parse(env.SAVE_START);
    if (!Number.isFinite(start)) {
      console.error('::warning::Reported cache saves cannot be confirmed without a valid save start time.');
      throw new Error('Missing or invalid cache save start time');
    }
    const results = await confirmSavedStores(saved, start, loadInventory, wait);
    for (const { receipt, status } of results) {
      summary.push(`- ${receipt.family}: ${status}`);
      if (status === 'confirmed') {
        fresh.push(receipt);
      }
    }
  }

  if (fresh.length) {
    appendFileSync(env.GITHUB_OUTPUT, `json=${JSON.stringify(fresh)}\n`);
  }
  summary.push('', `Published ${fresh.length} of ${saved.length} reported saves to the step output.`);
  const message = summary.join('\n');
  console.log(message);
  if (env.GITHUB_STEP_SUMMARY) {
    appendFileSync(env.GITHUB_STEP_SUMMARY, `${message}\n`);
  }
}

if (require.main === module) {
  publishSavedStores(process.env).catch((error) => {
    console.error(`::warning::Cache confirmation could not publish an output (${error.name}).`);
    process.exitCode = 1;
  });
}

module.exports = { publishSavedStores };
