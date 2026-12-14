'use strict';

const { execFileSync } = require('node:child_process');
const { closeSync, openSync } = require('node:fs');
const { join } = require('node:path');

function run(script, destination) {
  const output = destination ? openSync(destination, 'a') : 1;
  try {
    execFileSync(process.execPath, [join(__dirname, script)], { stdio: ['ignore', output, 'inherit'] });
  } finally {
    if (output !== 1) {
      closeSync(output);
    }
  }
}

switch (process.env.INPUT_OPERATION) {
  case 'scope':
    run('detect-change-scope.cjs', process.env.GITHUB_OUTPUT);
    break;
  case 'gate':
    run('require-ci-success.cjs');
    break;
  case 'timing':
    run('report-runner-timing.cjs', process.env.GITHUB_STEP_SUMMARY);
    break;
  default:
    throw new Error('Unknown CI operation.');
}
