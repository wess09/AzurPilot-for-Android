import 'dart:io';
import 'dart:ui' as ui;

import 'package:azurpilot_ui/app.dart' show buildTheme;
import 'package:azurpilot_ui/update_dialog.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

import 'preview_support.dart';

Future<void> _renderCard(
  WidgetTester tester, {
  required String name,
  required Brightness brightness,
  required Widget card,
  int accentArgb = 0xFFFA4F00,
}) async {
  final boundaryKey = GlobalKey();
  final theme = buildTheme(
    brightness,
    accentArgb,
  ).copyWith(fontFamily: 'MiSans', fontFamilyFallback: const ['MiSansLatin']);
  final bg = brightness == Brightness.dark
      ? const Color(0xFF141416)
      : const Color(0xFFDCD8D4);

  tester.view.physicalSize = const Size(840, 960);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    p.PrismApp(
      theme: theme,
      darkTheme: theme,
      themeMode: brightness == Brightness.dark
          ? p.ThemeMode.dark
          : p.ThemeMode.light,
      home: RepaintBoundary(
        key: boundaryKey,
        child: ColoredBox(
          color: bg,
          child: Center(
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                fontFamily: 'MiSans',
                fontFamilyFallback: ['MiSansLatin'],
              ),
              child: card,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 100));

  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  final file = File('$previewDir/$name.png');
  await tester.runAsync(() async {
    await file.parent.create(recursive: true);
    await file.writeAsBytes(byteData!.buffer.asUint8List());
  });
  expect(file.existsSync(), isTrue);
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPreviewFonts();
  });

  testWidgets('render downloading dialog light (orange like FlClash)', (
    tester,
  ) async {
    await _renderCard(
      tester,
      name: 'update_downloading_light',
      brightness: Brightness.light,
      accentArgb: 0xFFFF5000,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.downloading,
        title: '正在下载更新',
        subtitle: '19.5MB / 36.5MB',
        progress: 0.53,
        targetVersion: 'v0.9.7',
        actionLabel: '取消',
        onAction: _noop,
      ),
    );
  });

  testWidgets('render ready app dialog light', (tester) async {
    await _renderCard(
      tester,
      name: 'update_ready_app_light',
      brightness: Brightness.light,
      accentArgb: 0xFFFF5000,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.ready,
        title: '发现新版本',
        subtitle: '下载完成后将开始安装',
        description: '安装时请按系统提示操作',
        currentVersion: '0.9.6',
        targetVersion: '0.9.7',
        actionLabel: '下载并安装',
        onClose: _noop,
        onAction: _noop,
      ),
    );
  });

  testWidgets('render ready runtime dialog light', (tester) async {
    await _renderCard(
      tester,
      name: 'update_ready_runtime_light',
      brightness: Brightness.light,
      accentArgb: 0xFF1B6EF3,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.ready,
        title: '发现新版本',
        subtitle: '下载完成后将开始安装',
        description: '运行环境将解压并自动重启服务',
        currentVersion: 'a1b2c3d',
        targetVersion: 'f9e8d7c',
        actionLabel: '下载并安装',
        onClose: _noop,
        onAction: _noop,
      ),
    );
  });

  testWidgets('render downloading dialog dark', (tester) async {
    await _renderCard(
      tester,
      name: 'update_downloading_dark',
      brightness: Brightness.dark,
      accentArgb: 0xFF7AAAFF,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.downloading,
        title: '正在下载更新',
        subtitle: '24.8MB / 36.5MB',
        progress: 0.68,
        targetVersion: 'v0.9.7',
        actionLabel: '取消',
        onAction: _noop,
      ),
    );
  });

  testWidgets('render ready dialog dark', (tester) async {
    await _renderCard(
      tester,
      name: 'update_ready_dark',
      brightness: Brightness.dark,
      accentArgb: 0xFF7AAAFF,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.ready,
        title: '发现新版本',
        subtitle: '下载完成后将开始安装',
        description: '安装时请按系统提示操作',
        currentVersion: '0.9.6',
        targetVersion: '0.9.7',
        actionLabel: '下载并安装',
        onClose: _noop,
        onAction: _noop,
      ),
    );
  });

  testWidgets('render error dialog light', (tester) async {
    await _renderCard(
      tester,
      name: 'update_error_light',
      brightness: Brightness.light,
      accentArgb: 0xFF1B6EF3,
      card: const UpdateDialogCard(
        stage: UpdateDialogStage.error,
        title: '更新失败',
        subtitle: '网络连接失败，请检查网络或切换下载源后重试',
        actionLabel: '关闭',
        onClose: _noop,
        onAction: _noop,
      ),
    );
  });
}

void _noop() {}
