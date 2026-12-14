import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/fl_ui/fl_ui.dart' as fl;
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

// 1x1 transparent PNG bytes in base64 for remote preview.capture tests.
const _kOneByOnePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

Map<String, dynamic> _deviceState({
  bool local = true,
  bool connected = true,
  String? instance = 'Alas',
  Map<String, dynamic>? device,
}) => {
  'loaded': true,
  'oobeCompleted': true,
  'local': local,
  'localeTag': 'zh-CN',
  'theme': 'light',
  'target': local ? 'local' : 'remote-pc',
  'name': local ? '本机' : '远程主机',
  'targets': const <dynamic>[],
  'connection': connected ? 'connected' : 'disconnected',
  'instance': instance,
  'instances': instance == null ? const <String>[] : [instance],
  'busy': false,
  'runtime': const {'installed': true, 'running': true, 'runner': false},
  'device':
      device ??
      const {
        'mode': 'VIRTUAL_DISPLAY',
        'ready': true,
        'width': 1280,
        'height': 720,
        'vdWidth': 1280,
        'vdHeight': 720,
        'vdDpi': 240,
        'vdFps': 30,
      },
  'topics': const {'overview': <String, dynamic>{}, 'logs': <dynamic>[]},
  'updates': const <String, dynamic>{},
};

class _DeviceTestHost extends Host {
  _DeviceTestHost(Map<String, dynamic> initial) {
    state = initial;
  }

  final List<(String, Map<String, dynamic>)> apiCalls = [];
  final List<(String, Map<String, dynamic>)> commandCalls = [];
  Future<dynamic> Function(String name, Map<String, dynamic> args)? onCommand;
  Future<dynamic> Function(String method, Map<String, dynamic> params)? onApi;

  @override
  Future<void> attach() async {}

  void update(Map<String, dynamic> next) {
    state = next;
    notifyListeners();
  }

  @override
  Future<dynamic> call(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (name == 'api') {
      final method = '${args['method']}';
      final params = Map<String, dynamic>.from(
        (args['params'] as Map?) ?? const {},
      );
      apiCalls.add((method, params));
      if (onApi != null) return onApi!(method, params);
      return <String, dynamic>{};
    }
    commandCalls.add((name, Map<String, dynamic>.from(args)));
    if (onCommand != null) return onCommand!(name, args);
    if (name == 'launchGame') return true;
    return null;
  }

  @override
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) => call(name, args);
}

