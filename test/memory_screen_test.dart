import 'package:cmf_mobile/core/providers.dart';
import 'package:cmf_mobile/data/models/chat.dart';
import 'package:cmf_mobile/data/models/cmf_metadata.dart';
import 'package:cmf_mobile/data/models/local_model.dart';
import 'package:cmf_mobile/data/services/inference/inference_engine.dart';
import 'package:cmf_mobile/features/chat/lesson_screen.dart';
import 'package:cmf_mobile/features/chat/memory_hint.dart';
import 'package:cmf_mobile/features/chat/memory_screen.dart';
import 'package:cmf_mobile/features/models/replace_model_dialog.dart';
import 'package:cmf_mobile/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late _Engine engine;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    engine = _Engine();
    container = ProviderContainer(
      overrides: [
        engineProvider.overrideWithValue(engine),
        modelsProvider.overrideWith(_Models.new),
        chatControllerProvider.overrideWith(_Chat.new),
      ],
    );
  });
  tearDown(() => container.dispose());

  Future<void> load() async {
    expect(
      await container.read(engineControllerProvider.notifier).loadModel(_model),
      isTrue,
    );
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<Object?> calls() => [for (final r in engine.requests) r['do']];

  test('a load opens the file\'s tables; a file without memory is not asked',
      () async {
    await load();
    expect(calls(), ['info', 'project']);
    expect(engine.requests.last['name'], 'demo');
    expect(container.read(engineControllerProvider).memory!.project, 'demo');

    engine.requests.clear();
    final plain = LocalModel(
      id: 'plain',
      filePath: '/tmp/plain.cmf',
      sizeBytes: 1,
      modifiedAt: DateTime(2026),
      meta: _meta(hasMemory: false),
    );
    await container.read(engineControllerProvider.notifier).loadModel(plain);
    expect(calls(), isEmpty);
    expect(container.read(engineControllerProvider).memory, isNull);
  });

  test('a change is saved; one on a changed file is made again after a reload',
      () async {
    await load();
    engine.requests.clear();
    final controller = container.read(engineControllerProvider.notifier);
    const card = {'do': 'remember', 'keys': ['Wi-Fi'], 'answer': 'On the shelf'};
    await controller.changeMemory(card);
    expect(calls().take(2), ['remember', 'save']);

    engine.requests.clear();
    engine.failSaves = ['the file has changed since it was opened'];
    final loads = engine.loads;
    await controller.changeMemory(card);
    expect(engine.loads, loads + 1);
    expect(calls(), [
      'remember', 'save', 'info', 'project', 'remember', 'save', //
      'info', 'project',
    ]);

    engine.requests.clear();
    engine.failSaves = ['no space left on device'];
    await expectLater(controller.changeMemory(card), throwsStateError);
    expect(calls().take(2), ['remember', 'save']);
    expect(engine.loads, loads + 1, reason: 'a full disk needs no reload');
    expect(container.read(engineControllerProvider).loadedModelId, 'embryo');
  });

  testWidgets('a lesson: preview, the person\'s yes, then learn and save',
      (tester) async {
    await load();
    await show(
      tester,
      const LessonScreen(
        question: 'Which hall has the most seats?',
        table: 'id\trows\tseats\nNorth\t4\t30\nEast\t7\t12',
      ),
    );
    engine.requests.clear();
    final check = find.byKey(const Key('lesson-check'));
    expect(tester.widget<FilledButton>(check).onPressed, isNull,
        reason: 'the names are missing');
    for (final (language, names) in [
      ('English', ['Concert hall', 'rows', 'seats in one row', 'seats']),
      ('Русский', ['зал', 'ряды', 'места в одном ряду', 'места']),
    ]) {
      for (final (i, name) in names.indexed) {
        await tester.enterText(find.byKey(Key('lesson-$language-$i')), name);
      }
    }
    await tester.pump();
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(calls(), ['preview']);
    expect(find.text('North'), findsOneWidget);
    expect(find.text('which has the most · seats'), findsOneWidget);

    final yes = find.byKey(const Key('lesson-yes'));
    await tester.ensureVisible(yes);
    await tester.tap(yes);
    await tester.pumpAndSettle();
    expect(calls().take(3), ['preview', 'learn', 'save']);
    final learn = engine.requests[1];
    expect(learn['confirm'], 'argmax:mul:North');
    expect(learn['table'], 'id,rows,seats\nNorth,4,30\nEast,7,12');
    final schema = learn['schema'] as Map;
    expect(schema['project'], 'home');
    expect(schema['topic'], 'concert_hall');
    expect((schema['a'], schema['b']), ('rows', 'seats'));
    expect(schema['ru'], {
      'entity': 'зал',
      'a': 'ряды',
      'b': 'места в одном ряду',
      'mul': 'места',
    });
  });

  testWidgets('a known table asks for no names, an edit drops the preview',
      (tester) async {
    await load();
    await show(
      tester,
      const LessonScreen(
        question: 'Where are the most pupils?',
        table: 'id,classes,pupils_per_class\nNorth,24,22',
      ),
    );
    expect(find.byKey(const Key('lesson-English-0')), findsNothing);
    await tester.tap(find.byKey(const Key('lesson-check')));
    await tester.pumpAndSettle();
    expect((engine.requests.last['schema'] as Map)['project'], 'demo');
    expect(find.byKey(const Key('lesson-yes')), findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('lesson-question')), 'How many classes?');
    await tester.pump();
    expect(find.byKey(const Key('lesson-yes')), findsNothing);

    engine.blocked = true;
    await tester.tap(find.byKey(const Key('lesson-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lesson-yes')), findsNothing);
    expect(find.textContaining('could not be read'), findsOneWidget);
  });

  testWidgets('the memory screen removes a method and adds an answer',
      (tester) async {
    await load();
    await show(tester, const MemoryScreen());
    engine.requests.clear();
    await tester.tap(find.text('school'));
    await tester.pumpAndSettle();
    expect(find.text('which has the most · pupils'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(calls(), isEmpty, reason: 'asked first');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(engine.requests.first, {
      'do': 'revoke',
      'project': 'demo',
      'topic': 'school',
      'op': 'argmax',
      'column': 'mul',
    });
    expect(calls()[1], 'save');

    engine.requests.clear();
    await tester.tap(find.text('Add an answer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Question'), 'Wi-Fi');
    await tester.enterText(
        find.widgetWithText(TextField, 'Answer'), 'On the shelf');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(engine.requests.first, {
      'do': 'remember',
      'keys': ['Wi-Fi'],
      'answer': 'On the shelf',
    });
  });

  GenerationStats stats(Map<String, dynamic>? route) => GenerationStats(
        promptTokens: 1,
        completionTokens: 0,
        tokensPerSecond: 0,
        latencyMs: 1,
        route: route,
      );
  Future<void> hint(
    WidgetTester tester,
    String question,
    Map<String, dynamic>? route, {
    bool isLast = true,
  }) =>
      show(
        tester,
        Scaffold(
          body: MemoryHint(
            question: ChatMessage(role: ChatRole.user, content: question),
            reply: ChatMessage(
              role: ChatRole.assistant,
              content: 'x',
              stats: stats(route),
            ),
            isLast: isLast,
          ),
        ),
      );
  const school = 'id,classes,pupils_per_class\nNorth,24,22';

  testWidgets('a refusal without a column offers the columns', (tester) async {
    await load();
    final route = {
      'target': 'field_blocked',
      'table': {
        'reason': 'unnamed_quantity',
        'words': ['biggest'],
        'columns': ['classes', 'pupils per class', 'pupils'],
      },
    };
    await hint(tester, 'Which school is the biggest?\n\n$school', route,
        isLast: false);
    expect(find.byType(ActionChip), findsNothing);
    await hint(tester, 'Which school is the biggest?\n\n$school', route);
    expect(find.byType(ActionChip), findsNWidgets(3));
    await tester.tap(find.text('pupils'));
    final chat = container.read(chatControllerProvider.notifier) as _Chat;
    expect(chat.sent, ['Which school is the biggest — pupils?\n\n$school']);
  });

  testWidgets('new words and unknown tables offer a lesson', (tester) async {
    await load();
    await hint(tester, 'Which school rains?\n\n$school', {
      'target': 'field_blocked',
      'table': {
        'reason': 'unexplained_words',
        'words': ['rains'],
      },
    });
    expect(find.text('Teach this table'), findsOneWidget);

    const halls = 'Most seats?\n\nid,rows,seats\nNorth,4,30';
    await hint(tester, halls, null);
    expect(find.textContaining('may be a guess'), findsOneWidget);
    await tester.tap(find.text('Teach this table'));
    await tester.pumpAndSettle();
    expect(find.text('Most seats?'), findsOneWidget);
    expect(find.byKey(const Key('lesson-English-0')), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await hint(tester, 'Hello', null);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('an answer says how it was read', (tester) async {
    await load();
    await hint(tester, 'Most pupils?\n\n$school', {
      'target': 'field_card',
      'table': {
        'calls': [
          {
            'arguments': {'op': 'argmax', 'column': 'mul'},
          },
        ],
      },
    });
    expect(find.text('which has the most · pupils'), findsOneWidget);
  });

  testWidgets('a file that would replace a model with memory asks first',
      (tester) async {
    final answers = <bool>[];
    await show(
      tester,
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: Column(
            children: [
              for (final name in ['/x/embryo.cmf', 'other.cmf'])
                TextButton(
                  onPressed: () async =>
                      answers.add(await confirmReplace(context, ref, name)),
                  child: Text(name),
                ),
            ],
          ),
        ),
      ),
    );
    await container.read(modelsProvider.future);
    await tester.tap(find.text('other.cmf'));
    await tester.pumpAndSettle();
    expect(answers, [true]);
    await tester.tap(find.text('/x/embryo.cmf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answers, [true, false]);
  });
}

CmfMetadata _meta({bool hasMemory = true}) => CmfMetadata(
      version: 2,
      archName: 'cortiq_embryo',
      quantType: 'Q8_2F',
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
      hasMemory: hasMemory,
    );

final _model = LocalModel(
  id: 'embryo',
  filePath: '/tmp/embryo.cmf',
  sizeBytes: 1,
  modifiedAt: DateTime(2026),
  meta: _meta(),
);

class _Models extends ModelsController {
  @override
  Future<List<LocalModel>> build() async => [_model];
}

class _Chat extends ChatController {
  final sent = <String>[];

  @override
  ChatState build() => const ChatState();

  @override
  Future<void> send(String text, List<ChatAttachment> attachments) async =>
      sent.add(text);
}

class _Engine extends InferenceEngine {
  final requests = <Map<String, dynamic>>[];
  List<String> failSaves = [];
  bool blocked = false;
  int loads = 0;
  LocalModel? _loaded;

  static const _school = {
    'project': 'demo',
    'topic': 'school',
    'a': 'classes',
    'b': 'pupils_per_class',
    'en': {
      'entity': 'school',
      'a': 'classes',
      'b': 'pupils per class',
      'mul': 'pupils',
    },
    'ru': {
      'entity': 'школа',
      'a': 'классы',
      'b': 'ученики в одном классе',
      'mul': 'ученики',
    },
  };

  @override
  Future<Map<String, dynamic>> memory(Map<String, dynamic> request) async {
    requests.add(request);
    switch (request['do']) {
      case 'info':
        return {
          'project': null,
          'tables': true,
          'methods': [
            {'schema': _school, 'op': 'argmax', 'role': 'mul'},
          ],
          'cards': [
            {
              'keys': ['Embryo guide'],
              'text': 'Ask',
            },
          ],
        };
      case 'preview':
        return blocked
            ? {'blocked': true, 'reason': 'no_consensus'}
            : {
                'blocked': false,
                'answer': 'North',
                'confirm': 'argmax:mul:North',
              };
      case 'save' when failSaves.isNotEmpty:
        throw StateError(failSaves.removeAt(0));
    }
    return {};
  }

  @override
  bool get isAvailable => true;
  @override
  String get name => 'fake';
  @override
  LocalModel? get loadedModel => _loaded;
  @override
  Future<void> loadModel(
    LocalModel model, {
    int threads = 0,
    String engineFlags = '',
  }) async {
    loads++;
    _loaded = model;
  }

  @override
  Future<void> unload() async => _loaded = null;
  @override
  void cancel() {}
  @override
  Stream<GenerationEvent> generate(GenerationRequest request) =>
      const Stream.empty();
}
