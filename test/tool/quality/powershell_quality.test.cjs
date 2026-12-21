'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const test = require('node:test');
const { nativeFixture } = require('./desktop_quality_fixture.cjs');

const checker = path.resolve(__dirname, '../../../tool/quality/check-powershell-quality.ps1');
const nested = (depth) => `${'if ($true) { '.repeat(depth)} return; ${'} '.repeat(depth)}\n`;

function powershellFixture(context) {
  return nativeFixture(context, 'pwsh', ['-NoLogo', '-NoProfile', '-NonInteractive', '-File', checker]);
}

test('PowerShell gate accepts the inclusive limits and never executes input', (context) => {
  const fixture = powershellFixture(context);
  fixture.write('size.psd1', '# comment\n'.repeat(500));
  fixture.write(
    'functions.psm1',
    [
      `function Measure-Lines {\n${'\n'.repeat(98)}}\n`,
      'function Measure-Parameters($a, $b, $c, $d, $e, $f) {}\n',
      `function Measure-Branches { ${nested(1).repeat(19)} }\n`,
      `function Measure-Cognitive { ${[4, 4, 2, 1, 1].map(nested).join('')} }\n`,
      'throw "Input must never run"\n',
    ].join(''),
  );
  const result = fixture.run();
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /passed for 2 files/);
});

test('PowerShell gate rejects over-limit metrics, including script parameters and anonymous blocks', (context) => {
  const fixture = powershellFixture(context);
  fixture.write('size.psd1', '# comment\r\n'.repeat(501));
  fixture.write(
    'functions.ps1',
    [
      'param($a, $b, $c, $d, $e, $f, $g)\n',
      'class Sample { [void] Invoke([int]$a,[int]$b,[int]$c,[int]$d,[int]$e,[int]$f,[int]$g) {} }\n',
      `function Measure-Lines {\n${'\n'.repeat(99)}}\n`,
      'function Measure-Block { $inner = { param($a, $b, $c, $d, $e, $f, $g) } }\n',
      `function Measure-Branches { ${nested(1).repeat(20)} }\n`,
      `function Measure-Cognitive { ${[4, 4, 2, 1, 1, 1].map(nested).join('')} }\n`,
      `function Measure-Nesting { ${nested(5)} }\n`,
    ].join(''),
  );
  fixture.write('malformed.psm1', 'function Invalid {');
  const result = fixture.run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /size\.psd1 has 501 lines/);
  assert.match(result.stderr, /has lines 101/);
  assert.equal(result.stderr.match(/has parameters 7/g)?.length, 3, result.stderr);
  assert.match(result.stderr, /has cyclomatic 21/);
  assert.match(result.stderr, /has cognitive 26/);
  assert.match(result.stderr, /has nesting 5/);
  assert.match(result.stderr, /malformed\.psm1:.*cannot parse PowerShell/);
});
