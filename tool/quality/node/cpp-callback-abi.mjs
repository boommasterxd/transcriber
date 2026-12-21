const SIGNAL = 'GDBusConnection*,const char*,const char*,const char*,const char*,GVariant*,gpointer';
const METHOD =
  'GDBusConnection*,const char*,const char*,const char*,const char*,GVariant*,GDBusMethodInvocation*,gpointer';
const PROPERTY = 'GDBusConnection*,const char*,const char*,const char*,const char*,GError**,gpointer';
const WIN_EVENT = 'HWINEVENTHOOK,DWORD,HWND,LONG,LONG,DWORD,DWORD';

function argumentsOf(parent) {
  return parent?.namedChildren.filter((child) => child.type !== 'comment') ?? [];
}

function pointerSuffix(declarator) {
  if (!declarator || !['pointer_declarator', 'abstract_pointer_declarator'].includes(declarator.type)) {
    return '';
  }
  const nested = declarator.childForFieldName('declarator');
  return `*${pointerSuffix(nested ?? declarator.namedChildren.find((child) => child.type === 'abstract_pointer_declarator'))}`;
}

function parameterType(parameter) {
  const type = parameter.childForFieldName('type')?.text;
  const qualifier = parameter.namedChildren.find((child) => child.type === 'type_qualifier');
  return `${qualifier ? `${qualifier.text} ` : ''}${type}${pointerSuffix(parameter.childForFieldName('declarator'))}`;
}

function glibCallback(node, signature) {
  const { parent } = node;
  const index = argumentsOf(parent).findIndex((child) => child.id === node.id);
  if (parent?.type === 'argument_list') {
    return (
      index === 7 &&
      parent.parent?.childForFieldName('function')?.text === 'g_dbus_connection_signal_subscribe' &&
      signature === SIGNAL
    );
  }
  if (parent?.type !== 'initializer_list' || parent.parent?.type !== 'init_declarator') {
    return false;
  }
  const type = parent.parent.parent?.childForFieldName('type')?.text;
  return (
    type === 'GDBusInterfaceVTable' &&
    ((index === 0 && signature === METHOD) || (index === 1 && signature === PROPERTY))
  );
}

// Only external callback slots with an SDK-defined signature may exceed six.
// The compiler checks their conversion to the SDK function pointer type.
export function callbackParameterLimit(file, node, name, parameters) {
  if (parameters.length <= 6) {
    return 6;
  }
  const signature = parameters.map(parameterType).join(',');
  if (node.type === 'lambda_expression' && glibCallback(node, signature)) {
    return parameters.length;
  }
  if (
    file === 'windows/runner/editor.cpp' &&
    name === 'Editor::Changed' &&
    node.childForFieldName('type')?.text === 'void' &&
    node.namedChildren.some((child) => child.type === 'ms_call_modifier' && child.text === '__stdcall') &&
    signature === WIN_EVENT
  ) {
    return 7;
  }
  return 6;
}
