'use strict';

const JOB_NAMES = new Set([
  'Change scope',
  'Workflow lint',
  'Dart quality, tests and bundle',
  'JVM quality and tests',
  'Android quality and unit tests',
  'Android edition APKs',
  'Dependency audit / OSV Scanner',
]);

function duration(from, to) {
  if (typeof from !== 'string' || typeof to !== 'string') {
    return 'unavailable';
  }
  const milliseconds = Date.parse(to) - Date.parse(from);
  return Number.isFinite(milliseconds) && milliseconds >= 0 ? `${milliseconds / 1000} s` : 'unavailable';
}

function timingRows(jobs) {
  return jobs
    .filter((job) => JOB_NAMES.has(job?.name) && job.status === 'completed' && job.conclusion !== 'skipped')
    .map((job) => {
      const queue = duration(job.created_at, job.started_at);
      const execution = duration(job.started_at, job.completed_at);
      return `| ${job.name} | ${queue} | ${execution} |`;
    });
}

async function report() {
  const {
    GH_TOKEN: token,
    GITHUB_REPOSITORY: repo,
    GITHUB_RUN_ID: run,
    GITHUB_RUN_ATTEMPT: attempt,
  } = process.env;
  if (
    !token ||
    !repo ||
    !/^[\w.-]+\/[\w.-]+$/.test(repo) ||
    !/^\d+$/.test(run ?? '') ||
    !/^\d+$/.test(attempt ?? '')
  ) {
    throw new Error('Missing GitHub Actions run metadata.');
  }
  const response = await fetch(
    `https://api.github.com/repos/${repo}/actions/runs/${run}/attempts/${attempt}/jobs?per_page=30`,
    {
      headers: { authorization: `Bearer ${token}`, accept: 'application/vnd.github+json' },
      redirect: 'error',
      signal: AbortSignal.timeout(5000),
    },
  );
  if (!response.ok) {
    throw new Error('Cannot read GitHub Actions jobs.');
  }
  const data = await response.json();
  if (!Array.isArray(data?.jobs) || data.total_count !== data.jobs.length) {
    throw new Error('Incomplete GitHub Actions job inventory.');
  }
  const rows = timingRows(data.jobs);
  if (rows.length === 0) {
    throw new Error('No completed prerequisite jobs.');
  }
  console.log('| Prerequisite job | Queue estimate | Runner execution |');
  console.log('| --- | ---: | ---: |');
  console.log(rows.join('\n'));
}

module.exports = { timingRows };

if (require.main === module) {
  void report().catch(() => {
    console.log('Prerequisite job timing is unavailable for this run attempt.');
  });
}
