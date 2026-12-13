import 'dart:convert';

/// One tool call in a reply and what came back.
///
/// Embryo writes its calls into the answer, a JSON object between
/// `<tool_call>` tags. The runtime answers `calc` and `table` itself and puts
/// the result after the call between `<tool_response>` tags; any other call
/// is the caller's, so it has no [result].
class ToolStep {
  const ToolStep({required this.name, this.arguments = const {}, this.result});

  final String name;
  final Map<String, dynamic> arguments;
  final String? result;

  /// The call in one line: the expression of `calc`, else the arguments.
  String get summary {
    final expression = arguments['expression'] ?? arguments['expr'];
    if (name == 'calc' && expression is String) return expression;
    return arguments.entries
        .map((e) => '${e.key}: ${_plain(e.value)}')
        .join(', ');
  }

  static String _plain(Object? v) => v is String ? v : jsonEncode(v);
}

/// A reply split into its tool calls and the text around them.
class ToolSplit {
  const ToolSplit({this.steps = const [], this.text = '', this.open = false});

  final List<ToolStep> steps;

  /// The reply without the call and response blocks.
  final String text;

  /// A call is still being written.
  final bool open;
}

const _callOpen = '<tool_call>';
const _callClose = '</tool_call>';
const _responseOpen = '<tool_response>';
const _responseClose = '</tool_response>';

/// Splits [reply] into tool calls and text. A block that is not a call object
/// stays in the text: it is something the user should see.
ToolSplit splitTools(String reply) {
  if (!reply.contains(_callOpen)) return ToolSplit(text: reply);
  final steps = <ToolStep>[];
  final text = StringBuffer();
  var rest = reply;
  // Calls of one turn come before their results, in the same order.
  final waiting = <int>[];
  while (true) {
    final call = rest.indexOf(_callOpen);
    final response = waiting.isEmpty ? -1 : rest.indexOf(_responseOpen);
    if (response >= 0 && (call < 0 || response < call)) {
      text.write(rest.substring(0, response));
      final from = response + _responseOpen.length;
      final end = rest.indexOf(_responseClose, from);
      final body = rest.substring(from, end < 0 ? rest.length : end).trim();
      final i = waiting.removeAt(0);
      steps[i] = ToolStep(
        name: steps[i].name,
        arguments: steps[i].arguments,
        result: body,
      );
      if (end < 0) break;
      rest = rest.substring(end + _responseClose.length);
      continue;
    }
    if (call < 0) {
      text.write(rest);
      break;
    }
    text.write(rest.substring(0, call));
    final from = call + _callOpen.length;
    final end = rest.indexOf(_callClose, from);
    if (end < 0) {
      return ToolSplit(steps: steps, text: text.toString().trim(), open: true);
    }
    final step = _parse(rest.substring(from, end));
    if (step == null) {
      text.write(rest.substring(call, end + _callClose.length));
    } else {
      waiting.add(steps.length);
      steps.add(step);
    }
    rest = rest.substring(end + _callClose.length);
  }
  return ToolSplit(steps: steps, text: text.toString().trim());
}

ToolStep? _parse(String body) {
  try {
    final json = jsonDecode(body.trim());
    if (json is! Map || json['name'] is! String) return null;
    var arguments = json['arguments'];
    if (arguments is String) arguments = jsonDecode(arguments);
    return ToolStep(
      name: json['name'] as String,
      arguments: arguments is Map ? arguments.cast<String, dynamic>() : const {},
    );
  } catch (_) {
    return null;
  }
}

/// The tools the runtime runs itself, as the model was shown them in training
/// (`crates/cortiq-engine/src/tools.json` of the engine).
const engineTools = <Map<String, dynamic>>[
  {
    'name': 'calc',
    'description':
        'Exact arithmetic on integers and decimals: + - * / % ^ and parentheses, sum(), min(), max(), mean(), abs(), round(). Returns the exact result.',
    'parameters': {
      'type': 'object',
      'properties': {
        'expression': {'type': 'string'},
      },
      'required': ['expression'],
    },
  },
  {
    'name': 'table',
    'description':
        "Computes over the last command output read as a table: one row a line, columns split by spaces, a header line names the columns, a row's name is its last column, a total line is left out. op: count, sum, min, max, mean, get (one cell), argmax or argmin (the name of the row), diff (the first of two rows minus the second).",
    'parameters': {
      'type': 'object',
      'properties': {
        'op': {
          'type': 'string',
          'enum': [
            'count',
            'sum',
            'min',
            'max',
            'mean',
            'get',
            'argmax',
            'argmin',
            'diff',
          ],
        },
        'column': {
          'description': 'the column: its header name or its number from 1',
        },
        'rows': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'only the rows with these names',
        },
        'where': {
          'type': 'object',
          'properties': {
            'column': <String, dynamic>{},
            'op': {
              'type': 'string',
              'enum': ['=', '!=', '>', '<', '>=', '<=', 'contains'],
            },
            'value': <String, dynamic>{},
          },
          'description': 'only the rows whose cell passes the test',
        },
      },
      'required': ['op'],
    },
  },
];

/// The system turn that offers [tools] to an Embryo model, in the format it
/// was trained on: one JSON object a line. [system] is the caller's own text.
String toolSystemTurn(List<Map<String, dynamic>> tools, {String system = ''}) {
  final lines = tools.map(toolJson).join('\n');
  return '${system.trim().isEmpty ? '' : '${system.trim()}\n\n'}'
      'You have access to the following tools. To call a tool, reply with a '
      'JSON object inside <tool_call></tool_call> tags: {"name": <tool name>, '
      '"arguments": <arguments object>}.\n'
      "If none of the provided tools can solve the user's request, reply "
      'directly in plain text without calling a tool.\n'
      '<tools>\n$lines\n</tools>';
}

/// JSON with a space after every colon and comma, as the training text has it.
String toolJson(Object? v) => switch (v) {
  final Map<dynamic, dynamic> m =>
    '{${m.entries.map((e) => '${jsonEncode(e.key)}: ${toolJson(e.value)}').join(', ')}}',
  final List<dynamic> l => '[${l.map(toolJson).join(', ')}]',
  _ => jsonEncode(v),
};
