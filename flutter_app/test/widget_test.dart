import 'package:flutter_test/flutter_test.dart';
import 'package:mobus_app/app_target.dart';

void main() {
  test('App targets expose distinct titles', () {
    expect(MobusAppTarget.client.appTitle, 'MôBus Cliente');
    expect(MobusAppTarget.driver.appTitle, 'MôBus Motorista');
    expect(MobusAppTarget.unified.appTitle, 'MôBus');
  });
}
