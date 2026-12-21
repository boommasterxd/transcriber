"use strict";

const { posix } = require("node:path");
const { object, replacements, run: parseRun, text } = require("./planner.cjs");
const MAX_RECEIPTS = 20;
const MAX_PRODUCER_RUNS = 20;
const MAX_COMPARE_COMMITS = 100;
const COMPARE_FILE_CAP = 300;

/** @typedef {import('./types').Policy} Policy */
/** @typedef {import('./types').Replacement} Replacement */
/** @typedef {import('./types').Options & {api: import('./types').Api & {readReceipts(runId:number, attempt:number):unknown}}} RecoveryOptions */

/** @param {unknown} value @param {Policy} rules @returns {Replacement[]} */
function receipts(value, rules) {
  if (!Array.isArray(value) || value.length > MAX_RECEIPTS) {
    throw new Error("Invalid or oversized replacement receipts");
  }
  const result = value.map((raw) => {
    const item = object(raw);
    return { family: text(item.family), key: text(item.key), prefix: text(item.prefix) };
  });
  // Reuse the normal family, compatibility and duplicate validation before recovery.
  replacements([], result, rules);
  return result;
}

/** @param {RecoveryOptions['api']} api @param {string} route */
function readProducerRuns(api, route) {
  const rows = object(api.read(route)).workflow_runs;
  if (!Array.isArray(rows) || rows.length > MAX_PRODUCER_RUNS) {
    throw new Error("Invalid producer recovery page");
  }
  return rows.map(parseRun);
}

/** @param {RecoveryOptions['api']} api @param {Policy} rules @param {string} base @param {string} [head] */
function latestProducer(api, rules, base, head) {
  const branch = encodeURIComponent(rules.defaultBranch);
  const revision = head ? `head_sha=${encodeURIComponent(head)}&` : "";
  const query = `${revision}branch=${branch}&status=success&per_page=${MAX_PRODUCER_RUNS}`;
  const candidates = rules.producerWorkflows.flatMap((workflow) => {
    const file = encodeURIComponent(posix.basename(workflow.path));
    const runs = readProducerRuns(api, `${base}/actions/workflows/${file}/runs?${query}`);
    return runs
      .filter(
        (run) =>
          run.name === workflow.name &&
          run.path.split("@")[0] === workflow.path &&
          run.status === "completed" &&
          run.conclusion === "success" &&
          (!head || run.head_sha === head) &&
          run.head_branch === rules.defaultBranch &&
          ["push", "workflow_dispatch"].includes(run.event),
      )
      .map((run) => ({ run, workflow }));
  });
  return candidates.toSorted((first, second) => second.run.id - first.run.id)[0];
}

/** @param {RecoveryOptions} options @param {Policy} rules @param {string} base @param {string} source @param {string} head */
function unchangedInputs(options, rules, base, source, head) {
  if (source === head) {
    return true;
  }
  const comparison = object(
    options.api.read(`${base}/compare/${source}...${head}?per_page=${MAX_COMPARE_COMMITS}`),
  );
  const total = comparison.total_commits;
  if (
    !Number.isSafeInteger(total) ||
    Number(total) < 1 ||
    Number(total) > MAX_COMPARE_COMMITS ||
    comparison.ahead_by !== total ||
    comparison.status !== "ahead" ||
    !Array.isArray(comparison.commits) ||
    comparison.commits.length !== total ||
    !Array.isArray(comparison.files) ||
    comparison.files.length >= COMPARE_FILE_CAP
  ) {
    return false;
  }
  if (
    object(comparison.base_commit).sha !== source ||
    object(comparison.merge_base_commit).sha !== source ||
    object(comparison.commits.at(-1)).sha !== head
  ) {
    return false;
  }
  return comparison.files.every((raw) => {
    const file = object(raw);
    const paths = [text(file.filename)];
    if (file.previous_filename !== undefined) {
      paths.push(text(file.previous_filename));
    }
    return paths.every(
      (filename) =>
        !rules.producerInputs.some((input) =>
          input.endsWith("/") ? filename.startsWith(input) : filename === input,
        ),
    );
  });
}

/** @param {RecoveryOptions} options @param {Policy} rules @param {string} base @param {string} head @returns {Replacement[]} */
function recoverReceipts(options, rules, base, head) {
  const latest = latestProducer(options.api, rules, base, head) || latestProducer(options.api, rules, base);
  if (!latest) {
    return [];
  }
  const { run, workflow } = latest;
  if (!unchangedInputs(options, rules, base, run.head_sha, head)) {
    return [];
  }
  const jobs = options.api
    .list(`${base}/actions/runs/${run.id}/attempts/${run.run_attempt}/jobs?per_page=100`, "jobs")
    .map(object);
  const [job, duplicate] = jobs.filter((item) => item.name === workflow.job);
  if (!job || duplicate || job.status !== "completed" || job.conclusion !== "success") {
    throw new Error("Recovered producer attempt has no successful warmup job");
  }
  return receipts(options.api.readReceipts(run.id, run.run_attempt), rules);
}

module.exports = { recoverReceipts };
