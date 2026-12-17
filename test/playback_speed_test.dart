import 'package:flutter_test/flutter_test.dart';
import 'package:vitrtone/services/player.dart';

void main() {
  test('speed button cycles and wraps around', () {
    expect(nextSpeed(1.0), 1.25);
    expect(nextSpeed(2.0), 0.5);
    expect(nextSpeed(1.1), 1.0);
  });

  test('speed labels drop trailing zeros', () {
    expect(speedLabel(1.0), '1×');
    expect(speedLabel(0.75), '0.75×');
    expect(speedLabel(1.5), '1.5×');
    expect(speedLabel(2.0), '2×');
  });
}
