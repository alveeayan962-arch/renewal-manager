import 'dart:ui' show Color;

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'config.dart';
import 'db.dart';
import 'utils.dart';

/// What needs attention on one day.
class DayPlan {
  DayPlan(this.day);
  final DateTime day;
  final Map<int, List<Sub>> expiring = {}; // days-before -> subs
  final List<Sub> overstaying = [];
  final List<Due> dues = [];
  final List<Account> accounts = [];

  int get renewCount => expiring.values.fold(0, (a, l) => a + l.length) + overstaying.length;
  bool get isEmpty => renewCount == 0 && dues.isEmpty && accounts.isEmpty;

  String get title {
    final parts = <String>[
      if (renewCount > 0) '$renewCount to renew',
      if (dues.isNotEmpty) '${dues.length} payment${dues.length == 1 ? '' : 's'}',
      if (accounts.isNotEmpty) '${accounts.length} my account${accounts.length == 1 ? '' : 's'}',
    ];
    return 'Today: ${parts.join(' · ')}';
  }

  static String _names(List<String> names) {
    if (names.length <= 5) return names.join(', ');
    return '${names.take(5).join(', ')} +${names.length - 5} more';
  }

  String get body {
    final lines = <String>[];
    final keys = expiring.keys.toList()..sort();
    for (final k in keys) {
      final list = expiring[k]!;
      final label = k == 0 ? 'Ends today' : (k == 1 ? 'Ends tomorrow' : 'Ends in $k days');
      lines.add('$label: ${_names([for (final s in list) '${s.who} (${s.product})'])}');
    }
    if (overstaying.isNotEmpty) {
      lines.add('Using extra days: ${_names([
            for (final s in overstaying) '${s.who} (${-daysBetween(day, s.expiry)}d)'
          ])}');
    }
    if (dues.isNotEmpty) {
      lines.add('Collect money: ${_names([for (final d in dues) '${d.customerName} ${money(d.remaining)}'])}');
    }
    if (accounts.isNotEmpty) {
      lines.add('My accounts ending: ${_names([for (final a in accounts) a.title])}');
    }
    return lines.join('\n');
  }
}

/// One notification and one alarm per day, planned 30 days ahead.
/// Both work when the app is closed and come back after a phone restart.
class Notifier {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _busy = false;
  static bool _again = false;

  static const int _testId = 900001;
  static const int _testAlarmId = 900002;
  static const int _days = 30;

  static int dayId(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    const settings = InitializationSettings(android: AndroidInitializationSettings('ic_notify'));
    await _plugin.initialize(settings);
    try {
      await Alarm.init();
    } catch (e) {
      debugPrint('alarm init error: $e');
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<void> askPermissions() async {
    final a = _android;
    if (a == null) return;
    try {
      await a.requestNotificationsPermission();
      final canExact = await a.canScheduleExactNotifications() ?? true;
      if (!canExact) await a.requestExactAlarmsPermission();
    } catch (e) {
      debugPrint('permission error: $e');
    }
  }

  // ---------- Notification ----------
  static String _channelId(String sound) => 'rm3_$sound';

  static NotificationDetails _details(String title, String body, {String? sound}) {
    final snd = sound ?? cfg.notifSound;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId(snd),
        'Daily reminder – ${soundNames[snd] ?? snd}',
        channelDescription: 'One daily list of renewals and payments',
        icon: 'ic_notify',
        color: const Color(0xFF2563EB),
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: snd == 'default' ? null : RawResourceAndroidNotificationSound(snd),
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        ongoing: true,
        autoCancel: true,
        ticker: title,
        styleInformation: BigTextStyleInformation(body, contentTitle: title),
      ),
    );
  }

  static Future<void> previewNotification(String sound) async {
    const body = 'This is how your daily reminder will sound.';
    final title = 'Sound: ${soundNames[sound] ?? sound}';
    await _plugin.show(_testId, title, body, _details(title, body, sound: sound));
  }

  static Future<void> cleanupChannels() async {
    final a = _android;
    if (a == null) return;
    try {
      final keep = _channelId(cfg.notifSound);
      final channels = await a.getNotificationChannels() ?? [];
      for (final c in channels) {
        final ours = c.id.startsWith('rm_') || c.id.startsWith('rm2_') || c.id.startsWith('rm3_');
        if (ours && c.id != keep) await a.deleteNotificationChannel(c.id);
      }
    } catch (e) {
      debugPrint('channel cleanup error: $e');
    }
  }

