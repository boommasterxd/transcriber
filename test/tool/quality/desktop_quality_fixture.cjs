'use strict';

const { execFileSync, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

function nativeFixture(context, command, args) {
  const cwd = fs.mkdtempSync(path.join(os.tmpdir(), 'transcriber-native-quality-'));
  context.after(() => fs.rmSync(cwd, { force: true, recursive: true }));
  execFileSync('git', ['init', '--quiet', cwd]);
  return {
    write(name, source) {
      const file = path.join(cwd, name);
      fs.mkdirSync(path.dirname(file), { recursive: true });
      fs.writeFileSync(file, source);
    },
    run() {
      const result = spawnSync(command, args, { cwd, encoding: 'utf8', timeout: 5000 });
      if (result.error) {
        throw result.error;
      }
      return result;
    },
  };
}

module.exports = { nativeFixture };
