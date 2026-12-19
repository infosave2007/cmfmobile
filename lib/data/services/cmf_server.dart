import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:network_info_plus/network_info_plus.dart';

import '../../core/util/reasoning.dart';
import '../../core/util/tool_steps.dart';
import '../models/chat.dart';
import '../models/local_model.dart';
import '../models/server.dart';
import 'inference/demo_engine.dart';
import 'inference/inference_engine.dart';
import 'responses_api.dart';

/// The CMF protocol server running on the phone.
///
/// Implements the same HTTP surface as `cortiq serve` (cmfpublic):
///   POST /v1/chat/completions   (JSON + SSE streaming)
///   POST /v1/completions
///   POST /v1/responses, /v1/responses/input_tokens, /v1/responses/{id}/cancel
///   GET, DELETE /v1/responses/{id};  GET /v1/responses/{id}/input_items
///   POST /v1/conversations;  GET, DELETE /v1/conversations/{id}
///   GET  /v1/conversations/{id}/items
///   GET  /v1/models
///   GET  /v1/cortiq/status
///   GET  /v1/cortiq/masks
///   POST /v1/cortiq/switch
///   GET  /healthz
///
/// Mobile addition: optional Bearer-token auth (the desktop server is
/// local-first and unauthenticated; a phone on Wi-Fi should be able to
/// require a token).
class CmfServer {
  CmfServer({required this.engine});

  final InferenceEngine engine;

  HttpServer? _http;
  DateTime? _startedAt;
  String _activeTask = 'general';
  int _tokensGenerated = 0;

  // Decodes are serialized, like `cortiq serve --slots 1`.
  Future<void> _decodeQueue = Future.value();
  int _queuedDecodes = 0;
  int _queuedDecisions = 0;

  final _responses = ResponseStore();

  /// The background response being decoded now, to cancel the right one.
  String? _decodingResponse;

  /// Cap on requests waiting for the single decode slot; beyond it clients
  /// get 429 instead of an unbounded queue on a phone.
  static const int _maxQueuedDecodes = 8;

  /// Request bodies larger than this are rejected with 413 — a LAN-exposed
  /// server must not buffer arbitrary payloads into RAM.
  static const int _maxBodyBytes = 8 * 1024 * 1024;

  /// A generation that emits nothing for this long is considered stalled:
  /// it gets cancelled and the response finishes with what was produced.
  static const Duration _generationStallTimeout = Duration(minutes: 5);

  static const Duration _clientCheck = Duration(milliseconds: 200);

  /// A client that is there but takes nothing.
  static const Duration _writeTimeout = Duration(seconds: 30);

  final ServerStats stats = ServerStats();
  final List<ServerRequestRecord> requestLog = [];
  final _logController = StreamController<ServerRequestRecord>.broadcast();

  Stream<ServerRequestRecord> get onRequest => _logController.stream;
  bool get isRunning => _http != null;
  int? get port => _http?.port;
  DateTime? get startedAt => _startedAt;

  String? authToken; // null/empty = no auth

  Future<void> start({required int port, String? token}) async {
    if (_http != null) return;
    authToken = (token == null || token.isEmpty) ? null : token;
    _http = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _startedAt = DateTime.now();
    _tokensGenerated = 0;
    _http!.listen(_dispatch, onError: (_) {});
  }

  Future<void> stop() async {
    final server = _http;
    if (server == null) return;
    _http = null;
    _startedAt = null;
    // Let an in-flight decode wind down instead of cutting its socket:
    // ask the engine to stop, give the queue a moment to drain, then close
    // (force, to also drop idle keep-alive connections). Only a request of
    // the server is stopped: the chat shares the engine, and a cancel with
    // nothing running would end its next reply before the first word.
    if (_queuedDecodes > 0) engine.cancel();
    try {
      await _decodeQueue.timeout(const Duration(seconds: 5));
    } catch (_) {}
    await server.close(force: true);
    _responses.clear();
  }

