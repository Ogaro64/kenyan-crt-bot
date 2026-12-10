import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'models/crt_models.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/foreground_service.dart';
import 'services/secure_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  ForegroundServiceController.init();
  final saved = await SecureStorageService().loadCredentials();
  runApp(KenyanCrtBotApp(initialCreds: saved));
}

class KenyanCrtBotApp extends StatelessWidget {
  final BrokerCredentials? initialCreds;
  const KenyanCrtBotApp({super.key, this.initialCreds});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CRT Android Bot',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.amber,
          brightness: Brightness.dark,
        ),
      ),
      home: initialCreds == null
          ? const LoginScreen()
          : HomeScreen(credentials: initialCreds!),
    );
  }
}
