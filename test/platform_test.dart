import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/data/content_loader.dart';
import 'package:gate_study/screens/incoming_call_screen.dart';
import 'package:gate_study/screens/reader_screen.dart';
import 'package:gate_study/services/focus_lock.dart';
import 'package:gate_study/services/platform_services.dart';
import 'package:gate_study/services/reminder_service.dart';
import 'package:gate_study/state/app_state.dart';
import 'package:gate_study/theme.dart';
import 'package:gate_study/ui.dart';
import 'package:gate_study/widgets/glass_nav.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('opening a reader starts the reading focus lock; call screen opens the topic', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final content = await tester.runAsync(ContentLoader.load);
    final state = AppState(content!, prefs);
    await tester.runAsync(() => FocusLock.instance.init(prefs));
    FocusLock.instance.now = () => tester.binding.clock.now();
    expect(FocusLock.instance.isActive, isFalse);

    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        navigatorKey: PlatformServices.navigatorKey,
        navigatorObservers: PlatformServices.observers,
        builder: PlatformServices.builder,
        home: const Scaffold(body: Text('home')),
      ),
    ));
    PlatformServices.navigatorKey.currentState!.push(ReaderScreen.route('pds-recursion'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(FocusLock.instance.isActive, isTrue);
    expect(FocusLock.instance.remaining.value, const Duration(minutes: 30));
    // The countdown pill is shown above the page.
    expect(find.text('30:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('29:58'), findsOneWidget);
    FocusLock.instance.stop(); // not awaited: the platform channel only answers between pumps
    await tester.pump();
    expect(find.text('29:58'), findsNothing);

    // Back home, then an incoming study call; Accept opens the reader.
    PlatformServices.navigatorKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    FocusLock.instance.setReadingLockEnabled(false);
    const call = StudyCall(subjectId: 'pds', topicId: 'pds-recursion', tip: 'Revise daily.', credit: 'A. Topper, AIR 1');
    PlatformServices.navigatorKey.currentState!.push(IncomingCallScreen.route(call));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Incoming study call'), findsOneWidget);
    expect(find.text('Revise daily.'), findsOneWidget);
    expect(find.text('— A. Topper, AIR 1'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.byType(IncomingCallScreen), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    FocusLock.instance.setReadingLockEnabled(true);
    state.dispose();
  });

  testWidgets('glass bottom bar slides away while scrolling down and returns on scroll up', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: GlassBottomNavScaffold(
        selectedIndex: 0,
        body: ListView(children: [for (var i = 0; i < 60; i++) SizedBox(height: 60, child: Text('row $i'))]),
        navigationBar: NavigationBar(
          selectedIndex: 0,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.tune_outlined), label: 'Settings'),
          ],
        ),
      ),
    ));
    AnimatedSlide slide() => tester.widget<AnimatedSlide>(find.byType(AnimatedSlide));
    expect(slide().offset, Offset.zero);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(slide().offset, isNot(Offset.zero));
    await tester.drag(find.byType(ListView), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(slide().offset, Offset.zero);
  });
}
