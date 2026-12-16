import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/audio/audio_service.dart';
import 'core/haptics/haptics_service.dart';
import 'core/notifications/notification_service.dart';
import 'core/storage/local_storage.dart';
import 'repositories/dhikr_repository.dart';
import 'router/app_router.dart';

/// Runs an optional startup step. A failing plugin must never keep the app
/// stuck on the launch screen.
Future<void> _guard(String step, Future<void> Function() action) async {
  try {
    await action();
  } catch (e, stack) {
    debugPrint('Startup step "$step" failed: $e');
    debugPrintStack(stackTrace: stack);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Required: the router and every screen read from local storage.
  await LocalStorage.initialize();

  await _guard(
    'reset expired schedules',
    () => DhikrRepository(LocalStorage.instance).resetExpiredSchedules(),
  );
  await _guard('audio', AudioService().initialize);
  await _guard('haptics', HapticsService().initialize);
  await _guard('notifications', NotificationService().initialize);

  // Request notification permission (Android 13+ / iOS) only when the user
  // wants reminders. Reminders are synced after the first frame (app.dart).
  if (LocalStorage.instance.getSettings().reminderNotifications) {
    await _guard(
      'notification permission',
      NotificationService().requestPermission,
    );
  }

  // Deep-link: tapping a dhikr reminder while the app is running opens that
  // dhikr's counter.
  NotificationService().onDhikrReminderTap = (dhikrId) {
    appRouter.push(AppRoutes.counter, extra: dhikrId);
  };

  await _guard(
    'orientation',
    () => SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]),
  );

  runApp(const ProviderScope(child: TasbeehCounterApp()));
}
