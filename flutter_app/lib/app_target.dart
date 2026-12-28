/// Build target separating the two standalone mobile APKs (Client vs Driver)
/// while keeping the unified multi-role entrypoint for Web Admin & School Portal.
enum MobusAppTarget {
  unified,
  client,
  driver;

  /// Resolves the compile-time target from `--dart-define=APP_TARGET=client|driver`.
  static MobusAppTarget fromEnvironment() {
    const raw = String.fromEnvironment('APP_TARGET', defaultValue: 'unified');
    switch (raw.toLowerCase().trim()) {
      case 'client':
      case 'parent':
        return MobusAppTarget.client;
      case 'driver':
      case 'motorista':
        return MobusAppTarget.driver;
      default:
        return MobusAppTarget.unified;
    }
  }

  String get appTitle {
    switch (this) {
      case MobusAppTarget.client:
        return 'MôBus Cliente';
      case MobusAppTarget.driver:
        return 'MôBus Motorista';
      case MobusAppTarget.unified:
        return 'MôBus';
    }
  }

  String get windowTitle {
    switch (this) {
      case MobusAppTarget.client:
        return 'MôBus Cliente — Encarregados & Parceiros';
      case MobusAppTarget.driver:
        return 'MôBus Motorista — Operação de Rota';
      case MobusAppTarget.unified:
        return 'MôBus — Transporte Escolar Inteligente';
    }
  }

  String get authSubtitle {
    switch (this) {
      case MobusAppTarget.client:
        return 'App do Encarregado & Parceiro · Luanda';
      case MobusAppTarget.driver:
        return 'App Oficial do Motorista · Luanda';
      case MobusAppTarget.unified:
        return 'Transporte Escolar Inteligente · Luanda';
    }
  }

  String get loginHintLabel {
    switch (this) {
      case MobusAppTarget.client:
        return 'E-mail ou utilizador';
      case MobusAppTarget.driver:
        return 'Utilizador do motorista ou e-mail';
      case MobusAppTarget.unified:
        return 'Utilizador ou e-mail (ex: admin)';
    }
  }
}
