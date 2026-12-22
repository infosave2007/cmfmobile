/// The memory a chat file carries beside its weights (Embryo-340M alpha):
/// cards answered word for word, and tables it was taught to read. The runtime
/// answers from it inside an ordinary chat turn; this is what the app shows and
/// edits through `cortiq_memory`.
library;

/// The project the app keeps the user's own tables in. A published file brings
/// projects of its own (`demo`).
const ownProject = 'home';

/// The names of a table in one language: what a row is, its two columns and
/// their product.
class MemoryLabels {
  const MemoryLabels({
    required this.entity,
    required this.a,
    required this.b,
    required this.mul,
  });

  factory MemoryLabels.fromJson(Map<String, dynamic> j) => MemoryLabels(
    entity: '${j['entity'] ?? ''}',
    a: '${j['a'] ?? ''}',
    b: '${j['b'] ?? ''}',
    mul: '${j['mul'] ?? ''}',
  );

  final String entity, a, b, mul;

  /// The name of a column as the runtime calls it: `a`, `b` or `mul`.
  String column(String role) => switch (role) {
    'a' => a,
    'b' => b,
    _ => mul,
  };

  Map<String, dynamic> toJson() => {
    'entity': entity,
    'a': a,
    'b': b,
    'mul': mul,
  };
}

/// A kind of table: its project, its two CSV columns and their names.
class MemorySchema {
  const MemorySchema({
    required this.project,
    required this.topic,
    required this.a,
    required this.b,
    required this.en,
    required this.ru,
  });

  factory MemorySchema.fromJson(Map<String, dynamic> j) => MemorySchema(
    project: '${j['project'] ?? ''}',
    topic: '${j['topic'] ?? ''}',
    a: '${j['a'] ?? ''}',
    b: '${j['b'] ?? ''}',
    en: MemoryLabels.fromJson((j['en'] as Map? ?? {}).cast()),
    ru: MemoryLabels.fromJson((j['ru'] as Map? ?? {}).cast()),
  );

  final String project, topic, a, b;
  final MemoryLabels en, ru;

  /// The memory knows two languages; the others of the app see English.
  MemoryLabels labels(String languageCode) => languageCode == 'ru' ? ru : en;

  bool hasColumns(Iterable<String> columns) =>
      columns.length == 3 && columns.toSet().containsAll({'id', a, b});

  Map<String, dynamic> toJson() => {
    'project': project,
    'topic': topic,
    'a': a,
    'b': b,
    'en': en.toJson(),
    'ru': ru.toJson(),
  };
}

/// One thing a table can be asked: an operation over one of its columns.
class MemoryMethod {
  const MemoryMethod({required this.schema, required this.op, required this.role});

  factory MemoryMethod.fromJson(Map<String, dynamic> j) => MemoryMethod(
    schema: MemorySchema.fromJson((j['schema'] as Map? ?? {}).cast()),
    op: '${j['op'] ?? ''}',
    role: '${j['role'] ?? ''}',
  );

  final MemorySchema schema;
  final String op, role;
}

class MemoryCard {
  const MemoryCard({required this.keys, required this.text});

  final List<String> keys;
  final String text;
}

/// What `{"do":"info"}` says about the loaded file.
class ModelMemory {
  const ModelMemory({
    this.project,
    this.tables = false,
    this.methods = const [],
    this.cards = const [],
  });

  factory ModelMemory.fromInfo(Map<String, dynamic> j) => ModelMemory(
    project: j['project'] as String?,
    tables: j['tables'] == true,
    methods: [
      for (final m in j['methods'] as List? ?? const [])
        MemoryMethod.fromJson((m as Map).cast()),
    ],
    cards: [
      for (final c in j['cards'] as List? ?? const [])
        MemoryCard(
          keys: [for (final k in (c as Map)['keys'] as List? ?? const []) '$k'],
          text: '${c['text'] ?? ''}',
        ),
    ],
  );

  /// The project whose tables are answered now.
  final String? project;

  /// The file can read tables (it may hold cards only).
  final bool tables;
  final List<MemoryMethod> methods;
  final List<MemoryCard> cards;

  /// The methods of each kind of table, the user's own first.
  List<List<MemoryMethod>> get topics {
    final groups = <String, List<MemoryMethod>>{};
    for (final m in methods) {
      (groups['${m.schema.project}/${m.schema.topic}'] ??= []).add(m);
    }
    final own = groups.values.where((g) => g.first.schema.project == ownProject);
    return [
      ...own,
      ...groups.values.where((g) => g.first.schema.project != ownProject),
    ];
  }

  /// The kind of table with these columns: the user's own before the file's.
  MemorySchema? schemaFor(Iterable<String> columns) {
    for (final group in topics) {
      if (group.first.schema.hasColumns(columns)) return group.first.schema;
    }
    return null;
  }

  ModelMemory withProject(String? project) => ModelMemory(
    project: project,
    tables: tables,
    methods: methods,
    cards: cards,
  );

  /// The project to open for a message: the one that knows its table, or the
  /// one that is open. Tables are answered from one project at a time, and
  /// choosing it is not the user's job.
  String? projectFor(String message) {
    final table = TableQuestion.of(message);
    if (table == null) return project;
    return schemaFor(table.columns)?.project ?? project;
  }

