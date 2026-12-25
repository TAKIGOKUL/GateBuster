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
        title: 'Reading session length',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in FocusLock.minuteChoices)
              SelectChip(
                label: '$m min',
                selected: lock.readingMinutes == m,
                onTap: lock.readingLockEnabled ? () => lock.setReadingMinutes(m) : null,
              ),
          ],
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

    Widget timeButton(bool start) => OutlinedButton(
          onPressed: () => _pickTime(context, start: start),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(40), padding: EdgeInsets.zero),
          child: Text(_fmtMinute(context, start ? s.startMinute : s.endMinute)),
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
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var h = 1; h <= 6; h++)
              SelectChip(label: '$h h', selected: s.intervalHours == h, onTap: () => rem.update((x) => x.intervalHours = h)),
          ],
        ),
      ),
      SettingBlock(
        icon: Icons.schedule_rounded,
        title: 'Calling hours',
        subtitle: crosses ? 'Runs past midnight' : null,
        child: Row(
          children: [
            Expanded(child: timeButton(true)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('to', style: TextStyle(color: c.muted))),
            Expanded(child: timeButton(false)),
          ],
        ),
      ),
      if (nextLine != null) SettingBlock(icon: Icons.notifications_active_outlined, title: 'Next call', subtitle: nextLine),
      SettingBlock(
        icon: Icons.ring_volume_outlined,
        title: 'Try a call',
        trailing: Icon(Icons.play_arrow_rounded, size: 22, color: c.warmText),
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
