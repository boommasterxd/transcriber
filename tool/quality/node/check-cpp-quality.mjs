import { dirname, join, relative } from 'node:path';
import { existsSync, readFileSync } from 'node:fs';
import { cppFunctionViolations } from './cpp-function-metrics.mjs';
import { cppParserInput } from './cpp-parser-input.mjs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import nativeFiles from '../../ci/check-native-file-length.cjs';
import treeSitter from '@vscode/tree-sitter-wasm';

const { Language, Parser } = treeSitter;
const FILE_LIMIT = 500;
const EXTENSIONS = ['c++', 'cc', 'cpp', 'cxx', 'h', 'h++', 'hh', 'hpp', 'hxx', 'inl', 'ipp', 'tcc', 'tpp'];

function sourceFiles(cwd) {
  const output = execFileSync(
    'git',
    ['ls-files', '-coz', '--exclude-standard', '--', ...EXTENSIONS.map((extension) => `*.${extension}`)],
    { cwd, encoding: 'utf8', timeout: 5000, maxBuffer: 1024 * 1024 },
  );
  if (!output.endsWith('\0')) {
    throw new Error('Empty or incomplete C++ source inventory.');
  }
  const files = [...new Set(output.slice(0, -1).split('\0'))].filter((file) => existsSync(join(cwd, file)));
  if (!files.length) {
    throw new Error('No C++ source files were checked.');
  }
  return files;
}

function isBracedDefaultType(node) {
  // The grammar models a C++ braced default argument as a compound
  // literal with an omitted type. Its initializer remains available.
  return (
    node.isMissing &&
    node.type === 'type_identifier' &&
    node.parent?.type === 'compound_literal_expression' &&
    node.parent.parent?.type === 'optional_parameter_declaration' &&
    node.parent.childForFieldName('value')?.type === 'initializer_list'
  );
}

function collectParseErrors(node, file, errors) {
  if (node.isError || (node.isMissing && !isBracedDefaultType(node))) {
    errors.push(
      `${file}:${node.startPosition.row + 1}:${node.startPosition.column + 1} cannot parse C++ (${node.type}).`,
    );
    return;
  }
  if (node.hasError) {
    for (const child of node.children) {
      collectParseErrors(child, file, errors);
    }
  }
}

function checkSource(parser, cwd, file, violations) {
  const source = readFileSync(join(cwd, file), 'utf8');
  const lines = nativeFiles.countLines(source);
  if (lines > FILE_LIMIT) {
    violations.push(`${file} has ${lines} lines (limit ${FILE_LIMIT}).`);
  }
  const tree = parser.parse(cppParserInput(source.replace(/\r\n?/g, '\n')));
  if (!tree) {
    throw new Error(`${file} did not produce a C++ syntax tree.`);
  }
  try {
    const root = tree.rootNode;
    collectParseErrors(root, file, violations);
    cppFunctionViolations(root, file, violations);
  } finally {
    tree.delete();
  }
}

async function checkCppQuality(cwd) {
  const files = sourceFiles(cwd);
  const wasm = dirname(fileURLToPath(import.meta.resolve('@vscode/tree-sitter-wasm')));
  await Parser.init();
  const parser = new Parser();
  const violations = [];
  try {
    parser.setLanguage(await Language.load(join(wasm, 'tree-sitter-cpp.wasm')));
    for (const file of files) {
      checkSource(parser, cwd, file, violations);
    }
  } finally {
    parser.delete();
  }
  return { files: files.length, violations };
}

try {
  const { files, violations } = await checkCppQuality(process.cwd());
  if (violations.length) {
    console.error(violations.join('\n'));
    console.error(`C++ quality failed with ${violations.length} findings in ${files} checked files.`);
    process.exitCode = 1;
  } else {
    console.log(`C++ quality passed for ${files} files.`);
  }
} catch (error) {
  const location = relative(process.cwd(), fileURLToPath(import.meta.url));
  console.error(`${location}: ${error instanceof Error ? error.message : String(error)}`);
  process.exitCode = 1;
}
