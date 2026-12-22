import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/cmf_metadata.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/models/server.dart';
import 'package:cmf_mobile/data/services/cmf_server.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _FakeEngine engine;
  late CmfServer server;
  late HttpClient client;

  setUp(() async {
    engine = _FakeEngine();
    server = CmfServer(engine: engine);
    await server.start(port: 0);
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<_Response> request(String method, String path, {String? body}) async {
    final req = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${server.port}$path'),
    );
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(body));
    }
    final res = await req.close();
    return _Response(res.statusCode, res.headers, await utf8.decodeStream(res));
  }

  test(
    'a streamed call is a tool_calls delta, the reasoning is apart',
    () async {
      engine.script = const [
        '<think>\nUse `get_w',
        'eather`.\n</th',
        'ink>\n<tool_',
        'call>\n{"name": "get_weather", "arguments": {"city": "Paris"}}\n',
        '</tool_call>',
      ];
      final res = await request(
        'POST',
        '/v1/chat/completions',
        body: jsonEncode({
          'messages': [
            {'role': 'user', 'content': 'Weather in Paris?'},
          ],
          'stream': true,
        }),
      );
      final choices = [
        for (final line in res.body.split('\n'))
          if (line.startsWith('data: {'))
            ((jsonDecode(line.substring(6)) as Map)['choices'] as List).single
                as Map,
      ];
      String joined(String key) =>
          choices.map((c) => (c['delta'] as Map)[key] ?? '').join();
      expect(joined('content'), isEmpty);
      expect(joined('reasoning_content').trim(), 'Use `get_weather`.');
      final call =
          (choices
                      .map((c) => (c['delta'] as Map)['tool_calls'])
                      .whereType<List>()
                      .single)
                  .single
              as Map;
      expect(call['index'], 0);
      expect(call['function'], {
        'name': 'get_weather',
        'arguments': '{"city":"Paris"}',
      });
      expect(choices.last['finish_reason'], 'tool_calls');
    },
  );

  Future<Map<String, dynamic>> chat(
    Map<String, dynamic> extra, {
    int status = 200,
  }) async {
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'hello'},
        ],
        ...extra,
      }),
    );
    expect(res.status, status, reason: res.body);
    return res.body.startsWith('{')
        ? jsonDecode(res.body) as Map<String, dynamic>
        : {'stream': res.body};
  }

  const weather = {
    'type': 'function',
    'function': {
      'name': 'get_weather',
      'parameters': {'type': 'object'},
    },
  };
  const volume = {
    'type': 'function',
    'function': {'name': 'set_volume'},
  };

  test('functions reach the engine as declared, tool_choice picks', () async {
    await chat({
      'tools': [weather, volume],
    });
    expect(engine.last!.tools, [weather, volume]);
    await chat({
      'tools': [weather, volume],
      'tool_choice': {
        'type': 'function',
        'function': {'name': 'set_volume'},
      },
    });
    expect(engine.last!.tools, [volume]);
    await chat({
      'tools': [weather],
      'tool_choice': 'none',
    });
    expect(engine.last!.tools, isNull);
    await chat({'tools': 'weather'}, status: 400);
    await chat({
      'tools': [weather],
      'tool_choice': {
        'function': {'name': 'other'},
      },
    }, status: 400);
  });

  test('the options of a request reach the sampler, checked', () async {
    await chat({
      'messages': [
        {'role': 'developer', 'content': 'Be brief.'},
        {'role': 'user', 'content': 'hello'},
      ],
      'max_completion_tokens': 9,
      'temperature': 0,
      'top_k': 3,
      'presence_penalty': 0.5,
      'reasoning_effort': 'off',
    });
    final r = engine.last!;
    expect(r.conversation!.first, {'role': 'system', 'content': 'Be brief.'});
    expect((r.maxTokens, r.disableThinking), (9, true));
    expect(r.sampling, {
      'top_k': 3,
      'presence_penalty': 0.5,
      'repetition_penalty': 1.0,
    });
    await chat({'reasoning_effort': 'whatever'});
    expect(engine.last!.disableThinking, false);
    expect(engine.last!.maxTokens, 32, reason: 'a quarter of the context');
    for (final bad in [
      {'top_k': 1.5},
      {'min_p': 2},
      {'seed': 'x'},
      {'n': 2},
    ]) {
      await chat(bad, status: 400);
    }
  });

  test('response_format asks for JSON in the system turn', () async {
    await chat({
      'response_format': {
        'type': 'json_schema',
        'json_schema': {
          'name': 'city',
          'schema': {'type': 'object'},
        },
      },
    });
    final first = engine.last!.conversation!.first;
    expect(first['role'], 'system');
    expect(first['content'], contains('JSON Schema "city"'));
  });

  test('include_usage sends the counts in a last chunk of their own', () async {
    final res = await chat({
      'stream': true,
      'stream_options': {'include_usage': true},
    });
    final chunks = [
      for (final line in (res['stream'] as String).split('\n'))
        if (line.startsWith('data: {')) jsonDecode(line.substring(6)) as Map,
    ];
    expect(chunks.last['choices'], isEmpty);
    expect(chunks.last['usage']['total_tokens'], 3);
    expect(chunks.where((c) => c['usage'] != null), hasLength(1));
  });

  test('a request the template refuses is a 400, streamed too', () async {
    engine
      ..fail = true
      ..error =
          "generate: the model's chat template cannot render this request: x";
    for (final stream in [false, true]) {
      final body = await chat({'stream': stream}, status: 400);
      expect(body['error']['message'], startsWith("the model's chat template"));
    }
    engine.error = 'native secret';
    final body = await chat({'stream': true}, status: 500);
    expect(body['error']['message'], 'Internal server error');
  });

  test('a model is listed with the sizes agents plan by', () async {
    final res = await request('GET', '/v1/models/test-model');
    final model = jsonDecode(res.body) as Map;
    expect(model['context_length'], 128);
    expect(model['max_output_tokens'], 32);
    expect((await request('GET', '/v1/models/none')).status, 404);
    expect((await request('GET', '/health')).status, 200);
  });

  test('stopping the server cancels only its own generation', () async {
    await request('GET', '/healthz');
    await server.stop();
    expect(engine.cancels, 0, reason: 'the chat may be writing a reply');

    await server.start(port: 0);
    engine.gate = Completer<void>();
    final pending = request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'hello'},
        ],
      }),
    ).then<void>((_) {}, onError: (_) {});
    while (engine.calls == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await server.stop();
    expect(engine.cancels, 1);
    await pending;
  });

  test(
    'generation usage reaches the live counters the server screen reads',
    () async {
      expect(server.stats.completionTokens, 0);

    final events = <ServerRequestRecord>[];
    final sub = server.onRequest.listen(events.add);

    await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'model': 'test-model',
        'messages': [
          {'role': 'user', 'content': 'hello'},
        ],
        'max_tokens': 2,
      }),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();

    // The Server screen rebuilds from onRequest and then reads stats, so the
    // usage has to be booked before the record is emitted — otherwise the
    // counters stay at zero until some later request happens to refresh them.
    expect(events, isNotEmpty, reason: 'no request record was emitted');
    expect(events.single.completionTokens, 2);
    expect(server.stats.requests, 1);
    expect(server.stats.completionTokens, 2);
    expect(server.stats.tokensPerSecondEma, greaterThan(0));
  });

  test('chat completion validates model and reports length', () async {
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'model': 'test-model',
        'messages': [
          {'role': 'user', 'content': 'hello'},
        ],
        'max_tokens': 2,
      }),
    );

    expect(res.status, 200);
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    expect(json['model'], 'test-model');
    expect(json['choices'][0]['message']['content'], 'OK');
    expect(json['choices'][0]['finish_reason'], 'length');
    expect(json['usage']['completion_tokens'], 2);
  });

  test('malformed JSON is a safe 400 and is counted in stats', () async {
    final res = await request('POST', '/v1/chat/completions', body: '{bad');

    expect(res.status, 400);
    final error = (jsonDecode(res.body) as Map)['error'] as Map;
    expect(error['code'], 'invalid_json');
    expect(error['message'], 'Invalid JSON in request body');
    expect(res.body, isNot(contains('FormatException')));
    expect(server.stats.errors, 1);
    expect(server.requestLog.single.statusCode, 400);
  });

  test('empty messages is a safe 400', () async {
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({'model': 'test-model', 'messages': []}),
    );

    expect(res.status, 400);
    final error = (jsonDecode(res.body) as Map)['error'] as Map;
    expect(error['code'], 'invalid_messages');
    expect(error['param'], 'messages');
    expect(res.body, isNot(contains('Bad state')));
  });

  test('unknown model and task are rejected before generation', () async {
    final wrongModel = await request(
      'POST',
      '/v1/completions',
      body: jsonEncode({'model': 'missing', 'prompt': 'hello'}),
    );
    expect(wrongModel.status, 404);
    expect(
      (jsonDecode(wrongModel.body) as Map)['error']['code'],
      'model_not_found',
    );

    final wrongTask = await request(
      'POST',
      '/v1/cortiq/switch',
      body: jsonEncode({'task': 'missing'}),
    );
    expect(wrongTask.status, 400);
    expect(
      (jsonDecode(wrongTask.body) as Map)['error']['code'],
      'task_not_found',
    );
    expect(engine.calls, 0);
  });

  test('CORS preflight advertises supported methods', () async {
    final res = await request('OPTIONS', '/v1/chat/completions');

    expect(res.status, 204);
    expect(res.headers.value('access-control-allow-methods'), contains('POST'));
  });

  test('stop sequence trims output, cancels engine, finish_reason=stop',
      () async {
    engine.script = [
      'Hello ',
      'wor',
      'ld EN',
      'D tail that must not appear',
    ];
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'hi'},
        ],
        'stop': ['END'],
      }),
    );

    expect(res.status, 200);
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    expect(json['choices'][0]['message']['content'], 'Hello world ');
    expect(json['choices'][0]['finish_reason'], 'stop');
    expect(engine.cancels, 1);
  });

  test('without a stop match the held-back tail is flushed', () async {
    engine.script = ['Hello ', 'world'];
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'hi'},
        ],
        'stop': 'NEVERMATCHES',
      }),
    );

    expect(res.status, 200);
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    expect(json['choices'][0]['message']['content'], 'Hello world');
  });

  test('invalid stop parameter is a safe 400', () async {
    final res = await request(
      'POST',
      '/v1/chat/completions',
      body: jsonEncode({
        'messages': [
          {'role': 'user', 'content': 'hi'},
        ],
        'stop': 123,
      }),
    );

    expect(res.status, 400);
    final error = (jsonDecode(res.body) as Map)['error'] as Map;
    expect(error['param'], 'stop');
    expect(engine.calls, 0);
  });

  test(
    'internal generation errors do not leak implementation details',
    () async {
      engine.fail = true;
      final res = await request(
        'POST',
        '/v1/completions',
        body: jsonEncode({'model': 'test-model', 'prompt': 'hello'}),
      );

      expect(res.status, 500);
      final error = (jsonDecode(res.body) as Map)['error'] as Map;
      expect(error['code'], 'internal_error');
      expect(error['message'], 'Internal server error');
      expect(res.body, isNot(contains('native secret')));
    },
  );
}

