import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/fl_ui/fl_ui.dart' as fl;
import 'package:azurpilot_ui/host.dart';
import 'package:azurpilot_ui/l10n.dart';
import 'package:azurpilot_ui/stats_charts.dart';
import 'package:azurpilot_ui/words.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:prism_ui/prism_ui.dart' as p;

Map<String, dynamic> _baseState({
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
  'target': local ? 'local' : 'remote',
  'name': local ? '本机' : '远程 PC',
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

class _RegressionHost extends Host {
  _RegressionHost(Map<String, dynamic> initial) {
    state = initial;
  }

  final List<(String method, Map<String, dynamic> params)> apiCalls = [];
  final List<(String name, Map<String, dynamic> args)> commandCalls = [];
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
      if (onApi != null) return await onApi!(method, params);
      return <String, dynamic>{};
    }
    commandCalls.add((name, Map<String, dynamic>.from(args)));
    return null;
  }

  @override
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) => call(name, args);
}

Widget _wrapChartTestApp(Widget child) {
  return p.PrismApp(
    key: ValueKey(child.key),
    title: 'Regression',
    debugShowCheckedModeBanner: false,
    liquidGlass: p.LiquidGlassQuality.standard,
    theme: lightTheme,
    darkTheme: darkTheme,
    themeMode: p.ThemeMode.light,
    supportedLocales: const [Locale('zh', 'CN')],
    locale: const Locale('zh', 'CN'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      WordsDelegate(),
      GlobalWidgetsLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, inner) => p.ViewScope(
      size: MediaQuery.sizeOf(context),
      isMobile: MediaQuery.sizeOf(context).width < 840,
      child: inner ?? const SizedBox.shrink(),
    ),
    home: p.Surface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

CustomPaint _findChartPaint(WidgetTester tester) {
  final chartBox = find.descendant(
    of: find.byType(TrendChartPanel),
    matching: find.byWidgetPredicate(
      (w) => w is SizedBox && w.height == 220.0 && w.child is CustomPaint,
    ),
  );
  return tester.widget<CustomPaint>(
    find.descendant(of: chartBox, matching: find.byType(CustomPaint)),
  );
}

Future<ByteData> _rasterizePainter(
  WidgetTester tester,
  CustomPainter painter,
  Size size,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  painter.paint(canvas, size);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(size.width.toInt(), size.height.toInt());
  addTearDown(() {
    image.dispose();
    picture.dispose();
  });
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawStraightRgba),
  );
  return bytes!;
}

bool _colorMatches(int r, int g, int b, int a, Color target, {int tol = 22}) {
  if (a < 40) return false;
  final tr = (target.r * 255).round();
  final tg = (target.g * 255).round();
  final tb = (target.b * 255).round();
  return (r - tr).abs() <= tol &&
      (g - tg).abs() <= tol &&
      (b - tb).abs() <= tol;
}

