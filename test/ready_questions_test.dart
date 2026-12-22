import 'package:cmf_mobile/core/util/ready_questions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a greeting offers every line of its list', () {
    expect(
      readyQuestions(
        'about_hello_en',
        'Hello! I am Embryo-340M.\n\nYou can start with:\n'
            '• What can you do?\n• Write a Python function that reverses a string.',
      ),
      ['What can you do?', 'Write a Python function that reverses a string.'],
    );
  });

  test('elsewhere the quoted questions count, not the plain lines', () {
    expect(
      readyQuestions(
        'about_skills_ru',
        'Вот что я умею:\n• считать: «Сколько будет 12 умножить на 7?»\n'
            '• хранить точные ответы;\n\nСпросите ещё: «Расскажи о патентах» '
            'или «Что ты умеешь?»',
      ),
      ['Сколько будет 12 умножить на 7?', 'Что ты умеешь?'],
    );
    expect(readyQuestions('herbs', '• What is mint?'), isEmpty);
  });

  test('every language of the app has first questions', () {
    for (final l in ['en', 'ru', 'de', 'es', 'fr', 'tr', 'zh']) {
      expect(firstQuestions(l), hasLength(3), reason: l);
    }
  });
}
