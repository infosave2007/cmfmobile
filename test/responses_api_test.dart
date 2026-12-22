import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/cmf_metadata.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/services/cmf_server.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:cmf_mobile/data/services/responses_api.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Json = Map<String, dynamic>;

void main() {
  late _Engine engine;
  late CmfServer server;
  late HttpClient client;

  setUp(() async {
    engine = _Engine();
    server = CmfServer(engine: engine);
    await server.start(port: 0);
    client = HttpClient();
  });
  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<(int, String)> send(String method, String path, [Object? body]) async {
    final req = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${server.port}$path'),
    );
    if (body != null) req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close();
    return (res.statusCode, await utf8.decodeStream(res));
  }

  Future<Json> ok(String method, String path, [Object? body]) async {
    final (status, text) = await send(method, path, body);
    expect(status, 200, reason: text);
    return jsonDecode(text) as Json;
  }

  Future<String> refused(int status, String path, Object body) async {
    final (got, text) = await send('POST', path, body);
    expect(got, status, reason: text);
    return (jsonDecode(text) as Json)['error']['message'] as String;
  }

  List<(String, String)> turns() => [
    for (final m in engine.requests.last.messages) (m.role.name, m.content),
  ];

  test('a string input becomes a user turn, the reply an output item', () async {
    engine.script = ['<think>\nhm', 'm\n</think>\n\n', 'Par', 'is.'];
    final r = await ok('POST', '/v1/responses', {
      'model': 'test-model',
      'input': 'The capital of France?',
      'instructions': 'Be brief.',
      'max_output_tokens': 50,
      'metadata': {'a': 'b'},
    });
    expect(turns(), [
      ('system', 'Be brief.'),
      ('user', 'The capital of France?'),
    ]);
    expect(engine.requests.single.maxTokens, 50);
    expect(r['object'], 'response');
    expect(r['status'], 'completed');
    expect(r['id'], startsWith('resp_'));
    expect(r['metadata'], {'a': 'b'});
    expect(r['error'], isNull);
    final output = r['output'] as List;
    expect([for (final o in output) o['type']], ['reasoning', 'message']);
    expect(output[0]['content'][0]['text'], 'hmm');
    expect(output[1]['content'][0], {
      'type': 'output_text',
      'text': 'Paris.',
      'annotations': [],
    });
    expect(r['usage']['input_tokens'], 1);
    expect(r['usage']['output_tokens'], 2);
    expect(r['usage']['total_tokens'], 3);
  });

  test('a reply cut by the token limit is incomplete', () async {
    final r = await ok('POST', '/v1/responses', {
      'input': 'hi',
      'max_output_tokens': 2,
    });
    expect(r['status'], 'incomplete');
    expect(r['incomplete_details'], {'reason': 'max_output_tokens'});
  });

  test('previous_response_id carries the dialogue, not the instructions',
      () async {
    final first = await ok('POST', '/v1/responses', {
      'input': 'My name is Ann.',
      'instructions': 'Old rules.',
    });
    final second = await ok('POST', '/v1/responses', {
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': 'Who am I?'},
          ],
        },
      ],
      'previous_response_id': first['id'],
    });
    expect(turns(), [
      ('user', 'My name is Ann.'),
      ('assistant', 'OK'),
      ('user', 'Who am I?'),
    ]);
    expect(second['previous_response_id'], first['id']);

    expect(await ok('GET', '/v1/responses/${first['id']}'), first);
    final items = await ok('GET', '/v1/responses/${second['id']}/input_items');
    expect(items['data'].single['role'], 'user');
    expect(items['has_more'], false);

    expect(
      (await ok('DELETE', '/v1/responses/${first['id']}'))['deleted'],
      true,
    );
    final (status, _) = await send('GET', '/v1/responses/${first['id']}');
    expect(status, 404);
    expect(
      await refused(404, '/v1/responses', {
        'input': 'x',
        'previous_response_id': first['id'],
      }),
      contains('not found'),
    );
  });

  test('store: false keeps nothing', () async {
    final r = await ok('POST', '/v1/responses', {'input': 'hi', 'store': false});
    final (status, _) = await send('GET', '/v1/responses/${r['id']}');
    expect(status, 404);
  });

  test('a conversation collects the turns of its responses', () async {
    final c = await ok('POST', '/v1/conversations', {
      'items': [
        {'type': 'message', 'role': 'user', 'content': 'one'},
      ],
      'metadata': {'topic': 't'},
    });
    expect(c['object'], 'conversation');
    for (final text in ['two', 'three']) {
      await ok('POST', '/v1/responses', {
        'input': text,
        'instructions': 'Rules.',
        'conversation': {'id': c['id']},
        'store': false,
      });
    }
    expect(turns().map((t) => t.$2), [
      'Rules.', 'one', 'two', 'OK', 'three', //
    ]);
    final items = await ok(
      'GET',
      '/v1/conversations/${c['id']}/items?order=asc&limit=3',
    );
    expect(items['data'], hasLength(3));
    expect(items['has_more'], true);
    await ok('DELETE', '/v1/conversations/${c['id']}');
    final (status, _) = await send('GET', '/v1/conversations/${c['id']}');
    expect(status, 404);
  });

  test('a function call and its result go both ways', () async {
    engine.embryo = true;
    engine.script = [
      'Let me see.\n<tool_',
      'call>{"name": "weather", "arguments": {"city": "Riga"}}</tool_call>',
    ];
    final tool = {
      'type': 'function',
      'name': 'weather',
      'description': 'Weather in a city',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    };
    final r = await ok('POST', '/v1/responses', {
      'input': 'Weather in Riga?',
      'tools': [tool],
    });
    // The model's own template writes the functions, so they go as they are.
    expect(engine.requests.last.tools!.single['function']['name'], 'weather');
    final output = r['output'] as List;
    expect([for (final o in output) o['type']], ['message', 'function_call']);
    expect(output[0]['content'][0]['text'], 'Let me see.');
    expect(output[1]['name'], 'weather');
    expect(jsonDecode(output[1]['arguments'] as String), {'city': 'Riga'});

    engine.script = ['Sunny.'];
    await ok('POST', '/v1/responses', {
      'previous_response_id': r['id'],
      'input': [
        {
          'type': 'function_call_output',
          'call_id': output[1]['call_id'],
          'output': '{"sky":"clear"}',
        },
      ],
      'tools': [tool],
      'tool_choice': 'none',
    });
    expect(turns().map((t) => t.$1), ['user', 'assistant', 'tool']);
    expect(engine.requests.last.tools, isNull);
    final sent = engine.requests.last.conversation!;
    expect(sent[1]['content'], 'Let me see.');
    expect(sent[1]['tool_calls'][0]['function'], {
      'name': 'weather',
      'arguments': '{"city":"Riga"}',
    });
    expect(sent[2]['tool_call_id'], output[1]['call_id']);
    expect(sent[2]['content'], '{"sky":"clear"}');
  });

  test('sampling, effort and token counts pass through', () async {
    await ok('POST', '/v1/responses', {
      'input': 'Hi',
      'reasoning': {'effort': 'none'},
      'top_k': 5,
      'seed': 7,
    });
    expect(engine.requests.last.disableThinking, true);
    expect(engine.requests.last.sampling, {'top_k': 5, 'seed': 7});
    await ok('POST', '/v1/responses', {
      'input': 'Hi',
      'reasoning': {'effort': 'xhigh'},
    });
    expect(engine.requests.last.disableThinking, false);
    final count = await ok('POST', '/v1/responses/input_tokens', {
      'input': 'Hello there',
    });
    expect(count['input_tokens'], greaterThan(0));
  });

  test('the stream sends typed, numbered events that add up', () async {
    engine.embryo = true;
    engine.script = [
      '<thi', 'nk>\nLet ', 'me think.', '\n</think', '>\n\nThe answer', //
      ' is <', ' 5.\n<tool_call>{"name": "f", ', '"arguments": {}}</tool_call>',
    ];
    final (status, text) = await send('POST', '/v1/responses', {
      'input': 'hi',
      'stream': true,
    });
    expect(status, 200);
    final events = [
      for (final block in text.trim().split('\n\n'))
        (
          block.split('\n').first.substring('event: '.length),
          jsonDecode(block.split('\n').last.substring('data: '.length)) as Json,
        ),
    ];
    for (final (i, (name, data)) in events.indexed) {
      expect(data['type'], name);
      expect(data['sequence_number'], i);
    }
    final names = [for (final e in events) e.$1];
    expect(names.take(4), [
      'response.created',
      'response.in_progress',
      'response.output_item.added',
      'response.content_part.added',
    ]);
    expect(names.last, 'response.completed');
    String joined(String type) => [
      for (final (name, data) in events)
        if (name == type) data['delta'],
    ].join();
    expect(joined('response.reasoning_text.delta'), 'Let me think.');
    expect(joined('response.output_text.delta'), 'The answer is < 5.');
    final done = [
      for (final (name, data) in events)
        if (name == 'response.output_item.done') data['item'],
    ];
    final output = events.last.$2['response']['output'] as List;
    expect(output, done);
    expect([for (final o in output) o['type']], [
      'reasoning',
      'message',
      'function_call',
    ]);
    expect(output[1]['content'][0]['text'], 'The answer is < 5.');
    expect([
      for (final (name, data) in events)
        if (name == 'response.output_item.added') data['output_index'],
    ], [0, 1, 2]);
    expect(text, isNot(contains('tool_call>')));
  });

  test('a failed stream says so in the stream', () async {
    engine.fail = true;
    final (status, text) = await send('POST', '/v1/responses', {
      'input': 'hi',
      'stream': true,
    });
    expect(status, 200);
    expect(text, contains('event: response.failed'));
    expect(text, isNot(contains('native secret')));
  });

  test('a background response is polled, and can be cancelled', () async {
    final r = await ok('POST', '/v1/responses', {
      'input': 'hi',
      'background': true,
    });
    expect(r['status'], 'in_progress');
    Future<Json> settled(String id) async {
      for (var i = 0; i < 200; i++) {
        final now = await ok('GET', '/v1/responses/$id');
        if (now['status'] != 'in_progress') return now;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('still running');
    }

    final done = await settled(r['id'] as String);
    expect(done['status'], 'completed');
    expect(done['output'][0]['content'][0]['text'], 'OK');
    expect(
      await refused(400, '/v1/responses/${r['id']}/cancel', const {}),
      contains('terminal status'),
    );

    engine.gate = Completer<void>();
    final running = await ok('POST', '/v1/responses', {
      'input': 'long',
      'background': true,
    });
    final waiting = await ok('POST', '/v1/responses', {
      'input': 'later',
      'background': true,
    });
    final calls = engine.requests.length;
    for (final id in [waiting['id'], running['id']]) {
      expect(
        (await ok('POST', '/v1/responses/$id/cancel'))['status'],
        'cancelled',
      );
    }
    expect(engine.cancels, 1);
    // The queue is free again, and the cancelled one never ran.
    engine.gate = null;
    await ok('POST', '/v1/responses', {'input': 'next'});
    expect(engine.requests.length, lessThanOrEqualTo(calls + 2));
    expect(turns().last.$2, 'next');
    expect(
      engine.requests.map((r) => r.messages.last.content),
      isNot(contains('later')),
    );
  });

  test('text.format asks for JSON in this answer only', () async {
    final r = await ok('POST', '/v1/responses', {
      'input': 'Paris',
      'text': {
        'format': {
          'type': 'json_schema',
          'name': 'city',
          'schema': {'type': 'object'},
        },
      },
    });
    expect(turns().first.$2, contains('JSON Schema "city"'));
    await ok('POST', '/v1/responses', {
      'input': 'Rome',
      'previous_response_id': r['id'],
    });
    expect(turns().first, ('user', 'Paris'));
  });

  test('input_tokens counts without generating', () async {
    final r = await ok('POST', '/v1/responses/input_tokens', {
      'input': 'twelve chars',
    });
    expect(r, {'object': 'response.input_tokens', 'input_tokens': 3});
    expect(engine.requests, isEmpty);
  });

  test('what this server cannot do is refused before generation', () async {
    for (final (body, message) in [
      (<String, dynamic>{}, 'must not be empty'),
      ({'input': 5}, 'string or an array'),
      ({'input': 'x', 'tools': [{'type': 'web_search'}]}, 'web_search'),
      ({'input': 'x', 'stream': true, 'background': true}, 'stream=true'),
      ({'input': 'x', 'max_output_tokens': 0}, 'positive integer'),
      ({'input': 'x', 'tool_choice': 'maybe'}, 'tool_choice'),
      (
        {'input': 'x', 'conversation': 'c', 'previous_response_id': 'r'},
        'both',
      ),
      (
        {
          'input': [
            {
              'role': 'user',
              'content': [
                {'type': 'input_image', 'image_url': 'data:'},
              ],
            },
          ],
        },
        'only text',
      ),
    ]) {
      expect(await refused(400, '/v1/responses', body), contains(message));
    }
    expect(
      await refused(404, '/v1/responses', {'input': 'x', 'model': 'other'}),
      contains('does not exist'),
    );
    expect(engine.requests, isEmpty);
  });

  test('the store drops the oldest by count and by size', () {
    StoredResponse entry(String id, {int size = 0, String? status}) =>
        StoredResponse(
          response: {
            'id': id,
            'text': 'x' * size,
            'status': status ?? 'completed',
          },
        );
    final byCount = ResponseStore(maxResponses: 2);
    for (final id in ['a', 'b', 'c']) {
      byCount.putResponse(entry(id));
    }
    expect(byCount.response('a'), isNull);
    expect(byCount.response('c'), isNotNull);

    final bySize = ResponseStore(maxBytes: 1000)
      ..putResponse(entry('run', size: 400, status: 'in_progress'))
      ..putResponse(entry('old', size: 400))
      ..putResponse(entry('big', size: 5000));
    expect(bySize.response('old'), isNull);
    expect(bySize.response('run'), isNotNull, reason: 'still being written');
    expect(bySize.response('big'), isNotNull, reason: 'just written');
  });
}

