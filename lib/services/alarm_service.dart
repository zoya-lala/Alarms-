import 'package:alarm/alarm.dart';

import '../models/alarm_item.dart';

class AlarmService {
  static Future<void> scheduleAll(List<AlarmItem> alarms) async {
    for (final alarm in alarms) {
      if (alarm.time.isAfter(DateTime.now())) {
        final settings = AlarmSettings(
          id: alarm.id,
          dateTime: alarm.time,
          assetAudioPath: 'assets/alarm.mp3',
          notificationSettings: NotificationSettings(
            title: alarm.title,
            body: 'Tap to dismiss',
            // Shows a full-screen alarm UI when device is locked
            stopButton: 'Dismiss',
            icon: 'notification_icon',
          ),
          loopAudio: true,
          vibrate: true,
          volumeSettings: VolumeSettings.fade(
            volume: 0.5,
            fadeDuration: const Duration(seconds: 3),
          ),
          warningNotificationOnKill: true,
        );
        await Alarm.set(alarmSettings: settings);
      }
    }
  }

  static Future<void> cancelAll(List<AlarmItem> alarms) async {
    for (final alarm in alarms) {
      await Alarm.stop(alarm.id);
    }
  }
}
