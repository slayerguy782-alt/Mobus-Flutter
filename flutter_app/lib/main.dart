import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_target.dart';
import 'firebase_options.dart';
import 'screens/auth_gate_screen.dart';
import 'screens/home_shell.dart';
import 'services/firebase_service.dart';
import 'theme/mobus_theme.dart';

Future<void> main() => bootstrapMobus(
      target: MobusAppTarget.fromEnvironment(),
    );

Future<void> bootstrapMobus({
  MobusAppTarget target = MobusAppTarget.unified,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) => MobusFirebaseService(),
      child: MobusApp(target: target),
    ),
  );
}

class MobusApp extends StatelessWidget {
  const MobusApp({
    super.key,
    this.target = MobusAppTarget.unified,
  });

  final MobusAppTarget target;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();

    return MaterialApp(
      title: target.windowTitle,
      debugShowCheckedModeBanner: false,
      theme: MobusTheme.light(),
      darkTheme: MobusTheme.dark(),
      themeMode: ThemeMode.system,
      home: service.loading
          ? Scaffold(
              backgroundColor: MobusColors.bgDark,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.directions_bus_rounded,
                        size: 56, color: MobusColors.red),
                    const SizedBox(height: 16),
                    const CircularProgressIndicator(color: MobusColors.red),
                    const SizedBox(height: 12),
                    Text(
                      'A iniciar ${target.appTitle}...',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            )
          : service.profile == null
              ? AuthGateScreen(target: target)
              : HomeShell(target: target),
    );
  }
}
