import 'package:prism_ui/prism_ui.dart' as p;
import 'package:azurpilot_ui/dashboard_kit.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:azurpilot_ui/update_dialog.dart';
import 'package:azurpilot_ui/floating_overlay.dart';
import 'package:azurpilot_ui/overview.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stability_test.dart' show TestHost, baseState;

import 'preview_support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPreviewFonts();
  });
  for (final dark in [false, true]) {
    testWidgets('device rotation and overlay controls (dark=$dark)', (t) async {
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(860, 1720);
      final key = GlobalKey();
      final mode = dark ? 'dark' : 'light';
      final host = TestHost();
      final download = Completer<String>();
      final runtimeDownload = Completer<String>();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        Host.channel,
        (call) async => switch (call.method) {
          'updateApp' => download.future,
          'updateRuntime' => runtimeDownload.future,
          _ => 'null',
        },
      );
      final state = {
        ...baseState(),
        'installed': true,
        'runtime': 'running',
        'theme': mode,
        'privilegeMode': 'shizuku',
        'shizukuGranted': true,
        'updates': {'checked': true, 'currentApp': '2.1.1'},
      };
      host.update(state);
      Future<void> snap(String label, [int ms = 650]) async {
        await t.pump();
        await t.pump(Duration(milliseconds: ms));
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await b.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$previewDir/$label-$mode.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AzurPilot(showStartupNotice: false, host: host),
        ),
      );
      await t.pumpAndSettle();
      await snap('overview');
      final orientations = <List<dynamic>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations')
          orientations.add(call.arguments as List<dynamic>);
        return null;
      });
      await t.tap(find.text('设备').last);
      expect(orientations.last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      t.view.physicalSize = const Size(1720, 860);
      await t.pumpAndSettle();
      final rail = t.widget<p.NavigationSidebar>(
        find.byType(p.NavigationSidebar),
      );
      expect(rail.expanded, isFalse);
      await snap('device');
      rail.onSelected(0);
      expect(orientations.last, ['DeviceOrientation.portraitUp']);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      t.view.physicalSize = const Size(860, 1720);
      await t.pumpAndSettle();
      final ctx = t.element(find.byType(Overview));
      unawaited(
        showUpdateReadyDialog(
          ctx,
          currentVersion: '2.1.1',
          targetVersion: '2.1.2',
          description: '安装时请按系统提示操作',
        ),
      );
      await snap('update');
      t.view.physicalSize = const Size(1720, 760);
      await snap('landscape');
      t.view.physicalSize = const Size(860, 1720);
      await t.pumpAndSettle();
      Navigator.of(ctx, rootNavigator: true).pop();
      await t.pumpAndSettle();
      host.update({
        ...state,
        'updates': {
          'busy': true,
          'phase': 'downloading',
          'downloadedBytes': 39900000,
          'totalBytes': 75964256,
        },
      });
      unawaited(
        startUpdateWithDialog(
          ctx,
          host: host,
          command: 'updateApp',
          targetVersion: '2.1.2',
          formatError: (_, e) => e,
        ),
      );
      await snap('download');
      expect(find.text('v2.1.2'), findsOneWidget);
      await t.tap(find.text('取消').last);
      await snap('stop');
      download.complete('null');
      await t.pumpAndSettle();
      const target = 'avp2.arm64-v8a.145.a279a8a423e6.6dbce9f';
      unawaited(
        showUpdateReadyDialog(
          ctx,
          currentVersion: 'avp2.arm64-v8a.144.2ac8f2ae6a7e.6dbce9f',
          targetVersion: target,
          description: '运行环境将解压并自动重启服务',
        ),
      );
      await snap('runtime-ready');
      expect(find.text('#144'), findsOneWidget);
      expect(find.text('#145'), findsOneWidget);
      Navigator.of(ctx, rootNavigator: true).pop();
      await t.pumpAndSettle();
      host.update({
        ...state,
        'updates': {
          'busy': true,
          'phase': 'downloading',
          'runtime': target,
          'downloadedBytes': 80320922,
          'totalBytes': 1239100000,
        },
      });
      unawaited(
        startUpdateWithDialog(
          ctx,
          host: host,
          command: 'updateRuntime',
          targetVersion: target,
          formatError: (_, e) => e,
        ),
      );
      await snap('runtime-progress');
      expect(find.text('6%'), findsOneWidget);
      expect(find.textContaining('avp2.'), findsNothing);
      expect(
        t
            .widget<UpdateDialProgress>(find.byType(UpdateDialProgress))
            .versionLabel,
        isNull,
      );
      runtimeDownload.complete('null');
      await t.pumpAndSettle();
      const c = MethodChannel('azurpilot/overlay');
      final calls = <String>[];
      messenger.setMockMethodCallHandler(c, (call) async {
        calls.add(call.method);
        return null;
      });
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: dark ? const Color(0xff1e2430) : const Color(0xffe8eef8),
            child: const AzurPilotOverlayApp(),
          ),
        ),
      );
      for (final variant in [
        'idle',
        'running',
        'busy',
        'locked',
        'panel',
        'remote',
      ]) {
        final expanded = variant == 'panel' || variant == 'remote';
        t.view.physicalSize = expanded
            ? const Size(780, 960)
            : const Size(200, 200);
        await messenger.handlePlatformMessage(
          c.name,
          c.codec.encodeMethodCall(
            MethodCall(
              'overlay.state',
              jsonEncode({
                'theme': mode,
                'expanded': expanded,
                'running': expanded ? dark : variant == 'running',
                'busy': variant == 'busy',
                'locked': variant == 'locked',
                'local': variant != 'remote',
                'runtime': 'running',
                'connection': 'connected',
                'localeTag': 'zh-CN',
                'instance': 'Alas',
                'currentTask': dark ? '每日任务' : null,
              }),
            ),
          ),
          (_) {},
        );
        if (expanded) await t.pump();
        await snap(expanded ? variant : 'ball-$variant');
        if (dark && variant == 'panel') {
          await snap('morph-start');
        }
        if (variant == 'remote') {
          expect(find.text('Alas'), findsOneWidget);
          continue;
        }
        expect(find.text('Alas'), findsNothing);
        if (expanded) {
          await t.tap(find.byType(MorphToggleButton));
          await t.pump();
          expect(calls.last, 'overlay.toggleRunner');
          for (final e in {
            '锁定位置': 'toggleLock',
            '息屏运行': 'openScreenSaver',
            '回到应用': 'openApp',
          }.entries) {
            await t.tap(find.text(e.key));
            await t.pump();
            expect(calls.last, 'overlay.${e.value}');
          }
          await t.tap(find.text('实时日志'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(find.text('暂无实时日志'), findsOneWidget);
          final logs = [
            for (int i = 1; i <= 15; i++)
              {'level': 'DEBUG', 'text': '识别画面 · 第 $i 帧'},
            {'level': 'INFO', 'text': '开始执行每日任务'},
            {'level': 'INFO', 'text': '已领取委托奖励'},
            {'level': 'DEBUG', 'text': '正在识别任务列表'},
            {'level': 'WARN', 'text': '画面响应超时，重新识别'},
            {'level': 'INFO', 'text': '已进入每日挑战'},
            {'level': 'INFO', 'text': '战斗开始 · 第 1 轮'},
          ];
          Future<void> sendLogs() async {
            await messenger.handlePlatformMessage(
              c.name,
              c.codec.encodeMethodCall(
                MethodCall(
                  'overlay.state',
                  jsonEncode({
                    'theme': mode,
                    'expanded': true,
                    'running': true,
                    'runtime': 'running',
                    'connection': 'connected',
                    'localeTag': 'zh-CN',
                    'instance': 'Alas',
                    'local': true,
                    'currentTask': '每日任务',
                    'logs': logs,
                  }),
                ),
              ),
              (_) {},
            );
            await t.pump();
            await t.pump(const Duration(milliseconds: 400));
          }

          await sendLogs();
          await snap('logs');
          await t.timedDrag(
            find.byType(ListView),
            const Offset(0, 96),
            const Duration(milliseconds: 600),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(find.text('最新'), findsOneWidget);
          logs.removeAt(0);
          logs.add({'level': 'INFO', 'text': '战斗完成 · 获得胜利'});
          await sendLogs();
          expect(find.text('战斗完成 · 获得胜利'), findsNothing);
          await snap('history');
          await t.tap(find.text('最新'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(find.text('战斗完成 · 获得胜利'), findsOneWidget);
          expect(find.text('最新'), findsNothing);
          await snap('following');

          await t.tap(find.text('实时日志'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(find.byType(ListView), findsNothing);
          if (dark && Platform.environment['AP_RECORD_MOTION'] == '1') {
            var frame = 0;
            Future<void> capture(int n) async {
              for (var i = 0; i < n; i++) {
                await snap('motion-${frame++}', 50);
              }
            }

            await capture(10);
            await t.tap(find.text('实时日志'));
            await capture(38);
            final scroll = t
                .widget<ListView>(find.byType(ListView))
                .controller!;
            unawaited(
              scroll.animateTo(
                102,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeInOut,
              ),
            );
            await capture(41);
            await t.tap(find.text('最新'));
            await capture(37);
            await t.tap(find.text('实时日志'));
            await capture(18);
          }
        } else {
          await t.tapAt(const Offset(50, 50));
          await t.pump();
          expect(calls.last, 'overlay.expand');
        }
      }
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  test('assemble previews', () async {
    final dir = previewDir;
    var rec = ui.PictureRecorder();
    var c = Canvas(rec);
    c.drawColor(const Color(0xffe4e9f2), BlendMode.src);
    Future<void> place(
      String name,
      double x,
      double y,
      double w,
      double h,
    ) async {
      final codec = await ui.instantiateImageCodec(
        File('$dir/$name.png').readAsBytesSync(),
      );
      final img = (await codec.getNextFrame()).image;
      final r = Rect.fromLTWH(x, y, w, h);
      c.save();
      c.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(25)));
      c.drawImageRect(
        img,
        name.startsWith("panel")
            ? const Rect.fromLTWH(0, 100, 780, 760)
            : Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        r,
        Paint()..filterQuality = FilterQuality.high,
      );
      c.restore();
      codec.dispose();
    }

    await place('update-light', 24, 24, 390, 780);
    await place('download-dark', 438, 24, 390, 780);
    await place('stop-light', 852, 24, 390, 780);
    final pic = rec.endRecording();
    final out = await pic.toImage(1266, 828);
    File('$dir/updates.png').writeAsBytesSync(
      (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    c.drawColor(const Color(0xffe4e9f2), BlendMode.src);
    await place('panel-light', 20, 20, 540, 526);
    await place('panel-dark', 580, 20, 540, 526);
    final grid = await rec.endRecording().toImage(1140, 566);
    File('$dir/overlay.png').writeAsBytesSync(
      (await grid.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    c.drawColor(const Color(0xffe4e9f2), BlendMode.src);
    for (final mode in ['light', 'dark']) {
      final y = mode == 'light' ? 0.0 : 200.0;
      c.drawRect(
        Rect.fromLTWH(0, y, 800, 200),
        Paint()
          ..color = mode == 'light'
              ? const Color(0xffe8eef8)
              : const Color(0xff1e2430),
      );
      var x = 0.0;
      for (final v in ['idle', 'running', 'busy', 'locked']) {
        await place('ball-$v-$mode', x, y, 200, 200);
        x += 200;
      }
    }
    final balls = await rec.endRecording().toImage(800, 400);
    File('$dir/balls.png').writeAsBytesSync(
      (await balls.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    c.drawColor(const Color(0xffe4e9f2), BlendMode.src);
    await place('logs-light', 16, 16, 390, 480);
    await place('history-dark', 422, 16, 390, 480);
    final logs = await rec.endRecording().toImage(828, 512);
    File('$dir/logs.png').writeAsBytesSync(
      (await logs.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    c.drawColor(const Color(0xff151518), BlendMode.src);
    for (final (index, name) in [
      'runtime-ready-dark',
      'runtime-progress-dark',
    ].indexed) {
      final codec = await ui.instantiateImageCodec(
        File('$dir/$name.png').readAsBytesSync(),
      );
      final img = (await codec.getNextFrame()).image;
      c.drawImageRect(
        img,
        const Rect.fromLTWH(40, 440, 780, 840),
        Rect.fromLTWH(index * 390.0, 0, 390, 420),
        Paint()..filterQuality = FilterQuality.high,
      );
      codec.dispose();
    }
    final runtime = await rec.endRecording().toImage(780, 420);
    File('$dir/runtime-dialogs.png').writeAsBytesSync(
      (await runtime.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
  });
}
