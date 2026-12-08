import 'dart:convert';

/// Version of the backup file format. Bump when the shape changes.
const backupVersion = 1;

/// Hive boxes included in a backup. Unknown boxes in a file are ignored on
/// restore, so a stray entry can never create junk boxes.
const backupBoxNames = [
  'settings',
  'vocabulary',
  'study_stats',
  'speakers',
  'history',
];

Map<String, dynamic> _entriesOf(Map<dynamic, dynamic> box) => {
      for (final e in box.entries) e.key.toString(): e.value,
    };

/// Serializes the given boxes into one JSON document.
String encodeBackup(Map<String, Map<dynamic, dynamic>> boxes, {DateTime? now}) =>
    jsonEncode({
      'app': 'language-teacher',
      'version': backupVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'boxes': boxes.map((name, box) => MapEntry(name, _entriesOf(box))),
    });

/// Parses a backup file into box name → entries.
///
/// Throws a [FormatException] with a readable message when the file is not a
/// Language Teacher backup or comes from a newer app version.
Map<String, Map<String, dynamic>> decodeBackup(String raw) {
  dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    throw const FormatException('Dosya geçerli bir JSON değil.');
  }
  if (decoded is! Map || decoded['app'] != 'language-teacher') {
    throw const FormatException('Bu dosya bir Language Teacher yedeği değil.');
  }
  final version = (decoded['version'] as num?)?.toInt() ?? 0;
  if (version > backupVersion) {
    throw const FormatException(
        'Yedek daha yeni bir sürümden geliyor; uygulamayı güncelleyin.');
  }
  final boxes = decoded['boxes'];
  if (boxes is! Map) {
    throw const FormatException('Yedek bozuk: boxes eksik.');
  }
  return {
    for (final e in boxes.entries)
      if (backupBoxNames.contains(e.key.toString()) && e.value is Map)
        e.key.toString(): (e.value as Map).cast<String, dynamic>(),
  };
}
