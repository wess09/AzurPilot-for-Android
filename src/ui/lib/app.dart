import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, Icons;
import 'package:prism_ui/icons/icons.dart'
    show
        Glyph,
        GlyphBox,
        GlyphCircle,
        GlyphPath,
        GlyphPolyline,
        GlyphRole,
        GlyphVertex;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:prism_ui/shapes/shapes.dart' show MaterialShapes;

import 'app_font.dart';
import 'configuration.dart';
import 'dashboard_kit.dart' show ShapeBadge;
import 'data.dart';
import 'device.dart';
import 'host.dart';
import 'safe_prism_app.dart';
import 'l10n.dart';
import 'management.dart';
import 'oobe.dart';
import 'overview.dart';
import 'recovery.dart';
import 'runtime_install.dart' show localizeUpdateError;
import 'stats.dart';
import 'words.dart';
import 'press_buttons.dart';

final Map<(Brightness, int, bool), p.ThemeData> _themeCache = {};

p.ThemeData buildTheme(
  Brightness brightness,
  int customAccentArgb, {
  bool pureBlack = false,
}) {
  return _themeCache.putIfAbsent((brightness, customAccentArgb, pureBlack), () {
    final defaultSeed = brightness == Brightness.dark
        ? const Color(0xff7aaaff)
        : const Color(0xff1b6ef3);
    final seed = customAccentArgb != 0 ? Color(customAccentArgb) : defaultSeed;
    var scheme = p.seededColorScheme(seedColor: seed, brightness: brightness);
    if (brightness == Brightness.dark && pureBlack) {
      scheme = scheme.copyWith(
        surface: const Color(0xFF000000),
        surfaceContainerLowest: const Color(0xFF000000),
        surfaceContainerLow: const Color(0xFF0A0A0A),
      );
    }
    return p.ThemeData(
      colorScheme: scheme,
      fontFamily: appFont.fontFamily,
      fontFamilyFallback: appFont.fontFamilyFallback,
    );
  });
}

final lightTheme = buildTheme(Brightness.light, 0);
final darkTheme = buildTheme(Brightness.dark, 0);

const _glyphOverview = Glyph([
  GlyphBox(3.5, 3.5, 10.5, 10.5, 2.2),
  GlyphBox(13.5, 3.5, 20.5, 10.5, 2.2),
  GlyphBox(3.5, 13.5, 10.5, 20.5, 2.2),
  GlyphBox(13.5, 13.5, 20.5, 20.5, 2.2),
]);

const _glyphConfig = Glyph([
  GlyphPath('M 4 7 H 20 M 4 12 H 20 M 4 17 H 20', role: GlyphRole.line),
  GlyphCircle(9, 7, 1.9, solid: true),
  GlyphCircle(15, 12, 1.9, solid: true),
  GlyphCircle(10, 17, 1.9, solid: true),
]);

const _glyphStats = Glyph([
  GlyphBox(3.5, 4.5, 20.5, 19.5, 3.2),
  GlyphPolyline([
    GlyphVertex(7, 15),
    GlyphVertex(10.5, 11.5),
    GlyphVertex(13.5, 13.5),
    GlyphVertex(17.5, 9),
  ], role: GlyphRole.detail),
]);

const _glyphDevice = Glyph([
  GlyphBox(6, 2.5, 18, 21.5, 3),
  GlyphPath('M 10 18.5 H 14', role: GlyphRole.detail),
]);

const _glyphManage = Glyph([
  GlyphCircle(12, 12, 6.8),
  GlyphCircle(12, 12, 2.5, role: GlyphRole.detail),
  GlyphPath(
    'M 12 2.5 V 5.2 M 12 18.8 V 21.5 M 2.5 12 H 5.2 M 18.8 12 H 21.5',
    role: GlyphRole.detail,
  ),
]);

/// 唯一 GUI 壳：启用 `prism_ui` LiquidGlass 与 `NavigationDock` / `NavigationSidebar`。
class AzurPilot extends StatefulWidget {
  const AzurPilot({
    super.key,
    this.host,
    this.diagnostics,
    this.showStartupNotice = kDebugMode,
  });
  final Host? host;
  final UiDiagnostics? diagnostics;
  final bool showStartupNotice;

