import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../data/models/moment.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const int _dailyReminderId = 1001;
  static const String _capsulePayloadPrefix = 'capsule:';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _capsuleTapController =
      StreamController<String>.broadcast();
  bool _initialized = false;

  /// Emits the target `YYYY-MM-DD` local date whenever the user taps a Time
  /// Capsule unlock notification while the app is running or backgrounded.
  Stream<String> get onCapsuleNotificationTapped => _capsuleTapController.stream;

  /// Builds a canonical payload for Time Capsule unlock notifications.
  static String capsulePayloadForDate(String localDate) =>
      '$_capsulePayloadPrefix$localDate';

  /// Extracts `YYYY-MM-DD` from a Time Capsule notification payload, or `null`.
  static String? parseCapsuleDatePayload(String? payload) {
    if (payload == null || !payload.startsWith(_capsulePayloadPrefix)) {
      return null;
    }
    final datePart = payload.substring(_capsulePayloadPrefix.length).trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(datePart)) {
      return null;
    }
    return datePart;
  }

  static const Map<int, String> _preferredLocationByOffsetMinutes = {
    420: 'Asia/Ho_Chi_Minh', // UTC+7
    480: 'Asia/Singapore', // UTC+8
    540: 'Asia/Tokyo', // UTC+9
    330: 'Asia/Kolkata', // UTC+5:30
    0: 'Europe/London', // UTC+0
    60: 'Europe/Paris', // UTC+1
    120: 'Europe/Athens', // UTC+2
    -300: 'America/New_York', // UTC-5
    -360: 'America/Chicago', // UTC-6
    -420: 'America/Denver', // UTC-7
    -480: 'America/Los_Angeles', // UTC-8
    600: 'Australia/Sydney', // UTC+10
  };

  /// Pure helper resolving an IANA [tz.Location] matching [deviceOffset]
  /// (fixing the UTC-default scheduling bug without requiring extra native plugins).
  static tz.Location resolveLocationForOffset(
    Duration deviceOffset, {
    DateTime? referenceUtc,
  }) {
    final mins = deviceOffset.inMinutes;
    final refEpochMs =
        (referenceUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;

    final preferredName = _preferredLocationByOffsetMinutes[mins];
    if (preferredName != null) {
      final loc = tz.timeZoneDatabase.locations[preferredName];
      if (loc != null && loc.timeZone(refEpochMs).offset == deviceOffset) {
        return loc;
      }
    }

    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(refEpochMs).offset == deviceOffset) {
        return loc;
      }
    }
    return tz.UTC;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    try {
      final loc = resolveLocationForOffset(DateTime.now().timeZoneOffset);
      tz.setLocalLocation(loc);
    } catch (_) {}

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final targetDate = parseCapsuleDatePayload(response.payload);
        if (targetDate != null) {
          _capsuleTapController.add(targetDate);
        }
      },
    );
    _initialized = true;
  }

  /// Returns the target `YYYY-MM-DD` date if the app was cold-launched by
  /// tapping a Time Capsule unlock notification.
  Future<String?> getInitialCapsuleDateFromLaunch() async {
    try {
      await initialize();
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return parseCapsuleDatePayload(details?.notificationResponse?.payload);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> requestPermission() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return true;
  }

  Future<void> scheduleDailyReminder({
    required TimeOfDay time,
    required bool isVi,
    int? onThisDayYearsAgo,
    bool skipToday = false,
  }) async {
    await initialize();
    // Always re-sync local timezone in case the user traveled across time zones!
    try {
      tz.setLocalLocation(resolveLocationForOffset(DateTime.now().timeZoneOffset));
    } catch (_) {}
    await _plugin.cancel(id: _dailyReminderId);

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (skipToday || scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const androidDetails = AndroidNotificationDetails(
      'jotlook_daily_reminder',
      'Daily Moment Reminder',
      channelDescription: 'Gentle daily reminder to capture a Jotlook moment',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    final body = (onThisDayYearsAgo != null && onThisDayYearsAgo > 0)
        ? (isVi
            ? 'Bạn có kỷ niệm từ $onThisDayYearsAgo năm trước hôm nay — mở Jotlook xem lại và chụp khoảnh khắc mới nhé.'
            : 'You have a memory from $onThisDayYearsAgo yr ago today — revisit it and capture a new moment.')
        : (isVi
            ? 'Lưu lại một khoảnh khắc hôm nay nhé.'
            : 'Capture a quiet moment for today.');

    await _plugin.zonedSchedule(
      id: _dailyReminderId,
      title: 'Jotlook',
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> cancelDailyReminder() async {
    await initialize();
    await _plugin.cancel(id: _dailyReminderId);
  }

  /// Schedules a one-shot Time-Lock Capsule unlock notification on the exact
  /// future date when a sealed memory is ready to be unsealed, carrying the
  /// target [localDate] payload so tapping opens that exact day directly.
  Future<void> scheduleUnlockNotification({
    required String momentId,
    required String localDate,
    required DateTime unlockAtLocal,
    required bool isVi,
  }) async {
    try {
      await initialize();
      final notifId = 20000 + (momentId.hashCode.abs() % 500000);
      await _plugin.cancel(id: notifId);

      final now = DateTime.now();
      if (!unlockAtLocal.isAfter(now)) return;

      final scheduled = tz.TZDateTime.from(unlockAtLocal, tz.local);
      const androidDetails = AndroidNotificationDetails(
        'jotlook_time_capsule',
        'Time Capsule Unlock',
        channelDescription: 'Notifies when a sealed Jotlook memory unlocks',
        importance: Importance.high,
        priority: Priority.high,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      );

      await _plugin.zonedSchedule(
        id: notifId,
        title: isVi ? 'Hộp thời gian đã sẵn sàng mở' : 'A Time Capsule unlocked',
        body: isVi
            ? 'Một khoảnh khắc bạn gửi cho tương lai đã đến ngày mở niêm phong.'
            : 'A memory you sealed for your future self is ready to open.',
        scheduledDate: scheduled,
        notificationDetails: details,
        payload: capsulePayloadForDate(localDate),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {}
  }

  Future<void> cancelUnlockNotification(String momentId) async {
    try {
      await initialize();
      final notifId = 20000 + (momentId.hashCode.abs() % 500000);
      await _plugin.cancel(id: notifId);
    } catch (_) {}
  }

  /// Re-schedules Android unlock notifications for every future Time Capsule
  /// (used automatically after importing a ZIP backup on a new phone!).
  Future<void> rescheduleAllTimeCapsules({
    required List<Moment> moments,
    required bool isVi,
  }) async {
    for (final m in moments) {
      if (m.isTimeLocked && m.unlockDateTime != null) {
        await scheduleUnlockNotification(
          momentId: m.id,
          localDate: m.localDate,
          unlockAtLocal: m.unlockDateTime!,
          isVi: isVi,
        );
      }
    }
  }

  Future<void> cancelAllUnlockNotifications(List<Moment> moments) async {
    for (final m in moments) {
      if (m.unlockAt != null) {
        await cancelUnlockNotification(m.id);
      }
    }
  }
}
