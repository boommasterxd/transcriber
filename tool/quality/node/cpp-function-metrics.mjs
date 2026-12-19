import { callbackParameterLimit } from './cpp-callback-abi.mjs';

const CALLABLES = new Set(['function_definition', 'lambda_expression']);
const LOOPS = new Set(['for_statement', 'for_range_loop', 'while_statement', 'do_statement']);
const CONTROL = new Set([
  'if_statement',
  'switch_statement',
  'catch_clause',
  'conditional_expression',
  ...LOOPS,
]);
const LIMITS = { lines: 100, parameters: 6, cyclomatic: 20, cognitive: 25, nesting: 4 };

function innerDeclarator(node) {
  if (node.type === 'parenthesized_declarator') {
    return node.firstNamedChild;
  }
  return node.childForFieldName('declarator');
}

function functionDeclarator(node) {
  let current = innerDeclarator(node);
  let callable;
  while (current) {
    if (current.childForFieldName('parameters')) {
      callable = current;
    }
    current = innerDeclarator(current);
  }
  return callable;
}

function parameterNodes(declarator) {
  const list = declarator?.childForFieldName('parameters');
  return (
    list?.children.filter((child) => child.type.includes('parameter_declaration') || child.type === '...') ??
    []
  );
}

function isLogical(node) {
  return (
    node.type === 'binary_expression' &&
    ['&&', '||', 'and', 'or'].includes(node.childForFieldName('operator')?.text)
  );
}

function addDecision(node, depth, metrics) {
  const hasCaseValue = node.type === 'case_statement' && node.childForFieldName('value');
  if ((CONTROL.has(node.type) && node.type !== 'switch_statement') || hasCaseValue || isLogical(node)) {
    metrics.cyclomatic += 1;
  }
  if (CONTROL.has(node.type)) {
    const chained = node.type === 'if_statement' && node.parent?.type === 'else_clause';
    metrics.cognitive += chained ? 1 : 1 + depth;
  } else if (
    node.type === 'goto_statement' ||
    isLogical(node) ||
    (node.type === 'else_clause' && node.firstNamedChild?.type !== 'if_statement')
  ) {
    metrics.cognitive += 1;
  }
}

function childDepth(node, child, depth) {
  if (node.type === 'if_statement' && child.type === 'else_clause') {
    return depth;
  }
  if (CONTROL.has(node.type)) {
    return depth + 1;
  }
  if (node.type === 'else_clause' && child.type !== 'if_statement') {
    return depth + 1;
  }
  if (node.type === 'try_statement' && child.type === 'compound_statement') {
    return depth + 1;
  }
  if (node.type === 'compound_statement' && child.type === 'compound_statement') {
    return depth + 1;
  }
  return depth;
}

function walkBody(node, depth, metrics) {
  if (CALLABLES.has(node.type)) {
    return;
  }
  metrics.nesting = Math.max(metrics.nesting, depth);
  addDecision(node, depth, metrics);
  for (const child of node.namedChildren) {
    walkBody(child, childDepth(node, child, depth), metrics);
  }
}

function measure(node, file) {
  const declarator = functionDeclarator(node);
  const name = declarator?.childForFieldName('declarator')?.text ?? '<lambda>';
  const parameters = parameterNodes(declarator);
  const metrics = {
    lines: node.endPosition.row - node.startPosition.row + 1,
    parameters: parameters.length,
    cyclomatic: 1,
    cognitive: 0,
    nesting: 0,
  };
  if (parameters.length === 1 && parameters[0].text.trim() === 'void') {
    metrics.parameters = 0;
  }
  for (const child of node.namedChildren) {
    walkBody(child, 0, metrics);
  }

  const limits = { ...LIMITS, parameters: callbackParameterLimit(file, node, name, parameters) };
  const location = `${file}:${node.startPosition.row + 1}:${node.startPosition.column + 1}`;
  return Object.entries(metrics).flatMap(([metric, value]) =>
    value > limits[metric] ? [`${location} ${name} has ${metric} ${value} (limit ${limits[metric]}).`] : [],
  );
}

export function cppFunctionViolations(root, file, violations) {
  if (CALLABLES.has(root.type)) {
    violations.push(...measure(root, file));
  }
  for (const node of root.namedChildren) {
    cppFunctionViolations(node, file, violations);
  }
}
