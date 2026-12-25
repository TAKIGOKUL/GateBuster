import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/data/content_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every exam has subjects with notes and past questions', () async {
    final lib = await ContentLoader.load();
    for (final exam in ['CSE', 'DA', 'GA']) {
      final subjects = lib.subjectsForExam(exam);
      expect(subjects, isNotEmpty, reason: exam);
      for (final s in subjects) {
        expect(s.topics, isNotEmpty, reason: '${s.id} has no topics');
      }
    }
    expect(lib.subjectsForExam('CSE').map((s) => s.id),
        containsAll(['dm', 'dl', 'coa', 'pds', 'algo', 'toc', 'cd', 'os', 'db', 'cn']));
    expect(lib.subjectsForExam('DA').map((s) => s.id),
        containsAll(['prob', 'la', 'calc', 'pds', 'python', 'db', 'dw', 'ml', 'ai']));
    final pyqs = lib.subjects.expand((s) => s.topics).fold<int>(0, (n, t) => n + t.pyqs.length);
    expect(pyqs, greaterThan(500));
  });
}
