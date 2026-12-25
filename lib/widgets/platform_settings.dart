import 'package:flutter/foundation.dart';

import '../services/focus_lock.dart';
import '../services/native_bridge.dart';
import '../services/reminder_plan.dart' show minutesPerDay;
import '../services/reminder_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart';

/// Settings groups for the focus lock and study-call reminders.
class PlatformSettingsSection extends StatelessWidget {
  const PlatformSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final lock = FocusLock.instance;
    final rem = ReminderService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([lock, rem]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup('Focus', children: _FocusSettings(lock: lock).rows(context)),
          SettingsGroup('Study calls', children: _ReminderSettings(rem: rem).rows(context)),
        ],
      ),
    );
  }
}

String _fmtMinute(BuildContext context, int m) => MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: m ~/ 60, minute: m % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

class _FocusSettings {
  final FocusLock lock;
  const _FocusSettings({required this.lock});

  List<Widget> rows(BuildContext context) {
    final c = AppColors.of(context);
    final how = kIsWeb
        ? 'Fullscreen with a timer'
        : NativeBridge.isAndroid
            ? 'Pins the app while you read'
            : 'A timer while you read';
    return [
      SettingBlock(
        icon: Icons.lock_outline_rounded,
        title: 'Lock in when reading',
        subtitle: how,
        trailing: Switch(value: lock.readingLockEnabled, onChanged: lock.setReadingLockEnabled),
        onTap: () => lock.setReadingLockEnabled(!lock.readingLockEnabled),
      ),
      SettingBlock(
        icon: Icons.hourglass_bottom_rounded,
        title: 'Session length',
        trailing: ValueMenu<int>(
          tooltip: 'Session length',
          items: [for (final m in FocusLock.minuteChoices) (m, '$m min')],
          value: lock.readingMinutes,
          onChanged: lock.readingLockEnabled ? lock.setReadingMinutes : null,
        ),
      ),
      if (lock.isActive)
        SettingBlock(
          icon: Icons.timer_outlined,
          color: c.warm,
          title: 'Focus session running',
          subtitle: null,
          trailing: TextButton(onPressed: lock.stop, child: const Text('End')),
          child: ValueListenableBuilder<Duration>(
            valueListenable: lock.remaining,
            builder: (context, left, _) => Text('${FocusLock.format(left)} left', style: TextStyle(color: c.muted, fontSize: 13)),
          ),
        ),
    ];
  }
}

class _ReminderSettings {
  final ReminderService rem;
  const _ReminderSettings({required this.rem});

  Future<void> _toggle(BuildContext context, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await rem.setEnabled(on);
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(kIsWeb
            ? 'The browser did not allow notifications, so study calls stay off.'
            : 'Notifications are not allowed, so study calls stay off. You can allow them in system settings.'),
      ));
    }
  }

  Future<void> _pickTime(BuildContext context, {required bool start}) async {
    final s = rem.settings;
    final m = start ? s.startMinute : s.endMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: start ? 'Calls start at' : 'Calls end at',
    );
    if (picked == null) return;
    final v = (picked.hour * 60 + picked.minute).clamp(0, minutesPerDay - 1);
    await rem.update((x) => start ? x.startMinute = v : x.endMinute = v);
  }

  List<Widget> rows(BuildContext context) {
    final c = AppColors.of(context);
    final s = rem.settings;
    final app = AppScope.of(context);

    if (!rem.supported) {
      return [
        const SettingBlock(icon: Icons.call_outlined, title: 'Study calls', subtitle: 'Available on Android phones and in the browser'),
      ];
    }
    final webBlocked = kIsWeb && rem.webPermission == 'denied';
    final crosses = s.endMinute < s.startMinute;
    final next = rem.nextCall;
    String? nextLine;
    if (s.enabled && next != null && next.at != null) {
      final topic = app.content.topic(next.topicId)?.title ?? next.topicId;
      final day = _dayWord(next.at!);
      nextLine = '$topic · $day at ${_fmtMinute(context, next.at!.hour * 60 + next.at!.minute)}';
    }

    Widget timeButton(bool start) => Material(
          color: c.sunken,
          borderRadius: BorderRadius.circular(Radii.control),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: () => _pickTime(context, start: start),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              child: Text(_fmtMinute(context, start ? s.startMinute : s.endMinute),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface)),
            ),
          ),
        );

    return [
      SettingBlock(
        icon: Icons.call_outlined,
        title: 'Study calls',
        subtitle: webBlocked
            ? 'Notifications are blocked for this site in the browser'
            : kIsWeb
                ? 'A different subject each call · rings while this page is open'
                : 'A different subject each call',
        trailing: Switch(value: s.enabled, onChanged: webBlocked ? null : (v) => _toggle(context, v)),
        onTap: webBlocked ? null : () => _toggle(context, !s.enabled),
      ),
      SettingBlock(
        icon: Icons.repeat_rounded,
        title: 'Ring every',
        trailing: ValueMenu<int>(
          tooltip: 'Ring every',
          items: [for (var h = 1; h <= 6; h++) (h, h == 1 ? '1 hour' : '$h hours')],
          value: s.intervalHours,
          onChanged: (h) => rem.update((x) => x.intervalHours = h),
        ),
      ),
      SettingBlock(
        icon: Icons.schedule_rounded,
        title: 'Calling hours',
        subtitle: crosses ? 'Runs past midnight' : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            timeButton(true),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('–', style: TextStyle(color: c.muted))),
            timeButton(false),
          ],
        ),
      ),
      if (nextLine != null) SettingBlock(icon: Icons.notifications_active_outlined, title: 'Next call', subtitle: nextLine),
      SettingBlock(
        icon: Icons.ring_volume_outlined,
        title: 'Try a call',
        trailing: Icon(Icons.play_circle_outline_rounded, size: 22, color: c.warmText),
        onTap: () {
          rem.testCall();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(NativeBridge.isAndroid
                ? 'A test call rings in about 8 seconds. Lock the phone to see it full screen.'
                : 'A test call rings in a few seconds.'),
          ));
        },
      ),
      if (NativeBridge.isAndroid && s.enabled && !rem.exactAlarms)
        SettingBlock(
          icon: Icons.alarm_on_outlined,
          title: 'Ring on time',
          subtitle: 'Without exact alarms, calls may ring a few minutes late',
          trailing: Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
          onTap: rem.requestExactAlarms,
        ),
      if (NativeBridge.isAndroid && s.enabled)
        SettingBlock(
          icon: Icons.fullscreen_rounded,
          title: 'Allow full-screen calls',
          trailing: Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
          onTap: rem.requestFullScreen,
        ),
    ];
  }

  static String _dayWord(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day).difference(today).inDays;
    return switch (d) { 0 => 'today', 1 => 'tomorrow', _ => 'in $d days' };
  }
}
