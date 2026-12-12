import 'dart:async';
import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/fl_ui/fl_ui.dart' as fl;
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

Map<String, dynamic> _baseState({
  bool connected = true,
  String target = 'local',
  String? instance = 'Alas',
}) => {
  'loaded': true,
  'oobeCompleted': true,
  'local': target == 'local',
  'localeTag': 'zh-CN',
  'theme': 'light',
  'target': target,
  'name': target == 'local' ? '本机' : '远程 PC',
  'targets': const <dynamic>[],
  'connection': connected ? 'connected' : 'disconnected',
  'instance': instance,
  'instances': instance == null ? const <String>[] : [instance],
  'busy': false,
  'runtime': const {'installed': true, 'running': true, 'runner': false},
  'device': const {'mode': 'NONE', 'ready': false},
  'topics': const {'overview': <String, dynamic>{}, 'logs': <dynamic>[]},
  'updates': const <String, dynamic>{},
};

Map<String, dynamic> _sampleSchema() => {
  'translations': {
    'Task': {
      'Alas': {'name': '全局设置'},
      'Commission': {'name': '委托收菜'},
      'Research': {'name': '科研项目'},
      'OpsiHazard1Farming': {'name': '侵蚀1自律'},
    },
    'Scheduler': {
      '_info': {'name': '调度器'},
      'Enable': {'name': '启用任务'},
      'Command': {'name': '调度指令'},
    },
    'Emulator': {
      '_info': {'name': '模拟器'},
      'PackageName': {'name': '游戏包名'},
    },
  },
  'args': {
    'Alas': {
      'Scheduler': {
        'Enable': {'type': 'checkbox'},
        'Command': {'type': 'input'},
      },
      'Emulator': {
        'PackageName': {'type': 'input'},
      },
    },
  },
};

Map<String, dynamic> _sampleConfig() => {
  'instance': 'Alas',
  'revision': 'r1',
  'values': {
    'Alas': {
      'Scheduler': {'Enable': true, 'Command': 'Alas'},
      'Emulator': {'PackageName': 'com.bilibili.azurlane'},
    },
    'Commission': {
      'Scheduler': {'Enable': true},
    },
    'Research': {
      'Scheduler': {'Enable': false},
    },
    'OpsiHazard1Farming': {
      'Scheduler': {'Enable': false},
    },
  },
};

class _TestHost extends Host {
  _TestHost() {
    state = _baseState();
  }

  Future<dynamic> Function(String method, Map<String, dynamic> params)? respond;

  @override
  Future<void> attach() async {}

  void update(Map<String, dynamic> next) {
    state = next;
    notifyListeners();
  }

