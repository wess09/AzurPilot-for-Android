import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

Map<String, dynamic> _baseState({
  bool oobeCompleted = true,
  bool appLockEnabled = false,
  bool appLockSupported = true,
  bool appLockUnlocked = true,
  bool connected = false,
  Map<String, dynamic>? device,
}) => {
  'loaded': true,
  'oobeCompleted': oobeCompleted,
  'localeTag': 'zh-CN',
  'theme': 'system',
  'local': true,
  'name': '本机',
  'target': 'local',
  'targets': const <dynamic>[],
  'instances': connected ? const ['alas'] : const <dynamic>[],
  'instance': connected ? 'alas' : null,
  'busy': false,
  'connection': connected ? 'connected' : 'disconnected',
  'appLockEnabled': appLockEnabled,
  'appLockSupported': appLockSupported,
  'appLockUnlocked': appLockUnlocked,
  'device': device ?? const {'mode': 'NONE', 'ready': false},
  'keepalive': const {
    'enabled': false,
    'audioPlaying': false,
    'pixelOverlayAttached': false,
    'wakeLockHeld': false,
  },
  'ocrConfig': const {'threads': 0, 'precision': 'normal'},
  'runtime': const {'installed': false, 'running': false, 'runner': false},
  'updates': const <String, dynamic>{},
  'topics': const {'overview': <String, dynamic>{}, 'logs': <dynamic>[]},
};

