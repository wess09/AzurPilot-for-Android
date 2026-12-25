import 'dart:io';
import 'dart:ui' as ui;

import 'package:azurpilot_ui/app.dart' show buildTheme;
import 'package:azurpilot_ui/host.dart';
import 'package:azurpilot_ui/l10n.dart';
import 'package:azurpilot_ui/management.dart' show Management;
import 'package:azurpilot_ui/runtime_install.dart' show RuntimeInstallPage;
import 'package:azurpilot_ui/safe_prism_app.dart';
import 'package:azurpilot_ui/update_dialog.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:prism_ui/prism_ui.dart' as p;

import 'preview_support.dart';

class _PreviewHost extends Host {
  _PreviewHost(Map<String, dynamic> initial) {
    state = initial;
  }

  @override
  Future<void> attach() async {}

  @override
  Future<dynamic> call(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async => null;

  @override
  Future<dynamic> callQuiet(
    String name, [
    Map<String, dynamic> args = const {},
  ]) async => null;
}

Future<void> _capturePhonePreview(
  WidgetTester tester, {
  required String filename,
  required Brightness brightness,
  required int accentArgb,
  required Widget page,
  required Widget dialog,
}) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  final boundaryKey = GlobalKey();
  final theme = buildTheme(brightness, accentArgb);
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: 'MiSans',
          fontFamilyFallback: ['MiSansLatin'],
        ),
        child: SafePrismApp(
          theme: theme,
          darkTheme: theme,
          themeMode: brightness == Brightness.dark
              ? p.ThemeMode.dark
              : p.ThemeMode.light,
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: p.ViewScope(
            size: const Size(390, 844),
            isMobile: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontFamily: 'MiSans',
                    fontFamilyFallback: ['MiSansLatin'],
                  ),
                  child: page,
                ),
                // Matches prism_ui's alertScrim barrier
                ColoredBox(color: theme.colorScheme.alertScrim),
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontFamily: 'MiSans',
                    fontFamilyFallback: ['MiSansLatin'],
                  ),
                  child: SafeArea(child: dialog),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 120));

  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  final file = File('$previewDir/$filename');
  await tester.runAsync(() async {
    await file.writeAsBytes(byteData!.buffer.asUint8List());
  });
  expect(file.existsSync(), isTrue);
}

Map<String, dynamic> _appState() => {
  'loaded': true,
  'oobeCompleted': true,
  'installed': true,
  'local': true,
  'runtime': 'running',
  'runtimeVersion': 'a1b2c3d4e5f6',
  'mirrorId': 'direct',
  'releaseSource': 'release',
  'autoUpdateEnabled': true,
  'updateNotifyEnabled': true,
  'autoHotUpdateEnabled': false,
  'updates': {
    'busy': true,
    'phase': 'downloading',
    'checked': true,
    'currentApp': '0.9.6',
    'latestApp': '0.9.7',
    'app': '0.9.7',
    'runtime': 'f9e8d7c6b5a4',
    'latestRuntime': 'f9e8d7c6b5a4',
    'installedRuntime': 'a1b2c3d4e5f6',
    'downloadedBytes': 19.5 * 1024 * 1024,
    'totalBytes': 36.5 * 1024 * 1024,
    'needsInstallPermission': false,
  },
  'hotUpdate': {
    'enabled': true,
    'available': false,
    'busy': false,
    'localHead': 'a1b2c3d4e5f6',
  },
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPreviewFonts();
  });

  testWidgets('app preview: downloading update over UpdatesMirrorsPage', (
    tester,
  ) async {
    final host = _PreviewHost(_appState());
    await _capturePhonePreview(
      tester,
      filename: 'preview_app_downloading_light.png',
      brightness: Brightness.light,
      accentArgb: 0xFFFF5000,
      page: Management(host: host),
      dialog: const UpdateDialogCard(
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

  testWidgets('app preview: ready update over UpdatesMirrorsPage', (
    tester,
  ) async {
    final host = _PreviewHost(_appState());
    await _capturePhonePreview(
      tester,
      filename: 'preview_app_ready_light.png',
      brightness: Brightness.light,
      accentArgb: 0xFFFF5000,
      page: Management(host: host),
      dialog: const UpdateDialogCard(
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

  testWidgets('runtime preview: downloading over RuntimeInstallPage', (
    tester,
  ) async {
    final host = _PreviewHost(_appState());
    await _capturePhonePreview(
      tester,
      filename: 'preview_runtime_downloading_light.png',
      brightness: Brightness.light,
      accentArgb: 0xFF1B6EF3,
      page: RuntimeInstallPage(host: host),
      dialog: const UpdateDialogCard(
        stage: UpdateDialogStage.downloading,
        title: '正在下载更新',
        subtitle: '42.1MB / 68.0MB',
        progress: 0.62,
        targetVersion: 'f9e8d7c',
        actionLabel: '取消',
        onAction: _noop,
      ),
    );
  });

  testWidgets('runtime preview: ready dark over RuntimeInstallPage', (
    tester,
  ) async {
    final host = _PreviewHost(_appState());
    await _capturePhonePreview(
      tester,
      filename: 'preview_runtime_ready_dark.png',
      brightness: Brightness.dark,
      accentArgb: 0xFF7AAAFF,
      page: RuntimeInstallPage(host: host),
      dialog: const UpdateDialogCard(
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
}

void _noop() {}
