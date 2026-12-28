import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Optional local push reminder service for Ritm shift & goal check-ins.
class NotificationService {
  NotificationService();

  static const int _dailyReminderId = 2001;
  static const String _channelId = 'ritm_reminders';
  static const String _channelName = 'Напоминания Ritm';
  static const String _channelDescription =
      'Спокойные ежедневные напоминания о сменах и целях';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initFuture;
  Future<void> _opQueue = Future.value();

  bool get _isLinux =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final prev = _opQueue;
    final next = prev.then((_) => action());
    _opQueue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _refreshLocalTimeZone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      _applyOffsetFallbackTimeZone();
    }
  }

  void _applyOffsetFallbackTimeZone() {
    final offset = DateTime.now().timeZoneOffset;
    if (offset.inMinutes % 60 != 0) return;
    final hours = offset.inHours;
    if (hours == 0) {
      try {
        tz.setLocalLocation(tz.getLocation('Etc/GMT'));
      } catch (_) {}
      return;
    }
    // POSIX Etc/GMT signs are inverted: UTC+5 corresponds to Etc/GMT-5.
    if (hours >= -12 && hours <= 14) {
      final sign = hours > 0 ? '-' : '+';
      try {
        tz.setLocalLocation(tz.getLocation('Etc/GMT$sign${hours.abs()}'));
      } catch (_) {}
    }
  }

  Future<void> initialize() => _initFuture ??= _doInitialize();

  Future<void> _doInitialize() async {
    if (_initialized || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      await _refreshLocalTimeZone();
      const androidSettings =
          AndroidInitializationSettings('ic_stat_ritm');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Открыть',
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        linux: linuxSettings,
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      _initFuture = null;
    }
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb || _isLinux) return false;
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      if (macos != null) {
        return await macos.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String body,
  }) => _enqueue(() async {
    if (kIsWeb || _isLinux) return false;
    try {
      await initialize();
      if (!_initialized) return false;
      await _refreshLocalTimeZone();
      final safeHour = hour.clamp(0, 23);
      final safeMinute = minute.clamp(0, 59);
      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        safeHour,
        safeMinute,
      );
      if (!scheduled.isAfter(now)) {
        scheduled = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + 1,
          safeHour,
          safeMinute,
        );
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          icon: 'ic_stat_ritm',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      );

      await _plugin.zonedSchedule(
        id: _dailyReminderId,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Ritm — проверь график',
        body: body,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (_) {
      return false;
    }
  });

  Future<void> cancelDailyReminder() => _enqueue(() async {
    if (kIsWeb) return;
    try {
      await initialize();
      if (!_initialized) return;
      await _plugin.cancel(id: _dailyReminderId);
    } catch (_) {
      // Ignore safely.
    }
  });
}
