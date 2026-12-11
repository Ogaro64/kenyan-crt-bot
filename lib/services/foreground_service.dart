import 'package:flutter_foreground_task/flutter_foreground_task.dart';

@pragma('vm:entry-point')
void startForegroundCallback() {
 FlutterForegroundTask.setTaskHandler(CrtForegroundTaskHandler());
}

class CrtForegroundTaskHandler extends TaskHandler {
 @override
 Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

 @override
 void onRepeatEvent(DateTime timestamp) {
 FlutterForegroundTask.sendDataToMain({'tick': timestamp.toIso8601String()});
 }

 @override
 Future<void> onDestroy(DateTime timestamp) async {}
}

class ForegroundServiceController {
 static void init() {
 FlutterForegroundTask.init(
 androidNotificationOptions: AndroidNotificationOptions(
 channelId: 'crt_bot_foreground',
 channelName: 'CRT Trading Robot 24/7',
 channelDescription: 'Keeps the MT4/MT5 CRT trading bot active when screen is locked.',
 channelImportance: NotificationChannelImportance.LOW,
 priority: NotificationPriority.LOW,
 ),
 iosNotificationOptions: const IOSNotificationOptions(showNotification: true, playSound: false),
 foregroundTaskOptions: ForegroundTaskOptions(
 eventAction: ForegroundTaskEventAction.repeat(15000),
 autoRunOnBoot: true,
 allowWakeLock: true,
 allowWifiLock: true,
 ),
 );
 }

 /// Starts the foreground service and returns failures to the UI so it does
 /// not claim the bot is running when permissions or startup fail.
 /// Battery-optimisation decline still proceeds, just less reliably.
 static Future<ServiceRequestResult> requestPermissionsAndStart() async {
 final notificationPermission = await FlutterForegroundTask.requestNotificationPermission();
 if (notificationPermission != NotificationPermission.granted) {
 return ServiceRequestFailure(
 error: StateError('Notification permission ${notificationPermission.name}'),
 );
 }
 if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
 await FlutterForegroundTask.requestIgnoreBatteryOptimization();
 }
 if (await FlutterForegroundTask.isRunningService) {
 return await FlutterForegroundTask.restartService();
 }
 return await FlutterForegroundTask.startService(
 notificationTitle: 'CRT Robot Active',
 notificationText: 'Monitoring XAUUSD, XAGUSD, USDJPY & GBPUSD 24/7',
 callback: startForegroundCallback,
 );
 }

 static Future<void> stop() async {
 await FlutterForegroundTask.stopService();
 }
}
