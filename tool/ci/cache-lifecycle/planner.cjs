"use strict";

const MAX_TEXT_LENGTH = 1_024;
const MAX_PRODUCER_INPUTS = 100;

/** @typedef {import('./types').Cache} Cache */
/** @typedef {import('./types').Policy} Policy */
/** @typedef {import('./types').Replacement} Replacement */
/** @typedef {import('./types').Run} Run */
/** @typedef {import('./types').Candidate} Candidate */

/** @param {unknown} value @returns {Record<string, unknown>} */
function object(value) {
  if (!isRecord(value)) {
    throw new Error("Expected an object");
  }
  return value;
}

/** @param {unknown} value @returns {value is Record<string, unknown>} */
function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

/** @param {unknown} value @returns {string} */
function text(value) {
  if (typeof value !== "string" || !value || value.length > MAX_TEXT_LENGTH || /[\r\n\0]/.test(value)) {
    throw new Error("Expected a bounded nonempty string");
  }
  return value;
}

/** @param {unknown} value @returns {number} */
function identifier(value) {
  if (!Number.isSafeInteger(value) || Number(value) <= 0) {
    throw new Error("Invalid GitHub identifier");
  }
  return Number(value);
}

/** @param {unknown} value */
function producerInputs(value) {
  if (!Array.isArray(value) || !value.length || value.length > MAX_PRODUCER_INPUTS) {
    throw new Error("Missing bounded producer inputs");
  }
  for (const input of value) {
    if (
      !/^[\w.-][\w./-]*$/.test(text(input)) ||
      text(input)
        .split("/")
        .some((part) => part === ".." || part === ".")
    ) {
      throw new Error("Invalid producer input path");
    }
  }
}

/** @param {unknown} value @returns {Policy} */
function policy(value) {
  validatePolicy(value);
  return value;
}

/** @param {unknown} value @returns {asserts value is Policy} */
function validatePolicy(value) {
  const settings = object(value);
  if (settings.schemaVersion !== 1 || !/^[\w.-]+\/[\w.-]+$/.test(text(settings.repository))) {
    throw new Error("Invalid lifecycle policy");
  }
  if (!/^[\w./-]+$/.test(text(settings.defaultBranch))) {
    throw new Error("Invalid default branch");
  }
  producerInputs(settings.producerInputs);
  for (const field of ["producerWorkflows", "codeqlWorkflows"]) {
    if (!Array.isArray(settings[field])) {
      throw new Error("Missing workflow allowlist");
    }
    for (const raw of settings[field]) {
      const workflow = object(raw);
      text(workflow.name);
      if (field === "producerWorkflows") {
        text(workflow.job);
      }
      if (
        !/^(?:\.github\/workflows\/[\w.-]+\.ya?ml|dynamic\/github-code-scanning\/codeql)$/.test(
          text(workflow.path),
        )
      ) {
        throw new Error("Invalid trusted workflow path");
      }
    }
  }
  const families = object(settings.families);
  for (const [name, prefix] of Object.entries(families)) {
    if (!/^[\w-]+$/.test(name) || !/^[\w.-]{4,}-$/.test(text(prefix))) {
      throw new Error("Unbounded cache family");
    }
  }
  if (!Array.isArray(settings.retiredPrefixes)) {
    throw new Error("Missing retired-prefix policy");
  }
  for (const raw of settings.retiredPrefixes) {
    const retired = object(raw);
    if (!/^[\w.-]{8,}-$/.test(text(retired.prefix)) || !families[text(retired.replacement)]) {
      throw new Error("Invalid retired namespace mapping");
    }
  }
}

/** @param {unknown} value @returns {Cache} */
function cache(value) {
  validateCache(value);
  return value;
}

/** @param {unknown} value @returns {asserts value is Cache} */
function validateCache(value) {
  const entry = object(value);
  identifier(entry.id);
  for (const field of ["key", "ref", "version"]) {
    text(entry[field]);
  }
  for (const field of ["created_at", "last_accessed_at"]) {
    if (!Number.isFinite(Date.parse(text(entry[field])))) {
      throw new Error("Invalid cache timestamp");
    }
  }
  if (!Number.isSafeInteger(entry.size_in_bytes) || Number(entry.size_in_bytes) < 0) {
    throw new Error("Invalid cache size");
  }
}

/** @param {unknown} value @returns {Run} */
function run(value) {
  validateRun(value);
  return value;
}