  // ---------- Alarm ----------
  static AlarmSettings _alarm(int id, DateTime at, String title, String body, {String? sound}) {
    final snd = sound ?? cfg.alarmSound;
    return AlarmSettings(
      id: id,
      dateTime: at,
      assetAudioPath: snd == 'default' ? null : 'assets/sounds/$snd.wav',
      loopAudio: true,
      vibrate: true,
      warningNotificationOnKill: false,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      volumeSettings: VolumeSettings.fade(fadeDuration: const Duration(seconds: 3)),
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notify',
        iconColor: const Color(0xFF2563EB),
        androidStopAlarmOnDismiss: false,
      ),
    );
  }

  static Future<void> previewAlarm(String sound) async {
    await Alarm.set(
      alarmSettings: _alarm(_testAlarmId, DateTime.now().add(const Duration(seconds: 2)), 'Alarm test',
          'Tap Stop or open the app to silence it.',
          sound: sound),
    );
  }

  static Future<void> stopTestAlarm() async {
    try {
      await Alarm.stop(_testAlarmId);
    } catch (_) {}
  }

  static Future<void> testIn(Duration after) async {
    final at = DateTime.now().add(after);
    if (cfg.notifOn) {
      const body = 'If you hear this, notifications work.';
      await _plugin.zonedSchedule(
        _testId,
        'Test: daily reminder',
        body,
        tz.TZDateTime.from(at, tz.UTC),
        _details('Test: daily reminder', body),
        androidScheduleMode: await _mode(),
      );
    }
    if (cfg.alarmOn) {
      await Alarm.set(
        alarmSettings: _alarm(_testAlarmId, at.add(const Duration(seconds: 20)), 'Test alarm',
            'If you hear this, the alarm works. Open the app to stop it.'),
      );
    }
  }

  /// Called whenever the app is opened: stop ringing alarms, clear today's reminder.
  static Future<void> onAppOpened() async {
    try {
      final now = DateTime.now();
      for (final a in await Alarm.getAlarms()) {
        if (!a.dateTime.isAfter(now)) await Alarm.stop(a.id);
      }
      await _plugin.cancel(dayId(today()));
    } catch (e) {
      debugPrint('onAppOpened error: $e');
    }
    await rescheduleAll();
  }

  static Future<AndroidScheduleMode> _mode() async {
    try {
      final can = await _android?.canScheduleExactNotifications() ?? true;
      return can ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
  }

  // ---------- Planning ----------
  static DayPlan planFor(DateTime day, List<Sub> subs, List<Due> dues, List<Account> accounts) {
    final p = DayPlan(day);
    for (final s in subs) {
      if (s.noEnd) continue;
      final n = daysBetween(day, s.expiry);
      if (n < 0) {
        p.overstaying.add(s);
      } else if (cfg.reminderDays.contains(n)) {
        p.expiring.putIfAbsent(n, () => []).add(s);
      }
    }
    for (final d in dues) {
      if (d.promised != null && daysBetween(day, d.promised!) <= 0) p.dues.add(d);
    }
    for (final a in accounts) {
      if (a.expiry == null) continue;
      final n = daysBetween(day, a.expiry!);
      if (n >= 0 && n <= cfg.accountRemindDays) p.accounts.add(a);
    }
    return p;
  }

  static Future<void> rescheduleAll() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _run();
      } while (_again);
    } catch (e) {
      debugPrint('reschedule error: $e');
    } finally {
      _busy = false;
    }
  }

  static Future<void> _run() async {
    await cleanupChannels();
    final now = DateTime.now();
    final subs = await DB.subs(active: true);
    final dues = (await DB.dues()).where((d) => d.isOpen).toList();
    final accounts = await DB.accounts();

    // Remove old plans (keeps tests and alarms ringing right now).
    final pending = await _plugin.pendingNotificationRequests();
    for (final p in pending) {
      if (p.id != _testId) await _plugin.cancel(p.id);
    }
    try {
      for (final a in await Alarm.getAlarms()) {
        if (a.id != _testAlarmId && a.dateTime.isAfter(now)) await Alarm.stop(a.id);
      }
    } catch (e) {
      debugPrint('alarm list error: $e');
    }

    final mode = await _mode();
    final start = today();
    for (var k = 0; k <= _days; k++) {
      final day = DateTime(start.year, start.month, start.day + k);
      final plan = planFor(day, subs, dues, accounts);
      if (plan.isEmpty) continue;
      final id = dayId(day);

      if (cfg.notifOn) {
        final t = DateTime(day.year, day.month, day.day, cfg.notifHour, cfg.notifMinute);
        if (t.isAfter(now)) {
          await _plugin.zonedSchedule(
            id,
            plan.title,
            plan.body,
            tz.TZDateTime.from(t, tz.UTC),
            _details(plan.title, plan.body),
            androidScheduleMode: mode,
          );
        }
      }
      if (cfg.alarmOn) {
        final t = DateTime(day.year, day.month, day.day, cfg.alarmHour, cfg.alarmMinute);
        // Today's alarm is skipped once you have opened the app after the reminder.
        final seenToday = k == 0 &&
            cfg.notifOn &&
            !DateTime(day.year, day.month, day.day, cfg.notifHour, cfg.notifMinute).isAfter(now);
        if (t.isAfter(now) && !seenToday) {
          try {
            await Alarm.set(
                alarmSettings: _alarm(id, t, '⏰ ${plan.title}', 'Open the app to see who. The alarm stops when you open it.'));
          } catch (e) {
            debugPrint('alarm set error: $e');
          }
        }
      }
    }
  }
}