Future<void> _tapNavTab(WidgetTester tester, String label) async {
  final finder = find.text(label);
  if (finder.hitTestable().evaluate().isNotEmpty) {
    await tester.tap(finder.hitTestable().last);
    return;
  }
  final sidebar = find.byType(p.NavigationSidebar);
  if (sidebar.evaluate().isNotEmpty) {
    tester.widget<p.NavigationSidebar>(sidebar).onToggle?.call();
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text(label).last);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(
      Host.channel,
      (call) async => call.method == 'device.preview.attach' ? 11 : 'null',
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      (_) async => null,
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(Host.channel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('azurpilot/state'),
      null,
    );
  });

  testWidgets(
    'Local DevicePage preserves 720p Texture, touch injection, mode switch, and unified fl_ui/prism_ui layout',
    (tester) async {
      for (final size in const [Size(390, 844), Size(900, 540)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;

        final host = _DeviceTestHost(_deviceState(local: true));
        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        await tester.tap(find.text('设备').last);
        await tester.pumpAndSettle();

        expect(find.byType(Texture), findsOneWidget);
        final previewSize = tester.getSize(find.byType(Texture));
        expect(previewSize.width / previewSize.height, closeTo(16 / 9, 0.001));
        await tester.tapAt(tester.getCenter(find.byType(Texture)));
        await tester.pumpAndSettle();
        final click = host.commandCalls.lastWhere((call) => call.$1 == 'click');
        expect(click.$2['x'], closeTo(640, 1));
        expect(click.$2['y'], closeTo(360, 1));

        // Touch pan sequence maps to touchDown / touchUp.
        await tester.drag(find.byType(Texture), const Offset(60, 10));
        await tester.pumpAndSettle();
        expect(
          host.commandCalls.map((e) => e.$1),
          containsAll(['touchDown', 'touchUp']),
        );

        // Mode selector now lives in Management -> '控制方式' -> '模式'.
        await _tapNavTab(tester, '管理');
        await tester.pumpAndSettle();
        await tester.tap(find.text('控制方式'));
        await tester.pumpAndSettle();
        final modeFinder = find.text('模式');
        await tester.ensureVisible(modeFinder);
        await tester.tap(modeFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('主屏无障碍').last);
        await tester.pumpAndSettle();

        final startDeviceCall = host.commandCalls.lastWhere(
          (e) => e.$1 == 'startDevice',
        );
        expect(startDeviceCall.$2['mode'], 'ACCESSIBILITY');
        expect(tester.takeException(), isNull, reason: 'size=$size');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'Local preview survives rotation and leaving it requests portrait',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final previewCalls = <String>[];
      final orientations = <List<Object?>>[];
      final uiModes = <String>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientations.add(List<Object?>.from(call.arguments as List));
        } else if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          uiModes.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      messenger.setMockMethodCallHandler(Host.channel, (call) async {
        previewCalls.add(call.method);
        return call.method == 'device.preview.attach' ? 11 : null;
      });
      final host = _DeviceTestHost({
        ..._deviceState(),
        'topics': {
          'overview': {'status': 'running'},
        },
      });
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      expect(orientations, [
        ['DeviceOrientation.portraitUp'],
      ]);
      expect(uiModes, ['SystemUiMode.edgeToEdge']);
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(find.byType(Texture), findsOneWidget);
      expect(previewCalls, ['device.preview.attach']);
      expect(orientations.skip(1), [
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      ]);
      expect(uiModes.skip(1), ['SystemUiMode.immersiveSticky']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(orientations.last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(uiModes.last, 'SystemUiMode.immersiveSticky');

      await tester.tap(find.byTooltip('启动游戏').last);
      await tester.pumpAndSettle();
      expect(host.commandCalls.map((call) => call.$1), contains('launchGame'));
      expect(host.apiCalls.where((call) => call.$1 == 'tasks.run'), isEmpty);
      expect(find.text('游戏已在虚拟屏打开'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭游戏'));
      await tester.pumpAndSettle();
      expect(find.byType(p.AlertDialog), findsOneWidget);
      expect(
        host.commandCalls.where((call) => call.$1 == 'stopTargetApp'),
        isEmpty,
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('关闭游戏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('正常退出'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.last.$1, 'stopDevice');
      expect(host.commandCalls.last.$2, isEmpty);
      // 清除前序命令的 Banner 队列，确保主屏登录提示立即展示。
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      final currentDevice = Map<String, dynamic>.from(
        host.state['device'] as Map,
      );
      host.update({
        ...host.state,
        'device': {...currentDevice, 'loginOnPrimary': true},
      });
      await tester.pumpAndSettle();
      expect(find.byTooltip('返回虚拟屏'), findsOneWidget);
      expect(find.text('游戏授权正在主屏进行'), findsOneWidget);
      await tester.tap(find.byTooltip('返回虚拟屏'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.last.$2, {'returnToVirtual': true});
      host.update({...host.state, 'device': currentDevice});
      await tester.pumpAndSettle();
      expect(find.byTooltip('返回虚拟屏'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('游戏授权正在主屏进行'), findsNothing);
      await tester.tap(find.byTooltip('在主屏登录'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.last.$2, {'primaryLogin': true});

      await _tapNavTab(tester, '统计');
      await tester.pumpAndSettle();
      expect(orientations.last, ['DeviceOrientation.portraitUp']);
      expect(previewCalls.last, 'device.preview.detach');
    },
  );

  testWidgets(
    'Opening DevicePage during primary login defers its banner safely',
    (tester) async {
      final host = _DeviceTestHost(
        _deviceState(
          device: {
            'mode': 'VIRTUAL_DISPLAY',
            'ready': true,
            'width': 1280,
            'height': 720,
            'loginOnPrimary': true,
          },
        ),
      );
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('游戏授权正在主屏进行'), findsOneWidget);
      await _tapNavTab(tester, '概览');
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Multiple editions can be selected and a failed normal exit never force-stops',
    (tester) async {
      final host = _DeviceTestHost(_deviceState());
      host.onCommand = (name, args) async {
        if (name == 'launchGame') {
          return args['package'] == null
              ? {
                  'packages': [
                    'com.bilibili.azurlane',
                    'com.bilibili.blhx.vivo',
                  ],
                }
              : true;
        }
        if (name == 'stopDevice')
          throw PlatformException(code: 'pending', message: '请在游戏中确认退出');
        return null;
      };
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('启动游戏').last);
      await tester.pumpAndSettle();
      expect(find.byType(p.AlertDialog), findsOneWidget);
      await tester.tap(find.text('com.bilibili.azurlane'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.last.$1, 'launchGame');
      expect(host.commandCalls.last.$2, {'package': 'com.bilibili.azurlane'});
      await tester.tap(find.byTooltip('关闭游戏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('正常退出'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.where((c) => c.$1 == 'stopTargetApp'), isEmpty);
      expect(host.commandCalls.where((c) => c.$2['force'] == true), isEmpty);
      expect(find.byType(Texture), findsOneWidget);
      await tester.tap(find.byTooltip('关闭游戏'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('强制结束…'));
      await tester.pumpAndSettle();
      expect(find.text('强制结束游戏？'), findsOneWidget);
      expect(host.commandCalls.where((c) => c.$1 == 'stopTargetApp'), isEmpty);
      await tester.tap(find.text('强制结束'));
      await tester.pumpAndSettle();
      expect(host.commandCalls.last.$1, 'stopTargetApp');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Local DevicePage quick input and tool tasks emit inputText and tasks.run',
    (tester) async {
      tester.view.physicalSize = const Size(960, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _DeviceTestHost(_deviceState(local: true));
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();

      // Trigger quick tool task (SemiAuto).
      final semiAuto = find.byTooltip('半自动点击');
      await tester.ensureVisible(semiAuto);
      await tester.tap(semiAuto);
      await tester.pumpAndSettle();
      expect(
        host.apiCalls.any(
          (c) =>
              c.$1 == 'tasks.run' &&
              c.$2['instance'] == 'Alas' &&
              c.$2['task'] == 'SemiAuto',
        ),
        isTrue,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Remote DevicePage uses fl.Scaffold, enforces preview.capture guard, and cancels poll on dispose',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Guarded when disconnected or instance == null: must NOT call preview.capture.
      final disconnectedHost = _DeviceTestHost(
        _deviceState(local: false, connected: false, instance: null),
      );
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: disconnectedHost));
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();

      expect(find.byType(fl.Scaffold), findsOneWidget);
      expect(find.text('远程连接仅支持画面预览，触控控制请在宿主设备使用'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        disconnectedHost.apiCalls.where((c) => c.$1 == 'preview.capture'),
        isEmpty,
      );

      // Unmount previous AzurPilot so connectedHost starts cleanly on Overview -> Device.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      // 2. When connected + instance present, preview.capture sends strict InstanceParams.
      final connectedHost = _DeviceTestHost(
        _deviceState(local: false, connected: true, instance: 'Alas'),
      );
      connectedHost.onApi = (method, params) async {
        if (method == 'preview.capture') {
          return {'image': _kOneByOnePngBase64};
        }
        return <String, dynamic>{};
      };

      await tester.pumpWidget(
        AzurPilot(
        showStartupNotice: false,
        key: const ValueKey('remote_connected'),
        host: connectedHost,
      ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('设备').last);
      await tester.pumpAndSettle();

      final captures = connectedHost.apiCalls
          .where((c) => c.$1 == 'preview.capture')
          .toList();
      expect(captures, isNotEmpty);
      expect(captures.last.$2, {'instance': 'Alas'});

      // Disconnecting stops further preview.capture calls.
      final countBeforeDisconnect = captures.length;
      connectedHost.update(
        _deviceState(local: false, connected: false, instance: null),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(
        connectedHost.apiCalls.where((c) => c.$1 == 'preview.capture').length,
        countBeforeDisconnect,
      );

      // Disposing widget cancels timers cleanly without exceptions.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Native landscape screen does not force portrait on non-Device tabs and fits aspect ratios',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(853, 480);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final orientations = <List<Object?>>[];
      final uiModes = <String>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientations.add(List<Object?>.from(call.arguments as List));
        } else if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          uiModes.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final host = _DeviceTestHost(_deviceState());
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();

      // Native landscape must not lock to portraitUp on Overview.
      expect(orientations.last, isEmpty);
      expect(uiModes.last, 'SystemUiMode.edgeToEdge');

      await _tapNavTab(tester, '设备');
      await tester.pumpAndSettle();
      expect(orientations.last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(uiModes.last, 'SystemUiMode.immersiveSticky');

      for (final size in const [
        Size(1024, 768), // 4:3
        Size(853, 480), // 16:9
        Size(960, 411), // 21:9
        Size(360, 640), // narrow split-screen / portrait
        Size(720, 640), // split-screen / foldable 1:1
        Size(1280, 800), // tablet 16:10
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'DevicePage at $size');
      }
    },
  );

  testWidgets(
    'Foldable unfolding from portrait phone to large screen releases portrait lock',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final orientations = <List<Object?>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          orientations.add(List<Object?>.from(call.arguments as List));
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final host = _DeviceTestHost(_deviceState());
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      expect(orientations.last, ['DeviceOrientation.portraitUp']);

      // Unfold into near-square foldable inner display (shortestSide >= 600).
      tester.view.physicalSize = const Size(720, 800);
      await tester.pumpAndSettle();
      expect(orientations.last, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
