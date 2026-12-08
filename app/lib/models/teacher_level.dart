/// CEFR levels the Teacher can pitch its answers to. 'auto' lets the model
/// decide from the question itself.
const teacherLevels = ['auto', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

String teacherLevelLabel(String id) => switch (id) {
      'auto' => 'Otomatik',
      'A1' => 'A1 · Başlangıç',
      'A2' => 'A2 · Temel',
      'B1' => 'B1 · Orta',
      'B2' => 'B2 · Orta-üstü',
      'C1' => 'C1 · İleri',
      'C2' => 'C2 · Ustalık',
      _ => id,
    };
