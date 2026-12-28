import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app_target.dart';
import 'firebase_options.dart';
import 'screens/auth_gate_screen.dart';
import 'screens/home_shell.dart';
import 'services/firebase_service.dart';
import 'theme/mobus_theme.dart';
import 'widgets/urban_facade_backdrop.dart';

Future<void> main() => bootstrapMobus(
      target: MobusAppTarget.fromEnvironment(),
    );

Future<void> bootstrapMobus({
  MobusAppTarget target = MobusAppTarget.unified,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: MobusColors.bgDark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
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
    final isClientLight = target == MobusAppTarget.client;

    return MaterialApp(
      title: target.windowTitle,
      debugShowCheckedModeBanner: false,
      theme: MobusTheme.light(),
      darkTheme: MobusTheme.dark(),
      themeMode: target == MobusAppTarget.client
          ? ThemeMode.light
          : target == MobusAppTarget.driver
              ? ThemeMode.dark
              : ThemeMode.dark,
      home: service.loading
          ? Scaffold(
              backgroundColor:
                  isClientLight ? MobusColors.bgLight : MobusColors.loginDark,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  UrbanFacadeBackdrop(dark: !isClientLight),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          isClientLight
                              ? 'assets/images/mobus-logo-light.png'
                              : 'assets/images/mobus-logo-dark.png',
                          width: 210,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 28),
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: MobusColors.red,
                            strokeWidth: 2.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : service.profile == null
              ? AuthGateScreen(target: target)
              : HomeShell(target: target),
    );
  }
}
