import 'app_target.dart';
import 'main.dart' as entry;

/// Standalone entrypoint for the MôBus Motorista APK (Drivers).
///
/// Build with:
///   flutter build apk --release -t lib/main_driver.dart --flavor driver
Future<void> main() => entry.bootstrapMobus(target: MobusAppTarget.driver);