  /// LAN URLs clients can use (Wi-Fi IP first, then any other interface).
  Future<List<String>> serverUrls() async {
    final p = port;
    if (p == null) return const [];
    final urls = <String>[];
    final wifi = await NetworkInfo().getWifiIP();
    if (wifi != null && wifi.isNotEmpty) urls.add('http://$wifi:$p');
    for (final iface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    )) {
      for (final addr in iface.addresses) {
        final url = 'http://${addr.address}:$p';
        if (!urls.contains(url)) urls.add(url);
      }
    }
    return urls;
  }

  Future<void> _dispatch(HttpRequest req) async {
    final sw = Stopwatch()..start();
    var status = HttpStatus.ok;
    var promptTokens = 0, completionTokens = 0;
    try {
      req.response.headers.set('Access-Control-Allow-Origin', '*');
      req.response.headers.set(
        'Access-Control-Allow-Headers',
        'Authorization, Content-Type',
      );
      req.response.headers.set(
        'Access-Control-Allow-Methods',
        'GET, POST, DELETE, OPTIONS',
      );
      if (req.method == 'OPTIONS') {
        status = HttpStatus.noContent;
        req.response.statusCode = status;
        await _close(req.response);
        return;
      }

      final path = req.uri.path;
      if (authToken != null && path != '/healthz') {
        final auth = req.headers.value(HttpHeaders.authorizationHeader);
        if (!_constantTimeEquals(auth ?? '', 'Bearer $authToken')) {
          status = HttpStatus.unauthorized;
          await _json(req, status, {
            'error': {'message': 'invalid or missing bearer token'},
          });
          return;
        }
      }

      if (path == '/v1/decide' ||
          path == '/v1/decisions' ||
          path == '/api/alpha/decisions' ||
          path == '/v1/skills' ||
          path.startsWith('/v1/skills/')) {
        await _handleDecision(req);
        status = req.response.statusCode;
        return;
      }
      if (path == '/v1/responses' ||
          path.startsWith('/v1/responses/') ||
          path == '/v1/conversations' ||
          path.startsWith('/v1/conversations/')) {
        final usage = await _handleResponses(req);
        promptTokens = usage.$1;
        completionTokens = usage.$2;
        status = req.response.statusCode;
        return;
      }
      switch ((req.method, path)) {
        case ('GET', '/healthz'):
          await _json(req, 200, {'status': 'ok'});
        case ('GET', '/v1/models'):
          await _handleModels(req);
        case ('GET', '/v1/cortiq/status'):
          await _handleStatus(req);
        case ('GET', '/v1/cortiq/masks'):
          await _handleMasks(req);
        case ('POST', '/v1/cortiq/switch'):
          await _handleSwitch(req);
        case ('POST', '/v1/chat/completions'):
          final usage = await _handleChat(req, chatMode: true);
          promptTokens = usage.$1;
          completionTokens = usage.$2;
        case ('POST', '/v1/completions'):
          final usage = await _handleChat(req, chatMode: false);
          promptTokens = usage.$1;
          completionTokens = usage.$2;
        default:
          status = HttpStatus.notFound;
          await _json(req, status, {
            'error': {'message': 'not found: ${req.method} $path'},
          });
      }
      status = req.response.statusCode;
    } on ResponsesException catch (e) {
      status = e.status;
      try {
        await _error(
          req,
          e.status,
          e.message,
          param: e.param,
          code: e.status == 404 ? 'not_found' : 'invalid_request',
        );
      } catch (_) {}
    } on _ApiException catch (e) {
      status = e.status;
      try {
        await _error(req, e.status, e.message, param: e.param, code: e.code);
      } catch (_) {}
    } catch (e) {
      status = HttpStatus.internalServerError;
      try {
        await _error(
          req,
          status,
          'Internal server error',
          code: 'internal_error',
        );
      } catch (_) {}
    } finally {
      sw.stop();
      stats.requests++;
      if (status >= 400) stats.errors++;
      final record = ServerRequestRecord(
        timestamp: DateTime.now(),
        method: req.method,
        path: req.uri.path,
        statusCode: status,
        latencyMs: sw.elapsedMilliseconds,
        remote: req.connectionInfo?.remoteAddress.address ?? '',
        promptTokens: promptTokens,
        completionTokens: completionTokens,
      );
      requestLog.insert(0, record);
      if (requestLog.length > 100) requestLog.removeLast();
      _logController.add(record);
    }
  }

  Future<void> _json(HttpRequest req, int status, Object body) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType(
      'application',
      'json',
      charset: 'utf-8',
    );
    req.response.write(jsonEncode(body));
    await _close(req.response);
  }

  /// Waits for [write] to reach the client; false when there is none left.
  /// `dart:io` keeps quiet about a client that went away: `done` does not
  /// fire, and a `flush` or `close` under way never ends. The queue would
  /// wait for it forever, and every later request with it.
  static Future<bool> _sent(HttpResponse response, Future<void> write) async {
    final left = Completer<bool>();
    final waited = Stopwatch()..start();
    final timer = Timer.periodic(_clientCheck, (_) {
      if (left.isCompleted) return;
      if (_gone(response) || waited.elapsed > _writeTimeout) {
        left.complete(false);
      }
    });
    try {
      return await Future.any([write.then((_) => true), left.future]);
    } catch (_) {
      return false;
    } finally {
      timer.cancel();
    }
  }

  static bool _gone(HttpResponse response) => response.connectionInfo == null;

  static Future<bool> _close(HttpResponse response) =>
      _sent(response, response.close());

  /// Sends what is written; throws when the client has left.
  static Future<void> _flush(HttpResponse response) async {
    if (!await _sent(response, response.flush())) {
      throw const SocketException('the client has left');
    }
  }

  Future<void> _error(
    HttpRequest req,
    int status,
    String message, {
    String? param,
    String? code,
  }) {
    return _json(req, status, {
      'error': {
        'message': message,
        'type': status >= 500 ? 'server_error' : 'invalid_request_error',
        'param': param,
        'code': code,
      },
    });
  }

  /// Compares the auth header against the expected value in constant time,
  /// so response latency leaks nothing about a partial token match.
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<Map<String, dynamic>> _readJsonObject(HttpRequest req) async {
    if (req.contentLength > _maxBodyBytes) {
      throw const _ApiException(
        413,
        'Request body too large',
        code: 'payload_too_large',
      );
    }
    final builder = BytesBuilder(copy: false);
    await for (final part in req) {
      builder.add(part);
      if (builder.length > _maxBodyBytes) {
        throw const _ApiException(
          413,
          'Request body too large',
          code: 'payload_too_large',
        );
      }
    }
    try {
      final decoded = jsonDecode(utf8.decode(builder.takeBytes()));
      if (decoded is! Map<String, dynamic>) {
        throw const _ApiException(
          400,
          'Request body must be a JSON object',
          code: 'invalid_json',
        );
      }
      return decoded;
    } on _ApiException {
      rethrow;
    } on FormatException {
      throw const _ApiException(
        400,
        'Invalid JSON in request body',
        code: 'invalid_json',
      );
    }
  }

  Future<void> _handleDecision(HttpRequest req) async {
    if (!engine.isDecisionModel) {
      throw const _ApiException(
        409,
        'Load a CMF Decision model first',
        code: 'decision_model_required',
      );
    }
    if (_queuedDecisions >= 8) {
      throw const _ApiException(
        429,
        'Decision queue is full',
        code: 'server_busy',
      );
    }
    _queuedDecisions++;
    try {
      final body = req.method == 'POST'
          ? await _readJsonObject(req)
          : <String, dynamic>{};
      final result = await engine.decisionRequest(
        req.method,
        req.uri.path,
        body,
      );
      await _json(req, result['status'] as int, result['body'] as Object);
    } finally {
      _queuedDecisions--;
    }
  }

  Future<void> _handleModels(HttpRequest req) async {
    if (engine.isDecisionModel) {
      await _handleDecision(req);
      return;
    }
    final model = engine.loadedModel;
    await _json(req, 200, {
      'object': 'list',
      'data': [
        if (model != null)
          {
            'id': model.id,
            'object': 'model',
            'created': model.modifiedAt.millisecondsSinceEpoch ~/ 1000,
            'owned_by': 'cortiq',
          },
      ],
    });
  }

  Future<void> _handleStatus(HttpRequest req) async {
    final uptime = _startedAt == null
        ? 0
        : DateTime.now().difference(_startedAt!).inSeconds;
    await _json(req, 200, {
      'active_task': _activeTask,
      'active_sparsity': 0.0,
      'active_layers': engine.loadedModel?.meta?.numLayers ?? 0,
      'execution_mode': 'Mobile { engine: ${engine.name} }',
      'tokens_generated': _tokensGenerated,
      'avg_tokens_per_sec': double.parse(
        stats.tokensPerSecondEma.toStringAsFixed(1),
      ),
      'uptime_seconds': uptime,
    });
  }

  Future<void> _handleMasks(HttpRequest req) async {
    final meta = engine.loadedModel?.meta;
    final tasks = meta?.tasks ?? const <String>[];
    await _json(req, 200, {
      'masks': [
        {
          'task_id': 0,
          'name': 'general',
          'sparsity': 0.0,
          'quality_score': null,
          'quality_metric': null,
          'active_layers': meta?.numLayers ?? 0,
          'active_neurons_avg': 0.0,
          'has_hot_pack': false,
        },
        for (var i = 0; i < tasks.length; i++)
          if (tasks[i] != 'general')
            {
              'task_id': i + 1,
              'name': tasks[i],
              'sparsity': null,
              'quality_score': null,
              'quality_metric': null,
              'active_layers': meta?.numLayers ?? 0,
              'active_neurons_avg': null,
              'has_hot_pack': false,
            },
      ],
    });
  }

  Future<void> _handleSwitch(HttpRequest req) async {
    final body = await _readJsonObject(req);
    final task = body['task'];
    if (task != null && task is! String) {
      throw const _ApiException(
        400,
        '"task" must be a string',
        param: 'task',
        code: 'invalid_type',
      );
    }
    if (task == null || task.isEmpty) {
      throw const _ApiException(
        400,
        'Missing required field: "task"',
        param: 'task',
        code: 'missing_required_parameter',
      );
    }
    final available = {'general', ...?engine.loadedModel?.meta?.tasks};
    if (!available.contains(task)) {
      throw _ApiException(
        400,
        'Unknown task: $task',
        param: 'task',
        code: 'task_not_found',
      );
    }
    _activeTask = task;
    await _json(req, 200, {'ok': true, 'task': task});
  }

  /// The model that answers, or the reason why none does.
  LocalModel _chatModel() {
    if (engine.isDecisionModel) {
      throw const _ApiException(
        409,
        'Use /v1/decide or /v1/decisions for this model',
        code: 'decision_model_loaded',
      );
    }
    final model = engine.loadedModel;
    if (model == null) {
      throw const _ApiException(
        503,
        'no model loaded on device',
        code: 'model_not_loaded',
      );
    }
    return model;
  }

  /// Returns (promptTokens, completionTokens) for the request log.
  Future<(int, int)> _handleChat(
    HttpRequest req, {
    required bool chatMode,
  }) async {
    final model = _chatModel();
    final body = await _readJsonObject(req);
    final (request, stops, stream) = _generationRequest(
      body,
      model,
      chatMode: chatMode,
    );
    final id = 'cmf-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final created = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return _inDecodeQueue(
      () => stream
          ? _streamResponse(req, request, stops, id, created, chatMode)
          : _fullResponse(req, request, stops, id, created, chatMode),
    );
  }

  /// A request body, checked: what to generate, where to stop, whether to
  /// stream it.
  (GenerationRequest, List<String>, bool) _generationRequest(
    Map<String, dynamic> body,
    LocalModel model, {
    required bool chatMode,
  }) {
    final requestedModel = body['model'];
    if (requestedModel != null && requestedModel is! String) {
      throw const _ApiException(
        400,
        '"model" must be a string',
        param: 'model',
        code: 'invalid_type',
      );
    }
    if (requestedModel != null && requestedModel != model.id) {
      throw _ApiException(
        404,
        'The model "$requestedModel" does not exist or is not loaded',
        param: 'model',
        code: 'model_not_found',
      );
    }

    final messages = <ChatMessage>[];
    if (chatMode) {
      final rawMessages = body['messages'];
      if (rawMessages is! List || rawMessages.isEmpty) {
        throw const _ApiException(
          400,
          '"messages" must be a non-empty array',
          param: 'messages',
          code: 'invalid_messages',
        );
      }
      for (final raw in rawMessages) {
        if (raw is! Map<String, dynamic>) {
          throw const _ApiException(
            400,
            'Each message must be a JSON object',
            param: 'messages',
            code: 'invalid_messages',
          );
        }
        final m = raw;
        final roleName = m['role'];
        final role = roleName is String
            ? ChatRole.values.asNameMap()[roleName]
            : null;
        if (role == null) {
          throw const _ApiException(
            400,
            'Message role must be system, user, assistant, or tool',
            param: 'messages.role',
            code: 'invalid_role',
          );
        }
        final content = m['content'];
        final calls = m['tool_calls'];
        final text = switch (content) {
          // An assistant turn that only called tools has no content.
          null when role == ChatRole.assistant && calls is List => '',
          String value => value,
          List parts =>
            parts
                .whereType<Map>()
                .map((p) {
                  final partText = p['text'];
                  return partText is String ? partText : '';
                })
                .join('\n'),
          _ => null,
        };
        if (text == null) {
          throw const _ApiException(
            400,
            'Message content must be a string or an array of text parts',
            param: 'messages.content',
            code: 'invalid_content',
          );
        }
        messages.add(
          ChatMessage(
            role: role,
            content: _toolTurn(role, text, calls, model),
          ),
        );
      }
      final tools = body['tools'];
      if (tools is List && tools.isNotEmpty && (model.meta?.isEmbryo ?? false)) {
        _offerTools(messages, tools);
      }
    } else {
      final prompt = body['prompt'];
      if (prompt is! String || prompt.isEmpty) {
        throw const _ApiException(
          400,
          '"prompt" must be a non-empty string',
          param: 'prompt',
          code: 'invalid_prompt',
        );
      }
      messages.add(ChatMessage(role: ChatRole.user, content: prompt));
    }

    final temperature = body['temperature'];
    if (temperature != null && temperature is! num) {
      throw const _ApiException(
        400,
        '"temperature" must be a number',
        param: 'temperature',
        code: 'invalid_type',
      );
    }
    final topP = body['top_p'];
    if (topP != null && topP is! num) {
      throw const _ApiException(
        400,
        '"top_p" must be a number',
        param: 'top_p',
        code: 'invalid_type',
      );
    }
    final maxTokens = body['max_tokens'];
    if (maxTokens != null && (maxTokens is! int || maxTokens <= 0)) {
      throw const _ApiException(
        400,
        '"max_tokens" must be a positive integer',
        param: 'max_tokens',
        code: 'invalid_value',
      );
    }
    final stopRaw = body['stop'];
    final stops = <String>[];
    if (stopRaw != null) {
      if (stopRaw is String) {
        if (stopRaw.isNotEmpty) stops.add(stopRaw);
      } else if (stopRaw is List &&
          stopRaw.isNotEmpty &&
          stopRaw.length <= 4 &&
          stopRaw.every((s) => s is String && s.isNotEmpty)) {
        stops.addAll(stopRaw.cast<String>());
      } else {
        throw const _ApiException(
          400,
          '"stop" must be a string or an array of up to 4 non-empty strings',
          param: 'stop',
          code: 'invalid_type',
        );
      }
    }
    final streamValue = body['stream'];
    if (streamValue != null && streamValue is! bool) {
      throw const _ApiException(
        400,
        '"stream" must be a boolean',
        param: 'stream',
        code: 'invalid_type',
      );
    }
    final cortiq = body['cortiq'];
    if (cortiq != null && cortiq is! Map) {
      throw const _ApiException(
        400,
        '"cortiq" must be an object',
        param: 'cortiq',
        code: 'invalid_type',
      );
    }
    final requestedTask = cortiq is Map ? cortiq['task'] : null;
    if (requestedTask != null && requestedTask is! String) {
      throw const _ApiException(
        400,
        '"cortiq.task" must be a string',
        param: 'cortiq.task',
        code: 'invalid_type',
      );
    }
    final task = requestedTask as String? ?? _activeTask;
    final availableTasks = {'general', ...?model.meta?.tasks};
    if (!availableTasks.contains(task)) {
      throw _ApiException(
        400,
        'Unknown task: $task',
        param: 'cortiq.task',
        code: 'task_not_found',
      );
    }
    final builtinTools = body['builtin_tools'];
    if (builtinTools != null && builtinTools is! bool) {
      throw const _ApiException(
        400,
        '"builtin_tools" must be a boolean',
        param: 'builtin_tools',
        code: 'invalid_type',
      );
    }
    // What the request leaves open is the file's to say, then the app's.
    final recommended = model.meta?.sampling ?? const <String, double>{};
    final request = GenerationRequest(
      messages: messages,
      temperature:
          (temperature as num?)?.toDouble() ??
          recommended['temperature'] ??
          0.7,
      topP: (topP as num?)?.toDouble() ?? recommended['top_p'] ?? 0.95,
      maxTokens: maxTokens as int? ?? 1024,
      task: task == 'general' ? null : task,
      raw: !chatMode,
      builtinTools: builtinTools as bool? ?? false,
    );
    return (request, stops, streamValue as bool? ?? false);
  }

  /// Runs [decode] when its turn comes: one at a time, with a bounded queue.
  Future<T> _inDecodeQueue<T>(Future<T> Function() decode) {
    if (_queuedDecodes >= _maxQueuedDecodes) {
      throw const _ApiException(
        429,
        'Server is busy, try again later',
        code: 'server_busy',
      );
    }
    _queuedDecodes++;
    final completer = Completer<T>();
    _decodeQueue = _decodeQueue.then((_) async {
      try {
        completer.complete(await decode());
      } catch (e) {
        completer.completeError(e);
      } finally {
        _queuedDecodes--;
      }
    });
    return completer.future;
  }

  // --- Responses API --------------------------------------------------------

  /// `/v1/responses` and `/v1/conversations`, as `cortiq serve` answers them.
  Future<(int, int)> _handleResponses(HttpRequest req) async {
    final parts = req.uri.pathSegments.skip(1).toList(); // without "v1"
    final id = parts.length > 1 ? parts[1] : '';
    final what = parts.length > 2 ? parts.skip(2).join('/') : '';
    switch ((req.method, parts.first, id, what)) {
      case ('POST', 'responses', '', ''):
        return _createResponse(req);
      case ('POST', 'responses', 'input_tokens', ''):
        final model = _chatModel();
        final parsed = await _readResponsesRequest(req);
        final (request, _, _) = _generationRequest(
          parsed.chatBody,
          model,
          chatMode: true,
        );
        await _json(req, 200, {
          'object': 'response.input_tokens',
          // The estimate that `usage` reports too: the runtime's ABI has no
          // tokenizer call.
          'input_tokens': request.messages.fold(
            0,
            (sum, m) => sum + DemoEngine.estimateTokens(m.content),
          ),
        });
      case ('GET', 'responses', _, ''):
        await _json(req, 200, _storedResponse(id).response);
      case ('DELETE', 'responses', _, ''):
        if (_storedResponse(id).running) _cancelResponse(id);
        _responses.deleteResponse(id);
        await _json(req, 200, {
          'id': id,
          'object': 'response',
          'deleted': true,
        });
      case ('GET', 'responses', _, 'input_items'):
        await _json(
          req,
          200,
          itemPage(_storedResponse(id).inputItems, req.uri.queryParameters),
        );
      case ('POST', 'responses', _, 'cancel'):
        final stored = _storedResponse(id);
        if (!stored.running) {
          throw ResponsesException(
            'cannot cancel response "$id" in terminal status '
            '"${stored.response['status']}"',
          );
        }
        _cancelResponse(id);
        await _json(req, 200, stored.response);
      case ('POST', 'conversations', '', ''):
        final body = await _readJsonObject(req);
        final items = body['items'];
        final empty = items == null || (items is List && items.isEmpty);
        final conversation = StoredConversation(
          metadata: body['metadata'] ?? const <String, dynamic>{},
          history: empty ? [] : translateInput(const [], null, items),
          items: empty ? [] : [...normalizeItems(items)],
        );
        _responses.putConversation(conversation);
        await _json(req, 200, conversation.toJson());
      case ('GET', 'conversations', _, '') when id.isNotEmpty:
        await _json(req, 200, _storedConversation(id).toJson());
      case ('DELETE', 'conversations', _, '') when id.isNotEmpty:
        _storedConversation(id);
        _responses.deleteConversation(id);
        await _json(req, 200, {
          'id': id,
          'object': 'conversation.deleted',
          'deleted': true,
        });
      case ('GET', 'conversations', _, 'items'):
        await _json(
          req,
          200,
          itemPage(_storedConversation(id).items, req.uri.queryParameters),
        );
      default:
        throw ResponsesException(
          'not found: ${req.method} ${req.uri.path}',
          status: 404,
        );
    }
    return (0, 0);
  }

  StoredResponse _storedResponse(String id) =>
      _responses.response(id) ??
      (throw ResponsesException('Response "$id" not found', status: 404));

  StoredConversation _storedConversation(String id) =>
      _responses.conversation(id) ??
      (throw ResponsesException('Conversation "$id" not found', status: 404));

  /// Stops a background response: the running one through the engine, a
  /// waiting one by its status, which its turn in the queue looks at.
  void _cancelResponse(String id) {
    final stored = _responses.response(id)!;
    stored.response = {...stored.response, 'status': 'cancelled'};
    if (_decodingResponse == id) engine.cancel();
  }

  Future<ResponsesRequest> _readResponsesRequest(HttpRequest req) async =>
      ResponsesRequest.parse(
        await _readJsonObject(req),
        _responses,
        defaultMaxTokens: 1024,
      );

  Future<(int, int)> _createResponse(HttpRequest req) async {
    final model = _chatModel();
    final parsed = await _readResponsesRequest(req);
    final (request, _, _) = _generationRequest(
      parsed.chatBody,
      model,
      chatMode: true,
    );

    if (parsed.background) {
      final running = parsed.response('in_progress', model: model.id);
      _responses.putResponse(
        StoredResponse(
          response: running,
          history: parsed.history,
          hadInstructions: parsed.hadInstructions,
          inputItems: parsed.inputItems,
        ),
      );
      unawaited(
        _inDecodeQueue(() => _decodeInBackground(parsed, request, model))
        // A full queue throws before anything runs; nobody waits here.
        .catchError((_) {}),
      );
      await _json(req, 200, running);
      return (0, 0);
    }
    return _inDecodeQueue(
      () => parsed.stream
          ? _streamEvents(req, parsed, request, model)
          : _wholeResponse(req, parsed, request, model),
    );
  }

  /// The finished `response` object of a reply that [writer] has closed.
  Map<String, dynamic> _finishedResponse(
    ResponsesRequest parsed,
    GenerationRequest request,
    LocalModel model,
    ResponseWriter writer,
    GenerationStats s, {
    bool cancelled = false,
  }) => parsed.response(
    cancelled
        ? 'cancelled'
        : !writer.hasCalls && _finishReason(s, request) == 'length'
        ? 'incomplete'
        : 'completed',
    model: model.id,
    output: writer.output,
    usage: (
      input: s.promptTokens,
      output: s.completionTokens,
      reasoning: writer.reasoningTokens(s.completionTokens),
    ),
    extra: _cortiqFields(s),
  );

  Future<(int, int)> _wholeResponse(
    HttpRequest req,
    ResponsesRequest parsed,
    GenerationRequest request,
    LocalModel model,
  ) async {
    final writer = ResponseWriter();
    final s = await _consumeGeneration(
      req,
      request,
      const [],
      (delta) async => writer.add(delta),
    );
    writer.close();
    _recordUsage(s);
    final response = _finishedResponse(parsed, request, model, writer, s);
    parsed.keep(_responses, response);
    await _json(req, 200, response);
    return (s.promptTokens, s.completionTokens);
  }

  Future<(int, int)> _streamEvents(
    HttpRequest req,
    ResponsesRequest parsed,
    GenerationRequest request,
    LocalModel model,
  ) async {
    _openEventStream(req);
    final writer = ResponseWriter(
      emit: (type, data) => _gone(req.response)
          ? null
          : req.response.write('event: $type\ndata: ${jsonEncode(data)}\n\n'),
    );
    final running = parsed.response('in_progress', model: model.id);
    writer
      ..event('response.created', {'response': running})
      ..event('response.in_progress', {'response': running});
    var usage = (0, 0);
    try {
      final s = await _consumeGeneration(req, request, const [], (delta) async {
        writer.add(delta);
        await _flush(req.response);
      });
      // Half a reply nobody has seen is not kept.
      if (_gone(req.response)) return (s.promptTokens, s.completionTokens);
      writer.close();
      _recordUsage(s);
      usage = (s.promptTokens, s.completionTokens);
      final response = _finishedResponse(parsed, request, model, writer, s);
      parsed.keep(_responses, response);
      writer.event('response.${response['status']}', {'response': response});
    } catch (_) {
      // The headers are out: the failure goes into the stream.
      writer.event('response.failed', {
        'response': parsed.response(
          'failed',
          model: model.id,
          output: writer.output,
          error: (code: 'server_error', message: 'generation failed'),
        ),
      });
    }
    await _close(req.response);
    return usage;
  }

  Future<void> _decodeInBackground(
    ResponsesRequest parsed,
    GenerationRequest request,
    LocalModel model,
  ) async {
    bool waited() => _responses.response(parsed.id)?.running ?? false;
    if (!waited()) return; // cancelled or deleted before its turn
    _decodingResponse = parsed.id;
    try {
      final writer = ResponseWriter();
      final s = await _consumeGeneration(
        null,
        request,
        const [],
        (delta) async => writer.add(delta),
      );
      _recordUsage(s);
      final stored = _responses.response(parsed.id);
      if (stored == null) return;
      final cancelled = !stored.running;
      writer.close(calls: !cancelled);
      final response = _finishedResponse(
        parsed,
        request,
        model,
        writer,
        s,
        cancelled: cancelled,
      );
      if (cancelled) {
        stored.response = response;
      } else {
        parsed.keep(_responses, response);
      }
    } catch (_) {
      _responses.response(parsed.id)?.response = parsed.response(
        'failed',
        model: model.id,
        error: (code: 'server_error', message: 'generation failed'),
      );
    } finally {
      _decodingResponse = null;
    }
  }

  /// Runs a generation, forwarding deltas to [onDelta]; cancels the engine
  /// when the client disconnects, the stream stalls, or a [stops] sequence
  /// appears in the output (which is then trimmed, OpenAI-style). Returns
  /// final stats. Without a [req] nobody waits for the reply, so nobody can
  /// leave either.
  Future<GenerationStats> _consumeGeneration(
    HttpRequest? req,
    GenerationRequest request,
    List<String> stops,
    Future<void> Function(String delta) onDelta,
  ) async {
    // Generating tokens nobody reads wastes battery.
    bool clientGone() => req != null && _gone(req.response);

    // Stop-sequence matching holds back the last maxStop-1 chars so a
    // sequence split across tokens is never partially emitted.
    var maxStop = 0;
    for (final s in stops) {
      if (s.length > maxStop) maxStop = s.length;
    }
    var acc = '';
    var emitted = 0;
    var stoppedBySequence = false;

    Future<bool> forward(String delta) async {
      try {
        await onDelta(delta);
        return true;
      } catch (_) {
        engine.cancel(); // the socket died mid-write
        return false;
      }
    }

    GenerationStats? stats0;
    final events = engine
        .generate(request)
        .timeout(
          _generationStallTimeout,
          onTimeout: (sink) {
            engine.cancel();
            sink.close();
          },
        );
    await for (final ev in events) {
      if (ev.done) {
        stats0 = ev.stats;
        break;
      }
      if (clientGone()) {
        engine.cancel();
        break;
      }
      // After a stop match we still drain to the done event for its stats —
      // the cancel flag ends the generation within a token.
      if (stoppedBySequence || ev.delta.isEmpty) continue;
      if (stops.isEmpty) {
        if (!await forward(ev.delta)) break;
        continue;
      }
      acc += ev.delta;
      var stopPos = -1;
      for (final s in stops) {
        final p = acc.indexOf(s, emitted);
        if (p >= 0 && (stopPos < 0 || p < stopPos)) stopPos = p;
      }
      if (stopPos >= 0) {
        if (stopPos > emitted) {
          await forward(acc.substring(emitted, stopPos));
          emitted = stopPos;
        }
        stoppedBySequence = true;
        engine.cancel();
        continue;
      }
      final safe = acc.length - (maxStop - 1);
      if (safe > emitted) {
        final chunk = acc.substring(emitted, safe);
        emitted = safe;
        if (!await forward(chunk)) break;
      }
    }
    if (stops.isNotEmpty && !stoppedBySequence && emitted < acc.length) {
      // Flush the held-back tail: generation ended without a stop match.
      await forward(acc.substring(emitted));
    }
    final s =
        stats0 ??
        const GenerationStats(
          promptTokens: 0,
          completionTokens: 0,
          tokensPerSecond: 0,
          latencyMs: 0,
        );
    if (!stoppedBySequence) return s;
    // The engine saw a cancel; to the client this is a clean stop.
    return GenerationStats(
      promptTokens: s.promptTokens,
      completionTokens: s.completionTokens,
      tokensPerSecond: s.tokensPerSecond,
      latencyMs: s.latencyMs,
      finishReason: 'stop',
      taskUsed: s.taskUsed,
      recordId: s.recordId,
      firstTokenMs: s.firstTokenMs,
      route: s.route,
      tools: s.tools,
    );
  }

  /// A turn of a tool conversation as Embryo reads it: its template prints
  /// the content as it is, so the call and response tags go in here. Other
  /// models get the text unchanged; their templates have tags of their own.
  static String _toolTurn(
    ChatRole role,
    String text,
    Object? calls,
    LocalModel model,
  ) {
    if (!(model.meta?.isEmbryo ?? false)) return text;
    if (role == ChatRole.tool) {
      return '<tool_response>\n$text\n</tool_response>';
    }
    if (role != ChatRole.assistant || calls is! List || calls.isEmpty) {
      return text;
    }
    final written = [
      if (text.isNotEmpty) text,
      for (final call in calls.whereType<Map>())
        if (call['function'] case final Map function)
          '<tool_call>${toolJson({
            'name': function['name'],
            'arguments': _arguments(function['arguments']),
          })}</tool_call>',
    ];
    return written.join('\n');
  }

  static Object? _arguments(Object? raw) {
    if (raw is! String) return raw ?? const <String, dynamic>{};
    try {
      return jsonDecode(raw);
    } catch (_) {
      return raw;
    }
  }

  /// Puts the request's `tools` into the leading system turn, in the format
  /// the model was trained on (the router reads that turn too).
  static void _offerTools(List<ChatMessage> messages, List<dynamic> tools) {
    final functions = [
      for (final tool in tools.whereType<Map<String, dynamic>>())
        if (tool['function'] case final Map<String, dynamic> function) function,
    ];
    if (functions.isEmpty) return;
    final hasSystem =
        messages.isNotEmpty && messages.first.role == ChatRole.system;
    final turn = toolSystemTurn(
      functions,
      system: hasSystem ? messages.first.content : '',
    );
    final message = ChatMessage(role: ChatRole.system, content: turn);
    if (hasSystem) {
      messages[0] = message;
    } else {
      messages.insert(0, message);
    }
  }

  /// The reply of a chat request: the answer, the reasoning apart, and the
  /// calls left to the client as OpenAI `tool_calls`.
  static Map<String, dynamic> _chatMessage(String id, String reply) {
    final parts = splitReasoning(reply);
    final tools = splitTools(parts.answer);
    final calls = tools.steps.where((s) => s.result == null).toList();
    return {
      'role': 'assistant',
      'content': tools.text.isEmpty && calls.isNotEmpty ? null : tools.text,
      if (parts.reasoning != null) 'reasoning_content': parts.reasoning,
      if (calls.isNotEmpty)
        'tool_calls': [
          for (final (i, call) in calls.indexed)
            {
              'id': 'call_${id}_$i',
              'type': 'function',
              'function': {
                'name': call.name,
                'arguments': jsonEncode(call.arguments),
              },
            },
        ],
    };
  }

  /// The route and the tools of a reply, named as `cortiq serve` names them.
  static Map<String, dynamic> _cortiqFields(GenerationStats s) => {
    if (s.route != null) 'x_cortiq_route': s.route,
    if (s.tools != null)
      'x_cortiq_tools': {
        'calls': s.tools!['calls'],
        'transcript': s.tools!['transcript'],
      },
  };

  Future<(int, int)> _fullResponse(
    HttpRequest req,
    GenerationRequest request,
    List<String> stops,
    String id,
    int created,
    bool chatMode,
  ) async {
    final buffer = StringBuffer();
    final s = await _consumeGeneration(req, request, stops, (delta) async {
      buffer.write(delta);
    });
    _recordUsage(s);
    final message = _chatMessage(id, buffer.toString());
    // With built-in tools the stream holds every turn; the text of the
    // response is the last one, the rest is `x_cortiq_tools.transcript`.
    final text = s.tools?['text'] as String? ?? buffer.toString();
    await _json(req, 200, {
      'id': id,
      'object': chatMode ? 'chat.completion' : 'text_completion',
      'created': created,
      'model': engine.loadedModel?.id ?? 'cmf',
      'choices': [
        {
          'index': 0,
          if (chatMode) 'message': message else 'text': text,
          'finish_reason': chatMode && message.containsKey('tool_calls')
              ? 'tool_calls'
              : _finishReason(s, request),
        },
      ],
      'usage': {
        'prompt_tokens': s.promptTokens,
        'completion_tokens': s.completionTokens,
        'total_tokens': s.totalTokens,
      },
      ..._cortiqFields(s),
      'cortiq': {
        'task_used': s.taskUsed ?? 'general',
        'execution_mode': 'Mobile { engine: ${engine.name} }',
        'tokens_per_second': double.parse(s.tokensPerSecond.toStringAsFixed(1)),
        // Same shape as the desktop server's route label: the lookup record
        // that answered word for word, when one did (runtime >= 0.8.56).
        if (s.recordId != null)
          'x_cortiq_route': {'target': s.recordId, 'lookup_hit': true},
      },
    });
    return (s.promptTokens, s.completionTokens);
  }

  void _openEventStream(HttpRequest req) {
    req.response.headers.contentType = ContentType(
      'text',
      'event-stream',
      charset: 'utf-8',
    );
    req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    req.response.headers.set('Connection', 'keep-alive');
  }

  Future<(int, int)> _streamResponse(
    HttpRequest req,
    GenerationRequest request,
    List<String> stops,
    String id,
    int created,
    bool chatMode,
  ) async {
    _openEventStream(req);

    void sse(Map<String, dynamic> chunk) {
      req.response.write('data: ${jsonEncode(chunk)}\n\n');
    }

    Map<String, dynamic> chunk(Map<String, dynamic> delta, String? finish) => {
      'id': id,
      'object': chatMode ? 'chat.completion.chunk' : 'text_completion',
      'created': created,
      'model': engine.loadedModel?.id ?? 'cmf',
      'choices': [
        {
          'index': 0,
          if (chatMode) 'delta': delta else 'text': delta['content'] ?? '',
          'finish_reason': finish,
        },
      ],
    };

    if (chatMode) sse(chunk({'role': 'assistant'}, null));
    // The reasoning goes out apart from the answer, and a call as one delta
    // before the end, as `cortiq serve` sends them.
    final writer = !chatMode
        ? null
        : ResponseWriter(
            emit: (type, data) {
              final key = switch (type) {
                'response.reasoning_text.delta' => 'reasoning_content',
                'response.output_text.delta' => 'content',
                _ => null,
              };
              if (key != null) sse(chunk({key: data['delta']}, null));
            },
          );
    final s = await _consumeGeneration(req, request, stops, (delta) async {
      writer == null ? sse(chunk({'content': delta}, null)) : writer.add(delta);
      await _flush(req.response);
    });
    _recordUsage(s);
    if (_gone(req.response)) return (s.promptTokens, s.completionTokens);
    writer?.close();
    final calls = [
      for (final item in writer?.output ?? const <Map<String, dynamic>>[])
        if (item['type'] == 'function_call') item,
    ];
    if (calls.isNotEmpty) {
      sse(
        chunk({
          'tool_calls': [
            for (final (i, call) in calls.indexed)
              {
                'index': i,
                'id': call['call_id'],
                'type': 'function',
                'function': {
                  'name': call['name'],
                  'arguments': call['arguments'],
                },
              },
          ],
        }, null),
      );
    }
    sse({
      ...chunk({}, calls.isEmpty ? _finishReason(s, request) : 'tool_calls'),
      'usage': {
        'prompt_tokens': s.promptTokens,
        'completion_tokens': s.completionTokens,
        'total_tokens': s.totalTokens,
      },
      if (chatMode) ..._cortiqFields(s),
    });
    req.response.write('data: [DONE]\n\n');
    await _close(req.response);
    return (s.promptTokens, s.completionTokens);
  }

  void _recordUsage(GenerationStats s) {
    _tokensGenerated += s.completionTokens;
    stats.recordGeneration(
      s.promptTokens,
      s.completionTokens,
      s.tokensPerSecond,
    );
  }

  String _finishReason(GenerationStats stats, GenerationRequest request) {
    final reason = stats.finishReason;
    if ((reason == null || reason == 'stop') &&
        stats.completionTokens >= request.maxTokens) {
      return 'length';
    }
    return reason ?? 'stop';
  }

  void dispose() {
    stop();
    _logController.close();
  }
}

class _ApiException implements Exception {
  const _ApiException(this.status, this.message, {this.param, this.code});

  final int status;
  final String message;
  final String? param;
  final String? code;
}
