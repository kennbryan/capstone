import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/notifications/reminder_service.dart';

/// [ReminderService] that records what it was asked to do instead of
/// talking to the platform.
class FakeReminderService implements ReminderService {
  bool permission = true;
  TimeOfDay? scheduled;
  int cancels = 0;

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<bool> scheduleDaily(TimeOfDay time, ReminderText text) async {
    scheduled = time;
    return true;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    scheduled = null;
  }
}
