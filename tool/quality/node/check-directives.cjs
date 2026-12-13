'use strict';

const fs = require('node:fs');

// Oxlint still honors native suppression comments even with ESLint directives disabled.
const directive = /\b(?:oxlint[-]disable|(?:oxfmt|prettier)[-]ignore)\b/u;
for (const file of fs.globSync(['tool/**/*.{js,mjs,cjs,ts}', 'test/tool/**/*.{js,mjs,cjs,ts}'], {
  exclude: ['**/node_modules/**', '**/build/**', '**/.gradle/**', '**/.kotlin/**'],
})) {
  if (directive.test(fs.readFileSync(file, 'utf8'))) {
    console.error(file + ': inline suppression is forbidden');
    process.exitCode = 1;
  }
}
