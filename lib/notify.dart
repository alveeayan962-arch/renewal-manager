import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'config.dart';
import 'db.dart';
import 'utils.dart';

class _Item {
  _Item(this.time, this.title, this.body);
  final DateTime time;
  final String title;
  final String body;
}

/// Plans all reminders ahead of time with exact alarms, so they ring
/// even when the app is closed. Android restores them after a reboot.
class Notifier {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _busy = false;
  static bool _again = false;

  static const int _maxScheduled = 450;
  static const int _testNowId = 900001;
  static const int _testLaterId = 900002;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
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

  static NotificationDetails _details(String body) {
    final loud = cfg.loudSound;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        loud ? 'rm_loud' : 'rm_normal',
        loud ? 'Reminders (loud)' : 'Reminders (normal)',
        channelDescription: 'Renewal and payment reminders',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        audioAttributesUsage:
            loud ? AudioAttributesUsage.alarm : AudioAttributesUsage.notification,
        additionalFlags: cfg.insistent ? Int32List.fromList(<int>[4]) : null,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
  }

  static Future<void> showNow(String title, String body) async {
    await _plugin.show(_testNowId, title, body, _details(body));
  }

  static Future<void> testLater(Duration after) async {
    final body = 'This is a test. If you see this with sound, reminders work on your phone.';
    await _plugin.zonedSchedule(
      _testLaterId,
      'Test reminder',
      body,
      tz.TZDateTime.from(DateTime.now().add(after), tz.UTC),
      _details(body),
      androidScheduleMode: await _mode(),
    );
  }

  static Future<AndroidScheduleMode> _mode() async {
    try {
      final can = await _android?.canScheduleExactNotifications() ?? true;
      return can ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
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

  static DateTime _at(DateTime day, int h, int m) => DateTime(day.year, day.month, day.day, h, m);

  static Future<void> _run() async {
    final now = DateTime.now();
    final items = <_Item>[];
    final subs = await DB.subs(active: true);
    final dues = (await DB.dues()).where((d) => d.isOpen).toList();
    final accounts = await DB.accounts();
    final limit = now.add(const Duration(days: 60));

    if (cfg.perItemAlerts) {
      for (final s in subs) {
        for (final before in cfg.reminderDays) {
          final day = DateTime(s.expiry.year, s.expiry.month, s.expiry.day - before);
          final t = _at(day, cfg.remindHour, cfg.remindMinute);
          if (t.isAfter(now)) {
            items.add(_Item(
              t,
              'Renew: ${s.customerName} – ${s.product}',
              '${whenText(before)} (${fmtDate(s.expiry)}). Open the app to send a message.',
            ));
          }
        }
      }

      if (cfg.dueAlerts) {
        for (final d in dues) {
          final promised = d.promised;
          if (promised == null) continue;
          var day = promised;
          for (var i = 0; i < 40; i++) {
            final t = _at(day, cfg.remindHour, cfg.remindMinute);
            if (t.isAfter(limit)) break;
            if (t.isAfter(now)) {
              final what = d.title.isEmpty ? '' : ' for ${d.title}';
              items.add(_Item(
                t,
                'Collect money: ${d.customerName}',
                '${money(d.remaining)} due$what. Promised date: ${fmtDate(promised)}.',
              ));
            }
            if (cfg.dueRepeatDays <= 0) break;
            day = DateTime(day.year, day.month, day.day + cfg.dueRepeatDays);
          }
        }
      }

      for (final a in accounts) {
        final exp = a.expiry;
        if (exp == null) continue;
        final befores = <int>{cfg.accountRemindDays, 0};
        for (final before in befores) {
          final day = DateTime(exp.year, exp.month, exp.day - before);
          final t = _at(day, cfg.remindHour, cfg.remindMinute);
          if (t.isAfter(now)) {
            items.add(_Item(
              t,
              'My account: ${a.service}',
              '${a.login.isEmpty ? a.service : a.login} – ${whenText(before).toLowerCase()} (${fmtDate(exp)}). Renew it before your customers lose access.',
            ));
          }
        }
      }
    }

    if (cfg.summaryOn) {
      final start = today();
      for (var k = 0; k <= 30; k++) {
        final day = DateTime(start.year, start.month, start.day + k);
        final t = _at(day, cfg.summaryHour, cfg.summaryMinute);
        if (!t.isAfter(now)) continue;
        var expToday = 0, expTomorrow = 0, expired = 0;
        for (final s in subs) {
          final n = daysBetween(day, s.expiry);
          if (n == 0) expToday++;
          if (n == 1) expTomorrow++;
          if (n < 0) expired++;
        }
        final duesToday = cfg.dueAlerts
            ? dues.where((d) => d.promised != null && daysBetween(day, d.promised!) <= 0).length
            : 0;
        final accSoon = accounts.where((a) {
          if (a.expiry == null) return false;
          final n = daysBetween(day, a.expiry!);
          return n >= 0 && n <= cfg.accountRemindDays;
        }).length;
        if (expToday + expTomorrow + expired + duesToday + accSoon == 0) continue;
        final lines = <String>[
          if (expToday > 0) 'Expires today: $expToday',
          if (expTomorrow > 0) 'Expires tomorrow: $expTomorrow',
          if (expired > 0) 'Already expired: $expired',
          if (duesToday > 0) 'Money to collect: $duesToday',
          if (accSoon > 0) 'My accounts to renew: $accSoon',
        ];
        items.add(_Item(t, 'Today: $expToday renewals, $duesToday payments', lines.join('\n')));
      }
    }

    items.sort((a, b) => a.time.compareTo(b.time));
    final toSchedule = items.length > _maxScheduled ? items.sublist(0, _maxScheduled) : items;

    // Cancel old plans (keeps notifications already on screen).
    final pending = await _plugin.pendingNotificationRequests();
    for (final p in pending) {
      if (p.id == _testLaterId) continue;
      await _plugin.cancel(p.id);
    }

    final mode = await _mode();
    for (var i = 0; i < toSchedule.length; i++) {
      final it = toSchedule[i];
      await _plugin.zonedSchedule(
        i + 1,
        it.title,
        it.body,
        tz.TZDateTime.from(it.time, tz.UTC),
        _details(it.body),
        androidScheduleMode: mode,
      );
    }
  }
}
