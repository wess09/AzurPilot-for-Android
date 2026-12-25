import 'dart:async';
import 'dart:convert';

import 'package:azurpilot_ui/app.dart';
import 'package:azurpilot_ui/host.dart';
import 'package:azurpilot_ui/management.dart';
import 'package:azurpilot_ui/l10n.dart';
import 'package:azurpilot_ui/press_buttons.dart';
import 'package:azurpilot_ui/recovery.dart';
import 'package:azurpilot_ui/runtime_install.dart';
import 'package:azurpilot_ui/embedded_shizuku.dart';
import 'package:azurpilot_ui/update_dialog.dart';
import 'package:azurpilot_ui/words.dart';
import 'package:flutter/services.dart';
import 'package:azurpilot_ui/safe_prism_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

Map<String, dynamic> baseState() => {
  'loaded': true,
  'oobeCompleted': true,
  'local': true,
  'localeTag': 'zh-CN',
  'target': 'local',
  'connection': 'connected',
  'instance': 'Alas',
  'instances': ['Alas'],
};

class TestHost extends Host {
  TestHost() {
    state = baseState();
  }
  Future<dynamic> Function(String, Map<String, dynamic>)? respond;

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
  ]) async =>
      respond == null ? <String, dynamic>{} : await respond!(method, params);
}

class BuildFailure extends StatelessWidget {
  const BuildFailure({super.key, required this.shouldFail});
  final bool Function() shouldFail;