  @override
  State<AzurPilot> createState() => _AzurPilotState();
}

class _AzurPilotState extends State<AzurPilot> {
  late final host = widget.host ?? Host();
  late final _workspace = Workspace(
    host: host,
    showStartupNotice: widget.showStartupNotice,
  );
  String _themeSignature = '';

  String _computeThemeSignature() =>
      '${(host.state['customAccentArgb'] as num?)?.toInt() ?? 0}|'
      '${host.state['theme']}|'
      '${host.state['pureBlack'] == true}|'
      '${host.state['liquidGlass']}|'
      '${host.state['floatingBar'] != false}|'
      '${host.state['textScale']}|'
      '${host.state['localeTag']}';

  void _onHostChanged() {
    final next = _computeThemeSignature();
    if (next != _themeSignature && mounted) {
      setState(() => _themeSignature = next);
    }
  }

  @override
  void initState() {
    super.initState();
    _themeSignature = _computeThemeSignature();
    host.addListener(_onHostChanged);
    unawaited(host.attach());
  }

  @override
  void dispose() {
    host.removeListener(_onHostChanged);
    host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = (host.state['customAccentArgb'] as num?)?.toInt() ?? 0;
    final pureBlack = host.state['pureBlack'] == true;
    final liquidGlassQuality = switch (host.state['liquidGlass']) {
      'none' => null,
      'standard' => p.LiquidGlassQuality.standard,
      _ => p.LiquidGlassQuality.ultra,
    };
    final textScale = (host.state['textScale'] as num?)?.toDouble() ?? 0.0;
    final localeTag = host.state['localeTag'] as String?;
    // null（未设置/宿主未下发，如测试环境）兜底中文；显式 'system' 才真正跟随系统。
    final resolvedLocale = (localeTag == null || localeTag.isEmpty)
        ? const Locale('zh', 'CN')
        : L10n.resolveLocale(localeTag);

    return SafePrismApp(
      title: 'AzurPilot',
      debugShowCheckedModeBanner: false,
      liquidGlass: liquidGlassQuality,
      theme: accent == 0 ? lightTheme : buildTheme(Brightness.light, accent),
      darkTheme: (accent == 0 && !pureBlack)
          ? darkTheme
          : buildTheme(Brightness.dark, accent, pureBlack: pureBlack),
      themeMode: switch (host.state['theme']) {
        'light' => p.ThemeMode.light,
        'dark' => p.ThemeMode.dark,
        _ => p.ThemeMode.system,
      },
      supportedLocales: AppLocalizations.supportedLocales,
      // 语言偏好为"跟随系统"时 resolvedLocale 为 null,交给系统 locale 解析。
      locale: resolvedLocale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        WordsDelegate(),
        GlobalWidgetsLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        widget.diagnostics?.rememberTheme(p.Theme.of(context));
        return _AppViewScope(
          textScale: textScale,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: _workspace,
    );
  }
}

class _AppViewScope extends StatelessWidget {
  const _AppViewScope({
    required this.child,
    this.textScale = 0.0,
  });
  final Widget child;
  final double textScale;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    Widget content = DefaultTextStyle.merge(
      style: appFont,
      child: RepaintBoundary(child: child),
    );
    if (textScale > 0) {
      content = MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(textScale)),
        child: content,
      );
    }
    return p.ViewScope(
      size: size,
      isMobile: size.width < 840,
      child: content,
    );
  }
}

