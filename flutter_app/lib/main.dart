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

class MobusApp extends StatefulWidget {
  const MobusApp({
    super.key,
    this.target = MobusAppTarget.unified,
  });

  final MobusAppTarget target;

  @override
  State<MobusApp> createState() => _MobusAppState();
}

class _MobusAppState extends State<MobusApp> {
  bool _splashMinElapsed = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _splashMinElapsed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final isClientLight = widget.target == MobusAppTarget.client;
    final showSplash = !_splashMinElapsed || service.loading;

    final Widget screen = showSplash
        ? _MobusSplashScreen(
            key: const ValueKey('splash'),
            isClientLight: isClientLight,
            targetLabel: widget.target == MobusAppTarget.unified
                ? 'TRANSPORTE ESCOLAR INTELIGENTE'
                : widget.target.authSubtitle.toUpperCase(),
          )
        : service.profile == null
            ? AuthGateScreen(
                key: const ValueKey('auth'),
                target: widget.target,
              )
            : HomeShell(
                key: const ValueKey('home'),
                target: widget.target,
              );

    return MaterialApp(
      title: widget.target.windowTitle,
      debugShowCheckedModeBanner: false,
      theme: MobusTheme.light(),
      darkTheme: MobusTheme.dark(),
      themeMode: widget.target == MobusAppTarget.client
          ? ThemeMode.light
          : ThemeMode.dark,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: screen,
      ),
    );
  }
}

class _MobusSplashScreen extends StatefulWidget {
  const _MobusSplashScreen({
    super.key,
    required this.isClientLight,
    required this.targetLabel,
  });

  final bool isClientLight;
  final String targetLabel;

  @override
  State<_MobusSplashScreen> createState() => _MobusSplashScreenState();
}

class _MobusSplashScreenState extends State<_MobusSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLight = widget.isClientLight;
    final fgMuted = isLight
        ? MobusColors.paperInk.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: 0.55);

    return Scaffold(
      backgroundColor: isLight ? MobusColors.bgLight : MobusColors.loginDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          UrbanFacadeBackdrop(dark: !isLight),
          Center(
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: _controller,
                curve: Curves.easeOut,
              ),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                  CurvedAnimation(
                    parent: _controller,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      isLight
                          ? 'assets/images/mobus-logo-light.png'
                          : 'assets/images/mobus-logo-dark.png',
                      width: 224,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.targetLabel,
                      style: TextStyle(
                        color: fgMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 30),
                    SizedBox(
                      width: 148,
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        backgroundColor: isLight
                            ? MobusColors.line
                            : Colors.white.withValues(alpha: 0.14),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(MobusColors.red),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'A iniciar MôBus...',
                      style: TextStyle(
                        color: fgMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