class _Response {
  const _Response(this.status, this.headers, this.body);

  final int status;
  final HttpHeaders headers;
  final String body;
}

class _FakeEngine extends InferenceEngine {
  bool fail = false;
  String error = 'native secret';
  GenerationRequest? last;
  int calls = 0;
  int cancels = 0;

  /// Holds a generation back until it is cancelled.
  Completer<void>? gate;

  /// Deltas emitted per generation (tests override for multi-token output).
  List<String> script = const ['OK'];

  @override
  void setGpu(bool enable) {}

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
    meta: const CmfMetadata(
      version: 2,
      archName: 'test',
      quantType: 'F16',
      numLayers: 1,
      hiddenSize: 4,
      vocabSize: 4,
      contextLength: 128,
      tensorCount: 1,
      hasVocab: true,
      hasChatTemplate: true,
      eosTokenIds: [0],
      tasks: ['code'],
      requiredFeatures: 1,
    ),
  );

  @override
  Stream<GenerationEvent> generate(GenerationRequest request) async* {
    calls++;
    last = request;
    if (fail) throw StateError(error);
    await gate?.future;
    for (final delta in script) {
      yield GenerationEvent(delta: delta);
    }
    yield const GenerationEvent(
      done: true,
      stats: GenerationStats(
        promptTokens: 1,
        completionTokens: 2,
        tokensPerSecond: 10,
        latencyMs: 1,
        finishReason: 'stop',
        taskUsed: 'general',
      ),
    );
  }

  @override
  bool? get gpuBackendAvailable => null;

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
    if (gate case final gate? when !gate.isCompleted) gate.complete();
  }
}