class _Engine extends InferenceEngine {
  List<String> script = const ['OK'];
  bool fail = false;
  bool embryo = false;
  int cancels = 0;
  Completer<void>? gate;
  final requests = <GenerationRequest>[];

  @override
  bool get isAvailable => true;
  @override
  String get name => 'fake';
  @override
  LocalModel? get loadedModel => LocalModel(
    id: 'test-model',
    filePath: '/tmp/test.cmf',
    sizeBytes: 1,
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
    meta: CmfMetadata(
      version: 2,
      archName: embryo ? 'cortiq_embryo' : 'test',
      quantType: 'F16',
      numLayers: 1,
      hiddenSize: 4,
      vocabSize: 4,
      contextLength: 128,
      tensorCount: 1,
      hasVocab: true,
      hasChatTemplate: true,
      eosTokenIds: const [0],
      tasks: const [],
      requiredFeatures: 1,
    ),
  );

  @override
  Stream<GenerationEvent> generate(GenerationRequest request) async* {
    requests.add(request);
    if (fail) throw StateError('native secret');
    for (final delta in script) {
      yield GenerationEvent(delta: delta);
      await gate?.future;
    }
    yield const GenerationEvent(
      done: true,
      stats: GenerationStats(
        promptTokens: 1,
        completionTokens: 2,
        tokensPerSecond: 10,
        latencyMs: 1,
        finishReason: 'stop',
      ),
    );
  }

  @override
  Future<void> loadModel(
    LocalModel model, {
    int threads = 0,
    String engineFlags = '',
  }) async {}
  @override
  Future<void> unload() async {}
  @override
  void cancel() {
    cancels++;
    final waiting = gate;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }
}
