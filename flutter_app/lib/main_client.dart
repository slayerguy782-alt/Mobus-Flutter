import 'app_target.dart';
import 'main.dart' as entry;

/// Standalone entrypoint for the MôBus Cliente APK (Parents & Vehicle Owners).
///
/// Build with:
///   flutter build apk --release -t lib/main_client.dart --flavor client
Future<void> main() => entry.bootstrapMobus(target: MobusAppTarget.client);
