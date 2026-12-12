import 'package:azurpilot_ui/safe_prism_app.dart';
import 'package:azurpilot_ui/app.dart' show lightTheme, darkTheme;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

void main() {
  testWidgets('theme changes tolerate an empty layout without scene capture', (tester) async {
    tester.view.physicalSize = Size.zero;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app(p.ThemeMode mode) => SafePrismApp(
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: mode,
      home: const SizedBox.shrink(),
    );
    await tester.pumpWidget(app(p.ThemeMode.light));
    await tester.pumpWidget(app(p.ThemeMode.dark));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