class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.host,
    this.showStartupNotice = kDebugMode,
  });
  final Host host;
  final bool showStartupNotice;

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> with WidgetsBindingObserver {
  int selected = 0;
  bool sidebarExpanded = true;
  bool deviceSidebarExpanded = false;
  StreamSubscription<String>? shortcutSub;
  bool promptingLock = false;
  bool? _landscapeLocked;
  bool _startedLandscape = false;
  bool _allowNativeLandscape = false;
  bool _orientationInitialized = false;
  String _shellSignature = '';

  Host get host => widget.host;

  String _computeShellSignature() =>
      '${host.state['loaded'] == true}|'
      '${host.local}|'
      '${host.state['oobeCompleted'] == false}|'
      '${host.state['appLockEnabled'] == true}|'
      '${host.state['appLockSupported'] == true}|'
      '${host.state['appLockUnlocked'] == true}|'
      '${host.state['localeTag']}';

  String? _lastNoticeShown;
  String? _lastFailureShown;
  bool _startupNoticeShown = false;
  bool _startupNoticeOpen = false;
  String? _updatePromptVersion;

  void _onHostChanged() {
    final failure = host.failure;
    if (failure != null && failure != _lastFailureShown && mounted) {
      _lastFailureShown = failure;
      p.BannerHost.maybeOf(context)?.show(
        localizeUpdateError(AppLocalizations.of(context), failure),
        level: p.BannerLevel.error,
      );
      host.dismissFailure();
    } else if (failure == null) {
      _lastFailureShown = null;
    }
    final notice = host.state['notice'] as String?;
    if (notice != null && notice != _lastNoticeShown && mounted) {
      _lastNoticeShown = notice;
      p.BannerHost.maybeOf(context)?.show(notice, level: p.BannerLevel.info);
    } else if (notice == null) {
      _lastNoticeShown = null;
    }
    final next = _computeShellSignature();
    if (next != _shellSignature && mounted) {
      setState(() => _shellSignature = next);
      _updateOrientation();
    }
    _showStartupNotice();
    _showUpdateAvailable();
  }

  void _showStartupNotice() {
    if (selected == 0 && host.overviewLoading) return;
    if (!widget.showStartupNotice || _startupNoticeShown || !mounted) return;
    // 引导与锁屏期间不弹窗，等状态就绪后再由 _onHostChanged 触发。
    // Keep OOBE and app lock unobstructed; retry once host state is ready.
    if (host.state['loaded'] != true || host.state['oobeCompleted'] != true) return;
    if (host.state['appLockEnabled'] == true &&
        host.state['appLockSupported'] == true &&
        host.state['appLockUnlocked'] != true) return;
    // 首帧后再弹窗，确保 PrismApp 的浮层导航已就绪。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.mounted) return;
      _startupNoticeShown = true;
      _startupNoticeOpen = true;
      final l10n = AppLocalizations.of(context);
      unawaited(p.showFloatingDialog<void>(
        context: Navigator.of(context, rootNavigator: true).context,
        dismissible: false,
        child: Builder(
          builder: (dialogContext) => p.AlertDialog(
            title: l10n.devBuildNoticeTitle,
            child: Text(l10n.devBuildNoticeBody),
            actions: [
              AppTextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.devBuildNoticeAck),
              ),
            ],
          ),
        ),
      ).whenComplete(() {
        // 关闭后才轮到版本提示，避免两个弹窗叠在一起。
        // The release prompt waits for this dialog so two sheets never stack.
        _startupNoticeOpen = false;
        _showUpdateAvailable();
      }));
    });
  }

  /// 新版本每次会话只提示一次，推荐项放在末尾由 AlertDialog 填成主按钮。
  /// The release prompt shows once per session; the recommended action sits last so
  /// AlertDialog renders it as the filled primary button.
  void _showUpdateAvailable() {
    if (selected == 0 && host.overviewLoading) return;
    if (!widget.showStartupNotice || !mounted || _startupNoticeOpen) return;
    // 引导、锁屏与安装过程中不打扰，状态就绪后由 _onHostChanged 再次触发。
    // Stay out of OOBE, the lock screen, and an update already in flight.
    if (host.state['loaded'] != true || host.state['oobeCompleted'] != true) return;
    if (host.state['appLockEnabled'] == true &&
        host.state['appLockSupported'] == true &&
        host.state['appLockUnlocked'] != true) return;
    final updates = dataMap(host.state['updates']);
    final version = updates['app'];
    if (version is! String || version.isEmpty) return;
    if (updates['busy'] == true) return;
    if (_updatePromptVersion == version) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.mounted) return;
      // 真正展示后才标记，回调被跳过时下一拍还能重试。
      // Mark only after the dialog is actually shown so a skipped frame can retry.
      _updatePromptVersion = version;
      final l10n = AppLocalizations.of(context);
      unawaited(p.showFloatingDialog<void>(
        context: Navigator.of(context, rootNavigator: true).context,
        child: Builder(
          builder: (dialogContext) => p.AlertDialog(
            title: l10n.updateDialogTitle,
            child: Text(l10n.updateDialogBody(version)),
            // 两个选项同款 TextButton：AlertDialog 自己负责宽度与主按钮填充，
            // 换成 FilledButton 会保留自身内边距，视觉上比同排按钮窄一截。
            // Two plain TextButtons: AlertDialog owns width and the filled primary.
            actions: [
              AppTextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.updateLater),
              ),
              AppTextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  unawaited(host.command('updateApp'));
                },
                child: Text(l10n.updateNow),
              ),
            ],
          ),
        ),
      ));
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shellSignature = _computeShellSignature();
    host.addListener(_onHostChanged);
    shortcutSub = host.shortcuts.listen(_handleShortcut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return;
    if (!_orientationInitialized) {
      _orientationInitialized = true;
      _startedLandscape = size.width > size.height;
    }
    _syncNativeLandscape(size);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted || !_orientationInitialized) return;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final view = views.first;
    final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
    final size = view.physicalSize / dpr;
    if (!size.isEmpty) {
      _syncNativeLandscape(size);
    }
  }

  void _syncNativeLandscape(Size size) {
    final allow = _startedLandscape || size.shortestSide >= 600;
    if (allow != _allowNativeLandscape) {
      _allowNativeLandscape = allow;
      if (_landscapeLocked == false) {
        _landscapeLocked = null;
      }
    }
    _updateOrientation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setLandscape(false);
    host.removeListener(_onHostChanged);
    unawaited(shortcutSub?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 渠道 SDK 可改变主屏方向，回到宿主时重新应用当前页面的方向。
      _landscapeLocked = null;
      _updateOrientation();
    }
  }

  void _handleShortcut(String id) {
    if (!mounted) return;
    // 未就绪或锁屏时丢弃快捷方式，避免新路由盖过锁屏层。
    // Drop shortcuts until ready and unlocked; a new route would bury the lock overlay.
    final ready = host.state['loaded'] == true &&
        host.state['oobeCompleted'] == true;
    final locked =
        host.state['appLockEnabled'] == true &&
        host.state['appLockSupported'] == true &&
        host.state['appLockUnlocked'] != true;
    if (!ready || locked) {
      unawaited(host.consumeShortcut());
      return;
    }
    if (id == 'open_screen') {
      _selectPage(3);
      unawaited(host.consumeShortcut());
    } else if (id == 'open_runner_log') {
      _selectPage(0);
      unawaited(host.consumeShortcut());
      final l10n = AppLocalizations.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(openHostLogViewer(context, host, l10n));
      });
    }
  }

  void _selectPage(int index) {
    setState(() {
      selected = index;
      if (index == 3) deviceSidebarExpanded = false;
    });
    _updateOrientation();
  }

  void _updateOrientation() => _setLandscape(
    selected == 3 && host.local && host.state['loaded'] == true,
  );

  void _setLandscape(bool locked) {
    if (_landscapeLocked == locked) return;
    _landscapeLocked = locked;
    unawaited(
      SystemChrome.setPreferredOrientations(
        locked
            ? const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : _allowNativeLandscape
            ? const []
            : const [DeviceOrientation.portraitUp],
      ),
    );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        locked ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  Future<void> _unlockApp(AppLocalizations l10n) async {
    if (promptingLock) return;
    promptingLock = true;
    try {
      await host.authenticateAppLock(
        title: l10n.lockedTitle,
        subtitle: l10n.lockedSubtitle,
      );
    } finally {
      promptingLock = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (host.state['loaded'] == true && host.state['oobeCompleted'] == false) {
      return OobeWizard(host: host);
    }

    final locked =
        host.state['appLockEnabled'] == true &&
        host.state['appLockSupported'] == true &&
        host.state['appLockUnlocked'] != true;

    final tabs = [
      (l10n.navOverview, _glyphOverview),
      (l10n.navConfig, _glyphConfig),
      (l10n.navStats, _glyphStats),
      (l10n.navDevice, _glyphDevice),
      (l10n.navManage, _glyphManage),
    ];

    final rawPage = selected != 0 && host.state['loaded'] != true
        ? Center(child: Text(l10n.initCore))
        : switch (selected) {
            0 => Overview(
              host: host,
              onOpenHostLogs: () => openHostLogViewer(context, host, l10n),
              onOpenConfig: () => _selectPage(1),
            ),
            1 => Configuration(host: host),
            2 => StatsPage(host: host),
            3 => DevicePage(host: host),
            _ => Management(host: host),
          };

    // 切页时让旧页面的搜索浮层先卸载，避免旋转和切换导航时重挂同一个浮层。
    final page = TweenAnimationBuilder<double>(
      key: ValueKey((selected == 0 || host.state['loaded'] == true, selected)),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      child: RecoveryBoundary(child: rawPage),
    );

    final width = MediaQuery.sizeOf(context).width;
    final size = MediaQuery.sizeOf(context);
    final sidebar = width >= 840 || (size.width > size.height && width >= 600);
    final showLeftRail = sidebar || (selected == 3 && width >= 420);
    final workspace = KeyedSubtree(key: const ValueKey('active-page'), child: page);
    final cs = p.Theme.of(context).colorScheme;
    return p.Surface(
      color: p.SurfaceLevel.page.colorOf(cs),
      child: Stack(
        children: [
          p.BottomInsetScope(
            inset: showLeftRail ? 0 : p.NavigationDock.insetOf(context),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Row(
                    children: [
                      if (showLeftRail)
                        p.NavigationSidebar(
                          destinations: [
                            for (final tab in tabs)
                              p.SidebarDestination(
                                glyph: tab.$2,
                                label: tab.$1,
                              ),
                          ],
                          selectedIndex: selected,
                          expanded: selected == 3
                              ? deviceSidebarExpanded
                              : sidebarExpanded,
                          onSelected: _selectPage,
                          onToggle: () => setState(() {
                            if (selected == 3) {
                              deviceSidebarExpanded = !deviceSidebarExpanded;
                            } else {
                              sidebarExpanded = !sidebarExpanded;
                            }
                          }),
                        ),
                      Expanded(
                        key: const ValueKey('workspace'),
                        child: workspace,
                      ),
                    ],
                  ),
                ),
                if (!showLeftRail)
                  PositionedDirectional(
                    start: 0,
                    end: 0,
                    bottom: 0,
                    child: p.BarItemPresence.held(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        removeBottom: false,
                        removeLeft: true,
                        removeRight: true,
                        child: p.NavigationDock(
                          destinations: [
                            for (final tab in tabs)
                              p.NavigationDockDestination(
                                glyph: tab.$2,
                                label: tab.$1,
                              ),
                          ],
                          selectedIndex: selected,
                          onSelected: _selectPage,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (locked)
            Positioned.fill(
              child: ColoredBox(
                color: p.Theme.of(context).scaffoldBackgroundColor,
                child: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 24,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ShapeBadge(
                              shape: MaterialShapes.clover4Leaf,
                              color: cs.primaryContainer,
                              size: 80,
                              child: Icon(
                                Icons.lock_outline_rounded,
                                size: 34,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              l10n.lockedTitle,
                              textAlign: TextAlign.center,
                              style: p.AppTextStyle.title1.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              l10n.lockedSubtitle,
                              textAlign: TextAlign.center,
                              style: p.AppTextStyle.body
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 28),
                            SizedBox(
                              width: double.infinity,
                              child: AppFilledButton(
                                onPressed: () => _unlockApp(l10n),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.fingerprint_rounded,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(l10n.lockedButton),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
