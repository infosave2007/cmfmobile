import 'package:cmf_mobile/data/models/chat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ChatMessage ask(List<(String, String)> files) => ChatMessage(
        role: ChatRole.user,
        content: 'Which school has the most pupils? ',
        attachments: [
          for (final (name, text) in files)
            ChatAttachment(name: name, text: text, sizeBytes: text.length),
        ],
      );

  test('one table goes in as rows, anything else keeps its frame', () {
    const table = 'id,classes,pupils\nNorth,24,22\n';
    expect(withAttachments(ask([('schools.CSV', table)])),
        'Which school has the most pupils?\n\nid,classes,pupils\nNorth,24,22');
    for (final files in [
      [('notes.txt', table)],
      [('a.csv', table), ('b.csv', table)],
    ]) {
      final text = withAttachments(ask(files));
      for (final (name, _) in files) {
        expect(text, contains('--- $name ---\n$table\n--- end of $name ---'));
      }
    }
  });
}
