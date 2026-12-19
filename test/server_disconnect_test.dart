import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/services/cmf_server.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Clients that leave in the middle of a stream.
void main() {
  late _SlowEngine engine;
  late CmfServer server;

  setUp(() async {
    engine = _SlowEngine();
    server = CmfServer(engine: engine);
    await server.start(port: 0);
  });

  tearDown(() => server.stop());

  Future<Socket> open(String path, Map<String, dynamic> body) async {
    final socket = await Socket.connect('127.0.0.1', server.port!);
    final data = utf8.encode(jsonEncode(body));
    socket.add(
      utf8.encode(
        'POST $path HTTP/1.1\r\nHost: x\r\nContent-Type: application/json\r\n'
        'Content-Length: ${data.length}\r\n\r\n',
      ),
    );
    socket.add(data);
    await socket.flush();
    return socket;
  }

  const chat = {
    'messages': [
      {'role': 'user', 'content': 'hello'},
    ],
  };

  for (final (path, body) in [
    ('/v1/chat/completions', {...chat, 'stream': true}),
    ('/v1/responses', {'input': 'hello', 'stream': true}),
    ('/v1/chat/completions', chat),
    ('/v1/responses', {'input': 'hello'}),
  ]) {
    final kind = body['stream'] == true ? 'stream' : 'whole reply';
    for (final hard in [true, false]) {
      test('$path: a client that left a $kind holds nobody up '
          '(${hard ? 'reset' : 'closed'})', () async {
        // An orderly close looks the same as a client that only finished
        // sending, so a whole reply is written to its end.
        final stops = hard || body['stream'] == true;
        if (!stops) engine.length = 200;
        final socket = await open(path, body);
        final sub = socket.listen((_) {}, onError: (_) {});
        while (engine.emitted < 5) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        if (hard) {
          socket.setRawOption(
            // SO_LINGER {1, 0}: the close is a reset.
            RawSocketOption(
              RawSocketOption.levelSocket,
              Platform.isMacOS ? 0x80 : 13,
              // ignore: prefer_const_constructors
              _linger,
            ),
          );
          sub.pause();
        }
        socket.destroy();

        final client = HttpClient();
        final req = await client.postUrl(
          Uri.parse('http://127.0.0.1:${server.port}/v1/chat/completions'),
        );
        req.headers.contentType = ContentType.json;
        engine.length = 3;
        req.write(jsonEncode(chat));
        final res = await req.close().timeout(const Duration(seconds: 10));
        expect(res.statusCode, 200);
        expect(await utf8.decodeStream(res), contains('word word word'));
        client.close(force: true);
        expect(engine.emitted, lessThan(1000), reason: 'it went on writing');
      });
    }
  }
}

final _linger = (() {
  final data = ByteData(8)
    ..setInt32(0, 1, Endian.host)
    ..setInt32(4, 0, Endian.host);
  return data.buffer.asUint8List();
})();

class _SlowEngine extends InferenceEngine {
  int length = 4000;
  int emitted = 0;
  bool _cancelled = false;

  @override
  void setGpu(bool enable) {}
  @override
  bool get isAvailable => true;
  @override
  String get name => 'slow';
  @override
  LocalModel? get loadedModel => LocalModel(
    id: 'test-model',
    filePath: '/tmp/test.cmf',
    sizeBytes: 1,
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  @override
  Stream<GenerationEvent> generate(GenerationRequest request) {
    final out = StreamController<GenerationEvent>();
    final n = length;
    _cancelled = false;
    () async {
      var i = 0;
      for (; i < n && !_cancelled; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
        out.add(const GenerationEvent(delta: 'word '));
        emitted++;
      }
      out.add(
        GenerationEvent(
          done: true,
          stats: GenerationStats(
            promptTokens: 1,
            completionTokens: i,
            tokensPerSecond: 10,
            latencyMs: 1,
            finishReason: _cancelled ? 'cancelled' : 'stop',
          ),
        ),
      );
      unawaited(out.close());
    }();
    return out.stream;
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
  void cancel() => _cancelled = true;
}