  /// What to open right after a load: the user's tables, else the file's.
  String get firstProject {
    final projects = {for (final m in methods) m.schema.project};
    return projects.contains(ownProject) || projects.isEmpty
        ? ownProject
        : projects.first;
  }
}

/// The same question with the counted column named, for a refusal that asks
/// which one was meant. Of the wordings tried on the published file this one
/// was read right for every column, in both languages.
String askAboutColumn(String question, String column) =>
    '${question.trim().replaceFirst(RegExp(r'[?.!\s]+$'), '')} — $column?';

/// A question with its table, taken out of a message the way the runtime does
/// (`chat_memory::pasted`): commas or tabs, the header names `id` and two more
/// columns, the question stands before the table or after it.
class TableQuestion {
  const TableQuestion({required this.question, required this.table});

  final String question;

  /// Comma-separated, the header first.
  final String table;

  List<String> get columns => tableColumns(table);

  static TableQuestion? of(String message) {
    final lines = [
      for (final line in message.split(RegExp(r'\r?\n')))
        _fence.hasMatch(line.trim()) ? '' : line.trim(),
    ];
    for (final mark in const [',', '\t']) {
      final start = lines.indexWhere((l) => _isHeader(_cells(l, mark)));
      if (start < 0) continue;
      var question = lines.take(start).where((l) => l.isNotEmpty).join(' ');
      var rows = lines.skip(start + 1).toList();
      if (question.isEmpty) {
        // Table first: the question is the paragraph after it.
        final end = rows.indexOf('');
        if (end < 0) return null;
        question = rows.skip(end).where((l) => l.isNotEmpty).join(' ');
        rows = rows.take(end).toList();
      }
      rows.removeWhere((l) => l.isEmpty);
      if (question.isEmpty || rows.isEmpty) return null;
      return TableQuestion(
        question: question,
        table: [
          lines[start],
          ...rows,
        ].map((l) => _cells(l, mark).join(',')).join('\n'),
      );
    }
    return null;
  }

  static final _fence = RegExp(r'^```\w*$');

  static List<String> _cells(String line, String mark) =>
      [for (final c in line.split(mark)) c.trim()];

  static bool _isHeader(List<String> cells) =>
      cells.length == 3 &&
      cells.contains('id') &&
      cells.every((c) => c.isNotEmpty && !c.contains(' '));
}

final _name = RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,63}$');

List<String> tableColumns(String table) => [
  for (final c in table.trim().split('\n').first.split(',')) c.trim(),
];

/// Whether the runtime will take [table]: `id` and two more columns, at least
/// one row, names in Latin letters without repeats, whole numbers up to a
/// million. Checked before a lesson, to say it in the user's language.
bool isTeachableTable(String table) {
  final lines = [
    for (final l in table.trim().split(RegExp(r'\r?\n')))
      [for (final c in l.split(',')) c.trim()],
  ];
  final header = lines.first;
  final id = header.indexOf('id');
  if (header.length != 3 || id < 0 || lines.length < 2) return false;
  if (header.map((c) => c.toLowerCase()).toSet().length != 3) return false;
  if (!header.every(_name.hasMatch)) return false;
  final names = <String>{};
  for (final row in lines.skip(1)) {
    if (row.length != 3) return false;
    for (var i = 0; i < 3; i++) {
      if (i == id) {
        if (!_name.hasMatch(row[i]) || !names.add(row[i])) return false;
      } else {
        final n = RegExp(r'^\d{1,7}$').hasMatch(row[i]) ? int.parse(row[i]) : -1;
        if (n < 0 || n > 1000000) return false;
      }
    }
  }
  return true;
}

/// What the memory did in one reply, from the runtime's `cortiq_last_route`.
class MemoryReply {
  const MemoryReply._(this.target, this._table);

  static MemoryReply? of(Map<String, dynamic>? route) {
    final target = route?['target'];
    if (target is! String ||
        !const {'portable_card', 'field_card', 'field_blocked'}.contains(target)) {
      return null;
    }
    return MemoryReply._(
      target,
      (route!['table'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  final String target;
  final Map<String, dynamic> _table;

  bool get isCard => target == 'portable_card';
  bool get isRefusal => target == 'field_blocked';

  /// Why a table was not answered; null for a damaged one.
  String? get reason => _table['reason'] as String?;

  /// The columns to choose from when the question did not name one.
  List<String> get columns => [for (final c in _table['columns'] as List? ?? const []) '$c'];

  /// Operation and column of an answer, or of a refused question that could be
  /// read all the same.
  ({String op, String role})? get reading {
    final calls = _table['calls'];
    final args = calls is List && calls.isNotEmpty
        ? (calls.first as Map)['arguments']
        : _table['reading'];
    if (args is! Map || args['op'] is! String || args['column'] is! String) {
      return null;
    }
    return (op: args['op'] as String, role: args['column'] as String);
  }

  /// A lesson can settle this refusal. One that asks which column was meant
  /// only needs the column.
  bool get canTeach =>
      const {'unexplained_words', 'absent_method'}.contains(reason);
}
