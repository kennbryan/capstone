import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:msu_wellbeing/core/logging/app_logger.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

part 'reminder_service.g.dart';

/// Text of the reminder. Generic on purpose: it shows on the lock screen,
/// so it never mentions moods, notes, or reports.
typedef ReminderText = ({String title, String body, String channel});

/// The daily check-in reminder, scheduled as a local notification. Nothing
/// leaves the device. Platform failures are logged and reported as false,
/// never thrown, so a reminder can't break the screen that set it.
class ReminderService {
  new([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _dailyId = 1;
  static const _channelId = 'checkin_reminder';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_checkin'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  NotificationDetails _details(ReminderText text) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      text.channel,
      importance: Importance.high,
      priority: Priority.high,
      // Hidden content on a secure lock screen, even though it is generic.
      visibility: NotificationVisibility.private,
    ),
    iOS: const DarwinNotificationDetails(),
  );

  /// Asks for permission to post notifications (Android 13+, iOS).
  /// Returns whether notifications are allowed.
  Future<bool> requestPermission() async {
    try {
      await _init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    } on Object catch (error, stackTrace) {
      AppLogger.error('reminder.permission', error, stackTrace);
      return false;
    }
  }

  /// Shows the reminder every day at [time], replacing any earlier one.
  /// Uses an inexact alarm, so it needs no exact-alarm permission and may
  /// arrive a few minutes late, which is fine for a gentle nudge.
  Future<bool> scheduleDaily(TimeOfDay time, ReminderText text) async {
    try {
      await _init();
      final now = tz.TZDateTime.now(tz.local);
      var next = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        time.hour,
        time.minute,
      );
      if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: _dailyId,
        scheduledDate: next,
        notificationDetails: _details(text),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: text.title,
        body: text.body,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('reminder.schedule', error, stackTrace);
      return false;
    }
  }

  /// Stops the daily reminder.
  Future<void> cancel() async {
    try {
      await _init();
      await _plugin.cancel(id: _dailyId);
    } on Object catch (error, stackTrace) {
      AppLogger.error('reminder.cancel', error, stackTrace);
    }
  }
}

@Riverpod(keepAlive: true)
ReminderService reminderService(Ref ref) => ReminderService();