void main() {
  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Host.channel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      null,
    );
  });

  testWidgets('OOBE wizard advances 7 steps and persists completion', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final calls = <MethodCall>[];
    final state = _baseState(oobeCompleted: false);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      calls.add(call);
      if (call.method == 'snapshot') return jsonEncode(state);
      if (call.method == 'legal.read') {
        final args = jsonDecode(call.arguments as String) as Map;
        return 'Legal(${args['doc']})';
      }
      if (call.method == 'setUiPrefs') return 'null';
      return 'null';
    });

    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1900));

    // 1. 欢迎页（HyperOS 3 40/40/20 布局 + 流光字标 + 圆形继续按钮）
    expect(find.text('AzurPilot'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('继续'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('选择语言'), findsOneWidget);

    // 2. 语言页 -> 下一步到 3. 使用须知与条款
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('使用须知与条款'), findsOneWidget);
    await tester.tap(find.text('隐私政策'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Legal(privacy)'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // 勾选使用须知前禁止进入第 4 步
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('使用须知与条款'), findsOneWidget);

    await tester.tap(find.text('我已阅读并同意《用户协议》与《隐私政策》'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.binding.setSurfaceSize(const Size(380, 580));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('偏好设置'), findsOneWidget);

    final preferencesScroll = find.descendant(
      of: find.byKey(const ValueKey('oobe_step_3')),
      matching: find.byType(Scrollable),
    );
    ScrollPosition preferencesPosition() =>
        tester.state<ScrollableState>(preferencesScroll).position;
    expect(preferencesPosition().maxScrollExtent, greaterThan(0));
    await tester.drag(preferencesScroll, const Offset(0, -900));
    expect(preferencesPosition().extentAfter, lessThanOrEqualTo(1));
    await tester.pumpAndSettle();
    expect(preferencesPosition().extentAfter, lessThanOrEqualTo(1));

    // 到底后再往上读，「下一步」仍直接前进。
    await tester.drag(preferencesScroll, const Offset(0, 140));
    await tester.pumpAndSettle();
    expect(preferencesPosition().extentAfter, greaterThan(1));
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('运行权限'), findsOneWidget);

    // 重新进入后，「下一步」先展示页尾，再进入权限页。
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(preferencesPosition().pixels, 0);
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('偏好设置'), findsOneWidget);
    expect(preferencesPosition().extentAfter, lessThanOrEqualTo(1));

    // 4. 偏好设置 -> 5. 运行权限 -> 6. 快速上手 -> 7. 准备就绪
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    await tester.pumpAndSettle();
    expect(find.text('运行权限'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('快速上手'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('准备就绪'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('开始使用'));
    await tester.pumpAndSettle();
    final finishCall = calls.lastWhere((c) => c.method == 'setUiPrefs');
    final payload = jsonDecode(finishCall.arguments as String) as Map;
    expect(payload['oobeCompleted'], true);
    expect(payload['communityNoticeAccepted'], true);
    semantics.dispose();
  });

  testWidgets('Stats tab renders LineChart and queries AP endpoints', (
    tester,
  ) async {
    final apis = <String>[];
    final state = _baseState(connected: true);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'snapshot') return jsonEncode(state);
      if (call.method == 'api') {
        final args = jsonDecode(call.arguments as String) as Map;
        final method = '${args['method']}';
        apis.add(method);
        if (method == 'statistics.resources') {
          return jsonEncode({
            'series': [
              {'timestamp': 1700000000, 'value': 12000},
              {'timestamp': 1700003600, 'value': 12450},
              {'timestamp': 1700007200, 'value': 13100},
            ],
          });
        }
        return jsonEncode({'metrics': const <dynamic>[]});
      }
      return 'null';
    });

    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计').last);
    await tester.pumpAndSettle();

    expect(apis, contains('statistics.resources'));
    expect(find.byType(p.LineChart), findsOneWidget);

    await tester.tap(find.text('指挥喵'));
    await tester.pumpAndSettle();
    expect(apis, contains('meowfficer.scoreReport'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Device tab shows 720p virtual display preview and emits touch pan sequence', (
    tester,
  ) async {
    final commands = <MethodCall>[];
    final state = _baseState(
      device: const {
        'mode': 'VIRTUAL_DISPLAY',
        'ready': true,
        'width': 1280,
        'height': 720,
        'vdWidth': 1280,
        'vdHeight': 720,
        'vdDpi': 0,
        'vdFps': 0,
      },
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call);
      if (call.method == 'snapshot') return jsonEncode(state);
      if (call.method == 'device.preview.attach') return 7;
      return 'null';
    });

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设备').last);
    await tester.pumpAndSettle();

    expect(find.byType(Texture), findsOneWidget);
    expect(find.text('1080p'), findsNothing);

    final preview = find.byType(Texture);
    expect(preview, findsOneWidget);
    await tester.drag(preview, const Offset(80, 0));
    await tester.pumpAndSettle();

    final methodNames = commands.map((c) => c.method).toList();
    expect(methodNames, contains('touchDown'));
    expect(methodNames, contains('touchUp'));

    // 显示模式设置已迁移至「管理 -> 虚拟屏与显示」。
    final sidebar = find.byType(p.NavigationSidebar);
    if (sidebar.evaluate().isNotEmpty &&
        !tester.widget<p.NavigationSidebar>(sidebar).expanded) {
      tester.widget<p.NavigationSidebar>(sidebar).onToggle?.call();
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('控制方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主屏无障碍').last);
    await tester.pumpAndSettle();

    final modeCall = commands.lastWhere((c) => c.method == 'startDevice');
    final modeArgs = jsonDecode(modeCall.arguments as String) as Map;
    expect(modeArgs['mode'], 'ACCESSIBILITY');
  });

  testWidgets('Management tab handles keepalive, overlays, MNN OCR, logs and licenses', (
    tester,
  ) async {
    final commands = <MethodCall>[];
    final state = {..._baseState(), 'fontFamily': 'system'};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call);
      if (call.method == 'snapshot') return jsonEncode(state);
      if (call.method == 'testSampleOcr') {
        return jsonEncode({'engine': 'mnn', 'sample': '320x48', 'latency_ms': 4.2});
      }
      if (call.method == 'listLogs') {
        return jsonEncode([
          {'name': 'app.log', 'path': '/logs/app.log', 'sizeBytes': 128},
        ]);
      }
      if (call.method == 'readLogTail') {
        return jsonEncode({
          'text': 'BOOT OK MNN READY',
          'fromOffset': 0,
          'hasMore': false,
        });
      }
      if (call.method == 'licenses.list') {
        return jsonEncode({
          'licenses': {
            'Apache-2.0': {
              'name': 'Apache License 2.0',
              'spdxId': 'Apache-2.0',
              'text': 'Apache License 2.0 FULL TEXT',
            },
            'MIT': {
              'name': 'MIT License',
              'spdxId': 'MIT',
              'text': 'MIT License FULL TEXT',
            },
          },
          'components': [
            {
              'name': 'MNN',
              'licenseId': 'Apache-2.0',
              'category': 'core',
              'description': 'Deep learning inference engine',
            },
            {
              'name': 'prism_ui',
              'licenseId': 'MIT',
              'category': 'libs',
              'description': 'UI library',
            },
          ],
        });
      }
      return 'null';
    });

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    final familyLabel = find.text('应用字体');
    await tester.scrollUntilVisible(
      familyLabel,
      220,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    for (final label in ['字体', '应用字体', 'MiSans VF']) {
      final richText = tester.widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      expect(richText.text.style?.fontFamily, 'MiSans', reason: label);
      expect(richText.text.style?.fontFamilyFallback, ['MiSansLatin', 'MiSansTC']);
    }
    Navigator.of(tester.element(familyLabel)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('安全与运行'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('启用后台多重保活'),
          matching: find.byType(p.ListRow),
        ),
        matching: find.byType(p.Switch),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      jsonDecode(commands.lastWhere((c) => c.method == 'setKeepAlive').arguments as String)['enabled'],
      true,
    );
    Navigator.of(tester.element(find.text('启用后台多重保活'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('OCR 引擎'));
    await tester.pumpAndSettle();
    expect(find.text('推理线程'), findsOneWidget);
    Navigator.of(tester.element(find.text('OCR 引擎').last)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('日志查看'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看本地 / 崩溃日志'));
    await tester.pumpAndSettle();
    expect(find.textContaining('BOOT OK MNN READY'), findsOneWidget);
    Navigator.of(tester.element(find.text('本地与崩溃日志'))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('日志查看').last)).pop();
    await tester.pumpAndSettle();

    final licensesButton = find.text('开源组件与许可');
    await tester.scrollUntilVisible(
      licensesButton,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(licensesButton);
    await tester.pumpAndSettle();
    expect(find.text('开源组件 (2)'), findsOneWidget);
    final searchTooltip = p.UiLocalizations.of(
      tester.element(find.text('开源组件 (2)')),
    ).search;
    await tester.tap(find.byTooltip(searchTooltip).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(p.SearchField).last, 'MNN');
    await tester.pumpAndSettle();
    expect(find.text('Apache-2.0'), findsOneWidget);
    expect(find.text('prism_ui'), findsNothing);

    await tester.tap(find.text('Apache-2.0'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Apache License 2.0 FULL TEXT', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('AppLock blocks workspace until authenticated and shortcuts navigate', (
    tester,
  ) async {
    var authed = false;
    final state = _baseState(
      appLockEnabled: true,
      appLockSupported: true,
      appLockUnlocked: false,
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'snapshot') return jsonEncode(state);
      if (call.method == 'shortcut.pending') return 'open_screen';
      if (call.method == 'appLock.authenticate') {
        authed = true;
        // 解锁成功后宿主会下发新状态，快捷方式才允许继续。
        // A successful unlock pushes fresh state before shortcuts may proceed.
        ServicesBinding.instance.channelBuffers.push(
          'azurpilot/state',
          const StandardMethodCodec().encodeSuccessEnvelope({
            ...state,
            'appLockUnlocked': true,
          }),
          (_) {},
        );
        return true;
      }
      if (call.method == 'listLogs') {
        return jsonEncode([
          {'name': 'runner.log', 'path': '/logs/runner.log', 'sizeBytes': 64},
        ]);
      }
      if (call.method == 'readLogTail') {
        return jsonEncode({'text': 'RUNNER TRACE', 'fromOffset': 0, 'hasMore': false});
      }
      return 'null';
    });

    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    expect(find.text('AzurPilot 已锁定'), findsOneWidget);
    await tester.tap(find.text('立即解锁'));
    await tester.pumpAndSettle();
    expect(authed, true);

    // 触发 open_runner_log 快捷方式
    final codec = Host.channel.codec;
    await messenger.handlePlatformMessage(
      Host.channel.name,
      codec.encodeMethodCall(
        const MethodCall('shortcut.navigate', 'open_runner_log'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('RUNNER TRACE'), findsOneWidget);
  });
}
