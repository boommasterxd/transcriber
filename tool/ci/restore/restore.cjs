'use strict';

const { spawn } = require('node:child_process');
const { createHash } = require('node:crypto');
const { mkdtempSync, readFileSync, rmSync, writeFileSync, appendFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { dirname, join } = require('node:path');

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

function runChild(command, args, env = process.env) {
  return new Promise((resolve) => {
    const child = spawn(command, args, { env, stdio: 'inherit' });
    child.once('error', () => resolve(null));
    child.once('close', resolve);
  });
}

async function restore(store, directory, entry) {
  if (!entry) {
    return `${store}: cold-or-error`;
  }
  const output = join(directory, store);
  writeFileSync(output, '');
  const env = {
    ...process.env,
    GITHUB_OUTPUT: output,
    SEGMENT_DOWNLOAD_TIMEOUT_MINS: '3',
    INPUT_KEY: process.env[`${store}_KEY`],
    INPUT_PATH: process.env[`${store}_PATHS`],
    'INPUT_RESTORE-KEYS': process.env[`${store}_PREFIX`] ?? '',
  };
  const code = await runChild(process.execPath, [entry], env);
  const match = /^cache-matched-key<<[^\n]+\n(?<key>[^\n]+)$/m.exec(readFileSync(output, 'utf8'));
  const outcome = match?.groups.key === env.INPUT_KEY ? 'exact' : 'fallback';
  return `${store}: ${code === 0 && match ? outcome : 'cold-or-error'}`;
}

async function prepareNdk(directory, entry) {
  const result = process.env.NDK_KEY ? await restore('NDK', directory, entry) : 'NDK: preinstalled';
  const code = await runChild('bash', [join(dirname(__dirname), 'setup_android_ndk.sh')]);
  if (code !== 0) {
    throw new Error('Could not prepare the pinned Android NDK');
  }
  return result;
}

async function main() {
  if (process.versions.node.split('.')[0] !== '26') {
    throw new Error('Android restore requires Node.js 26 LTS');
  }
  const directory = mkdtempSync(join(tmpdir(), 'android-stores-'));
  try {
    const file = join(directory, 'restore.mjs');
    const entry = await download(file)
      .then(() => file)
      .catch(() => {
        console.warn('::warning::Cache action unavailable, using locked setup.');
        return null;
      });
    const results = await Promise.allSettled([
      restore('GRADLE', directory, entry),
      restore('FLUTTER', directory, entry),
      prepareNdk(directory, entry),
    ]);
    for (const result of results) {
      if (result.status === 'rejected') {
        throw result.reason;
      }
      console.log(result.value);
      appendFileSync(process.env.GITHUB_STEP_SUMMARY, `- ${result.value}\n`);
    }
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : 'Android setup failed');
  process.exitCode = 1;
});
