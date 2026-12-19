import 'package:cmf_mobile/data/models/model_memory.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> schema(String project, String topic, String a, String b) =>
    {
      'project': project,
      'topic': topic,
      'a': a,
      'b': b,
      'en': {'entity': topic, 'a': a, 'b': b, 'mul': 'all $b'},
      'ru': {'entity': 'р-$topic', 'a': 'р-$a', 'b': 'р-$b', 'mul': 'р-все'},
    };

Map<String, dynamic> method(Map<String, dynamic> schema, String op, String role) =>
    {'schema': schema, 'op': op, 'role': role};

void main() {
  final demo = schema('demo', 'school', 'classes', 'pupils_per_class');
  final info = {
    'project': null,
    'tables': true,
    'methods': [method(demo, 'argmax', 'mul'), method(demo, 'sum', 'a')],
    'cards': [
      {
        'keys': ['Embryo guide', 'Embryo ONE guide'],
        'text': 'Ask: …',
      },
    ],
  };

  test('info: the file\'s own project is opened until the user has one', () {
    final file = ModelMemory.fromInfo(info);
    expect(file.firstProject, 'demo');
    expect(file.cards.single.keys.last, 'Embryo ONE guide');
    expect(file.topics.single, hasLength(2));
    expect(file.topics.single.first.schema.labels('ru').column('a'), 'р-classes');
    expect(file.topics.single.first.schema.labels('de').column('mul'),
        'all pupils_per_class');

    final own = ModelMemory.fromInfo({
      ...info,
      'methods': [
        ...info['methods']! as List,
        method(schema('home', 'halls', 'rows', 'seats'), 'sum', 'mul'),
      ],
    });
    expect(own.firstProject, 'home');
    expect(own.topics.first.first.schema.topic, 'halls');
    expect(const ModelMemory(tables: true).firstProject, 'home');
  });

  test('a message opens the project that knows its table', () {
    final memory = ModelMemory.fromInfo({
      ...info,
      'project': 'demo',
      'methods': [
        method(demo, 'sum', 'a'),
        method(schema('home', 'halls', 'rows', 'seats'), 'sum', 'mul'),
        // The same columns as in the file, taught by the user.
        method(
            schema('home', 'mine', 'classes', 'pupils_per_class'), 'sum', 'b'),
      ],
    });
    String table(String header) => 'How many?\n\n$header\nA,1,2';
    expect(memory.projectFor(table('id,rows,seats')), 'home');
    expect(memory.projectFor(table('seats,id,rows')), 'home');
    expect(memory.projectFor(table('classes,id,pupils_per_class')), 'home');
    expect(memory.projectFor(table('id,x,y')), 'demo');
    expect(memory.projectFor('Just a question'), 'demo');
  });

  test('a question and its table are told apart', () {
    final plain = TableQuestion.of(
        'Which school has the most?\n\nid, classes ,pupils\nNorth,24,22\nHill,30,19\n')!;
    expect(plain.question, 'Which school has the most?');
    expect(plain.table, 'id,classes,pupils\nNorth,24,22\nHill,30,19');
    expect(plain.columns, ['id', 'classes', 'pupils']);

    final fenced = TableQuestion.of(
        '```csv\nid\tclasses\tpupils\nNorth\t24\t22\n```\n\nWho has\nthe most?')!;
    expect(fenced.question, 'Who has the most?');
    expect(fenced.table, 'id,classes,pupils\nNorth,24,22');

    expect(TableQuestion.of('id,classes,pupils\nNorth,24,22'), isNull,
        reason: 'no question');
    expect(TableQuestion.of('What is id, name, and code?'), isNull);
    expect(TableQuestion.of('Hello'), isNull);
  });

  test('a table the runtime would refuse is known beforehand', () {
    expect(isTeachableTable('id,rows,seats\nNorth,4,30'), isTrue);
    expect(isTeachableTable('rows,id,seats\n4,North,1000000\n0,East,3'), isTrue);
    for (final bad in [
      '',
      'id,rows,seats',
      'name,rows,seats\nNorth,4,30',
      'id,rows,ряды\nNorth,4,30',
      'id,rows,seats\nСевер,4,30',
      'id,rows,seats\nNorth,4,30\nNorth,5,1',
      'id,rows,seats\nNorth,4,3.5',
      'id,rows,seats\nNorth,-4,3',
      'id,rows,seats\nNorth,4,1000001',
      'id,rows,seats\nNorth,4',
    ]) {
      expect(isTeachableTable(bad), isFalse, reason: bad);
    }
  });

  test('a refusal carries what to offer next', () {
    final unnamed = MemoryReply.of({
      'target': 'field_blocked',
      'generated': false,
      'table': {
        'blocked': true,
        'reason': 'unnamed_quantity',
        'words': ['biggest'],
        'columns': ['classes', 'pupils per class', 'pupils'],
        'reading': {'op': 'argmax', 'column': 'a'},
      },
    })!;
    expect(unnamed.isRefusal, isTrue);
    expect(unnamed.canTeach, isFalse, reason: 'a column is enough');
    expect(unnamed.columns, hasLength(3));
    expect(unnamed.reading, (op: 'argmax', role: 'a'));

    final answer = MemoryReply.of({
      'target': 'field_card',
      'table': {
        'blocked': false,
        'calls': [
          {
            'name': 'table',
            'arguments': {'op': 'sum', 'column': 'mul'},
          },
        ],
      },
    })!;
    expect(answer.reading, (op: 'sum', role: 'mul'));

    final damaged = MemoryReply.of({'target': 'field_blocked'})!;
    expect(damaged.reason, isNull);
    expect(damaged.canTeach, isFalse);
    expect(MemoryReply.of({'target': 'tools'}), isNull);
    expect(MemoryReply.of(null), isNull);
  });

  test('a column is named the way the runtime reads it', () {
    expect(askAboutColumn('Which school is the biggest?', 'pupils'),
        'Which school is the biggest — pupils?');
    expect(askAboutColumn('Какой отель самый большой ?! ', 'номера'),
        'Какой отель самый большой — номера?');
  });
}
