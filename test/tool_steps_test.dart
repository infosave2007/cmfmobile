import 'dart:convert';

import 'package:cmf_mobile/core/util/reasoning.dart';
import 'package:cmf_mobile/core/util/tool_steps.dart';
import 'package:flutter_test/flutter_test.dart';

const _table =
    '<tool_call>\n{"name": "table", "arguments": {"op": "sum", "column": 1, "rows": ["boot.log", "debug.log"]}}\n</tool_call>';

void main() {
  test('a reply without calls is text', () {
    final s = splitTools('The capital of Italy is Rome.');
    expect(s.steps, isEmpty);
    expect(s.text, 'The capital of Italy is Rome.');
    expect(s.open, isFalse);
  });

  test('a call the runtime answered carries its result', () {
    final s = splitTools(
      '$_table\n<tool_response>\n611\n</tool_response>\n611',
    );
    expect(s.steps.single.name, 'table');
    expect(s.steps.single.result, '611');
    expect(s.steps.single.summary,
        'op: sum, column: 1, rows: ["boot.log","debug.log"]');
    expect(s.text, '611');
  });

  test('two calls of one turn take their results in order', () {
    String calc(String e) =>
        '<tool_call>${jsonEncode({'name': 'calc', 'arguments': {'expression': e}})}</tool_call>';
    final s = splitTools(
      '${calc('2+2')}${calc('3*3')}'
      '<tool_response>4</tool_response><tool_response>9</tool_response>done',
    );
    expect([for (final t in s.steps) '${t.summary}=${t.result}'],
        ['2+2=4', '3*3=9']);
    expect(s.text, 'done');
  });

  test('a call of another tool has no result', () {
    final s = splitTools(
      '<tool_call>{"name": "terminal", "arguments": {"command": "df -h"}}</tool_call>',
    );
    expect(s.steps.single.result, isNull);
    expect(s.steps.single.summary, 'command: df -h');
    expect(s.text, isEmpty);
  });

  test('a call still being written stays out of the text', () {
    final s = splitTools('Let me see. <tool_call>{"name": "ca');
    expect(s.open, isTrue);
    expect(s.text, 'Let me see.');
  });

  test('a malformed block is shown as it came', () {
    final s = splitTools('<tool_call>not json</tool_call>');
    expect(s.steps, isEmpty);
    expect(s.text, '<tool_call>not json</tool_call>');
  });

  test('history and Copy take the answer, not the calls', () {
    expect(
      replyAnswer(
        '<think>\nThe table tool computes it.\n</think>\n$_table\n'
        '<tool_response>\n611\n</tool_response>\n611',
      ),
      '611',
    );
    expect(replyAnswer(_table), _table, reason: 'nothing but a call');
  });

  test('the system turn is the text the model was trained on', () {
    // The first BFCL case of the Embryo-340M Space.
    final turn = toolSystemTurn([
      {
        'name': 'play_song',
        'description': 'Plays the specified song by the given artist.',
        'parameters': {
          'type': 'dict',
          'required': ['artist_name', 'song_name'],
        },
      },
    ]);
    expect(
      turn,
      'You have access to the following tools. To call a tool, reply with a JSON object inside <tool_call></tool_call> tags: {"name": <tool name>, "arguments": <arguments object>}.\n'
      "If none of the provided tools can solve the user's request, reply directly in plain text without calling a tool.\n"
      '<tools>\n'
      '{"name": "play_song", "description": "Plays the specified song by the given artist.", "parameters": {"type": "dict", "required": ["artist_name", "song_name"]}}\n'
      '</tools>',
    );
    expect(toolSystemTurn(const [], system: 'Be brief.'),
        startsWith('Be brief.\n\nYou have access'));
  });
}
