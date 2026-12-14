'use strict';

const { spawn } = require('node:child_process');
const { createHash } = require('node:crypto');
const { mkdtempSync, readFileSync, rmSync, writeFileSync, appendFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

// actions/cache v6.1.0. Use the same restore-only executable as the serial consumers.
// The action runtime supplies cache service credentials only to JavaScript actions.
const revision = '55cc8345863c7cc4c66a329aec7e433d2d1c52a9';
const digest = '8522c6be9a4650a3b1571f7222293f262cc4c4708fbe061d8ed04654d476cf16';

async function download(destination) {
  const url = `https://raw.githubusercontent.com/actions/cache/${revision}/dist/restore-only/index.js`;
  const response = await fetch(url, { signal: AbortSignal.timeout(15000), redirect: 'error' });
  if (!response.ok) {
    throw new Error(`Cache action download returned ${response.status}`);
  }
  const data = Buffer.from(await response.arrayBuffer());
  if (createHash('sha256').update(data).digest('hex') !== digest) {
    throw new Error('Invalid cache action checksum');
  }
  writeFileSync(destination, data);
}

function restore(store, directory, entry) {
  const output = join(directory, store);
  writeFileSync(output, '');
  const env = {
    ...process.env,
    GITHUB_OUTPUT: output,
    SEGMENT_DOWNLOAD_TIMEOUT_MINS: '3',
    INPUT_KEY: process.env[`${store}_KEY`],
    INPUT_PATH: process.env[`${store}_PATHS`],
    'INPUT_RESTORE-KEYS': process.env[`${store}_PREFIX`],
  };
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [entry], { env, stdio: 'inherit' });
    child.on('error', () => console.warn(`Could not start ${store} restore`));
    child.once('close', (code) => {
      const match = /^cache-matched-key<<[^\n]+\n(?<key>[^\n]+)$/m.exec(readFileSync(output, 'utf8'));
      const outcome = match?.groups.key === env.INPUT_KEY ? 'exact' : 'fallback';
      resolve(`${store}: ${code === 0 && match ? outcome : 'cold-or-error'}`);
    });
  });
}

async function main() {
  const directory = mkdtempSync(join(tmpdir(), 'android-stores-'));
  const entry = join(directory, 'restore.mjs');
  try {
    await download(entry);
    const results = await Promise.all(['GRADLE', 'FLUTTER'].map((store) => restore(store, directory, entry)));
    for (const result of results) {
      console.log(result);
      appendFileSync(process.env.GITHUB_STEP_SUMMARY, `- ${result}\n`);
    }
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

main().catch((error) => console.warn(`::warning::Cache unavailable, using locked setup. ${error.message}`));
