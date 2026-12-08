import 'package:flutter_test/flutter_test.dart';
import 'package:language_teacher/data/backup.dart';

void main() {
  group('backup', () {
    test('round-trips box entries', () {
      final raw = encodeBackup({
        'vocabulary': {'en_apple': '{"word":"apple"}'},
        'settings': {'config': '{"dailyGoal":10}'},
      }, now: DateTime(2026, 1, 1));

      final boxes = decodeBackup(raw);
      expect(boxes['vocabulary'], {'en_apple': '{"word":"apple"}'});
      expect(boxes['settings'], {'config': '{"dailyGoal":10}'});
    });

    test('ignores unknown boxes', () {
      final raw = encodeBackup({
        'vocabulary': {'k': 'v'},
        'some_junk_box': {'x': 'y'},
      });

      final boxes = decodeBackup(raw);
      expect(boxes.keys, ['vocabulary']);
    });

    test('rejects a foreign JSON file', () {
      expect(() => decodeBackup('{"hello":"world"}'),
          throwsA(isA<FormatException>()));
      expect(() => decodeBackup('not json'),
          throwsA(isA<FormatException>()));
    });

    test('rejects a backup from a newer app version', () {
      final raw = encodeBackup({'vocabulary': {}})
          .replaceFirst('"version":$backupVersion', '"version":${backupVersion + 1}');

      expect(() => decodeBackup(raw), throwsA(isA<FormatException>()));
    });
  });
}