List<({int x, int y})> _findColorPixels(
  ByteData rgba,
  int width,
  int height,
  Color target, {
  int xMin = 0,
  int xMax = 10000,
  int yMin = 0,
  int yMax = 10000,
}) {
  final out = <({int x, int y})>[];
  final maxX = xMax < width ? xMax : width;
  final maxY = yMax < height ? yMax : height;
  for (var y = yMin < 0 ? 0 : yMin; y < maxY; y++) {
    for (var x = xMin < 0 ? 0 : xMin; x < maxX; x++) {
      final idx = (y * width + x) * 4;
      final r = rgba.getUint8(idx);
      final g = rgba.getUint8(idx + 1);
      final b = rgba.getUint8(idx + 2);
      final a = rgba.getUint8(idx + 3);
      if (_colorMatches(r, g, b, a, target)) {
        out.add((x: x, y: y));
      }
    }
  }
  return out;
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

  group('R1-1 & R1-2: TrendChartPanel / _WebUiChartPainter edge cases', () {
    testWidgets(
      'all-negative, zero-crossing, and flat-negative series paint in-bounds without NaN or inverted axis',
      (tester) async {
        tester.view.physicalSize = const Size(500, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final t0 = DateTime(2026, 12, 6, 10, 0);
        final t1 = DateTime(2026, 12, 6, 11, 0);
        final t2 = DateTime(2026, 12, 6, 12, 0);

        // 1. All-negative ascending [-500, -300, -100] with zeroBase: false.
        await tester.pumpWidget(
          _wrapChartTestApp(
            TrendChartPanel(
              key: const ValueKey('all_neg'),
              title: '全负上升',
              initialBucket: 0,
              initialZeroBase: false,
              series: [
                TrendSeries(
                  key: 'Oil',
                  label: '石油',
                  points: [
                    TrendPoint(value: -500, time: t0, label: '2026-12-06 10:00:00'),
                    TrendPoint(value: -300, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: -100, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        var paintWidget = _findChartPaint(tester);
        final oilColor = seriesColorFor('Oil', 0);
        var bytes = await _rasterizePainter(
          tester,
          paintWidget.painter!,
          const Size(400, 220),
        );
        final leftNeg = _findColorPixels(
          bytes,
          400,
          220,
          oilColor,
          xMin: 40,
          xMax: 120,
          yMin: 5,
          yMax: 205,
        );
        final rightNeg = _findColorPixels(
          bytes,
          400,
          220,
          oilColor,
          xMin: 300,
          xMax: 395,
          yMin: 5,
          yMax: 205,
        );
        expect(leftNeg, isNotEmpty, reason: 'All-negative left point must be visible');
        expect(rightNeg, isNotEmpty, reason: 'All-negative right point must be visible');
        final avgLeftY =
            leftNeg.map((p) => p.y).reduce((a, b) => a + b) / leftNeg.length;
        final avgRightY =
            rightNeg.map((p) => p.y).reduce((a, b) => a + b) / rightNeg.length;
        // -500 (left) must be lower on screen (larger Y) than -100 (right).
        expect(avgLeftY, greaterThan(avgRightY));

        // 2. Zero-crossing [-50, 0, 50] with zeroBase: false.
        await tester.pumpWidget(
          _wrapChartTestApp(
            TrendChartPanel(
              key: const ValueKey('zero_cross'),
              title: '跨零',
              initialBucket: 0,
              initialZeroBase: false,
              series: [
                TrendSeries(
                  key: 'Oil',
                  label: '石油',
                  points: [
                    TrendPoint(value: -50, time: t0, label: '2026-12-06 10:00:00'),
                    TrendPoint(value: 0, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: 50, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        paintWidget = _findChartPaint(tester);
        bytes = await _rasterizePainter(
          tester,
          paintWidget.painter!,
          const Size(400, 220),
        );
        final leftCross = _findColorPixels(
          bytes,
          400,
          220,
          oilColor,
          xMin: 40,
          xMax: 120,
          yMin: 5,
          yMax: 205,
        );
        expect(leftCross, isNotEmpty);

        // 3. Flat-negative [-10, -10, -10] with zeroBase: true AND false (no NaN / UnsupportedError).
        for (final zb in [true, false]) {
          await tester.pumpWidget(
            _wrapChartTestApp(
              TrendChartPanel(
                key: ValueKey('flat_neg_$zb'),
                title: '平直负值 $zb',
                initialBucket: 0,
                initialZeroBase: zb,
                series: [
                  TrendSeries(
                    key: 'Oil',
                    label: '石油',
                    points: [
                      TrendPoint(value: -10, time: t0, label: '2026-12-06 10:00:00'),
                      TrendPoint(value: -10, time: t1, label: '2026-12-06 11:00:00'),
                      TrendPoint(value: -10, time: t2, label: '2026-12-06 12:00:00'),
                    ],
                  ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'flat negative zeroBase=$zb');
          paintWidget = _findChartPaint(tester);
          bytes = await _rasterizePainter(
            tester,
            paintWidget.painter!,
            const Size(400, 220),
          );
          final flatPixels = _findColorPixels(
            bytes,
            400,
            220,
            oilColor,
            xMin: 40,
            xMax: 395,
            yMin: 5,
            yMax: 205,
          );
          expect(flatPixels, isNotEmpty, reason: 'flat negative line visible zeroBase=$zb');
        }
      },
    );

    testWidgets(
      'multi-series aligns by timestamp across mismatched bucket counts and candlestick dual-Y keeps large primary candles in-bounds',
      (tester) async {
        tester.view.physicalSize = const Size(500, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final t0 = DateTime(2026, 12, 6, 10, 0);
        final t1 = DateTime(2026, 12, 6, 11, 0);
        final t2 = DateTime(2026, 12, 6, 12, 0);

        // Series A ('Oil') spans 10:00..12:00; Series B ('Coin') only has 11:00 and 12:00.
        await tester.pumpWidget(
          _wrapChartTestApp(
            TrendChartPanel(
              key: const ValueKey('time_align'),
              title: '时间戳对齐',
              initialBucket: 60,
              initialMode: 'line',
              initialAxisMode: 'unified',
              initialSelectedKeys: const ['Oil', 'Coin'],
              series: [
                TrendSeries(
                  key: 'Oil',
                  label: '石油',
                  points: [
                    TrendPoint(value: 1000, time: t0, label: '2026-12-06 10:00:00'),
                    TrendPoint(value: 1500, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: 2000, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
                TrendSeries(
                  key: 'Coin',
                  label: '物资',
                  points: [
                    TrendPoint(value: 1800, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: 2200, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        var paintWidget = _findChartPaint(tester);
        final coinColor = seriesColorFor('Coin', 1);
        var bytes = await _rasterizePainter(
          tester,
          paintWidget.painter!,
          const Size(400, 220),
        );
        // Before 11:00 midpoint (~x=200), Coin must have NO pixels in [45..150].
        final coinEarly = _findColorPixels(
          bytes,
          400,
          220,
          coinColor,
          xMin: 45,
          xMax: 150,
          yMin: 5,
          yMax: 205,
        );
        final coinLate = _findColorPixels(
          bytes,
          400,
          220,
          coinColor,
          xMin: 210,
          xMax: 390,
          yMin: 5,
          yMax: 205,
        );
        expect(coinEarly, isEmpty, reason: 'Series B starts at 11:00, not 10:00');
        expect(coinLate, isNotEmpty, reason: 'Series B must render in 11:00..12:00');

        // Candlestick dual-Y axis: Series 0 ('Coin') is large (50000..52000 -> axis 1),
        // Series 1 ('ap') is small (100..150 -> axis 0). Primary candles must stay on-screen!
        await tester.pumpWidget(
          _wrapChartTestApp(
            TrendChartPanel(
              key: const ValueKey('candle_dual_y'),
              title: 'K线双轴',
              initialBucket: 60,
              initialMode: 'candlestick',
              initialAxisMode: 'separate',
              initialSelectedKeys: const ['Coin', 'ap'],
              series: [
                TrendSeries(
                  key: 'Coin',
                  label: '物资',
                  points: [
                    TrendPoint(value: 50000, time: t0, label: '2026-12-06 10:00:00'),
                    TrendPoint(value: 51200, time: t0.add(const Duration(minutes: 20)), label: '2026-12-06 10:20:00'),
                    TrendPoint(value: 50800, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: 52000, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
                TrendSeries(
                  key: 'ap',
                  label: '行动力',
                  points: [
                    TrendPoint(value: 100, time: t0, label: '2026-12-06 10:00:00'),
                    TrendPoint(value: 130, time: t1, label: '2026-12-06 11:00:00'),
                    TrendPoint(value: 150, time: t2, label: '2026-12-06 12:00:00'),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        paintWidget = _findChartPaint(tester);
        bytes = await _rasterizePainter(
          tester,
          paintWidget.painter!,
          const Size(400, 220),
        );
        final riseCandles = _findColorPixels(
          bytes,
          400,
          220,
          const Color(0xFFE05252),
          xMin: 40,
          xMax: 360,
          yMin: 5,
          yMax: 205,
        );
        expect(
          riseCandles,
          isNotEmpty,
          reason: 'Primary candlestick on axis 1 must render inside plotRect',
        );
      },
    );
  });

  group('R1-3: StructuredStatTable sorted & paginated onTapCell resolution', () {
    testWidgets(
      'StatsPage flows tables pick the exact resource/task after sorting and on page 2',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState());
        host.onApi = (method, params) async {
          if (method == 'statistics.resourceFlows') {
            return {
              'total': 25,
              'throughId': 77,
              'oilControl': {'enable': true, 'target': 20000},
              'tasks': [
                for (var i = 0; i < 25; i++) 'Task_$i',
              ],
              'resources': [
                {
                  'key': 'Oil',
                  'label': '石油',
                  'current': 8000,
                  'observedAt': '2026-12-06 12:00',
                  'income': 1000,
                  'expense': 100,
                  'adjustment': 0,
                },
                {
                  'key': 'Coin',
                  'label': '物资',
                  'current': 65000,
                  'observedAt': '2026-12-06 12:00',
                  'income': 12000,
                  'expense': 9000,
                  'adjustment': 0,
                },
              ],
              'entries': [
                for (var i = 0; i < 25; i++)
                  {
                    'ts': '2026-12-06 12:${(25 - i).toString().padLeft(2, '0')}',
                    'resource': 'Oil',
                    'task': i >= 20 ? 'Commission_$i' : 'Campaign_$i',
                    'operation': 'Op_$i',
                    'amount': -10,
                    'evidence': 'confirmed',
                  },
              ],
              'flows': const <dynamic>[],
            };
          }
          return <String, dynamic>{};
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();
        await tester.tap(find.text('统计').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('流水').last);
        await tester.pumpAndSettle();

        // 1. Sort 资源收支 by 支出 descending so Coin (9000) moves above Oil (100).
        final expenseHeader = find.text('支出').first;
        await tester.ensureVisible(expenseHeader);
        await tester.tap(expenseHeader);
        await tester.pumpAndSettle();

        // Tap 物资 in the sorted table -> must filter by Coin, NOT Oil!
        final coinCell = find.descendant(
          of: find.byType(StructuredStatTable).first,
          matching: find.text('物资'),
        );
        await tester.ensureVisible(coinCell);
        await tester.tap(coinCell);
        await tester.pumpAndSettle();
        expect(
          host.apiCalls.lastWhere((c) => c.$1 == 'statistics.resourceFlows').$2['resource'],
          'Coin',
        );

        // 2. Navigate to page 2 of 流水明细 (20 rows/page -> Commission_20..24 on page 2).
        final ledgerTable = find.byType(StructuredStatTable).last;
        final nextBtn = find.descendant(
          of: ledgerTable,
          matching: find.text('下一页'),
        );
        await tester.scrollUntilVisible(
          nextBtn,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(nextBtn);
        await tester.pumpAndSettle();

        final page2TaskCell = find.descendant(
          of: ledgerTable,
          matching: find.text('Commission_20'),
        );
        expect(page2TaskCell, findsOneWidget);
        await tester.tap(page2TaskCell);
        await tester.pumpAndSettle();
        expect(
          host.apiCalls.lastWhere((c) => c.$1 == 'statistics.resourceFlows').$2['task'],
          'Commission_20',
        );

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('R1-4: Meowfficer clear vs in-flight poll race', () {
    testWidgets(
      'stale in-flight meowfficer.scoreReport resolved after clearReport does not resurrect deleted cats',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var reportCalls = 0;
        final inFlightPoll = Completer<Map<String, dynamic>>();
        final host = _RegressionHost(_baseState());
        final sampleReport = {
          'generatedAt': '2026-12-06 15:10:00',
          'cats': [
            {
              'cat': '克雷喵',
              'level': 30,
              'maxed': true,
              'rubrics': [
                {'key': 'bb', 'label': '通用口径', 'tier': '毕业', 'score': 96, 'primary': true},
              ],
            },
          ],
        };
        host.onApi = (method, params) async {
          if (method == 'meowfficer.scoreReport') {
            reportCalls++;
            if (reportCalls == 1) return sampleReport;
            return inFlightPoll.future;
          }
          if (method == 'meowfficer.clearReport') {
            return {'cleared': true};
          }
          return <String, dynamic>{};
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();
        await tester.tap(find.text('统计').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('指挥喵').last);
        await tester.pumpAndSettle();

        expect(find.text('克雷喵'), findsOneWidget);

        // Trigger the 5s periodic poll and leave it in flight.
        await tester.pump(const Duration(seconds: 5));
        await tester.pump();
        expect(reportCalls, greaterThanOrEqualTo(2));

        // Clear report while poll #2 is still in flight.
        await tester.tap(find.byTooltip('清空评分报告'));
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(p.AlertDialog),
                matching: find.byType(p.TextButton),
              )
              .last,
        );
        await tester.pumpAndSettle();
        expect(find.text('克雷喵'), findsNothing);

        // Now resolve the stale pre-clear poll response.
        inFlightPoll.complete(sampleReport);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('克雷喵'), findsNothing);
        expect(find.textContaining('暂无'), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('R3-1 & R3-2: DevicePage touch purity & rapid tab-switch lifecycle', () {
    testWidgets(
      'local single tap emits ONLY click (never spurious touchUp) and drag emits touchDown/touchUp',
      (tester) async {
        tester.view.physicalSize = const Size(960, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState(local: true));
        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();
        await tester.tap(find.text('设备').last);
        await tester.pumpAndSettle();

        host.commandCalls.clear();
        await tester.tap(find.byType(Texture));
        await tester.pumpAndSettle();

        final tapCommands = host.commandCalls.map((e) => e.$1).toList();
        expect(tapCommands, contains('click'));
        expect(tapCommands, isNot(contains('touchUp')));
        expect(tapCommands, isNot(contains('touchDown')));

        host.commandCalls.clear();
        await tester.drag(find.byType(Texture), const Offset(50, 20));
        await tester.pumpAndSettle();
        final dragCommands = host.commandCalls.map((e) => e.$1).toList();
        expect(dragCommands, containsAll(['touchDown', 'touchUp']));

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'rapid Device -> Overview -> Device within 260ms does not detach active preview or clobber landscape orientation',
      (tester) async {
        // Width 390 keeps showLeftRail=false so PageTransitionSwitcher runs 260ms FadeThroughTransition.
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final previewCalls = <String>[];
        final orientationCalls = <List<dynamic>>[];
        messenger.setMockMethodCallHandler(Host.channel, (call) async {
          if (call.method == 'device.preview.attach') {
            previewCalls.add('attach');
            return 15;
          }
          if (call.method == 'device.preview.detach') {
            previewCalls.add('detach');
          }
          return 'null';
        });
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientationCalls.add(List<dynamic>.from(call.arguments as List));
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        final host = _RegressionHost(_baseState(local: true));
        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        await tester.tap(find.text('设备').last);
        await tester.pumpAndSettle();
        previewCalls.clear();
        orientationCalls.clear();

        // Switch away to Overview, then back to Device mid-transition (100ms < 260ms).
        await tester.tap(find.text('概览').last);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.text('设备').last);
        await tester.pumpAndSettle();

        expect(previewCalls.last, 'attach');
        expect(orientationCalls, isNotEmpty);
        expect(
          orientationCalls.last,
          unorderedEquals([
            'DeviceOrientation.landscapeLeft',
            'DeviceOrientation.landscapeRight',
          ]),
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('R2: Root Configuration searchState -> null -> non-null lifecycle', () {
    testWidgets(
      'root Configuration with active focused search clears cleanly when instance/connection drops and recovers on reconnect',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState());
        host.onApi = (method, params) async => switch (method) {
          'schema.get' => {
            'translations': {
              'Task': {
                'Alas': {'name': '全局设置'},
                'Commission': {'name': '委托收菜'},
              },
            },
          },
          'config.get' => {
            'instance': 'Alas',
            'revision': 'r1',
            'values': {
              'Alas': {
                'Scheduler': {'Enable': true},
              },
              'Commission': {
                'Scheduler': {'Enable': true},
              },
            },
          },
          'startup.get' => {'enabled': false},
          _ => <String, dynamic>{},
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();
        await tester.tap(find.text('配置').last);
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byType(fl.Scaffold).first);
        await tester.tap(find.byTooltip(p.UiLocalizations.of(ctx).search));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(p.SearchField), 'Comm');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('task_open_Alas')), findsNothing);

        // Transition searchState -> null while search is open & focused.
        host.update(_baseState(local: false, connected: false, instance: null));
        await tester.pumpAndSettle();
        expect(find.byType(p.SearchField), findsNothing);
        expect(tester.takeException(), isNull);

        // Reconnect: old search query must not linger.
        host.update(_baseState(local: true, connected: true, instance: 'Alas'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);
        expect(find.byKey(const ValueKey('task_open_Commission')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('Overview initial translation loading', () {
    testWidgets('home keeps status and navigation while the three data cards load', (tester) async {
      tester.view.physicalSize = const Size(390, 1350);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final host = _RegressionHost({'loaded': false});
      final ready = {
        ..._baseState(),
        'installed': true,
        'runtime': 'running',
        'topics': {
          'overview': {
            'resources': [
              {'name': 'Oil', 'label': 'Oil', 'value': 123},
            ],
            'tasks': <dynamic>[],
          },
          'logs': {'entries': <dynamic>[]},
        },
      };
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      for (final snapshot in [
        {'loaded': false},
        {...ready, 'runtime': 'starting'},
        {...ready, 'connection': 'connecting'},
        {...ready, 'overviewLoading': true},
      ]) {
        host.update(snapshot);
        await tester.pump();
        expect(find.text('AzurPilot'), findsOneWidget);
        expect(find.text('正在启动'), findsOneWidget);
        expect(find.text('加载中…'), findsNWidgets(3));
        for (final text in ['概览', '管理', '状态', '资源概览', '任务计划', '实时日志']) {
          expect(find.text(text), findsWidgets);
        }
        for (final text in ['已就绪', '自定义', '石油', '123']) {
          expect(find.text(text), findsNothing);
        }
      }
      host.update({...ready, 'overviewLoading': false});
      await tester.pumpAndSettle();
      expect(find.text('石油'), findsOneWidget);
      expect(find.text('管理'), findsOneWidget);
      host.update({...ready, 'connection': 'connecting'});
      await tester.pump();
      expect(find.text('石油'), findsNothing);
      host.update({...ready, 'connection': 'failed', 'runtime': 'failed',
        'runtimeError': '测试启动失败', 'topics': <String, dynamic>{}});
      await tester.pumpAndSettle();
      expect(find.text('加载中…'), findsNothing);
      expect(find.text('管理'), findsOneWidget);
      expect(find.text('测试启动失败'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('remote status ignores local runtime and supports reconnect', (tester) async {
      final remote = {
        ..._baseState(local: false, connected: false),
        'name': 'PC',
        'runtime': 'starting',
        'runtimeError': '本机错误',
        'installation': 'Extracting',
        'connection': 'connecting',
      };
      final host = _RegressionHost(remote);
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      expect(find.text('远程 · PC'), findsOneWidget);
      expect(find.text('正在连接'), findsOneWidget);
      expect(find.text('本机错误'), findsNothing);
      expect(find.text('正在启动'), findsNothing);
      host.update({...remote, 'connection': 'connected', 'overviewLoading': true});
      await tester.pumpAndSettle();
      expect(find.text('已连接'), findsOneWidget);
      host.update({...remote, 'connection': 'failed'});
      await tester.pumpAndSettle();
      expect(find.text('连接失败'), findsOneWidget);
      expect(find.text('重新连接'), findsOneWidget);
      await tester.tap(find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == 'MorphToggleButton',
      ));
      await tester.pumpAndSettle();
      expect(host.commandCalls.any((call) => call.$1 == 'reconnect'), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('overview stays localized before schema, after English replies and on reconnect', (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = _baseState();
      state['topics'] = const {
        'overview': {
          'resources': [
            {'name': 'Oil', 'label': 'Oil', 'value': 0},
            {'name': 'Pt', 'label': 'Event PT', 'value': 0},
            {'name': 'YellowCoin', 'label': 'OpSi Coins', 'value': 0},
            {'name': 'Core', 'label': 'Core Data', 'value': 0},
          ],
          'tasks': [
            {'name': 'Commission', 'title': 'Commission', 'state': 'waiting'},
          ],
        },
      };
      final host = _RegressionHost(state);
      final reply = Completer<Map<String, dynamic>>();
      host.onApi = (method, params) async {
        if (method != 'schema.get') return {};
        if (reply.isCompleted) throw StateError('offline');
        return reply.future;
      };
      void checkChinese() {
        for (final label in ['石油', '活动PT', '大世界黄币', '核心数据', '委托', '等待中']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Oil'), findsNothing);
        expect(find.text('Commission'), findsNothing);
      }

      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      checkChinese();
      reply.complete({
        'translations': {
          'Gui': {'Overview': {'Oil': 'Oil'}},
          'Task': {'Commission': {'name': 'Commission'}},
        },
      });
      await tester.pumpAndSettle();
      checkChinese();
      host.update({...state, 'connection': 'disconnected'});
      await tester.pumpAndSettle();
      host.update(state);
      await tester.pumpAndSettle();
      checkChinese();
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(find.text('活动PT'), findsWidgets);
      expect(find.text('Event PT'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'Overview fetches schema translations when host connects after initial mount',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState(connected: false));
        host.onApi = (method, params) async => switch (method) {
          'schema.get' => {
            'translations': {
              'Gui': {
                'Overview': {'Oil': '石油', 'Coin': '物资'},
              },
              'Task': {
                'Restart': {'name': '重启'},
                'Commission': {'name': '委托收菜'},
              },
            },
          },
          _ => <String, dynamic>{},
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        expect(
          host.apiCalls.where((c) => c.$1 == 'schema.get'),
          isEmpty,
        );

        final connectedState = _baseState(connected: true);
        connectedState['topics'] = const {
          'overview': {
            'status': 'running',
            'resources': [
              {'name': 'Oil', 'label': 'Oil', 'value': '1234'},
              {'name': 'Coin', 'label': 'Coin', 'value': '5678'},
            ],
            'tasks': [
              {'name': 'Restart', 'title': 'Restart', 'nextRun': '10:00'},
              {'name': 'Commission', 'title': 'Commission', 'nextRun': '12:00'},
            ],
          },
          'logs': <dynamic>[],
        };
        host.update(connectedState);
        await tester.pumpAndSettle();

        expect(
          host.apiCalls.where((c) => c.$1 == 'schema.get'),
          isNotEmpty,
        );
        expect(find.text('石油'), findsOneWidget);
        expect(find.text('物资'), findsOneWidget);
        expect(find.text('重启'), findsOneWidget);
        expect(find.text('委托收菜'), findsOneWidget);
        expect(find.text('Oil'), findsNothing);
        expect(find.text('Restart'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Configuration reuses Overview schema cache and renders cached config immediately on tab revisit',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState(connected: true));
        var configDelay = Duration.zero;
        host.onApi = (method, params) async {
          if (method == 'config.get' && configDelay > Duration.zero) {
            await Future<void>.delayed(configDelay);
          }
          return switch (method) {
            'schema.get' => {
              'translations': {
                'Task': {
                  'Alas': {'name': '全局设置'},
                },
              },
            },
            'config.get' => {
              'instance': 'Alas',
              'revision': 'r1',
              'values': {
                'Alas': {
                  'Scheduler': {'Enable': true},
                },
              },
            },
            'startup.get' => {'enabled': false},
            _ => <String, dynamic>{},
          };
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        expect(host.apiCalls.where((c) => c.$1 == 'schema.get').length, 1);

        // First visit to Configuration: reuses Overview's schema.get without re-fetching schema.
        await tester.tap(find.text('配置').last);
        await tester.pumpAndSettle();
        expect(host.apiCalls.where((c) => c.$1 == 'schema.get').length, 1);
        expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);

        // Switch away and revisit while config.get is slow: cached config renders immediately.
        await tester.tap(find.text('概览').last);
        await tester.pumpAndSettle();
        configDelay = const Duration(milliseconds: 200);
        await tester.tap(find.text('配置').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.byKey(const ValueKey('task_open_Alas')), findsOneWidget);

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Enabling a task inside _TaskSubPage immediately updates enabled status on Configuration upon pop',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState(connected: true));
        host.onApi = (method, params) async => switch (method) {
          'schema.get' => {
            'translations': {
              'Task': {
                'Commission': {'name': '委托收菜'},
              },
              'Scheduler': {
                'Enable': {'name': '启用该功能'},
              },
            },
            'args': {
              'Commission': {
                'Scheduler': {
                  'Enable': {'type': 'checkbox', 'value': false},
                },
              },
            },
          },
          'config.get' => {
            'instance': 'Alas',
            'revision': 'r1',
            'values': {
              'Commission': {
                'Scheduler': {'Enable': false},
              },
            },
          },
          'config.patch' => {'revision': 'r2'},
          'startup.get' => {'enabled': false},
          _ => <String, dynamic>{},
        };

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();
        await tester.tap(find.text('配置').last);
        await tester.pumpAndSettle();

        expect(find.text('未启用'), findsOneWidget);
        expect(find.text('已启用'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('task_open_Commission')));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(p.Switch).first);
        await tester.pumpAndSettle();
        expect(host.apiCalls.where((c) => c.$1 == 'config.patch').length, 1);

        Navigator.of(tester.element(find.byType(p.Switch).first)).pop();
        await tester.pumpAndSettle();

        expect(find.text('已启用'), findsOneWidget);
        expect(find.text('未启用'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Device page in landscape keeps NavigationSidebar collapsed by default',
      (tester) async {
        tester.view.physicalSize = const Size(844, 390);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final host = _RegressionHost(_baseState(connected: true));
        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        await tester.tap(find.text('设备').last);
        await tester.pumpAndSettle();

        final sidebar = tester.widget<p.NavigationSidebar>(
          find.byType(p.NavigationSidebar),
        );
        expect(sidebar.expanded, isFalse);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Overview status chip does not fall back to statusStarting when host busy is true',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final state = _baseState(connected: true);
        state['busy'] = true;
        state['installed'] = true;
        final host = _RegressionHost(state);

        await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
        await tester.pumpAndSettle();

        expect(find.text('已就绪'), findsOneWidget);
        expect(find.text('正在启动'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
}
