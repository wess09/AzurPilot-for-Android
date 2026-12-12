import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <Map<String, dynamic>>[];
  late Map<String, dynamic> settings;
  late List<Map<String, dynamic>> clients;
  late String pairingState;
  final state = {
    'loaded': true,
    'target': 'cloudflare-session',
    'local': false,
    'name': 'PC',
    'theme': 'light',
    'busy': false,
    'installed': false,
    'connection': 'connected',
    'runtime': 'stopped',
    'installation': 'Idle',
    'instances': [],
    'topics': {},
    'device': {'ready': false},
    'updates': {},
    'targets': [
      {
        'id': 'saved-pc',
        'name': '已配对 PC',
        'entry':
            'wss://remote.azurpilot.com/d/device_0123456789abcdef/api/v1/ws',
        'active': false,
      },
    ],
  };
  setUp(() {
    calls.clear();
    clients = [];
    pairingState = 'pending';
    settings = {
      'groups': [
        {
          'key': 'RemoteAccess',
          'label': '远程访问',
          'fields': [
            {
              'key': 'RemoteAccessMode',
              'label': '模式',
              'value': 'cloudflare',
              'options': ['cloudflare'],
            },
            {
              'key': 'StunServers',
              'label': 'STUN 服务器',
              'value': 'stun:unused.invalid',
            },
            {'key': 'TurnServers', 'label': 'TURN 服务器', 'value': ''},
          ],
        },
      ],
      'remote': {
        'enabled': true,
        'state': 'cloudflare_ready',
        'address': 'https://remote.azurpilot.com/d/device_0123456789abcdef/',
        'error': '',
      },
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Host.channel, (call) async {
          if (call.method == 'snapshot') return jsonEncode(state);
          final args = Map<String, dynamic>.from(
            jsonDecode(call.arguments as String) as Map,
          );
          calls.add({'command': call.method, ...args});
          if (call.method == 'setLanAccess') return jsonEncode(args['enabled']);
          if (call.method != 'api') return 'null';
          final params = args['params'] as Map;
          return jsonEncode(switch (args['method']) {
            'settings.get' => settings,
            'settings.patch' => {
              'updated': (params['values'] as Map).keys.toList(),
            },
            'remote.clients' => clients,
            'remote.pair.create' => {
              'id': 'pair-1',
              'client_id': 'client-1',
              'particle_secret': 'b' * 32,
              'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
            },
            'remote.pair.status' => {'state': pairingState},
            'remote.revoke' => {'revoked': true},
            _ => {},
          });
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('azurpilot/state'),
          (_) async => null,
        );
  });

  Future<void> openSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AzurPilot 设置'));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    final button = find.text(text).last;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('runtime has independent access controls without pairing', (
    tester,
  ) async {
    final original = Map.of(state);
    addTearDown(
      () => state
        ..clear()
        ..addAll(original),
    );
    state.addAll({
      'local': true,
      'target': 'local-session',
      'installed': true,
      'runtime': 'running',
    });
    tester.view.physicalSize = const Size(1080, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await press(tester, '管理');
    await press(tester, '运行环境');
    expect(find.text('扫描配对二维码'), findsNothing);
    expect(find.text('已配对 PC'), findsNothing);
    expect(find.text('生成配对二维码'), findsNothing);
    expect(find.text('已授权客户端'), findsNothing);
    expect(find.text('设置密码'), findsOneWidget);
    expect(find.text('重启本机运行环境'), findsOneWidget);
    expect(find.text('Cloudflare 远程访问'), findsOneWidget);
    expect(calls.where((c) => c['method'] == 'settings.get'), hasLength(1));
    expect(calls.where((c) => c['method'] == 'settings.patch'), isEmpty);
    await press(tester, '局域网访问');
    expect(calls.lastWhere((c) => c['command'] == 'setLanAccess'), {
      'command': 'setLanAccess', 'target': 'local-session', 'enabled': true,
    });
    expect(calls.where((c) => c['method'] == 'settings.patch'), isEmpty);
    await press(tester, 'Cloudflare 远程访问');
    expect(calls.lastWhere((c) => c['method'] == 'settings.patch')['params'], {
      'values': {'EnableRemoteAccess': false, 'RemoteAccessMode': 'cloudflare'},
    });
    expect(calls.where((c) => '${c['method']}'.startsWith('remote.')), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('uses saved Cloudflare flag while runtime status is stale', (
    tester,
  ) async {
    (settings['groups'][0]['fields'] as List).add({
      'key': 'EnableRemoteAccess',
      'value': false,
    });
    settings['groups'].add({
      'key': 'Webui',
      'fields': [
        {'key': 'WebuiHost', 'value': '127.0.0.1'},
        {'key': 'WebuiPort', 'type': 'int', 'value': 25548},
        {'key': 'Password', 'type': 'password', 'value': ''},
      ],
    });
    await openSettings(tester);
    expect(find.text('127.0.0.1'), findsOneWidget);
    expect(find.text('25548'), findsOneWidget);
    expect(find.text('未设置'), findsNothing);
    await press(tester, '启用 Cloudflare');
    expect(find.text('操作失败，请重试'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'publishing uses AP settings and never offers retired transports',
    (tester) async {
      await openSettings(tester);
      expect(find.text('STUN 服务器'), findsNothing);
      expect(find.text('TURN 服务器'), findsNothing);
      expect(find.text('旧模式'), findsNothing);
      await press(tester, '关闭远程访问');
      final patch = calls.lastWhere(
        (call) => call['method'] == 'settings.patch',
      );
      expect(patch['target'], 'cloudflare-session');
      expect(patch['params'], {
        'values': {
          'EnableRemoteAccess': false,
          'RemoteAccessMode': 'cloudflare',
        },
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('standard QR polls AP status and client revocation uses AP API', (
    tester,
  ) async {
    await openSettings(tester);
    clients = [
      {'id': 'client-1', 'created_at': 123},
    ];
    await press(tester, '生成配对二维码');
    expect(find.byType(QrImageView), findsOneWidget);
    pairingState = 'claimed';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('配对成功'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    final polls = calls
        .where((call) => call['method'] == 'remote.pair.status')
        .length;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call['method'] == 'remote.pair.status').length,
      polls,
    );
    await press(tester, '撤销授权');
    expect(
      calls.lastWhere((call) => call['method'] == 'remote.revoke')['params'],
      {'id': 'client-1'},
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('saved connection switches by identity without GUI credentials', (
    tester,
  ) async {
    await tester.pumpWidget(const AzurPilot(showStartupNotice: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await press(tester, '连接与配对');
    await press(tester, '点击连接此设备');
    expect(calls.lastWhere((call) => call['command'] == 'connectSaved'), {
      'command': 'connectSaved',
      'target': 'cloudflare-session',
      'id': 'saved-pc',
    });
    await press(tester, '移除');
    expect(
      calls.lastWhere((call) => call['command'] == 'forgetTarget')['id'],
      'saved-pc',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'pairing works when registered and excludes legacy direct_ready',
    (tester) async {
      (settings['remote'] as Map)['state'] = 'registered';
      await openSettings(tester);
      await press(tester, '生成配对二维码');
      expect(
        calls.where((call) => call['method'] == 'remote.pair.create'),
        hasLength(1),
      );
      expect(find.byType(QrImageView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());

      calls.clear();
      (settings['remote'] as Map)['state'] = 'direct_ready';
      await openSettings(tester);
      await press(tester, '生成配对二维码');
      expect(
        calls.where((call) => call['method'] == 'remote.pair.create'),
        isEmpty,
      );
      expect(find.byType(QrImageView), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
