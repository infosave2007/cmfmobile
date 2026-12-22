/// The records Embryo-340M answers about itself: `about_hello_ru`,
/// `about_who_en` and so on.
bool isReadyAnswer(String? recordId) => recordId?.startsWith('about_') ?? false;

final _quoted = RegExp('«([^»]+)»|"([^"]+)"|“([^”]+)”|„([^“]+)“|「([^」]+)」');

/// The questions a ready answer invites to ask, to offer as buttons: what it
/// puts in quotes, and the lines of its list that are questions themselves.
List<String> readyQuestions(String recordId, String answer) {
  if (!isReadyAnswer(recordId)) return const [];
  final greeting = recordId.startsWith('about_hello');
  final found = <String>{};
  for (final line in answer.split('\n')) {
    final quoted = [
      for (final m in _quoted.allMatches(line))
        [for (var i = 1; i <= m.groupCount; i++) ?m.group(i)].first.trim(),
    ];
    if (quoted.isNotEmpty) {
      found.addAll(quoted.where((q) => RegExp(r'[?？.。]$').hasMatch(q)));
    } else if (line.startsWith('• ')) {
      final item = line.substring(2).trim();
      if (RegExp(r'[?？]$').hasMatch(item) || greeting) found.add(item);
    }
  }
  return found.take(5).toList();
}

/// What to ask Embryo-340M first, in the languages it has ready answers in.
List<String> firstQuestions(String language) => switch (language) {
  'ru' => const [
    'Что ты умеешь?',
    'Кто тебя создал?',
    'Сколько будет 17 плюс 25?',
  ],
  'de' => const [
    'Was kannst du?',
    'Wer hat dich erschaffen?',
    'Welche Patente stecken in dir?',
  ],
  'es' => const [
    '¿Qué puedes hacer?',
    '¿Quién te creó?',
    '¿Qué patentes tienes?',
  ],
  'fr' => const [
    'Que sais-tu faire ?',
    "Qui t'a créé ?",
    'Quels sont tes brevets ?',
  ],
  'tr' => const [
    'Neler yapabilirsin?',
    'Seni kim yaptı?',
    'Hangi patentlerin var?',
  ],
  'zh' => const ['你能做什么？', '谁创造了你？', '你有哪些专利？'],
  _ => const [
    'What can you do?',
    'Who created you?',
    'Write a Python function that reverses a string.',
  ],
};
