// These platform macros affect spelling at parse time. Preserve every line
// and every executable expression so metrics describe the checked-in source.
const PLATFORM_TOKENS =
  /R"(?<delimiter>[^\s()\\]{0,16})\([\s\S]*?\)\k<delimiter>"|\/\/(?:\\\r?\n|[^\r\n])*|\/\*[\s\S]*?\*\/|"(?:\\[\s\S]|[^"\\\r\n])*"|'(?:\\[\s\S]|[^'\\\r\n])*'|\b(?<word>[A-Za-z_]\w*)\b|(?<punctuation>[(),])|(?<comparison>==|!=|<=|>=|<(?!<)|>(?!>))/g;

const WIN32_CALLING_CONVENTIONS = new Set(['CALLBACK', 'APIENTRY', 'STDMETHODCALLTYPE']);
const DECLARATIONS = new Set(['G_DECLARE_FINAL_TYPE', 'G_DEFINE_AUTOPTR_CLEANUP_FUNC', 'G_DEFINE_TYPE']);
const COMPARISON_MACROS = new Set(['g_assert_cmpint', 'g_assert_cmpstr']);

function isComparisonArgument(frame, source, after) {
  return COMPARISON_MACROS.has(frame?.name) && frame.argument === 1 && /^\s*,/.test(source.slice(after));
}

function typeMacroReplacement(word, source, offset) {
  if (word !== 'g_autoptr' && word !== 'g_auto') {
    return undefined;
  }
  return /^\((?<type>[A-Za-z_]\w*)\)/.exec(source.slice(offset + word.length))?.groups.type;
}

function pointerArgument(call, source, index) {
  const expected = call?.name === 'g_new0' && call.argument === 0;
  const arrayIndex = call?.name === 'g_array_index' && call.argument === 1;
  if (!expected && !arrayIndex) {
    return null;
  }
  return /^\w+\s*\*(?=\s*,)/.exec(source.slice(index));
}

function wordSpelling(word, call, source, index) {
  const type = typeMacroReplacement(word, source, index);
  if (type !== undefined) {
    const spelling = word === 'g_autoptr' ? `${type}*` : type;
    return { spelling, end: index + word.length + type.length + 2 };
  }
  if (word === 'g_autofree') {
    return { spelling: ' '.repeat(word.length), end: index + word.length };
  }
  if (WIN32_CALLING_CONVENTIONS.has(word)) {
    // The grammar supports this modifier on definitions, but not consistently
    // on declarations. Retain it where the ABI parameter check reads it.
    const suffix = source.slice(index + word.length);
    const eventCallback = word === 'CALLBACK' && /^\s+Editor::Changed\s*\(/.test(suffix);
    const spelling = eventCallback ? '__stdcall' : ' '.repeat(word.length);
    return { spelling, end: index + word.length };
  }
  const pointer = pointerArgument(call, source, index);
  if (pointer) {
    return { spelling: `sizeof(${pointer[0]})`, end: index + pointer[0].length };
  }
  return { spelling: word, end: index + word.length };
}

function punctuationSpelling(token, previous, calls) {
  switch (token) {
    case '(':
      calls.push({ name: previous, argument: 0 });
      break;
    case ',': {
      const call = calls.at(-1);
      if (call) {
        call.argument += 1;
      }
      break;
    }
    case ')':
      if (DECLARATIONS.has(calls.pop()?.name)) {
        return ');';
      }
      break;
  }
  return token;
}

export function cppParserInput(source) {
  const parts = [];
  const calls = [];
  let end = 0;
  let previous = '';
  for (const match of source.matchAll(PLATFORM_TOKENS)) {
    const [token] = match;
    const { word, punctuation, comparison } = match.groups;
    const { index } = match;
    if (index < end) {
      continue;
    }
    parts.push(source.slice(end, index));
    end = index + token.length;
    let replacement = token;
    if (word) {
      ({ spelling: replacement, end } = wordSpelling(word, calls.at(-1), source, index));
    } else if (punctuation) {
      replacement = punctuationSpelling(token, previous, calls);
    } else if (comparison && isComparisonArgument(calls.at(-1), source, end)) {
      replacement = `"${token}"`;
    }
    parts.push(replacement);
    if (!token.startsWith('/')) {
      previous = token;
    }
  }
  parts.push(source.slice(end));
  return parts.join('');
}
