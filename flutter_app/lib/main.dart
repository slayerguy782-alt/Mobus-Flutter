import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'screens/auth_gate_screen.dart';
import 'screens/home_shell.dart';
import 'services/firebase_service.dart';
import 'theme/mobus_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(
    ChangeNotifierProvider(
      create: (_) => MobusFirebaseService(),
      child: const MobusApp(),
    ),
  );
}

class MobusApp extends StatelessWidget {
  const MobusApp({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();

    return MaterialApp(
      title: 'MôBus — Transporte Escolar Inteligente',
      debugShowCheckedModeBanner: false,
      theme: MobusTheme.light(),
      darkTheme: MobusTheme.dark(),
      themeMode: ThemeMode.system,
      home: service.loading
          ? const Scaffold(
              backgroundColor: MobusColors.bgDark,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.directions_bus_rounded,
                        size: 56, color: MobusColors.red),
                    SizedBox(height: 16),
                    CircularProgressIndicator(color: MobusColors.red),
                    SizedBox(height: 12),
                    Text('A iniciar MôBus...',
                        style: TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            )
          : service.profile == null
              ? const AuthGateScreen()
              : const HomeShell(),
    );
  }
}