/** @param {unknown} value @returns {asserts value is Run} */
function validateRun(value) {
  const record = object(value);
  identifier(record.id);
  identifier(record.run_attempt);
  for (const field of ["name", "path", "head_branch", "event", "status"]) {
    text(record[field]);
  }
  if (!/^[a-f0-9]{40}$/.test(text(record.head_sha))) {
    throw new Error("Invalid workflow revision");
  }
  if (record.pull_requests !== undefined && record.pull_requests !== null) {
    if (!Array.isArray(record.pull_requests)) {
      throw new Error("Invalid pull requests");
    }
    for (const pull of record.pull_requests) {
      identifier(object(pull).number);
    }
  }
  if (record.conclusion !== null) {
    text(record.conclusion);
  }
}

/** @param {Cache[]} caches @param {Replacement[]} receipts @param {Policy} rules @returns {Candidate[]} */
function replacements(caches, receipts, rules) {
  /** @type {Candidate[]} */
  const result = [];
  const seen = new Set();
  const protectedKeys = new Set(receipts.map((record) => record.key));
  for (const receipt of receipts) {
    const base = rules.families[text(receipt.family)];
    const prefix = text(receipt.prefix);
    if (!base || !prefix.startsWith(base) || prefix.length <= base.length + 3 || !prefix.endsWith("-")) {
      throw new Error("Replacement does not identify a concrete compatible family");
    }
    if (seen.has(receipt.family) || !text(receipt.key).startsWith(prefix)) {
      throw new Error("Invalid replacement identity");
    }
    seen.add(receipt.family);
    const matches = caches.filter(
      (entry) => entry.ref === `refs/heads/${rules.defaultBranch}` && entry.key === receipt.key,
    );
    if (matches.length !== 1 || matches[0].size_in_bytes === 0) {
      continue;
    }
    const [replacement] = matches;
    for (const entry of caches) {
      if (
        protectedKeys.has(entry.key) ||
        entry.ref !== replacement.ref ||
        Date.parse(entry.created_at) >= Date.parse(replacement.created_at)
      ) {
        continue;
      }
      const obsolete = entry.version === replacement.version && entry.key.startsWith(prefix);
      const retired = rules.retiredPrefixes.some(
        (record) => record.replacement === receipt.family && entry.key.startsWith(record.prefix),
      );
      if (obsolete || retired) {
        result.push({
          cache: entry,
          replacement,
          reason: retired ? "retired namespace" : "superseded generation",
        });
      }
    }
  }
  return result;
}

/** @param {Cache} entry */
function codeqlIdentity(entry) {
  const match =
    /^(?<family>codeql-overlay-base-database-\d+-.+)-(?<sha>[a-f0-9]{40})-(?<runId>\d+)-(?<attempt>\d+)$/.exec(
      entry.key,
    );
  return match
    ? {
        family: match.groups.family,
        sha: match.groups.sha,
        runId: Number(match.groups.runId),
        attempt: Number(match.groups.attempt),
      }
    : null;
}

/** @param {Run} record @param {{name:string,path:string}[]} workflows */
function trustedRun(record, workflows) {
  return (
    record.status === "completed" &&
    record.conclusion === "success" &&
    workflows.some((workflow) => workflow.name === record.name && workflow.path === record.path.split("@")[0])
  );
}

/** @param {Cache[]} caches @param {Run[]} runs @param {Policy} rules @param {string} head @returns {Candidate[]} */
function codeql(caches, runs, rules, head) {
  /** @type {Candidate[]} */
  const result = [];
  /** @type {Map<string, Cache>} */
  const latest = new Map();
  for (const replacement of caches) {
    const current = codeqlIdentity(replacement);
    if (
      !current ||
      current.sha !== head ||
      replacement.ref !== `refs/heads/${rules.defaultBranch}` ||
      !replacement.size_in_bytes
    ) {
      continue;
    }
    const proof = runs.find(
      (record) =>
        record.id === current.runId &&
        record.run_attempt === current.attempt &&
        record.head_sha === head &&
        record.head_branch === rules.defaultBranch,
    );
    if (!proof || !trustedRun(proof, rules.codeqlWorkflows)) {
      continue;
    }
    const identity = JSON.stringify([current.family, replacement.version]);
    const previous = latest.get(identity);
    if (!previous || Date.parse(previous.created_at) < Date.parse(replacement.created_at)) {
      latest.set(identity, replacement);
    }
  }
  for (const replacement of latest.values()) {
    const family = codeqlIdentity(replacement)?.family;
    for (const entry of caches) {
      const previous = codeqlIdentity(entry);
      if (
        previous?.family === family &&
        entry.ref === replacement.ref &&
        entry.version === replacement.version &&
        Date.parse(entry.created_at) < Date.parse(replacement.created_at) &&
        entry.id !== replacement.id
      ) {
        result.push({ cache: entry, replacement, reason: "superseded CodeQL snapshot" });
      }
    }
  }
  return result;
}

module.exports = {
  object,
  text,
  identifier,
  policy,
  cache,
  run,
  replacements,
  codeqlIdentity,
  codeql,
};