  @override
  Future<dynamic> api(
    String method, [
    Map<String, dynamic> params = const {},
  ]) async {
    if (respond != null) return respond!(method, params);
    return switch (method) {
      'schema.get' => _sampleSchema(),
      'config.get' => {
        ..._sampleConfig(),
        'instance': params['instance'] ?? 'Alas',
      },
      'startup.get' => {'enabled': false, 'remember': false},
      _ => <String, dynamic>{},
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(
      Host.channel,
      (call) async => call.method == 'device.preview.attach' ? 9 : 'null',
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

  Finder findSearchOpenButton(WidgetTester tester) {
    final scaffoldCtx = tester.element(find.byType(fl.Scaffold).first);
    final tooltip = p.UiLocalizations.of(scaffoldCtx).search;
    return find.byTooltip(tooltip);
  }

  Finder findSearchCloseButton(WidgetTester tester) {
    final scaffoldCtx = tester.element(find.byType(fl.Scaffold).first);
    final tooltip = p.UiLocalizations.of(scaffoldCtx).cancel;
    return find.byTooltip(tooltip);
  }

  testWidgets('long mobile sections mount rows on demand and search offscreen fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    host.respond = (method, _) async => switch (method) {
      'schema.get' => _sampleSchema(),
      'config.get' => {
        'instance': 'Alas',
        'revision': 'r1',
        'values': {
          for (var i = 0; i < 100; i++)
            'Task$i': {
              'Group': {for (var j = 0; j < 100; j++) 'Field$j': j},
            },
        },
      },
      _ => <String, dynamic>{},
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task_open_Task99')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('task_open_Task0')));
    await tester.pumpAndSettle();
    final first = find.byKey(const ValueKey('field_Field0'));
    final last = find.byKey(const ValueKey('field_Field99'));
    expect(first, findsOneWidget);
    expect(last, findsNothing);
    await tester.drag(first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    final page = tester.widget<fl.Scaffold>(find.byType(fl.Scaffold).last);
    page.searchState!.onSearch('Field99');
    await tester.pumpAndSettle();
    expect(last, findsOneWidget);
    page.searchState!.onSearch('');
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('large configuration responses preserve nested values', () async {
    final host = Host();
    addTearDown(host.dispose);
    final config = {..._sampleConfig(), 'description': '设置' * 40000};
    messenger.setMockMethodCallHandler(
      Host.channel,
      (call) async => jsonEncode(config),
    );
    expect(await host.api('config.get'), config);
  });

  test('concurrent schema loads share the request and allow retry', () async {
    final host = _TestHost();
    addTearDown(host.dispose);
    var calls = 0;
    host.respond = (method, params) async {
      if (++calls == 1) throw StateError('offline');
      return _sampleSchema();
    };
    final first = host.fetchSchema('local@zh-CN', 'zh-CN');
    expect(host.fetchSchema('local@zh-CN', 'zh-CN'), same(first));
    await expectLater(first, throwsStateError);
    expect(await host.fetchSchema('local@zh-CN', 'zh-CN'), _sampleSchema());
    expect(calls, 2);
  });

  testWidgets('pending and rejected patches leave cached snapshots intact', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    final pending = Completer<String>();
    final patches = <Map>[];
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method != 'api') return 'null';
      final args = jsonDecode(call.arguments as String) as Map;
      if (args['method'] != 'config.patch') return 'null';
      patches.add(args['params'] as Map);
      return patches.length == 1 ? pending.future : '{"revision":"r2"}';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
    await tester.pumpAndSettle();
    final original = host.configCache['local/Alas']!;
    final toggle = find.byKey(const ValueKey('field_Enable'));
    await tester.tap(toggle);
    await tester.pump();
    expect(original, _sampleConfig());
    pending.complete('{}');
    await tester.pumpAndSettle();
    expect(host.configCache['local/Alas'], same(original));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(patches, hasLength(2));
    expect(patches.last, patches.first);
    final saved = host.configCache['local/Alas']!;
    expect(saved['revision'], 'r2');
    expect(saved['values']['Alas']['Scheduler']['Enable'], isFalse);
    expect(saved['values']['Research'], same(original['values']['Research']));
    expect(original, _sampleConfig());
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('startup switch verifies the persisted value before caching', (tester) async {
    final host = _TestHost();
    var reads = 0;
    var writes = 0;
    host.respond = (method, params) async {
      if (method == 'startup.get') {
        reads++;
        return {'enabled': false};
      }
      if (method == 'startup.set') {
        writes++;
        expect(params, {'instance': 'Alas', 'enabled': true});
        return {'enabled': true};
      }
      if (method == 'schema.get') return _sampleSchema();
      if (method == 'config.get') return _sampleConfig();
      return <String, dynamic>{};
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    final before = reads;
    final toggle = find.text('随运行环境自启动');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(reads, before + 1);
    expect(host.startupCache['local/Alas']?['enabled'], false);
    expect(find.text('操作失败，请重试'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Configuration uses native AppBarSearchState morphing open, filter, clear, and close',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _TestHost();
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('配置').last);
      await tester.pumpAndSettle();

      // Preserved seams & native AppBarSearchState contract (no header workaround).
      final scaffold = tester.widget<fl.Scaffold>(
        find.byType(fl.Scaffold).first,
      );
      expect(scaffold.searchState, isNotNull);
      expect(scaffold.header, isNull);
      expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('task_open_Commission')),
        findsOneWidget,
      );
      expect(find.text('AzurPilot 设置'), findsOneWidget);
      expect(find.byType(p.SearchField), findsNothing);

      // Morph open via AppBar search button.
      await tester.tap(findSearchOpenButton(tester));
      await tester.pumpAndSettle();
      expect(find.byType(p.SearchField), findsOneWidget);

      // Filter by query.
      await tester.enterText(find.byType(p.SearchField), 'Comm');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('task_open_Commission')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('task_open_Alas')), findsNothing);

      // Close search restores full list and hides SearchField.
      await tester.tap(findSearchCloseButton(tester));
      await tester.pumpAndSettle();
      expect(find.byType(p.SearchField), findsNothing);
      expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('task_open_Commission')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  Future<void> tapTab(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    if (find.byType(p.NavigationSidebar).evaluate().isNotEmpty) {
      final center = tester.getCenter(target);
      await tester.tapAt(Offset(36, center.dy));
    } else {
      await tester.tap(target);
    }
  }

  testWidgets(
    'Workspace tab transitions and showLeftRail flip with active AppBar search emit zero assertions',
    (tester) async {
      // Width 600 triggers showLeftRail=false on Config(1) and showLeftRail=true on Device(3).
      for (final size in const [Size(390, 844), Size(600, 900), Size(1024, 900)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;

        final host = _TestHost();
        await tester.pumpWidget(AzurPilot(showStartupNotice: false, key: ValueKey(size), host: host));
        await tester.pumpAndSettle();

        await tapTab(tester, '配置');
        await tester.pumpAndSettle();

        // Open AppBar search and enter a query.
        await tester.tap(findSearchOpenButton(tester));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(p.SearchField), 'Research');
        await tester.pump();

        // Switch immediately to Device (flips showLeftRail at 600px) mid-frame.
        await tapTab(tester, '设备');
        await tester.pump(const Duration(milliseconds: 80));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Config -> Device ($size)');

        // Switch through Stats and back to Config, re-open search, then jump to Overview.
        await tapTab(tester, '统计');
        await tester.pump(const Duration(milliseconds: 80));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Device -> Stats ($size)');

        await tapTab(tester, '配置');
        await tester.pumpAndSettle();
        await tester.tap(findSearchOpenButton(tester));
        await tester.pump(const Duration(milliseconds: 60));
        await tapTab(tester, '概览');
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Mid-morph Config -> Overview ($size)',
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'Task subpage uses AppBarSearchState with searchInBar and survives target switch',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _TestHost();
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('配置').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('field_Enable')), findsOneWidget);
      expect(find.byKey(const ValueKey('field_Command')), findsOneWidget);

      final taskScaffold = tester.widget<fl.Scaffold>(
        find.byType(fl.Scaffold).last,
      );
      expect(taskScaffold.searchState, isNotNull);
      expect(taskScaffold.searchInBar, isTrue);
      expect(taskScaffold.header, isNull);

      // Open bar search inside pushed mobile task subpage (not bottom-docked).
      final taskCtx = tester.element(find.byType(fl.Scaffold).last);
      await tester.tap(
        find.byTooltip(p.UiLocalizations.of(taskCtx).search).last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(p.SearchField), findsOneWidget);

      await tester.enterText(find.byType(p.SearchField), 'Command');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('field_Command')), findsOneWidget);
      expect(find.byKey(const ValueKey('field_Enable')), findsNothing);

      // Switching target while search is open inside _TaskSubPage pops cleanly.
      host.update(
        _baseState(connected: false, target: 'remote', instance: null),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('field_Command')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Root Configuration searchState non-null -> null -> non-null on instance switch resets search cleanly without assertions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _TestHost();
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();

      await tester.tap(find.text('配置').last);
      await tester.pumpAndSettle();

      // Open search, keep focus, and enter non-empty query.
      await tester.tap(findSearchOpenButton(tester));
      await tester.pumpAndSettle();
      expect(find.byType(p.SearchField), findsOneWidget);
      await tester.enterText(find.byType(p.SearchField), 'Comm');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('task_open_Commission')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('task_open_Alas')), findsNothing);

      // Switch instance to null (searchState: non-null -> null).
      host.update(_baseState(connected: true, target: 'local', instance: null));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final nullScaffold = tester.widget<fl.Scaffold>(
        find.byType(fl.Scaffold).first,
      );
      expect(nullScaffold.searchState, isNull);
      expect(find.byType(p.SearchField), findsNothing);

      // Switch instance back to non-null ('Alas2'): searchState -> non-null and query reset.
      host.update(
        _baseState(connected: true, target: 'local', instance: 'Alas2'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final restoredScaffold = tester.widget<fl.Scaffold>(
        find.byType(fl.Scaffold).first,
      );
      expect(restoredScaffold.searchState, isNotNull);
      expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('task_open_Commission')),
        findsOneWidget,
      );

      // Re-opening search starts with empty text controller (no stale 'Comm').
      await tester.tap(findSearchOpenButton(tester));
      await tester.pumpAndSettle();
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(p.SearchField),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('run now saves an overdue datetime and closes only the editor', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    final schema = jsonDecode(jsonEncode(_sampleSchema())) as Map<String, dynamic>;
    final config = jsonDecode(jsonEncode(_sampleConfig())) as Map<String, dynamic>;
    schema['args']['Alas']['Scheduler']['NextRun'] = {
      'type': 'datetime', 'value': '2020-01-01 00:00:00',
    };
    config['values']['Alas']['Scheduler']['NextRun'] = '2099-01-01 00:00:00';
    final patches = <Map<String, dynamic>>[];
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'api') {
        final args = jsonDecode(call.arguments as String) as Map;
        if (args['method'] == 'config.patch') {
          patches.add(Map<String, dynamic>.from(args['params'] as Map));
          return jsonEncode(config);
        }
      }
      return 'null';
    });
    host.respond = (method, params) async => switch (method) {
      'schema.get' => schema,
      'config.get' => config,
      'startup.get' => {'enabled': false, 'remember': false},
      _ => <String, dynamic>{},
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('field_NextRun'));
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('快捷时间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('立即运行'));
    await tester.pumpAndSettle();
    expect(patches, hasLength(1));
    expect(patches.single['changes'], [
      {'path': 'Alas.Scheduler.NextRun', 'value': '2020-01-01 00:00:00'},
    ]);
    expect(find.byType(EditableText), findsNothing);
    expect(field, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('repair fraction accepts decimals despite a previously stored integer', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    final schema = jsonDecode(jsonEncode(_sampleSchema())) as Map<String, dynamic>;
    final config = jsonDecode(jsonEncode(_sampleConfig())) as Map<String, dynamic>;
    schema['args']['Alas']['Optimization'] = {
      'RepairPackThreshold': {'type': 'input', 'value': 0.9},
    };
    config['values']['Alas']['Optimization'] = {'RepairPackThreshold': 40};
    final patches = <Map<String, dynamic>>[];
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'api') {
        final args = jsonDecode(call.arguments as String) as Map;
        if (args['method'] == 'config.patch') {
          patches.add(Map<String, dynamic>.from(args['params'] as Map));
          return jsonEncode(config);
        }
      }
      return 'null';
    });
    host.respond = (method, params) async => switch (method) {
      'schema.get' => schema,
      'config.get' => config,
      'startup.get' => {'enabled': false, 'remember': false},
      'config.patch' => () { patches.add(params); return config; }(),
      _ => <String, dynamic>{},
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('field_RepairPackThreshold'));
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, '40');
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    expect(patches, isEmpty);
    expect(find.text('请输入 0 到 1 之间的小数'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, '0.3');
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    expect(patches, hasLength(1));
    expect(jsonEncode(patches.single), contains('0.3'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('import config dialog picks JSON file and shows removed unsupported count', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    String? patchedContent;
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'config.pickFile') {
        return jsonEncode({
          'name': 'desktop_alas.json',
          'content': '{"Alas":{"Emulator":{"ControlMethod":"adb"},"EmulatorInfo":{"Emulator":"MuMu"}},"Main":{"Scheduler":{"Enable":true}}}',
        });
      }
      if (call.method == 'patchSanitizedConfig') {
        final args = jsonDecode(call.arguments as String) as Map<String, dynamic>;
        patchedContent = args['content'] as String?;
        return jsonEncode({
          'appliedChanges': 2,
          'batches': 1,
          'removedUnsupported': 2,
        });
      }
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();

    final menuButton = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_OverflowMenuButton',
    );
    await tester.tap(menuButton.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入配置').last);
    await tester.pumpAndSettle();
    expect(find.text('免责声明'), findsOneWidget);
    await tester.tap(find.text('继续导入'));
    await tester.pumpAndSettle();

    expect(find.text('选择配置文件'), findsOneWidget);
    // 仅允许文件导入：不应出现手动粘贴/填写输入框。
    expect(find.text('{ "Alas": { ... } }'), findsNothing);
    await tester.tap(find.text('选择配置文件'));
    await tester.pumpAndSettle();

    expect(find.text('已选择文件：desktop_alas.json'), findsOneWidget);
    await tester.tap(find.text('规整并应用到当前实例'));
    await tester.pumpAndSettle();

    expect(patchedContent, contains('"ControlMethod":"adb"'));
    expect(find.text('已规整并应用 2 项改动（1 批），已移除 2 项不支持的配置'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('local overview blocks start until Shizuku or privilege is configured', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _TestHost();
    host.state = {
      ..._baseState(),
      'installed': true,
      'device': {
        'ready': false,
        'savedMode': 'VIRTUAL_DISPLAY',
        'shizukuGranted': false,
        'embeddedAdbReady': false,
        'rootGranted': false,
        'privilegeConfigured': false,
      },
    };
    final commands = <String>[];
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call.method);
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();

    expect(find.text('未授权'), findsOneWidget);
    final startButton = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'MorphToggleButton',
    );
    await tester.tap(startButton);
    await tester.pumpAndSettle();
    expect(commands, isNot(contains('startRunner')));
    // Tapping start when unauthorized navigates directly to the Permissions page
    expect(find.text('权限管理'), findsAtLeastNWidgets(1));
    Navigator.of(tester.element(find.text('权限管理').first)).pop();
    await tester.pumpAndSettle();

    host.update({
      ...host.state,
      'device': {
        'ready': false,
        'savedMode': 'VIRTUAL_DISPLAY',
        'shizukuGranted': true,
        'embeddedAdbReady': false,
        'rootGranted': false,
        'privilegeConfigured': true,
      },
    });
    await tester.pumpAndSettle();
    await tester.tap(startButton);
    await tester.pumpAndSettle();
    expect(commands, contains('startRunner'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
