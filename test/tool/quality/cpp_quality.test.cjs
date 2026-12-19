'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const test = require('node:test');
const { nativeFixture } = require('./desktop_quality_fixture.cjs');

const checker = path.resolve(__dirname, '../../../tool/quality/node/check-cpp-quality.mjs');
const nested = (depth) => `${'if (true) { '.repeat(depth)} return; ${'} '.repeat(depth)}\n`;

function cppFixture(context) {
  return nativeFixture(context, process.execPath, [checker]);
}

test('C++ gate accepts every inclusive limit and measures nested callables independently', (context) => {
  const fixture = cppFixture(context);
  fixture.write('size.hpp', '// comment\n'.repeat(500));
  fixture.write(
    'windows/runner/editor.cpp',
    'void CALLBACK Editor::Changed(HWINEVENTHOOK, DWORD, HWND, LONG, LONG, DWORD, DWORD) {}\n',
  );
  fixture.write(
    'functions.cc',
    [
      `void length() {\n${'\n'.repeat(98)}}\n`,
      'void params(int a, int b, int c, int d, int e, void (*f)(int, int)) {}\n',
      `void cyclomatic() { ${nested(1).repeat(19)} }\n`,
      `void cognitive() { ${[4, 4, 2, 1, 1].map(nested).join('')} }\n`,
      'void outer() { auto inner = [](int a, int b, int c, int d, int e, int f) { }; }\n',
      'const char* text = R"native(if (true) { class Broken } END MARKER)native";\n',
      'void g() { g_autoptr(Foo) pointer = nullptr; g_assert_cmpint(a, ==, b); }\n',
      'void braces(Foo value = {});\n',
    ].join(''),
  );
  const result = fixture.run();
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /passed for 3 files/);
});

test('C++ gate rejects over-limit metrics, parse errors and fixed-ABI lookalikes', (context) => {
  const fixture = cppFixture(context);
  fixture.write('size.hxx', '// comment\r\n'.repeat(501));
  fixture.write(
    'windows/runner/editor.cpp',
    'void Editor::Changed(HWINEVENTHOOK, DWORD, HWND, LONG, LONG, DWORD, DWORD) {}\n',
  );
  fixture.write(
    'violations.cxx',
    [
      `void length() {\n${'\n'.repeat(99)}}\n`,
      `void macLineEndings() {\r${'\r'.repeat(99)}}\r`,
      'void f() { auto lambda = [](int a, int b, int c, int d, int e, int f, int g) { }; }\n',
      `void cyclomatic() { ${nested(1).repeat(20)} }\n`,
      `void cognitive() { ${[4, 4, 2, 1, 1, 1].map(nested).join('')} }\n`,
      `void nesting() { ${nested(5)} }\n`,
      'void external(GDBusConnection*, const char*, const char*, const char*, const char*, GVariant*, gpointer) {}\n',
      'int (*returnPointer(int a, int b, int c, int d, int e, int f, int g))(void) { return nullptr; }\n',
      'void valid() { g_dbus_connection_signal_subscribe(0, 0, 0, 0, 0, 0, 0,\n' +
        '[](GDBusConnection*, const char*, const char*, const char*, const char*, GVariant*, gpointer) {}, 0, 0); }\n',
    ].join(''),
  );
  fixture.write('malformed.hh', 'void broken( {');
  const result = fixture.run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /size\.hxx has 501 lines/);
  assert.match(result.stderr, /length has lines 101/);
  assert.match(result.stderr, /macLineEndings has lines 101/);
  assert.match(result.stderr, /<lambda> has parameters 7/);
  assert.match(result.stderr, /cyclomatic has cyclomatic 21/);
  assert.match(result.stderr, /cognitive has cognitive 26/);
  assert.match(result.stderr, /nesting has nesting 5/);
  assert.match(result.stderr, /external has parameters 7/);
  assert.match(result.stderr, /Editor::Changed has parameters 7/);
  assert.match(result.stderr, /returnPointer has parameters 7/);
  assert.equal(result.stderr.match(/has parameters 7/g)?.length, 4, result.stderr);
  assert.match(result.stderr, /malformed\.hh:.*cannot parse C\+\+/);
});

test('C++ gate rejects an empty inventory', (context) => {
  const result = cppFixture(context).run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Empty or incomplete C\+\+ source inventory/);
});
