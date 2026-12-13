import { cruise } from 'dependency-cruiser';
import { globSync } from 'node:fs';

const sources = globSync(['tool/**/*.{js,mjs,cjs,ts}', 'test/tool/**/*.{js,mjs,cjs,ts}'], {
  exclude: ['**/node_modules/**', '**/build/**', '**/.gradle/**', '**/.kotlin/**'],
}).toSorted();

if (sources.length === 0) {
  throw new Error('No maintained Node modules found.');
}

const { output } = await cruise(sources, {
  validate: true,
  outputType: 'json',
  tsPreCompilationDeps: true,
  doNotFollow: { path: '(^|/)node_modules/' },
  ruleSet: {
    forbidden: [
      {
        name: 'tool-must-not-import-tests',
        severity: 'error',
        from: { path: '^tool/' },
        to: { path: '^test/' },
      },
      {
        name: 'no-circular-imports',
        severity: 'error',
        from: { path: '^(tool|test/tool)/' },
        to: { circular: true },
      },
      {
        name: 'no-unresolved-imports',
        severity: 'error',
        from: { path: '^(tool|test/tool)/' },
        to: { couldNotResolve: true },
      },
    ],
  },
});

const { modules, summary } = JSON.parse(output);
const inventoried = new Set(modules.map(({ source }) => source));
const missing = sources.filter((source) => !inventoried.has(source));
if (missing.length > 0) {
  console.error('Modules missing from the dependency graph:\n' + missing.join('\n'));
  process.exitCode = 1;
}
for (const { from, to, rule } of summary.violations) {
  console.error(`${rule.name}: ${from} -> ${to}`);
}
if (summary.error > 0) {
  process.exitCode = 1;
}
if (!process.exitCode) {
  console.log(`Node architecture passed for ${sources.length} modules.`);
}
