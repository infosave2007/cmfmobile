import 'dart:convert';
import 'dart:math';

import '../../core/util/reasoning.dart';
import '../../core/util/tool_steps.dart';

/// OpenAI's Responses API as `cortiq serve` speaks it
/// (`crates/cortiq-server/src/responses.rs`): the request is translated into a
/// Chat Completions one, the reply back into output items and events. Nothing
/// here knows about HTTP or the engine; [CmfServer] does the rest.
class ResponsesException implements Exception {
  const ResponsesException(this.message, {this.param, this.status = 400});

  final String message;
  final String? param;
  final int status;
}

final _random = Random.secure();

String newResponseId(String prefix) {
  final hex = [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return '${prefix}_$hex';
}

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

// --- requests ---------------------------------------------------------------

/// One request, checked and translated.
class ResponsesRequest {
  ResponsesRequest._({
    required this.id,
    required this.createdAt,
    required this.body,
    required this.chatBody,
    required this.history,
    required this.hadInstructions,
    required this.inputItems,
    required this.conversationId,
    required this.maxOutputTokens,
  });

  /// [store] gives the history behind `previous_response_id` and
  /// `conversation`.
  factory ResponsesRequest.parse(
    Map<String, dynamic> body,
    ResponseStore store, {
    required int defaultMaxTokens,
  }) {
    final conversationId = _conversationId(body['conversation']);
    final previousId = _string(body, 'previous_response_id');
    if (conversationId != null && previousId != null) {
      throw const ResponsesException(
        'cannot specify both "conversation" and "previous_response_id"',
      );
    }
    _bool(body, 'stream');
    _bool(body, 'store');
    if ((_bool(body, 'background') ?? false) && body['stream'] == true) {
      throw const ResponsesException(
        'background responses do not support stream=true',
        param: 'stream',
      );
    }
    final maxTokens = body['max_output_tokens'];
    if (maxTokens != null && (maxTokens is! int || maxTokens <= 0)) {
      throw const ResponsesException(
        '"max_output_tokens" must be a positive integer',
        param: 'max_output_tokens',
      );
    }

    var base = const <Map<String, dynamic>>[];
    var baseHadInstructions = false;
    if (previousId != null) {
      final previous = store.response(previousId);
      if (previous == null) {
        throw ResponsesException(
          'Previous response "$previousId" not found',
          param: 'previous_response_id',
          status: 404,
        );
      }
      base = previous.history;
      baseHadInstructions = previous.hadInstructions;
    } else if (conversationId != null) {
      final conversation = store.conversation(conversationId);
      if (conversation == null) {
        throw ResponsesException(
          'Conversation "$conversationId" not found',
          param: 'conversation',
          status: 404,
        );
      }
      base = conversation.history;
    }

    final instructions = _string(body, 'instructions');
    final input = body['input'];
    final history = translateInput(
      // The instructions of an earlier response are not carried over.
      baseHadInstructions ? base.sublist(1) : base,
      instructions,
      input,
    );
    final prompt = _withTextFormat(body['text'], history);
    final (tools, choice) = _tools(body['tools'], body['tool_choice']);

    return ResponsesRequest._(
      id: newResponseId('resp'),
      createdAt: _now(),
      body: body,
      chatBody: {
        'model': ?_string(body, 'model'),
        'messages': prompt,
        'temperature': ?body['temperature'],
        'top_p': ?body['top_p'],
        'max_tokens': maxTokens ?? defaultMaxTokens,
        'tools': ?tools,
        'tool_choice': ?choice,
        'cortiq': ?body['cortiq'],
        'builtin_tools': ?body['builtin_tools'],
        'enable_thinking': ?body['enable_thinking'],
        'chat_template_kwargs': ?body['chat_template_kwargs'],
        if (body['reasoning'] case {'effort': final String effort})
          'reasoning_effort': effort,
        for (final key in const [
          'top_k',
          'min_p',
          'repetition_penalty',
          'presence_penalty',
          'seed',
        ])
          key: ?body[key],
      },
      history: history,
      hadInstructions: (instructions ?? '').trim().isNotEmpty,
      inputItems: normalizeItems(input),
      conversationId: conversationId,
      maxOutputTokens: maxTokens as int? ?? defaultMaxTokens,
    );
  }

  final String id;
  final int createdAt;
  final Map<String, dynamic> body;

  /// The same request for `/v1/chat/completions`.
  final Map<String, dynamic> chatBody;

  /// The conversation as it is stored: without the JSON directive of
  /// `text.format`, which belongs to this answer only.
  final List<Map<String, dynamic>> history;
  final bool hadInstructions;
  final List<Map<String, dynamic>> inputItems;
  final String? conversationId;
  final int maxOutputTokens;

  bool get stream => body['stream'] == true;
  bool get background => body['background'] == true;

  /// A background response is always kept: there is no other way to read it.
  bool get store => background || body['store'] != false;

  /// The `response` object in [status].
  Map<String, dynamic> response(
    String status, {
    required String model,
    List<Map<String, dynamic>> output = const [],
    ({int input, int cached, int output, int reasoning})? usage,
    ({String code, String message})? error,
    Map<String, dynamic> extra = const {},
  }) {
    final finished = status == 'completed' || status == 'incomplete';
    return {
      'id': id,
      'object': 'response',
      'created_at': createdAt,
      'completed_at': finished ? _now() : null,
      'status': status,
      'error': error == null
          ? null
          : {'code': error.code, 'message': error.message},
      'incomplete_details': status == 'incomplete'
          ? {'reason': 'max_output_tokens'}
          : null,
      'instructions': body['instructions'],
      'max_output_tokens': maxOutputTokens,
      'model': model,
      'output': output,
      'parallel_tool_calls': body['parallel_tool_calls'] ?? true,
      'previous_response_id': body['previous_response_id'],
      if (conversationId != null) 'conversation': {'id': conversationId},
      'background': background,
      'reasoning': body['reasoning'] ?? {'effort': null, 'summary': null},
      'store': store,
      'temperature': body['temperature'],
      'text':
          body['text'] ??
          {
            'format': {'type': 'text'},
          },
      'tool_choice': body['tool_choice'] ?? 'auto',
      'tools': body['tools'] ?? const [],
      'top_p': body['top_p'],
      'truncation': body['truncation'] ?? 'disabled',
      'usage': usage == null
          ? null
          : {
              'input_tokens': usage.input,
              'input_tokens_details': {'cached_tokens': usage.cached},
              'output_tokens': usage.output,
              'output_tokens_details': {'reasoning_tokens': usage.reasoning},
              'total_tokens': usage.input + usage.output,
            },
      'user': body['user'],
      'metadata': body['metadata'] ?? const <String, dynamic>{},
      ...extra,
    };
  }

  /// Keeps a finished response for `previous_response_id`, and adds its turns
  /// to the conversation it belongs to.
  void keep(ResponseStore into, Map<String, dynamic> response) {
    final output = (response['output'] as List).cast<Map<String, dynamic>>();
    final turns = [...history, _assistantTurn(output)];
    if (store) {
      into.putResponse(
        StoredResponse(
          response: response,
          history: turns,
          hadInstructions: hadInstructions,
          inputItems: inputItems,
        ),
      );
    }
    final conversation = conversationId == null
        ? null
        : into.conversation(conversationId!);
    if (conversation != null) {
      conversation
        // Instructions are of one request, not of the conversation.
        ..history = hadInstructions ? turns.sublist(1) : turns
        ..items.addAll([...inputItems, ...output]);
      into.trim();
    }
  }
}

Map<String, dynamic> _assistantTurn(List<Map<String, dynamic>> output) {
  final text = [
    for (final item in output)
      if (item['type'] == 'message') (item['content'] as List).first['text'],
  ].join('\n');
  final calls = [
    for (final item in output)
      if (item['type'] == 'function_call')
        {
          'id': item['call_id'],
          'type': 'function',
          'function': {'name': item['name'], 'arguments': item['arguments']},
        },
  ];
  return {
    'role': 'assistant',
    'content': text.isEmpty && calls.isNotEmpty ? null : text,
    if (calls.isNotEmpty) 'tool_calls': calls,
  };
}

String? _string(Map<String, dynamic> body, String key) {
  final value = body[key];
  if (value == null || value is String) return value as String?;
  throw ResponsesException('"$key" must be a string', param: key);
}

bool? _bool(Map<String, dynamic> body, String key) {
  final value = body[key];
  if (value == null || value is bool) return value as bool?;
  throw ResponsesException('"$key" must be a boolean', param: key);
}

String? _conversationId(Object? raw) {
  if (raw == null) return null;
  final id = raw is Map ? raw['id'] : raw;
  if (id is String && id.trim().isNotEmpty) return id;
  throw const ResponsesException(
    '"conversation" must be a conversation id string or {"id": "..."}',
    param: 'conversation',
  );
}

/// Tool declarations in the nested shape of Chat Completions. `none` takes the
/// tools away, `allowed_tools` leaves the named ones.
(List<Map<String, dynamic>>?, Object?) _tools(Object? raw, Object? choice) {
  if (raw != null && raw is! List) {
    throw const ResponsesException('"tools" must be an array', param: 'tools');
  }
  var tools = [for (final item in raw as List? ?? const []) _tool(item)];
  List<Map<String, dynamic>>? some() => tools.isEmpty ? null : tools;
  String? nameOf(Object? t) {
    if (t is! Map) return null;
    final function = t['function'];
    final name = t['name'] ?? (function is Map ? function['name'] : null);
    return name is String && name.isNotEmpty ? name : null;
  }

  switch (choice) {
    case null:
      return (some(), null);
    case 'none':
      return (null, 'none');
    case 'auto' || 'required':
      return (some(), choice);
    case {'type': 'allowed_tools'}:
      final mode = choice['mode'] ?? 'auto';
      if (mode == 'none') return (null, 'none');
      final allowed = {
        for (final t in choice['tools'] as List? ?? const []) ?nameOf(t),
      };
      if (allowed.isNotEmpty) {
        tools = tools.where((t) => allowed.contains(nameOf(t))).toList();
      }
      return (some(), mode);
    case Map() when (choice['type'] ?? 'function') == 'function':
      final name = nameOf(choice);
      if (name == null) {
        throw const ResponsesException(
          'function tool_choice must specify "name"',
          param: 'tool_choice',
        );
      }
      // The model is not forced here; offering it the one tool is the closest.
      tools = tools.where((t) => nameOf(t) == name).toList();
      return (
        some(),
        {
          'type': 'function',
          'function': {'name': name},
        },
      );
  }
  throw const ResponsesException(
    'unsupported tool_choice; use "auto", "none", "required", a function or '
    '"allowed_tools"',
    param: 'tool_choice',
  );
}

Map<String, dynamic> _tool(Object? item) {
  if (item is! Map) {
    throw const ResponsesException(
      'each tool must be an object',
      param: 'tools',
    );
  }
  final kind = item['type'] ?? 'function';
  if (kind != 'function') {
    throw ResponsesException(
      'built-in tool type "$kind" is not supported on this local server; only '
      'function tools (type "function") are',
      param: 'tools',
    );
  }
  final source = item['function'] is Map ? item['function'] as Map : item;
  final name = source['name'];
  if (name is! String || name.isEmpty) {
    throw const ResponsesException(
      'function tool must specify a non-empty "name"',
      param: 'tools',
    );
  }
  return {
    'type': 'function',
    'function': {
      'name': name,
      'description': ?source['description'],
      'parameters':
          source['parameters'] ??
          {'type': 'object', 'properties': <String, dynamic>{}},
    },
  };
}

List<Map<String, dynamic>> _items(Object? input) {
  if (input is! List || input.any((e) => e is! Map<String, dynamic>)) {
    throw const ResponsesException(
      '"input" must be a string or an array of objects',
      param: 'input',
    );
  }
  return input.cast<Map<String, dynamic>>();
}

/// The input as items with ids, for `input_items`.
List<Map<String, dynamic>> normalizeItems(Object? input) {
  if (input == null) return const [];
  if (input is String) {
    return [
      {
        'id': newResponseId('msg'),
        'type': 'message',
        'status': 'completed',
        'role': 'user',
        'content': [
          {'type': 'input_text', 'text': input},
        ],
      },
    ];
  }
  return [
    for (final item in _items(input))
      {
        ...item,
        'type': item['type'] ?? 'message',
        'id': item['id'] is String && (item['id'] as String).isNotEmpty
            ? item['id']
            : newResponseId(switch (item['type'] ?? 'message') {
                'message' => 'msg',
                'reasoning' => 'rs',
                'function_call' => 'fc',
                'function_call_output' => 'fco',
                _ => 'item',
              }),
      },
  ];
}

/// [base] + [instructions] + [input] as Chat Completions messages.
List<Map<String, dynamic>> translateInput(
  List<Map<String, dynamic>> base,
  String? instructions,
  Object? input,
) {
  final out = [...base];
  if (input is String) {
    out.add({'role': 'user', 'content': input});
  } else if (input != null) {
    for (final item in _items(input)) {
      switch (item['type'] ?? 'message') {
        case 'message':
          final role = item['role'];
          if (role is! String) {
            throw const ResponsesException(
              'message input item requires "role"',
              param: 'input',
            );
          }
          out.add({
            'role': role == 'developer' ? 'system' : role,
            'content': _messageText(item['content']),
          });
        case 'function_call':
          final name = item['name'];
          if (name is! String || name.isEmpty) {
            throw const ResponsesException(
              'function_call item requires a non-empty "name"',
              param: 'input',
            );
          }
          final arguments = item['arguments'];
          final call = {
            'id': item['call_id'] ?? item['id'] ?? newResponseId('call'),
            'type': 'function',
            'function': {
              'name': name,
              'arguments': arguments is String
                  ? arguments
                  : jsonEncode(arguments ?? const <String, dynamic>{}),
            },
          };
          // The calls of one turn stay in one turn, beside its text.
          if (out.isNotEmpty && out.last['role'] == 'assistant') {
            final last = out.removeLast();
            out.add({
              ...last,
              'tool_calls': [...?last['tool_calls'] as List?, call],
            });
          } else {
            out.add({
              'role': 'assistant',
              'content': null,
              'tool_calls': [call],
            });
          }
        case 'function_call_output':
          if (item['call_id'] is! String) {
            throw const ResponsesException(
              'function_call_output item requires "call_id"',
              param: 'input',
            );
          }
          out.add({
            'role': 'tool',
            'tool_call_id': item['call_id'],
            'content': _outputText(item['output']),
          });
        // Reasoning is not sent back to the model, as in the app's chat.
        case 'reasoning' || 'item_reference':
          break;
        case final other:
          throw ResponsesException(
            'unsupported input item type "$other"',
            param: 'input',
          );
      }
    }
  }
  if ((instructions ?? '').trim().isNotEmpty) {
    out.insert(0, {'role': 'system', 'content': instructions});
  }
  if (out.isEmpty) {
    throw const ResponsesException('input must not be empty', param: 'input');
  }
  return out;
}

String _messageText(Object? content) {
  if (content == null) return '';
  if (content is String) return content;
  if (content is! List) {
    throw const ResponsesException(
      'message "content" must be a string or an array',
      param: 'input',
    );
  }
  return content
      .map((part) {
        if (part is String) return part;
        if (part is Map) {
          final text = part['text'] ?? part['refusal'];
          if (text is String) return text;
        }
        throw const ResponsesException(
          'only text content is supported on this device',
          param: 'input',
        );
      })
      .join('\n');
}

String _outputText(Object? output) => switch (output) {
  null => '',
  final String s => s,
  final List<dynamic> l =>
    l
        .map(
          (e) => e is String
              ? e
              : e is Map && e['text'] is String
              ? e['text']
              : jsonEncode(e),
        )
        .join('\n'),
  _ => jsonEncode(output),
};

/// `response_format` of Chat Completions, asked for in the same way as
/// `text.format`; [messages] that are not a list of objects come back as they
/// are, for the check that follows.
Object? withResponseFormat(Object? format, Object? messages) {
  if (format == null || messages is! List || messages.isEmpty) return messages;
  if (messages.any((m) => m is! Map<String, dynamic>)) return messages;
  final schema = format is Map ? format['json_schema'] : null;
  return _withTextFormat({
    'format': schema is Map ? {...schema, 'type': 'json_schema'} : format,
  }, messages.cast<Map<String, dynamic>>());
}

/// `text.format`: JSON is asked for in the system turn.
List<Map<String, dynamic>> _withTextFormat(
  Object? text,
  List<Map<String, dynamic>> messages,
) {
  final format = text is Map ? text['format'] : null;
  if (format == null) return messages;
  if (format is! Map) {
    throw const ResponsesException(
      'text.format must be an object',
      param: 'text.format',
    );
  }
  final String directive;
  switch (format['type'] ?? 'text') {
    case 'text':
      return messages;
    case 'json_object':
      directive =
          'Respond with valid JSON only, with no markdown fences or '
          'surrounding commentary.';
    case 'json_schema':
      if (format['schema'] == null) {
        throw const ResponsesException(
          'text.format with type "json_schema" requires a "schema" object',
          param: 'text.format',
        );
      }
      directive =
          'Respond with valid JSON only (no markdown fences or commentary) '
          'matching JSON Schema "${format['name'] ?? 'response'}":\n'
          '${jsonEncode(format['schema'])}';
    case final other:
      throw ResponsesException(
        'unsupported text.format.type "$other"; expected "text", '
        '"json_object", or "json_schema"',
        param: 'text.format',
      );
  }
  final first = messages.first;
  if (first['role'] == 'system') {
    return [
      {...first, 'content': '${first['content']}\n\n$directive'},
      ...messages.skip(1),
    ];
  }
  return [
    {'role': 'system', 'content': directive},
    ...messages,
  ];
}

// --- replies ----------------------------------------------------------------

/// Turns the model's raw text into output items, as it comes: the reasoning,
/// the answer, then the calls left to the client. With [emit] every step is
/// also sent as an event of the stream.
class ResponseWriter {
  ResponseWriter({this.emit});

  final void Function(String type, Map<String, dynamic> data)? emit;
  final output = <Map<String, dynamic>>[];

  final _raw = StringBuffer();
  String _reasoning = '';
  String _text = '';
  String? _reasoningId;
  String? _messageId;
  int _sequence = 0;

  static const _tags = [
    '<think>',
    '</think>',
    '<tool_call>',
    '</tool_call>',
    '<tool_response>',
    '</tool_response>',
  ];

  void event(String type, Map<String, dynamic> data) =>
      emit?.call(type, {...data, 'type': type, 'sequence_number': _sequence++});

  void add(String delta) {
    _raw.write(delta);
    if (emit != null) _sync(_settled(_raw.toString()));
  }

  /// [raw] without a tail that may still become a tag.
  static String _settled(String raw) {
    final at = raw.lastIndexOf('<');
    if (at < 0) return raw;
    final tail = raw.substring(at);
    return _tags.any((t) => t.length > tail.length && t.startsWith(tail))
        ? raw.substring(0, at)
        : raw;
  }

  void _sync(String raw) {
    final parts = splitReasoning(raw);
    final reasoning = parts.reasoning ?? '';
    // Once the answer has begun the reasoning item is closed.
    if (_messageId == null &&
        reasoning.length > _reasoning.length &&
        reasoning.startsWith(_reasoning)) {
      _openReasoning();
      event('response.reasoning_text.delta', {
        'item_id': _reasoningId,
        'output_index': output.length,
        'content_index': 0,
        'delta': reasoning.substring(_reasoning.length),
      });
      _reasoning = reasoning;
    }
    final text = splitTools(parts.answer).text;
    if (text.length > _text.length && text.startsWith(_text)) {
      _openMessage();
      event('response.output_text.delta', {
        'item_id': _messageId,
        'output_index': output.length,
        'content_index': 0,
        'delta': text.substring(_text.length),
      });
      _text = text;
    }
  }

  void _openReasoning() {
    if (_reasoningId != null) return;
    _reasoningId = newResponseId('rs');
    event('response.output_item.added', {
      'output_index': output.length,
      'item': {
        'id': _reasoningId,
        'type': 'reasoning',
        'status': 'in_progress',
        'summary': const [],
        'content': const [],
      },
    });
    event('response.content_part.added', {
      'item_id': _reasoningId,
      'output_index': output.length,
      'content_index': 0,
      'part': {'type': 'reasoning_text', 'text': ''},
    });
  }

  void _closeReasoning() {
    final id = _reasoningId;
    if (id == null || output.isNotEmpty) return;
    final part = {'type': 'reasoning_text', 'text': _reasoning};
    final at = {'item_id': id, 'output_index': 0, 'content_index': 0};
    event('response.reasoning_text.done', {...at, 'text': _reasoning});
    event('response.content_part.done', {...at, 'part': part});
    _finish({
      'id': id,
      'type': 'reasoning',
      'status': 'completed',
      'summary': [
        {'type': 'summary_text', 'text': _reasoning},
      ],
      'content': [part],
    });
  }

  void _openMessage() {
    if (_messageId != null) return;
    _closeReasoning();
    _messageId = newResponseId('msg');
    event('response.output_item.added', {
      'output_index': output.length,
      'item': {
        'id': _messageId,
        'type': 'message',
        'status': 'in_progress',
        'role': 'assistant',
        'content': const [],
      },
    });
    event('response.content_part.added', {
      'item_id': _messageId,
      'output_index': output.length,
      'content_index': 0,
      'part': {'type': 'output_text', 'text': '', 'annotations': const []},
    });
  }

  void _closeMessage() {
    final id = _messageId;
    if (id == null) return;
    final part = {
      'type': 'output_text',
      'text': _text,
      'annotations': const [],
    };
    final at = {
      'item_id': id,
      'output_index': output.length,
      'content_index': 0,
    };
    event('response.output_text.done', {...at, 'text': _text});
    event('response.content_part.done', {...at, 'part': part});
    _finish({
      'id': id,
      'type': 'message',
      'status': 'completed',
      'role': 'assistant',
      'content': [part],
    });
  }

  void _finish(Map<String, dynamic> item) {
    event('response.output_item.done', {
      'output_index': output.length,
      'item': item,
    });
    output.add(item);
  }

  /// Ends the reply. A call is the client's to run, so it gets its own item;
  /// those the runtime answered itself are already in the text. [calls] false
  /// leaves them out: a cancelled reply may end in half a call.
  void close({bool calls = true}) {
    final raw = _raw.toString();
    _sync(raw);
    final left = !calls
        ? const <ToolStep>[]
        : splitTools(
            splitReasoning(raw).answer,
          ).steps.where((s) => s.result == null).toList();
    _closeReasoning();
    if (left.isEmpty) _openMessage();
    _closeMessage();
    for (final call in left) {
      final id = newResponseId('fc');
      final item = {
        'id': id,
        'type': 'function_call',
        'status': 'completed',
        'call_id': newResponseId('call'),
        'name': call.name,
        'arguments': jsonEncode(call.arguments),
      };
      final at = {'item_id': id, 'output_index': output.length};
      event('response.output_item.added', {
        'output_index': output.length,
        'item': {...item, 'status': 'in_progress', 'arguments': ''},
      });
      event('response.function_call_arguments.delta', {
        ...at,
        'delta': item['arguments'],
      });
      event('response.function_call_arguments.done', {
        ...at,
        'name': call.name,
        'arguments': item['arguments'],
      });
      _finish(item);
    }
  }

  bool get hasCalls => output.any((i) => i['type'] == 'function_call');

  /// The share of [tokens] spent on reasoning, by length: the engine counts
  /// the whole reply only.
  int reasoningTokens(int tokens) {
    final length = _raw.length;
    return length == 0 ? 0 : (tokens * _reasoning.length / length).round();
  }
}

// --- store ------------------------------------------------------------------

class StoredResponse {
  StoredResponse({
    required this.response,
    this.history = const [],
    this.hadInstructions = false,
    this.inputItems = const [],
  });

  Map<String, dynamic> response;
  final List<Map<String, dynamic>> history;
  final bool hadInstructions;
  final List<Map<String, dynamic>> inputItems;

  bool get running => response['status'] == 'in_progress';
}

class StoredConversation {
  StoredConversation({
    required this.metadata,
    required this.history,
    required this.items,
  });

  final String id = newResponseId('conv');
  final int createdAt = _now();
  final Object metadata;
  List<Map<String, dynamic>> history;
  final List<Map<String, dynamic>> items;

  Map<String, dynamic> toJson() => {
    'id': id,
    'object': 'conversation',
    'created_at': createdAt,
    'metadata': metadata,
  };
}

/// Responses and conversations kept in memory until the server stops; the
/// oldest leave first. The bounds are a phone's, not the desktop's.
class ResponseStore {
  ResponseStore({
    this.maxResponses = 128,
    this.maxConversations = 32,
    this.maxBytes = 16 * 1024 * 1024,
  });

  final int maxResponses, maxConversations;

  /// Of each kind, by the length of its JSON.
  final int maxBytes;

  final _responses = <String, StoredResponse>{};
  final _conversations = <String, StoredConversation>{};

  StoredResponse? response(String id) => _responses[id];
  StoredConversation? conversation(String id) => _conversations[id];

  void putResponse(StoredResponse r) {
    _responses[r.response['id'] as String] = r;
    trim();
  }

  void putConversation(StoredConversation c) {
    _conversations[c.id] = c;
    trim();
  }

  bool deleteResponse(String id) => _responses.remove(id) != null;
  bool deleteConversation(String id) => _conversations.remove(id) != null;

  void clear() {
    _responses.clear();
    _conversations.clear();
  }

  void trim() {
    _trim(
      _responses,
      maxResponses,
      (r) => jsonEncode([r.response, r.history, r.inputItems]).length,
      // Its own answer is still being written into it.
      keep: (r) => r.running,
    );
    _trim(
      _conversations,
      maxConversations,
      (c) => jsonEncode([c.history, c.items]).length,
    );
  }

  void _trim<T>(
    Map<String, T> map,
    int count,
    int Function(T) size, {
    bool Function(T)? keep,
  }) {
    var bytes = map.values.fold(0, (sum, e) => sum + size(e));
    // The newest entry stays, however large.
    for (final id in map.keys.take(max(0, map.length - 1)).toList()) {
      if (map.length <= count && bytes <= maxBytes) return;
      final entry = map[id] as T;
      if (keep?.call(entry) ?? false) continue;
      bytes -= size(entry);
      map.remove(id);
    }
  }
}

/// A page of [items]: newest first unless `order=asc`, up to `limit`.
Map<String, dynamic> itemPage(
  List<Map<String, dynamic>> items,
  Map<String, String> query,
) {
  final limit = (int.tryParse(query['limit'] ?? '') ?? 20).clamp(1, 100);
  final ordered = query['order'] == 'asc' ? items : items.reversed.toList();
  final data = ordered.take(limit).toList();
  return {
    'object': 'list',
    'data': data,
    'first_id': data.firstOrNull?['id'],
    'last_id': data.lastOrNull?['id'],
    'has_more': ordered.length > limit,
  };
}
