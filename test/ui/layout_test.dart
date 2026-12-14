import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final state = {
    'loaded': true,
    'target': 'test-session',
    'local': true,
    'name': '本机',
    'theme': 'light',
    'busy': false,
    'installed': false,
    'connection': 'disconnected',
    'runtime': 'stopped',
    'installation': 'Idle',
    'instances': [],
    'topics': {},
    'device': {'ready': false},
    'updates': {},
  };
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Host.channel, (call) async {
          if (call.method == 'snapshot') return jsonEncode(state);
          return 'null';
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('azurpilot/state'),
          (_) async => null,
        );
  });
  for (final size in const [
    Size(320, 820),
    Size(390, 820),
    Size(600, 820),
    Size(840, 820),
    Size(1440, 820),
    Size(853, 480),
    Size(720, 800),
    Size(480, 320),
  ]) {
    testWidgets('all pages fit size $size without overflow', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final page in ['配置', '统计', '设备', '管理', '概览']) {
        await tester.tap(find.bySemanticsLabel(page).hitTestable().last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$page at size $size');
      }
    });
  }
  testWidgets('connections use only Cloudflare QR pairing and saved targets', (tester) async {
    MethodCall? sent;
    final pairedState = {
      ...state,
      'targets': [
        {'id': 'pc-1', 'name': 'Cloudflare PC', 'active': false},
      ],
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Host.channel, (call) async {
          if (call.method == 'snapshot') return jsonEncode(pairedState);
          if (call.method == 'connectSaved') sent = call;
          return 'null';
        });
    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('连接与配对'));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('扫描配对二维码'), findsOneWidget);
    final button = find.text('点击连接此设备').last;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    final arguments = jsonDecode(sent!.arguments as String) as Map;
    expect(arguments['id'], 'pc-1');
    expect(arguments['target'], 'test-session');
  });
}
