import 'dart:convert';

import 'package:azurpilot_ui/dashboard_kit.dart';
import 'package:azurpilot_ui/floating_overlay.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;

void main() {
  testWidgets(
    'overlay waits for the matching viewport and reports command errors',
    (t) async {
      const channel = MethodChannel('azurpilot/overlay');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'overlay.toggleRunner') {
          throw PlatformException(code: 'RUNNER_FAILED', message: '设备未就绪');
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      t.view.devicePixelRatio = 1;
      const ball = Size(68, 68);
      const panel = Size(390, 844);
      t.view.physicalSize = ball;
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(const AzurPilotOverlayApp());
      Future<void> send(bool expanded, {bool busy = false}) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall(
              'overlay.state',
              jsonEncode({
                'localeTag': 'zh-CN',
                'local': true,
                'expanded': expanded,
                'busy': busy,
                'connection': 'connected',
                'running': false,
              }),
            ),
          ),
          (_) {},
        );
        await t.pump();
      }

      await send(false, busy: true);
      final spin = t.widget<RotationTransition>(
        find.byType(RotationTransition).first,
      );
      expect(spin.turns, isA<ReverseAnimation>());
      await send(false);
      await t.pump(const Duration(milliseconds: 350));
      expect(find.byIcon(Icons.layers_rounded), findsOneWidget);
      await send(true);
      expect(find.byType(MorphToggleButton), findsNothing);
      expect(find.byIcon(Icons.layers_rounded), findsNothing);
      t.view.physicalSize = panel;
      await t.pumpAndSettle();
      await t.tap(find.byType(MorphToggleButton));
      await t.pumpAndSettle();
      expect(find.text('设备未就绪'), findsOneWidget);
      await send(false);
      await t.pumpAndSettle();
      expect(calls.last, 'overlay.onCollapsed');
      expect(find.byIcon(Icons.layers_rounded), findsNothing);
      t.view.physicalSize = ball;
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.layers_rounded), findsOneWidget);
      t.view.physicalSize = panel;
      await t.pump();
      expect(find.byIcon(Icons.layers_rounded), findsNothing);
      await send(true);
      await t.pumpAndSettle();
      expect(find.byType(MorphToggleButton), findsOneWidget);
      expect(find.text('设备未就绪'), findsNothing);
    },
  );
}
