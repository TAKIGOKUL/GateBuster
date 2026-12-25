import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/services/focus_lock.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('start, extend, keep the later end, stop', () async {
    SharedPreferences.setMockInitialValues({});
    final lock = FocusLock.instance;
    var t = DateTime(2026, 12, 25, 10);
    lock.now = () => t;
    await lock.init();
    expect(lock.isActive, isFalse);
    expect(lock.readingLockEnabled, isTrue);
    expect(lock.readingMinutes, 30);

    await lock.start(const Duration(minutes: 10));
    expect(lock.isActive, isTrue);
    expect(lock.remaining.value, const Duration(minutes: 10));

    // A shorter request keeps the later end time; a longer one extends it.
    await lock.start(const Duration(minutes: 5));
    expect(lock.endsAt, DateTime(2026, 12, 25, 10, 10));
    await lock.start(const Duration(minutes: 69));
    expect(lock.endsAt, DateTime(2026, 12, 25, 11, 9));

    // The reading lock does not restart a running lock.
    await lock.startReading();
    expect(lock.endsAt, DateTime(2026, 12, 25, 11, 9));

    t = DateTime(2026, 12, 25, 11, 0);
    await lock.refresh();
    expect(lock.remaining.value, const Duration(minutes: 9));

    await lock.stop();
    expect(lock.isActive, isFalse);
    expect(lock.remaining.value, Duration.zero);

    lock.setReadingMinutes(45);
    await lock.startReading();
    expect(lock.endsAt, DateTime(2026, 12, 25, 11, 45));
    await lock.stop();

    lock.setReadingLockEnabled(false);
    await lock.startReading();
    expect(lock.isActive, isFalse);
  });

  test('format', () {
    expect(FocusLock.format(const Duration(minutes: 24, seconds: 5)), '24:05');
    expect(FocusLock.format(const Duration(minutes: 69)), '1:09:00');
    expect(FocusLock.format(const Duration(seconds: 9)), '0:09');
  });
}
