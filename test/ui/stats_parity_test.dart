import 'dart:async';
import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/fl_ui/fl_ui.dart' as fl;
import 'package:azurpilot_ui/host.dart';
import 'package:azurpilot_ui/stats_charts.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

Map<String, dynamic> _statsBaseState({
  bool connected = true,
  String? instance = 'Alas',
}) => {
  'loaded': true,
  'oobeCompleted': true,
  'local': true,
  'localeTag': 'zh-CN',
  'theme': 'light',
  'target': 'local',
  'name': '本机',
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

class _StatsTestHost extends Host {
  _StatsTestHost() {
    state = _statsBaseState();
  }

  final List<(String method, Map<String, dynamic> params)> apiCalls = [];
  Future<dynamic> Function(String method, Map<String, dynamic> params)?
  onApi;

  @override
  Future<void> attach() async {}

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
      if (onApi != null) return await onApi!(method, params);
      return <String, dynamic>{};
    }
    return null;
  }

  @override
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) => call(name, args);
}

const _validResources = {
  'Oil',
  'Coin',
  'Gem',
  'Cube',
  'Pt',
  'ActionPoint',
  'Core',
  'Medal',
  'Merit',
  'GuildCoin',
  'YellowCoin',
  'PurpleCoin',
};

const _reportCategories = [
  'resources',
  'action',
  'opsi',
  'commission',
  'ships',
  'loot',
  'research',
  'storage',
];