  @override
  Widget build(BuildContext context) {
    if (shouldFail()) throw StateError('test build failure');
    return const Text('recovered');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  testWidgets('embedded Shizuku pairs, connects, and clears pairing code', (tester) async {
    final host = TestHost();
    host.update({...baseState(), 'device': {'wirelessPairingSupported': true}});
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      calls.add(call);
      return call.method == 'system.notificationPermission' ? 'true' : 'null';
    });
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(SafePrismApp(
      theme: lightTheme,
      locale: const Locale('zh'),
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => p.ViewScope(
        size: MediaQuery.sizeOf(context), isMobile: true, child: child!,
      ),
      home: EmbeddedShizukuPage(host: host),
    ));
    await tester.pumpAndSettle();
    expect(find.text('打开开发者选项'), findsOneWidget);
    expect(
      find.text(
        'adb shell sh /storage/emulated/0/Android/data/com.azurpilot.ghio/files/start.sh',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('启动'));
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'activateAdb'), isTrue);
    await tester.tap(find.text('一键配对'));
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'startAdbPairingNotification'), isTrue);
    await tester.tap(find.text('特权后端').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Root').last);
    await tester.pumpAndSettle();
    expect(
      calls.any(
        (call) =>
            call.method == 'setBackend' &&
            jsonDecode(call.arguments as String)['backend'] == 'ROOT',
      ),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('runtime progress animates within each installation stage', (
    tester,
  ) async {
    final host = TestHost();
    double? progress() => tester
        .widget<p.LinearProgressIndicator>(
          find.byType(p.LinearProgressIndicator),
        )
        .value;
    Map<String, dynamic> download(int bytes) => {
      ...baseState(),
      'updates': {
        'phase': 'downloading',
        'downloadedBytes': bytes,
        'totalBytes': 1000,
      },
    };
    Map<String, dynamic> unpack(int bytes) => {
      ...baseState(),
      'updates': {'phase': 'unpacking'},
      'installation': 'Extracting',
      'extractionBytes': bytes,
      'extractionTotal': 500,
    };

    host.update(download(200));
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: RuntimeInstallPage(host: host),
      ),
    );
    await tester.pump();
    expect(progress(), 0.2);

    host.update(download(800));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(progress(), allOf(greaterThan(0.2), lessThan(0.8)));
    await tester.pump(const Duration(milliseconds: 220));
    expect(progress(), 0.8);

    host.update(unpack(25));
    await tester.pump();
    expect(progress(), 0.05);

    host.update(unpack(100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(progress(), allOf(greaterThan(0.05), lessThan(0.2)));
    await tester.pump(const Duration(milliseconds: 220));
    expect(progress(), 0.2);

    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('runtime page keeps an indeterminate bar while total is unknown', (
    tester,
  ) async {
    final host = TestHost();
    double? progress() => tester
        .widget<p.LinearProgressIndicator>(
          find.byType(p.LinearProgressIndicator),
        )
        .value;
    // 总字节数未知时进度为 null；旧代码据此构造 end 为 null 的 Tween，
    // release 包会在该帧抛 "Null check operator used on a null value"。
    // An unknown total leaves the progress null; the old code built a tween with
    // a null end and release builds threw a null-check error on that frame.
    host.update({
      ...baseState(),
      'updates': {'phase': 'downloading', 'downloadedBytes': 120},
    });
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: RuntimeInstallPage(host: host),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(progress(), isNull);

    // 总量到达后应切回可确定进度的进度条。
    // Once the total arrives the bar becomes determinate again.
    host.update({
      ...baseState(),
      'updates': {
        'phase': 'downloading',
        'downloadedBytes': 500,
        'totalBytes': 1000,
      },
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(progress(), 0.5);

    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('runtime page keeps the start failure reason visible', (
    tester,
  ) async {
    final host = TestHost();
    // 启动失败（如架构不匹配）只发一次性通知时，界面会退回「未运行」而看不到原因。
    // A start failure shown only as a one-shot notice leaves the page on "not
    // running" with no reason, so the card must keep the message.
    host.update({
      ...baseState(),
      'installed': true,
      'runtime': 'stopped',
      'runtimeError': '当前为 x86_64 设备，但安装的是 ARM 版应用；请安装 x86_64 安装包',
    });
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: RuntimeInstallPage(host: host),
      ),
    );
    await tester.pump();
    expect(find.textContaining('请安装 x86_64 安装包'), findsOneWidget);

    // 启动成功后不应再显示旧原因。
    // A successful start drops the stale reason.
    host.update({...baseState(), 'installed': true, 'runtime': 'running'});
    await tester.pump();
    expect(find.textContaining('请安装 x86_64 安装包'), findsNothing);

    // 页面装好后会延时 900ms 自动返回，先走完这段时间避免遗留定时器。
    // The page pops itself after 900ms once installed; drain that timer first.
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('settings row mirrors the live runtime state', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final host = TestHost();
    // 装好但没起来时必须说未运行：只看 installed 会把停止状态写成已就绪。
    // Installed but not running must read as not running; keying off `installed`
    // alone reported a stopped runtime as ready.
    host.update({...baseState(), 'installed': true, 'runtime': 'stopped'});
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: Management(host: host),
      ),
    );
    await tester.pump();
    expect(find.text('未运行'), findsOneWidget);

    host.update({...baseState(), 'installed': true, 'runtime': 'running'});
    await tester.pump();
    expect(find.text('运行中'), findsOneWidget);

    // 下载/解包阶段只显示「更新中」，不下沉具体原因。
    // Download and unpack phases read as updating; reasons never leak into the row.
    host.update({
      ...baseState(),
      'installed': true,
      'runtime': 'stopped',
      'updates': {'phase': 'downloading', 'downloadedBytes': 10},
    });
    await tester.pump();
    expect(find.text('更新中'), findsOneWidget);

    // 失败原因写在页面里，设置项不展示长文案。
    // Failure reasons belong to the page, not to the settings row.
    host.update({
      ...baseState(),
      'installed': true,
      'runtime': 'stopped',
      'runtimeError': '当前为 x86_64 设备，但安装的是 ARM 版应用；请安装 x86_64 安装包',
    });
    await tester.pump();
    expect(find.text('未运行'), findsOneWidget);
    expect(find.textContaining('请安装 x86_64 安装包'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('mirror source hides the CDK row outside MirrorChyan', (
    tester,
  ) async {
    final host = TestHost();
    // 下载渠道选 GitHub / CNB 时，Mirror酱 CDK 与本行无关，不该出现。
    // The CDK row belongs to MirrorChyan only; GitHub/CNB must not list it.
    host.update({
      ...baseState(),
      'mirrorId': 'direct',
      'mirrorChyanEnabled': false,
      'hasMirrorChyanCdk': true,
    });
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: MirrorSourceSection(host: host),
      ),
    );
    await tester.pump();
    expect(find.text('下载渠道'), findsOneWidget);
    expect(find.textContaining('Mirror酱 CDK'), findsNothing);

    host.update({
      ...baseState(),
      'mirrorId': 'direct',
      'mirrorChyanEnabled': true,
      'hasMirrorChyanCdk': true,
    });
    await tester.pump();
    expect(find.textContaining('Mirror酱 CDK'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('runtime page states up to date instead of a hash', (tester) async {
    final host = TestHost();
    // 版本号是 commit hash，截断后毫无信息量；这里只应出现结论文案。
    // The runtime version is a commit hash whose truncation means nothing, so the
    // page must show the conclusion instead.
    host.update({
      ...baseState(),
      'installed': true,
      'runtime': 'running',
      'checked': true,
      'updates': {
        'checked': true,
        'installedRuntime': '48070e0ad7d5-84d3a3b523-2b398e5a974be696',
      },
    });
    await tester.pumpWidget(
      p.PrismApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const WordsDelegate(),
      ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => p.ViewScope(
          size: MediaQuery.sizeOf(context),
          isMobile: true,
          child: child!,
        ),
        home: RuntimeInstallPage(host: host),
      ),
    );
    await tester.pump();
    expect(find.text('已是最新'), findsWidgets);
    expect(find.textContaining('48070e0a'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
  });

  testWidgets('runtime check asks before updating', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final host = TestHost();
    final commands = <String>[];
    Map<String, dynamic> state([Map<String, dynamic> updates = const {}]) => {
      ...baseState(),
      'installed': true,
      'runtime': 'running',
      'hotUpdate': const <String, dynamic>{},
      'updates': updates,
    };
    host.update(state({'checked': true}));
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call.method);
      if (call.method == 'checkUpdates') {
        // 检查完成后才出现新版本，模拟真实先后顺序。
        // The new version only shows up after the check, as in the real flow.
        host.update(
          state({'checked': true, 'runtime': 'next', 'latestRuntime': 'abc'}),
        );
      }
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行环境').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(commands, contains('checkUpdates'));
    final dialog = find.byType(UpdateDialogCard);
    final card = tester.widget<UpdateDialogCard>(dialog);
    expect(card.stage, UpdateDialogStage.ready);
    expect(card.targetVersion, 'next');
    final l10n = AppLocalizations.of(tester.element(dialog));
    expect(find.text(l10n.updateRuntimeReadyHint), findsOneWidget);
    expect(commands, isNot(contains('updateRuntime')));

    // 关闭弹窗不应触发更新。
    // Closing the dialog must not start the update.
    await tester.tap(
      find.descendant(of: dialog, matching: find.byIcon(Icons.close_rounded)),
    );
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(commands, isNot(contains('updateRuntime')));

    // Cached updates must also wait for explicit consent.
    await tester.tap(find.text('更新运行环境'));
    await tester.pumpAndSettle();
    expect(commands, isNot(contains('updateRuntime')));
    await tester.tap(find.text('下载并安装'));
    await tester.pumpAndSettle();
    expect(commands.where((c) => c == 'updateRuntime'), hasLength(1));
  });

  testWidgets('cached app download is gated by confirmation', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = TestHost()..update({...baseState(), 'updates': {
      'checked': true, 'app': '2.1.3', 'currentApp': '2.1.2',
    }});
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var starts = 0;
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'updateApp') starts++;
      return 'null';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(Host.channel, null));
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    for (final label in ['管理', '软件更新', '安装应用更新 (2.1.3)']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    expect(starts, 0);
    await tester.tap(find.descendant(of: find.byType(UpdateDialogCard), matching: find.byIcon(Icons.close_rounded)));
    await tester.pumpAndSettle();
    expect(starts, 0);
    await tester.tap(find.text('安装应用更新 (2.1.3)'));
    await tester.pumpAndSettle();
    expect(starts, 0);
    await tester.tap(find.text('下载并安装'));
    await tester.pumpAndSettle();
    expect(starts, 1);
  });

  testWidgets('stopping an update requires confirmation and waits for the host', (tester) async {
    final host = TestHost();
    final transfer = Completer<String>();
    final calls = <String>[];
    host.update({...baseState(), 'updates': {'busy': true, 'phase': 'downloading'}});
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      calls.add(call.method);
      return call.method == 'updateApp' ? transfer.future : 'true';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(Host.channel, null));
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    unawaited(startUpdateWithDialog(
      tester.element(find.text('管理').last),
      host: host,
      command: 'updateApp',
      formatError: (_, error) => error,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tap('取消');
    await tap('继续下载');
    expect(calls, isNot(contains('cancelUpdateDownload')));
    await tap('取消');
    await tap('停止下载');
    expect(calls.where((name) => name == 'cancelUpdateDownload'), hasLength(1));
    expect(find.byType(UpdateDialogCard), findsOneWidget);
    transfer.complete('null');
    await tester.pumpAndSettle();
    expect(find.byType(UpdateDialogCard), findsNothing);
  });

  testWidgets('runtime page checks and applies source hot updates', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final host = TestHost();
    final commands = <String>[];
    const available = {
      'enabled': true,
      'available': true,
      'localHead': 'old',
      'upstreamHead': 'new',
    };
    Map<String, dynamic> state([Map<String, dynamic> hotUpdate = const {}]) => {
      ...baseState(),
      'installed': true,
      'runtime': 'running',
      'hotUpdate': hotUpdate,
    };
    host.update(state());
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call.method);
      if (call.method == 'hotUpdateStatus') host.update(state(available));
      if (call.method == 'hotUpdateApply') {
        host.update(state({...available, 'busy': true, 'phase': 'git'}));
      }
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行环境').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查增量更新'));
    await tester.pumpAndSettle();
    expect(commands, contains('hotUpdateStatus'));
    // 检查发现新版本会直接弹窗询问，确认后才应用。
    // A check that finds an update asks first; applying only happens on confirm.
    expect(find.text('发现新的增量更新，是否立即应用？'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(p.AlertDialog), matching: find.text('取消')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用增量更新'));
    await tester.pumpAndSettle();
    expect(commands, isNot(contains('hotUpdateApply')));
    await tester.tap(
      find.descendant(
        of: find.byType(p.AlertDialog),
        matching: find.text('应用增量更新'),
      ),
    );
    // 忙碌时操作行有常驻转圈动画，pumpAndSettle 永远不会收敛。
    // Busy spinners never settle, so pump a fixed duration instead.
    await tester.pump(const Duration(milliseconds: 300));
    expect(commands, contains('hotUpdateApply'));
    // 摘要行已删除，忙碌状态只体现在操作行。
    // The summary row is gone; the action row alone carries the busy state.
    host.update(state({...available, 'busy': true, 'phase': 'dist'}));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('正在处理增量更新'), findsOneWidget);
    host.update(state({...available, 'requiresRuntimeUpdate': true}));
    await tester.pumpAndSettle();
    expect(find.text('依赖有变更，请更新完整运行环境'), findsOneWidget);
    // 依赖变更时明确提示完整更新并禁用操作，重复点击不应再次应用。
    await tester.tap(find.text('依赖有变更，请更新完整运行环境'));
    await tester.pumpAndSettle();
    expect(commands.where((command) => command == 'hotUpdateApply'), hasLength(1));
  });

  testWidgets('runtime check waits for the asynchronously pushed verdict', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final host = TestHost();
    const available = {
      'enabled': true,
      'available': true,
      'localHead': 'old',
      'upstreamHead': 'new',
    };
    Map<String, dynamic> state([Map<String, dynamic> hotUpdate = const {}]) => {
      ...baseState(),
      'installed': true,
      'runtime': 'running',
      'hotUpdate': hotUpdate,
    };
    host.update(state());
    // 真实链路里检查命令先返回，宿主随后才异步回推状态；弹窗必须等到那一步。
    // In the real flow the command returns first and the state is pushed later,
    // so the prompt has to wait for that push.
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'hotUpdateStatus') {
        Future<void>.delayed(
          const Duration(milliseconds: 200),
          () => host.update(state(available)),
        );
      }
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行环境').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查增量更新'));
    await tester.pump();
    expect(find.text('发现新的增量更新，是否立即应用？'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('发现新的增量更新，是否立即应用？'), findsOneWidget);
  });

  testWidgets('runtime page one-tap reinstalls the latest runtime', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final host = TestHost();
    final commands = <String>[];
    host.update({
      ...baseState(),
      'installed': true,
      // 卡在启动中时也应能一键重装。
      'runtime': 'starting',
      'hotUpdate': const <String, dynamic>{},
    });
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      commands.add(call.method);
      return 'null';
    });
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行环境').last);
    // 启动中状态带常驻转圈，pumpAndSettle 无法收敛；逐帧推进入场动画。
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('下载最新版重装'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('下载最新版重装'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(commands, isNot(contains('checkUpdates')));
    expect(commands, containsAllInOrder(['stopRuntime', 'installRuntime', 'startRuntime']));
  });

  testWidgets('a pressed button can go busy without corrupting the widget tree', (
    tester,
  ) async {
    var enabled = true;
    await tester.pumpWidget(p.PrismApp(
      theme: lightTheme,
      home: Center(child: StatefulBuilder(builder: (_, update) {
        return AppIconButton(
          icon: const Text('press'),
          onPressed: enabled ? () => update(() => enabled = false) : null,
        );
      })),
    ));
    await tester.pumpAndSettle();
    final press = await tester.startGesture(tester.getCenter(find.text('press')));
    await tester.pump(const Duration(milliseconds: 180));
    await press.up();
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    expect(tester.takeException(), isNull);
  });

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

  void emit(dynamic payload) {
    ServicesBinding.instance.channelBuffers.push(
      'azurpilot/state',
      const StandardMethodCodec().encodeSuccessEnvelope(payload),
      (_) {},
    );
  }

  testWidgets('bad snapshots keep the last state and later events still work', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(
      Host.channel,
      (call) async =>
          call.method == 'snapshot' ? jsonEncode(baseState()) : 'null',
    );
    final host = Host();
    await host.attach();
    final initial = host.state;
    for (final invalid in [
      'null',
      '[]',
      '{',
      '{"topics":42}',
      '{"localeTag":false}',
    ]) {
      emit(invalid);
      await tester.pump();
      expect(host.state, same(initial));
      expect(host.failure, isNotNull);
      expect(tester.takeException(), isNull);
    }
    emit(jsonEncode({...baseState(), 'name': 'recovered'}));
    await tester.pump();
    expect(host.state['name'], 'recovered');
    host.dispose();
  });

  testWidgets('new events win over delayed snapshot and attach is idempotent', (
    tester,
  ) async {
    final snapshot = Completer<String>();
    int snapshots = 0;
    messenger.setMockMethodCallHandler(Host.channel, (call) async {
      if (call.method == 'snapshot') {
        snapshots++;
        return snapshot.future;
      }
      return 'null';
    });
    final host = Host();
    final pending = host.attach();
    await host.attach();
    await tester.pump();
    emit(jsonEncode({...baseState(), 'name': 'new'}));
    await tester.pump();
    snapshot.complete(jsonEncode({...baseState(), 'name': 'old'}));
    await pending;
    expect(snapshots, 1);
    expect(host.state['name'], 'new');
    host.dispose();
  });

  testWidgets(
    'dispose during attach and malformed command responses are contained',
    (tester) async {
      final snapshot = Completer<String>();
      messenger.setMockMethodCallHandler(
        Host.channel,
        (call) async => call.method == 'snapshot' ? snapshot.future : '{',
      );
      final host = Host();
      final pending = host.attach();
      await tester.pump();
      host.dispose();
      snapshot.completeError(PlatformException(code: 'closed'));
      await pending;
      final active = Host();
      await active.command('refresh');
      expect(active.failure, contains('FormatException'));
      active.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed build shows retry and remounts only its region', (
    tester,
  ) async {
    final previous = ErrorWidget.builder;
    addTearDown(() => ErrorWidget.builder = previous);
    installRecoveryUi();
    bool fail = true;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            const Text('navigation'),
            Expanded(
              child: RecoveryBoundary(
                child: BuildFailure(shouldFail: () => fail),
              ),
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isStateError);
    expect(find.text('此处暂时无法显示，请重试。'), findsOneWidget);
    expect(find.text('navigation'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('重新加载'));
    await tester.pump();
    expect(find.text('recovered'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('root failure can show and copy diagnostics, then reload', (
    tester,
  ) async {
    final previous = ErrorWidget.builder;
    final diagnostics = UiDiagnostics();
    addTearDown(diagnostics.dispose);
    addTearDown(() {
      ErrorWidget.builder = previous;
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    installRecoveryUi(diagnostics);
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    bool fail = true;
    await tester.pumpWidget(UiRecoveryHost(
      diagnostics: diagnostics,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BuildFailure(shouldFail: () => fail),
      ),
    ));
    final error = tester.takeException();
    expect(error, isStateError);
    diagnostics.report('$error', StackTrace.fromString('fixture.dart:31'));
    diagnostics.report('secondary layout failure', StackTrace.empty);
    await tester.pumpAndSettle();
    expect(find.text('界面发生错误'), findsOneWidget);
    expect(find.textContaining('test build failure'), findsOneWidget);
    expect(find.text('fixture.dart:31'), findsNothing);
    expect(find.text('secondary layout failure'), findsNothing);

    await tester.tap(find.text('复制堆栈'));
    await tester.pumpAndSettle();
    expect(copied, contains('fixture.dart:31'));
    expect(find.text('已复制错误详情'), findsOneWidget);
    await tester.tap(find.text('查看堆栈'));
    await tester.pumpAndSettle();
    expect(find.text('fixture.dart:31'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('重新加载界面'));
    await tester.pumpAndSettle();
    expect(find.text('界面发生错误'), findsNothing);
    expect(find.text('recovered'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rendering failures replace the app until it is reloaded', (
    tester,
  ) async {
    var nativeCalls = 0;
    final diagnostics = UiDiagnostics(presentFatal: (_, _) async {
      nativeCalls++;
      return true;
    });
    addTearDown(diagnostics.dispose);
    await tester.pumpWidget(UiRecoveryHost(
      diagnostics: diagnostics,
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('application'),
      ),
    ));
    diagnostics.report('bad layout', StackTrace.current, needsReload: true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(nativeCalls, 0);
    expect(find.text('application'), findsNothing);
    expect(find.text('界面发生错误'), findsOneWidget);
    expect(find.text('关闭'), findsNothing);
    await tester.tap(find.text('重新加载界面'));
    await tester.pumpAndSettle();
    expect(find.text('application'), findsOneWidget);
  });

  testWidgets('native recovery waits for a Flutter frame before taking over', (
    tester,
  ) async {
    final calls = <(String, String)>[];
    final diagnostics = UiDiagnostics(presentFatal: (message, stack) async {
      calls.add((message, stack));
      return true;
    });
    addTearDown(diagnostics.dispose);
    await tester.pumpWidget(const SizedBox.shrink());
    diagnostics.report('modal could not paint', StackTrace.fromString('root.dart:12'));
    await tester.pump(const Duration(seconds: 1));
    expect(calls, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, [('modal could not paint', 'root.dart:12')]);
  });

  testWidgets('recovery uses the active dark theme in a short viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final diagnostics = UiDiagnostics()..rememberTheme(darkTheme);
    addTearDown(diagnostics.dispose);
    await tester.pumpWidget(UiRecoveryHost(
      diagnostics: diagnostics,
      child: const SizedBox.shrink(),
    ));
    diagnostics.report('failed', StackTrace.fromString('short_view.dart:20'));
    await tester.pumpAndSettle();
    final title = tester.element(find.text('界面发生错误'));
    expect(p.Theme.of(title), same(darkTheme));
    expect(find.byType(p.AlertDialog), findsOneWidget);
    await tester.ensureVisible(find.text('查看堆栈'));
    await tester.tap(find.text('查看堆栈'));
    await tester.pumpAndSettle();
    expect(find.text('short_view.dart:20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'partial overview, invalid dimensions and mixed records do not break pages',
    (tester) async {
      final host = TestHost();
      host.state.addAll({
        'topics': {
          'overview': {
            'resources': [
              null,
              1,
              {'name': 'Oil'},
            ],
            'tasks': 'bad',
          },
          'logs': {'entries': false},
        },
        'device': {
          'ready': true,
          'mode': 'VIRTUAL_DISPLAY',
          'width': 0,
          'height': -1,
        },
        'targets': [
          null,
          1,
          {'name': 'missing id'},
        ],
        'screenSaverBrightness': 20,
        'autoUpdateHour': 'bad',
      });
      messenger.setMockMethodCallHandler(
        Host.channel,
        (call) async => call.method == 'device.preview.attach' ? 12 : 'null',
      );
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final page in ['设备', '管理', '概览']) {
        await tester.tap(find.bySemanticsLabel(page).hitTestable().last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('statistics ignores stale replies after rapid filter changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = TestHost();
    final first = Completer<dynamic>();
    final second = Completer<dynamic>();
    host.respond = (method, params) async {
      if (method != 'statistics.resources') return {};
      return params['resource'] == 'Oil' ? first.future : second.future;
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('统计').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('资源类型'));
    await tester.tap(find.text('资源类型'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('物资').last);
    await tester.pump();
    second.complete({
      'series': [10, 20],
    });
    await tester.pumpAndSettle();
    first.complete({
      'series': [999, 999],
    });
    await tester.pumpAndSettle();
    expect(tester.widget<p.LineChart>(find.byType(p.LineChart)).values, [
      10.0,
      20.0,
    ]);
    host.update({...baseState(), 'connection': 'disconnected'});
    await tester.pumpAndSettle();
    expect(find.byType(p.LineChart), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'statistics tolerates missing rows, mixed records and non-finite samples',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final host = TestHost();
      host.respond = (method, params) async => switch (method) {
        'statistics.resources' => {
          'series': [
            double.nan,
            double.infinity,
            null,
            'bad',
            {'value': 5},
          ],
        },
        'statistics.report' => {
          'metrics': [
            null,
            false,
            {'label': 'valid'},
          ],
          'tables': [
            null,
            {
              'rows': [
                null,
                'bad',
                [1, 2],
              ],
            },
          ],
        },
        'statistics.resourceFlows' => {
          'resources': false,
          'flows': [
            null,
            {'resource': 'Oil', 'delta': 'bad'},
          ],
        },
        'meowfficer.scoreReport' => {
          'cats': [
            null,
            false,
            {'name': 'valid cat'},
          ],
        },
        _ => <String, dynamic>{},
      };
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await tester.tap(find.text('统计').last);
      await tester.pumpAndSettle();
      expect(tester.widget<p.LineChart>(find.byType(p.LineChart)).values, [
        5.0,
        5.0,
      ]);
      for (final section in ['报表', '流水', '指挥喵']) {
        await tester.tap(find.text(section));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('target switch safely closes an open task page', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = TestHost();
    host.respond = (method, params) async => switch (method) {
      'config.get' => {
        'instance': 'Alas',
        'revision': 'r1',
        'values': {
          'Alas': {
            'Scheduler': {'Enable': true},
          },
        },
      },
      _ => <String, dynamic>{},
    };
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('field_Enable')), findsOneWidget);
    host.update({
      ...baseState(),
      'target': 'remote',
      'connection': 'disconnected',
      'instance': null,
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('field_Enable')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'invalid save response rolls back the field and keeps the page usable',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final host = TestHost();
      host.respond = (method, params) async => switch (method) {
        'config.get' => {
          'instance': 'Alas',
          'revision': 'r1',
          'values': {
            'Alas': {
              'Scheduler': {'Enable': true},
            },
          },
        },
        _ => <String, dynamic>{},
      };
      Map? sent;
      messenger.setMockMethodCallHandler(Host.channel, (call) async {
        if (call.method == 'api')
          sent = jsonDecode(call.arguments as String) as Map;
        return 'null';
      });
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      await tester.tap(find.text('配置').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('task_open_Alas')));
      await tester.pumpAndSettle();
      final toggle = find.descendant(
        of: find.byKey(const ValueKey('field_Enable')),
        matching: find.byType(p.Switch),
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sent?['target'], 'local');
      expect(sent?['method'], 'config.patch');
      expect(tester.widget<p.Switch>(toggle).value, isTrue);
      expect(find.textContaining('返回数据格式异常'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('settings without an instance also close when target changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = TestHost();
    host.state['instance'] = null;
    await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
    await tester.pumpAndSettle();
    await tester.tap(find.text('配置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AzurPilot 设置'));
    await tester.pumpAndSettle();
    expect(find.text('Cloudflare 远程访问'), findsOneWidget);
    host.update({
      ...baseState(),
      'target': 'remote',
      'connection': 'disconnected',
      'instance': null,
    });
    await tester.pumpAndSettle();
    expect(find.text('Cloudflare 远程访问'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'closing log dialog while a read is pending does not update disposed state',
    (tester) async {
      final tail = Completer<String>();
      messenger.setMockMethodCallHandler(
        Host.channel,
        (call) async => switch (call.method) {
          'listLogs' => jsonEncode([
            {'name': 'app.log', 'path': '/app.log', 'sizeBytes': 1},
          ]),
          'readLogTail' => tail.future,
          _ => 'null',
        },
      );
      final host = TestHost();
      await tester.pumpWidget(AzurPilot(showStartupNotice: false, host: host));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Workspace));
      final l10n = AppLocalizations.of(context);
      final dialog = openHostLogViewer(context, host, l10n);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text(l10n.localCrashLogs))).pop();
      await tester.pumpAndSettle();
      await dialog;
      tail.complete(jsonEncode({'text': 'late log', 'fromOffset': 0}));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
