'use strict';

// Only a JavaScript action receives the runner's cache service credentials.
// Run the restore and its subprocesses with the LTS installed by setup-node.
const { execFileSync } = require('node:child_process');
const { join } = require('node:path');

execFileSync('node', [join(__dirname, 'restore.cjs')], { stdio: 'inherit' });