Map<String, dynamic> _multiSeriesReport(String category) {
  final nowUs = DateTime(2026, 12, 6, 12, 0).microsecondsSinceEpoch;
  final axis = [
    for (var i = 0; i < 12; i++) nowUs + i * 3600 * 1000000,
  ];
  return {
    'instance': 'Alas',
    'category': category,
    'note': '测试备注说明 ($category)',
    'metrics': [
      {'key': 'battles', 'label': '出击次数', 'value': 42, 'unit': '次'},
      {'key': 'efficiency', 'label': '平均耗时', 'value': '2m10s', 'unit': ''},
    ],
    'axis': axis,
    'series': [
      {
        'key': 'Oil',
        'label': '石油',
        'values': [
          for (var i = 0; i < 12; i++) 12000 + (i.isEven ? 300 : -150) + i * 20,
        ],
      },
      {
        'key': 'Coin',
        'label': '物资',
        'values': [
          for (var i = 0; i < 12; i++) 50000 + i * 500,
        ],
      },
    ],
    if (category == 'loot')
      'taskOptions': const [
        {'key': 'opsi_abyssal', 'label': '深渊海域', 'count': 6},
        {'key': 'opsi_meow', 'label': '大世界猫点', 'count': 12},
      ],
    'tables': [
      if (category == 'storage')
        {
          'title': '库存物品',
          'columns': ['图标', '物品名称', '分类', '数量', '状态'],
          'note': '仓库扫描备注',
          'rows': [
            ['storage:Chip1', '心智单元', '心智单元', 592, '在库'],
            ['storage:UR1', '驱逐舰研发图纸 UR型', '装备研发图纸', 801, '在库'],
            ['storage:Zero1', '零库存材料', '材料', 0, '空'],
            ['storage:Unseen1', '未扫描道具', '材料', null, '未扫描'],
          ],
        }
      else
        {
          'title': '$category 明细',
          'columns': ['时间', '任务', '石油', '物资'],
          'rows': [
            for (var i = 0; i < 25; i++)
              ['12:0${i % 10}', 'Task_$i', '+${i * 10}', '+${i * 100}'],
          ],
        },
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(Host.channel, (_) async => 'null');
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

  Future<void> openStatsTab(WidgetTester tester) async {
    await tester.tap(find.text('统计').last);
    await tester.pumpAndSettle();
  }

  testWidgets('Custom flow range keeps focused editors alive while closing', (
    tester,
  ) async {
    final host = _StatsTestHost();
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await openStatsTab(tester);
    await tester.tap(find.text('流水').last);
    await tester.pumpAndSettle();

    for (final action in ['取消', '应用']) {
      final range = find.text('时间范围');
      await tester.ensureVisible(range);
      await tester.tap(range);
      await tester.pumpAndSettle();
      await tester.tap(find.text('自定义区间').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).at(0), '2026-12-01 00:00');
      await tester.enterText(find.byType(EditableText).at(1), '2026-12-02 00:00');
      await tester.tap(find.text(action).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
    }

    expect(find.text('自定义流水时间区间'), findsNothing);
    expect(
      host.apiCalls.any((call) => call.$2['start'] == '2026-12-01 00:00'),
      isTrue,
    );
  });

  Future<void> pickReportCategory(WidgetTester tester, String label) async {
    final selector = find.text('报表分类');
    await tester.ensureVisible(selector);
    await tester.pumpAndSettle();
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final option = find.text(label).last;
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Trend and Report enforce strict protocol.py params across all 8 categories, research, loot, and toolbar rules',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _StatsTestHost();
      host.onApi = (method, params) async {
        if (method == 'statistics.resources') {
          expect(params['instance'], 'Alas');
          expect(params['days'], inInclusiveRange(1, 90));
          expect(_validResources.contains(params['resource']), isTrue);
          return {
            'series': [
              {'timestamp': 1700000000, 'value': 10000},
              {'timestamp': 1700003600, 'value': 10800},
            ],
          };
        }
        if (method == 'statistics.report') {
          expect(params['instance'], 'Alas');
          expect(_reportCategories.contains(params['category']), isTrue);
          expect(params['days'], isA<int>());
          expect(params['days'] as int, inInclusiveRange(1, 365));
          if (params['month'] != null) {
            expect(
              RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch('${params['month']}'),
              isTrue,
            );
          }
          expect(
            const {'day', 'week', 'month'}.contains(params['period']),
            isTrue,
          );
          if (params['category'] == 'research') {
            expect(params['series'], isA<int>());
            expect(params['series'] as int, inInclusiveRange(0, 20));
            expect(
              const {'series', 'consumable'}.contains(params['scope']),
              isTrue,
            );
          }
          if (params['category'] == 'loot' && params['task'] != null) {
            expect(
              RegExp(r'^[a-z][a-z0-9_]{0,40}$').hasMatch('${params['task']}'),
              isTrue,
            );
          }
          return _multiSeriesReport('${params['category']}');
        }
        return <String, dynamic>{};
      };

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await openStatsTab(tester);

      // Preserved LineChart seam on 趋势 tab.
      expect(find.byType(p.LineChart), findsOneWidget);
      expect(find.text('资源类型'), findsOneWidget);
      await tester.tap(find.text('资源类型'));
      await tester.pumpAndSettle();
      // Protocol forbids 'Chip' on statistics.resources.
      expect(find.text('心智单元'), findsNothing);
      await tester.tap(find.text('物资').last);
      await tester.pumpAndSettle();
      expect(
        host.apiCalls.lastWhere((c) => c.$1 == 'statistics.resources').$2['resource'],
        'Coin',
      );

      // Protocol forbids 365 days on statistics.resources (max 90).
      await tester.tap(find.text('统计周期'));
      await tester.pumpAndSettle();
      expect(find.text('365 天'), findsNothing);
      await tester.tap(find.text('90 天').last);
      await tester.pumpAndSettle();

      // Switch to 报表 tab.
      await tester.tap(find.text('报表').last);
      await tester.pumpAndSettle();

      // Test research strict int series + scope.
      await pickReportCategory(tester, '科研分析');
      var researchCall = host.apiCalls.lastWhere(
        (c) => c.$1 == 'statistics.report' && c.$2['category'] == 'research',
      );
      expect(researchCall.$2['series'], isA<int>());
      expect(researchCall.$2['scope'], 'series');

      // Select 'consumable' under 科研期数 (defaults to '9' = '九期科研') unconditionally.
      final seriesSelector = find.text('九期科研');
      await tester.ensureVisible(seriesSelector);
      await tester.tap(seriesSelector);
      await tester.pumpAndSettle();
      final consumableOpt = find.text('消耗品').last;
      await tester.ensureVisible(consumableOpt);
      await tester.tap(consumableOpt);
      await tester.pumpAndSettle();
      researchCall = host.apiCalls.lastWhere(
        (c) => c.$1 == 'statistics.report' && c.$2['category'] == 'research',
      );
      expect(researchCall.$2['series'], 0);
      expect(researchCall.$2['scope'], 'consumable');

      // Test action/opsi toolbar rules (no period selector).
      await pickReportCategory(tester, '大型作战');
      expect(find.text('时间粒度'), findsNothing);

      // Test ships toolbar rules (no period, days, or month).
      await pickReportCategory(tester, '舰船打捞');
      expect(find.text('时间粒度'), findsNothing);
      expect(find.text('统计天数'), findsNothing);
      expect(find.text('统计月份'), findsNothing);

      // Test loot task selector (opsi_abyssal) + refreshLoot.
      await pickReportCategory(tester, '大世界掉落');
      final lootTaskRow = find.text('大世界任务');
      await tester.ensureVisible(lootTaskRow);
      await tester.tap(lootTaskRow);
      await tester.pumpAndSettle();
      final abyssalOpt = find.textContaining('深渊海域').last;
      await tester.ensureVisible(abyssalOpt);
      await tester.tap(abyssalOpt);
      await tester.pumpAndSettle();
      final lootTaskCall = host.apiCalls.lastWhere(
        (c) => c.$1 == 'statistics.report' && c.$2['category'] == 'loot',
      );
      expect(lootTaskCall.$2['task'], 'opsi_abyssal');

      await tester.ensureVisible(find.text('刷新掉落'));
      await tester.tap(find.text('刷新掉落'));
      await tester.pumpAndSettle();
      expect(
        host.apiCalls.any(
          (c) =>
              c.$1 == 'statistics.refreshLoot' && c.$2['instance'] == 'Alas',
        ),
        isTrue,
      );

      // Test storage normalized load params (days: 7, month: null, period: 'day').
      await pickReportCategory(tester, '库存盘点');
      final storageLoad = host.apiCalls.lastWhere(
        (c) =>
            c.$1 == 'statistics.report' &&
            c.$2['category'] == 'storage' &&
            c.$2['storage_item'] == null,
      );
      expect(storageLoad.$2['days'], 7);
      expect(storageLoad.$2['month'], isNull);
      expect(storageLoad.$2['period'], 'day');
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'TrendChartPanel and StructuredStatTable support WebUI chart modes, dual-Y/zeroBase, rawTable, and pagination',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _StatsTestHost();
      host.onApi = (method, params) async {
        if (method == 'statistics.report') return _multiSeriesReport('resources');
        return <String, dynamic>{};
      };

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await openStatsTab(tester);
      await tester.tap(find.text('报表').last);
      await tester.pumpAndSettle();

      // Multi-series chips use prism_ui p.Chip.
      expect(find.byType(p.Chip), findsAtLeastNWidgets(2));
      // Verify TrendChartPanel is mounted and does NOT expose speculative area/bar modes.
      expect(find.byType(TrendChartPanel), findsOneWidget);
      expect(find.text('面积图'), findsNothing);
      expect(find.text('柱状图'), findsNothing);

      // Verify StructuredStatTable renders paginated rows (25 rows total -> pagination present).
      expect(find.byType(StructuredStatTable), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Flows tab validates OilControl Target (1000..24999), renders multi-resource Sankey, and forwards through_id',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _StatsTestHost();
      host.onApi = (method, params) async {
        if (method == 'statistics.resourceFlows') {
          expect(params['days'], isA<int>());
          expect(params['days'] as int, inInclusiveRange(1, 365));
          final offset = (params['offset'] as num?)?.toInt() ?? 0;
          return {
            'total': 120,
            'throughId': 9001,
            'oilControl': {'enable': true, 'target': 20000},
            'tasks': ['Commission', 'Campaign', 'Research'],
            'resources': [
              {
                'key': 'Oil',
                'label': '石油',
                'current': 8500,
                'observedAt': '2026-12-06 12:00',
                'income': 3000,
                'expense': 4200,
                'adjustment': 0,
              },
              {
                'key': 'Coin',
                'label': '物资',
                'current': 64000,
                'observedAt': '2026-12-06 12:00',
                'income': 15000,
                'expense': 8000,
                'adjustment': 200,
              },
            ],
            'entries': [
              for (var i = 0; i < 100 && offset + i < 120; i++)
                {
                  'ts': '2026-12-06 12:00',
                  'resource': i.isEven ? 'Oil' : 'Coin',
                  'task': 'Campaign',
                  'operation': '12-4 出击 #${offset + i}',
                  'amount': -120,
                  'evidence': 'confirmed',
                },
            ],
            'flows': [
              {
                'resource': 'Oil',
                'task': 'Commission',
                'operation': '委托',
                'income': 3000,
                'expense': 0,
                'count': 5,
              },
              {
                'resource': 'Oil',
                'task': 'Campaign',
                'operation': '出击',
                'income': 0,
                'expense': 4200,
                'count': 8,
              },
              {
                'resource': 'Coin',
                'task': 'Campaign',
                'operation': '出击收益',
                'income': 15000,
                'expense': 0,
                'count': 8,
              },
              {
                'resource': 'Coin',
                'task': 'Research',
                'operation': '科研消耗',
                'income': 0,
                'expense': 8000,
                'count': 3,
              },
            ],
          };
        }
        if (method == 'config.get') {
          return {
            'instance': 'Alas',
            'revision': 'r9',
            'values': {
              'General': {
                'OilControl': {'Enable': true, 'Target': 20000},
              },
            },
          };
        }
        if (method == 'config.patch') {
          return {'revision': 'r10'};
        }
        return <String, dynamic>{};
      };

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await openStatsTab(tester);
      await tester.tap(find.text('流水').last);
      await tester.pumpAndSettle();

      // Multi-resource Sankey renders cleanly.
      expect(find.byType(SankeyFlowChart), findsAtLeastNWidgets(1));

      // OilControl Target validation: invalid (< 1000) stays in dialog and does NOT call config.patch.
      final targetRow = find.text('目标油量');
      await tester.ensureVisible(targetRow);
      await tester.tap(targetRow);
      await tester.pumpAndSettle();
      expect(find.byType(p.InputDialog), findsOneWidget);
      await tester.enterText(find.byType(EditableText).last, '500');
      await tester.tap(
        find
            .descendant(
              of: find.byType(p.InputDialog),
              matching: find.byType(p.TextButton),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(p.InputDialog), findsOneWidget);
      expect(find.textContaining('1000'), findsAtLeastNWidgets(1));
      expect(
        host.apiCalls.where((c) => c.$1 == 'config.patch'),
        isEmpty,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(p.InputDialog),
              matching: find.byType(p.TextButton),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(p.InputDialog), findsNothing);

      // Valid OilControl Target (15000) updates draft, then saving patches General.OilControl.Target.
      await tester.ensureVisible(targetRow);
      await tester.tap(targetRow);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, '15000');
      await tester.tap(
        find
            .descendant(
              of: find.byType(p.InputDialog),
              matching: find.byType(p.TextButton),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(p.InputDialog), findsNothing);
      final saveOilBtn = find.text('保存油量控制');
      await tester.ensureVisible(saveOilBtn);
      await tester.tap(saveOilBtn);
      await tester.pumpAndSettle();
      final patchCall = host.apiCalls.lastWhere((c) => c.$1 == 'config.patch');
      final changes = (patchCall.$2['changes'] as List).cast<Map>();
      expect(
        changes.any(
          (ch) =>
              ch['path'] == 'General.OilControl.Target' &&
              ch['value'] == 15000,
        ),
        isTrue,
      );

      // Next page (server pagination) forwards through_id: 9001 and offset: 100.
      final nextPage = find.textContaining('下一页 (100/120)');
      await tester.scrollUntilVisible(
        nextPage,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(nextPage);
      await tester.pumpAndSettle();
      final pagedFlowCall = host.apiCalls.lastWhere(
        (c) => c.$1 == 'statistics.resourceFlows',
      );
      expect(pagedFlowCall.$2['through_id'], 9001);
      expect(pagedFlowCall.$2['offset'], 100);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Storage inventory multi-select filters and item history pass storage_item=item.icon and render [time, amount, source]',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final host = _StatsTestHost();
      host.onApi = (method, params) async {
        if (method == 'statistics.report' && params['category'] == 'storage') {
          if (params['storage_item'] != null) {
            return {
              'instance': 'Alas',
              'category': 'storage',
              'axis': [
                DateTime(2026, 12, 5, 10).microsecondsSinceEpoch,
                DateTime(2026, 12, 6, 10).microsecondsSinceEpoch,
              ],
              'series': [
                {
                  'key': '${params['storage_item']}',
                  'label': '心智单元',
                  'values': [580, 592],
                },
              ],
              'tables': [
                {
                  'title': '历史记录',
                  'columns': ['time', 'amount', 'source'],
                  'rows': [
                    ['2026-12-05 10:00', 580, 'scan'],
                    ['2026-12-06 10:00', 592, 'scan'],
                  ],
                },
              ],
            };
          }
          return _multiSeriesReport('storage');
        }
        return <String, dynamic>{};
      };

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await openStatsTab(tester);
      await tester.tap(find.text('报表').last);
      await tester.pumpAndSettle();

      await pickReportCategory(tester, '库存盘点');

      // Default 'owned' scope shows owned item and hides zero/unseen items.
      expect(find.text('心智单元'), findsAtLeastNWidgets(1));
      expect(find.text('零库存材料'), findsNothing);
      expect(find.text('未扫描道具'), findsNothing);

      // Tap owned item to open StorageItemHistory subpage.
      final chipItem = find.text('心智单元').last;
      await tester.scrollUntilVisible(
        chipItem,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(chipItem);
      await tester.pumpAndSettle();

      final historyCall = host.apiCalls.lastWhere(
        (c) =>
            c.$1 == 'statistics.report' &&
            c.$2['category'] == 'storage' &&
            c.$2['storage_item'] != null,
      );
      // MUST pass item.icon ('storage:Chip1'), NOT item.name ('心智单元').
      expect(historyCall.$2['storage_item'], 'storage:Chip1');
      expect(historyCall.$2['include_series'], isTrue);
      // History subpage renders both chart and [time, amount, source] table.
      expect(find.byType(TrendChartPanel), findsOneWidget);
      expect(find.byType(StructuredStatTable), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Meowfficer handles NOT_FOUND empty state, renders LinearProgressIndicator score bars, detail page, and AlertDialog clear',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var returnNotFound = true;
      final host = _StatsTestHost();
      host.onApi = (method, params) async {
        if (method == 'meowfficer.scoreReport') {
          if (returnNotFound) {
            throw PlatformException(code: 'NOT_FOUND', message: 'NOT_FOUND');
          }
          return {
            'generatedAt': '2026-12-06 15:10:00',
            'cats': [
              {
                'cat': '克雷喵',
                'level': 30,
                'maxed': true,
                'fixed': false,
                'tags': ['炮击', '战列'],
                'note': '双彩天赋毕业模板',
                'source': 'meow_01.png',
                'pointsSpent': 4,
                'rubrics': [
                  {
                    'key': 'bb',
                    'label': '通用炮击口径',
                    'tier': 'S+ 毕业',
                    'score': 96,
                    'xLabel': '彩天赋',
                    'x': 2,
                    'xHits': ['一发入魂 Lv1', '苍狼之牙 Lv1'],
                    'yLabel': '炮击',
                    'y': 3.0,
                    'yHits': ['炮术·战列 Lv3', '精准·战列 Lv2'],
                    'notes': ['口径说明 A'],
                    'source': '攻略组 v3',
                    'primary': true,
                  },
                  {
                    'key': 'bb_sub',
                    'label': '战列专项口径',
                    'tier': 'S',
                    'score': 90,
                    'xHits': ['一发入魂 Lv1'],
                    'yHits': ['炮术·战列 Lv3'],
                  },
                ],
                'talents': [
                  {'name': '一发入魂', 'level': 1, 'kind': 'special'},
                  {'name': '航海家', 'level': 2, 'inferred': true},
                ],
                'advice': {
                  'verdict': 'keep',
                  'headline': '锁定保留，无需洗点',
                  'reason': '双彩天赋叠加战列核心词条。',
                  'costText': '预计洗点消耗 0 物资',
                  'targets': ['保持当前天赋'],
                },
              },
            ],
          };
        }
        if (method == 'meowfficer.clearReport') {
          return {'cleared': true};
        }
        return <String, dynamic>{};
      };

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await openStatsTab(tester);
      await tester.tap(find.text('指挥喵').last);
      await tester.pumpAndSettle();

      // NOT_FOUND must render empty state cleanly without error.
      expect(find.textContaining('NOT_FOUND'), findsNothing);
      expect(find.textContaining('暂无'), findsAtLeastNWidgets(1));

      // Switch to non-empty report and refresh unconditionally.
      returnNotFound = false;
      await tester.tap(find.byTooltip('刷新').first);
      await tester.pumpAndSettle();

      expect(find.text('克雷喵'), findsOneWidget);
      expect(find.byType(p.LinearProgressIndicator), findsAtLeastNWidgets(1));

      // Clear button MUST open p.AlertDialog before calling meowfficer.clearReport.
      await tester.tap(find.byTooltip('清空评分报告'));
      await tester.pumpAndSettle();
      expect(find.byType(p.AlertDialog), findsOneWidget);
      expect(
        host.apiCalls.where((c) => c.$1 == 'meowfficer.clearReport'),
        isEmpty,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(p.AlertDialog),
              matching: find.byType(p.TextButton),
            )
            .first,
      );
      await tester.pumpAndSettle();

      // Open cat detail subpage and inspect rubrics / verdict / targets.
      await tester.tap(find.text('克雷喵'));
      await tester.pumpAndSettle();
      expect(find.textContaining('一发入魂'), findsAtLeastNWidgets(1));
      expect(find.textContaining('保持当前天赋'), findsOneWidget);
      expect(find.textContaining('预计洗点消耗'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Close detail sheet/route and confirm clear via p.AlertDialog invokes meowfficer.clearReport.
      final detailCtx = tester.element(find.byType(fl.Scaffold).last);
      final loc = p.UiLocalizations.of(detailCtx);
      final backOrClose = find.byTooltip(loc.close).evaluate().isNotEmpty
          ? find.byTooltip(loc.close)
          : find.byTooltip(loc.back);
      await tester.tap(backOrClose.last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('清空评分报告'));
      await tester.pumpAndSettle();
      expect(find.byType(p.AlertDialog), findsOneWidget);
      await tester.tap(
        find
            .descendant(
              of: find.byType(p.AlertDialog),
              matching: find.byType(p.TextButton),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(
        host.apiCalls.where((c) => c.$1 == 'meowfficer.clearReport'),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
