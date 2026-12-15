'use strict';

const { identifier, object, run, text } = require('./planner.cjs');

const MAX_PROOF_RUNS = 25;
const TRAP_JOBS = new Map([
  ['actions', 'Analyze (actions)'],
  ['javascript', 'Analyze (javascript-typescript)'],
  ['java', 'Analyze (java-kotlin)'],
]);

/** @typedef {import('./types').Api} Api */
/** @typedef {import('./types').Cache} Cache */
/** @typedef {import('./types').Candidate} Candidate */
/** @typedef {import('./types').Policy} Policy */
/** @typedef {import('./types').Run} Run */
/** @typedef {{runId: number, attempt: number} | {jobName: string}} Proof */
/** @typedef {{cache: Cache, sha: string, family: string, proof: Proof}} Snapshot */

/** @param {Cache} cache @returns {Snapshot | null} */
function parseSnapshot(cache) {
  const overlay =
    /^(?<family>codeql-overlay-base-database-\d+-.+)-(?<sha>[a-f0-9]{40})-(?<runId>\d+)-(?<attempt>\d+)$/.exec(
      cache.key,
    )?.groups;
  if (overlay) {
    return {
      cache,
      sha: overlay.sha,
      family: overlay.family,
      proof: { runId: Number(overlay.runId), attempt: Number(overlay.attempt) },
    };
  }
  const trap = /^(?<family>codeql-trap-1-\d+\.\d+\.\d+-(?<language>[a-z]+))-(?<sha>[a-f0-9]{40})$/.exec(
    cache.key,
  )?.groups;
  const jobName = trap && TRAP_JOBS.get(trap.language);
  return trap && jobName ? { cache, sha: trap.sha, family: trap.family, proof: { jobName } } : null;
}

/** @param {Run} record @param {Policy} rules @param {string} head */
function trustedRun(record, rules, head) {
  return (
    record.status === 'completed' &&
    record.conclusion === 'success' &&
    record.head_sha === head &&
    record.head_branch === rules.defaultBranch &&
    rules.codeqlWorkflows.some(({ name, path }) => name === record.name && path === record.path.split('@')[0])
  );
}

/** @param {Snapshot[]} current @param {Api} api @param {string} base */
function overlayRuns(current, api, base) {
  const ids = new Set(current.flatMap(({ proof }) => ('runId' in proof ? [proof.runId] : [])));
  if (ids.size > MAX_PROOF_RUNS) {
    throw new Error('Too many CodeQL overlay proofs');
  }
  return [...ids].map((id) => run(api.read(`${base}/actions/runs/${identifier(id)}`)));
}

/** @param {Record<string, unknown>} record */
function succeeded(record) {
  return record.status === 'completed' && record.conclusion === 'success';
}

/** @param {Record<string, unknown>} job */
function analysisWindow(job) {
  if (!succeeded(job) || !Array.isArray(job.steps)) {
    return [];
  }
  const [step, duplicate] = job.steps.map(object).filter(({ name }) => name === 'Analyze');
  if (!step || duplicate || !succeeded(step)) {
    return [];
  }
  const start = Date.parse(text(step.started_at));
  const end = Date.parse(text(step.completed_at));
  if (!Number.isFinite(start) || !Number.isFinite(end) || end < start) {
    throw new Error('Invalid CodeQL analysis timestamps');
  }
  // The cache API can report fractions while the step API reports whole seconds.
  return [{ jobName: text(job.name), start, end: end + 1000 }];
}

/** @param {Snapshot[]} current @param {Api} api @param {string} base @param {Policy} rules @param {string} head */
function trapWindows(current, api, base, rules, head) {
  const jobs = new Set(current.flatMap(({ proof }) => ('jobName' in proof ? [proof.jobName] : [])));
  if (!jobs.size) {
    return [];
  }
  const branch = encodeURIComponent(rules.defaultBranch);
  const runs = api
    .list(
      `${base}/actions/runs?branch=${branch}&head_sha=${head}&status=success&per_page=100`,
      'workflow_runs',
    )
    .map(run)
    .filter(
      (record) =>
        ['push', 'schedule', 'workflow_dispatch'].includes(record.event) && trustedRun(record, rules, head),
    );
  if (runs.length > MAX_PROOF_RUNS) {
    throw new Error('Too many CodeQL TRAP proofs');
  }
  return runs.flatMap(({ id, run_attempt: attempt }) => {
    const records = api
      .list(`${base}/actions/runs/${id}/attempts/${attempt}/jobs?per_page=100`, 'jobs')
      .map(object);
    return [...jobs].flatMap((jobName) => {
      const [job, duplicate] = records.filter(({ name }) => name === jobName);
      return job && !duplicate ? analysisWindow(job) : [];
    });
  });
}

/** @param {Snapshot} snapshot @param {Run[]} overlays @param {ReturnType<typeof trapWindows>} windows */
function verified({ cache, proof }, overlays, windows) {
  if ('runId' in proof) {
    return overlays.some(({ id, run_attempt: attempt }) => id === proof.runId && attempt === proof.attempt);
  }
  const created = Date.parse(cache.created_at);
  return (
    windows.filter(
      ({ jobName, start, end }) => jobName === proof.jobName && created >= start && created < end,
    ).length === 1
  );
}

/** @param {Snapshot} snapshot */
function identity({ cache, family }) {
  return JSON.stringify([family, cache.version]);
}

/** @param {Cache[]} caches @param {Api} api @param {string} base @param {Policy} rules @param {string} head @returns {Candidate[]} */
function codeqlCandidates(caches, api, base, rules, head) {
  const snapshots = caches
    .filter(({ ref }) => ref === `refs/heads/${rules.defaultBranch}`)
    .map(parseSnapshot)
    .filter((snapshot) => snapshot !== null);
  const current = snapshots.filter(({ cache, sha }) => sha === head && cache.size_in_bytes > 0);
  const overlays = overlayRuns(current, api, base).filter((record) => trustedRun(record, rules, head));
  const windows = trapWindows(current, api, base, rules, head);
  /** @type {Map<string, Cache>} */
  const latest = new Map();
  for (const snapshot of current.filter((entry) => verified(entry, overlays, windows))) {
    const key = identity(snapshot);
    const previous = latest.get(key);
    if (!previous || Date.parse(previous.created_at) < Date.parse(snapshot.cache.created_at)) {
      latest.set(key, snapshot.cache);
    }
  }
  return snapshots.flatMap((snapshot) => {
    const replacement = latest.get(identity(snapshot));
    const { cache } = snapshot;
    if (
      !replacement ||
      cache.id === replacement.id ||
      Date.parse(cache.created_at) >= Date.parse(replacement.created_at)
    ) {
      return [];
    }
    return [{ cache, replacement, reason: 'superseded CodeQL snapshot' }];
  });
}

module.exports = { codeqlCandidates };
