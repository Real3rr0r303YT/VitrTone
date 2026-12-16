import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitrtone/services/settings.dart';
import 'package:vitrtone/ui/settings_screen.dart';

void main() {
  testWidgets('the see-through switch shows its new state right after a tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(Settings.instance.load);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SettingsScreen())));
    bool shown() => tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;
    expect(shown(), isTrue);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(Settings.instance.seeThrough, isFalse);
    expect(shown(), isFalse);
  });
}
