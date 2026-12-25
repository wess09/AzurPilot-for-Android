import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart'
    show GlobalMaterialLocalizations, Icons;
import 'package:prism_ui/shapes/shapes.dart';
import 'package:prism_ui/prism_ui.dart' as p;

import 'app.dart' show buildTheme;
import 'dashboard_kit.dart' show MorphToggleButton, DashShadows;
import 'l10n.dart';

/// 悬浮窗状态快照，由 Android [FlutterOverlayHost] 经 `azurpilot/overlay` 通道推送。
class _OverlayState {
  const _OverlayState({
    this.expanded = false,
    this.ballVisible = true,
    this.locked = false,
    this.dragging = false,
    this.dockSide = 'right',
    this.ballCenterX = 320,
    this.ballCenterY = 240,
    this.running = false,
    this.runtime = 'stopped',
    this.connection = 'disconnected',
    this.busy = false,
    this.instance,
    this.currentTask,
    this.theme = 'system',
    this.localeTag = 'system',
    this.pureBlack = false,
    this.customAccentArgb = 0,
    this.logs = const [],
  });

  final bool expanded;
  final bool ballVisible;
  final bool locked;
  final bool dragging;
  final String dockSide;
  final double ballCenterX;
  final double ballCenterY;
  final bool running;
  final String runtime;
  final String connection;
  final bool busy;
  final String? instance;
  final String? currentTask;
  final String theme;
  final String localeTag;
  final bool pureBlack;
  final int customAccentArgb;
  final List<_OverlayLogEntry> logs;

  factory _OverlayState.fromJson(Map<String, dynamic> map) {
    final rawLogs = map['logs'];
    final parsedLogs = <_OverlayLogEntry>[];
    if (rawLogs is List) {
      for (final item in rawLogs) {
        if (item is Map) {
          final text = '${item['text'] ?? ''}'.trim();
          if (text.isNotEmpty) {
            parsedLogs.add(
              _OverlayLogEntry(
                level: '${item['level'] ?? 'INFO'}'.toUpperCase(),
                text: text,
              ),
            );
          }
        }
      }
    }
    return _OverlayState(
      expanded: map['expanded'] == true,
      ballVisible: map['ballVisible'] != false,
      locked: map['locked'] == true,
      dragging: map['dragging'] == true,
      dockSide: '${map['dockSide'] ?? 'right'}',
      ballCenterX: (map['ballCenterX'] as num?)?.toDouble() ?? 320,
      ballCenterY: (map['ballCenterY'] as num?)?.toDouble() ?? 240,
      running: map['running'] == true,
      runtime: '${map['runtime'] ?? 'stopped'}',
      connection: '${map['connection'] ?? 'disconnected'}',
      busy: map['busy'] == true,
      instance: map['local'] == false && map['instance'] is String
          ? map['instance'] as String
          : null,
      currentTask: map['currentTask'] is String
          ? map['currentTask'] as String
          : null,
      theme: '${map['theme'] ?? 'system'}',
      localeTag: '${map['localeTag'] ?? 'system'}',
      pureBlack: map['pureBlack'] == true,
      customAccentArgb: (map['customAccentArgb'] as num?)?.toInt() ?? 0,
      logs: parsedLogs,
    );
  }
}

class _OverlayLogEntry {
  const _OverlayLogEntry({required this.level, required this.text});
  final String level;
  final String text;
}

/// 独立 Flutter 引擎运行的透明悬浮窗根应用。
class AzurPilotOverlayApp extends StatefulWidget {
  const AzurPilotOverlayApp({super.key});

  @override
  State<AzurPilotOverlayApp> createState() => _AzurPilotOverlayAppState();
}

class _AzurPilotOverlayAppState extends State<AzurPilotOverlayApp>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _channel = MethodChannel('azurpilot/overlay');

  _OverlayState _state = const _OverlayState();
  bool _panelMounted = false;
  bool _runnerPending = false;
  String? _runnerError;
  bool _receivedState = false;
  bool _showLogs = false;
  bool _ballPressed = false;

  late final AnimationController _panelController;
  late final AnimationController _pulseController;
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _panelController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 240),
    )..addStatusListener(_onPanelAnimStatus);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _channel.setMethodCallHandler(_handleHostCall);
    unawaited(_channel.invokeMethod<void>('overlay.ready'));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _channel.setMethodCallHandler(null);
    _panelController.dispose();
    _pulseController.dispose();
    _spinController.dispose();

    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  Future<dynamic> _handleHostCall(MethodCall call) async {
    if (call.method == 'overlay.state' && call.arguments is String) {
      final decoded = jsonDecode(call.arguments as String);
      if (decoded is Map<String, dynamic>) {
        _applyState(_OverlayState.fromJson(decoded));
      }
    }
    return null;
  }

  void _applyState(_OverlayState next) {
    if (!mounted) return;
    final wasExpanded = _state.expanded;

    setState(() {
      _receivedState = true;
      if (next.expanded != wasExpanded || next.running != _state.running) {
        _runnerError = null;
      }
      _state = next;
      if (next.expanded) {
        _panelMounted = true;
      }
    });

    if (next.running) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat();
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 0;
    }

    if (next.busy) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else {
      _spinController.stop();
      _spinController.value = 0;
    }

    if (!next.expanded && wasExpanded) {
      if (_panelController.isDismissed) {
        _onPanelAnimStatus(AnimationStatus.dismissed);
      } else {
        _panelController.reverse();
      }
    }
  }

  void _onPanelAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !_state.expanded) {
      if (mounted) {
        setState(() => _panelMounted = false);
      }
      unawaited(_channel.invokeMethod<void>('overlay.onCollapsed'));
    }
  }

  Brightness _resolveBrightness() {
    switch (_state.theme) {
      case 'dark':
        return Brightness.dark;
      case 'light':
        return Brightness.light;
      default:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness;
    }
  }

  Future<void> _toggleRunner(AppLocalizations l10n) async {
    if (_runnerPending || _state.busy) return;
    setState(() {
      _runnerPending = true;
      _runnerError = null;
    });
    try {
      await _channel.invokeMethod<void>('overlay.toggleRunner');
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _runnerError = e.message ?? l10n.opFailedRetry);
      }
    } finally {
      if (mounted) setState(() => _runnerPending = false);
    }
  }

  void _invoke(String method) {
    unawaited(_channel.invokeMethod<void>(method));
  }

  @override
  Widget build(BuildContext context) {
    final brightness = _resolveBrightness();
    final theme = buildTheme(
      brightness,
      _state.customAccentArgb,
      pureBlack: _state.pureBlack,
    );
    final locale = L10n.resolveLocale(_state.localeTag);

    return WidgetsApp(
      color: const Color(0x00000000),
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, _) {
        return p.Theme(
          data: theme,
          child: DefaultTextStyle(
            style: TextStyle(
              fontFamily: theme.fontFamily,
              fontFamilyFallback: theme.fontFamilyFallback,
              color: theme.colorScheme.onSurface,
              decoration: TextDecoration.none,
            ),
            child: _viewport(context, theme, brightness),
          ),
        );
      },
      onGenerateRoute: (_) => PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }

  // Android window metrics and the channel payload arrive independently.
  // Never paint the ball in a full-screen texture, or the panel in 68 dp.
  Widget _viewport(
    BuildContext context,
    p.ThemeData theme,
    Brightness brightness,
  ) {
    if (!_receivedState) return const SizedBox.shrink();
    final small = MediaQuery.sizeOf(context).longestSide <= 100;
    if (small) {
      return !_state.expanded && _state.ballVisible
          ? _buildFloatingBall(theme)
          : const SizedBox.shrink();
    }
    if (!_panelMounted) return const SizedBox.shrink();
    if (_state.expanded &&
        !_panelController.isCompleted &&
        _panelController.status != AnimationStatus.forward) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _state.expanded &&
            MediaQuery.sizeOf(context).longestSide > 100) {
          _panelController.forward();
        }
      });
    }
    return _buildExpandedOverlay(context, theme, brightness);
  }

  Widget _buildFloatingBall(p.ThemeData theme) {
    final cs = theme.colorScheme;
    final running = _state.running;
    final busy = _state.busy;

    final glowColor = busy
        ? cs.onWarningContainer
        : running
        ? cs.onSuccessContainer
        : cs.onPrimaryContainer;
    final fill = busy
        ? cs.warningContainer
        : running
        ? cs.successContainer
        : cs.primaryContainer;

    final targetScale = _state.dragging ? 1.10 : (_ballPressed ? 0.88 : 1.0);

    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _ballPressed = true),
        onTapUp: (_) => setState(() => _ballPressed = false),
        onTapCancel: () => setState(() => _ballPressed = false),
        onTap: () {
          setState(() => _ballPressed = false);
          _invoke('overlay.expand');
        },
        child: SizedBox(
          width: 68,
          height: 68,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 运行中声呐脉冲光环
              if (running)
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (_, _) {
                    final t = Curves.easeOutCubic.transform(
                      _pulseController.value,
                    );
                    final ringSize = 48.0 + 18.0 * t;
                    final alpha = (1.0 - t) * 0.24;
                    return Container(
                      width: ringSize,
                      height: ringSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: glowColor.withValues(alpha: alpha),
                          width: 2.0 * (1.0 - t * 0.5),
                        ),
                      ),
                    );
                  },
                ),
              AnimatedScale(
                scale: targetScale,
                duration: Duration(milliseconds: _ballPressed ? 100 : 240),
                curve: _ballPressed ? Curves.easeOutCubic : Curves.easeOutBack,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: fill,
                        border: Border.all(
                          color: glowColor.withValues(alpha: 0.12),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: cs.onSurface.withValues(alpha: 0.14),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutBack,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) => ScaleTransition(
                              scale: anim,
                              child: FadeTransition(
                                opacity: anim,
                                child: child,
                              ),
                            ),
                            child: busy
                                ? RotationTransition(
                                    key: const ValueKey('busy'),
                                    turns: ReverseAnimation(_spinController),
                                    child: Icon(
                                      Icons.sync_rounded,
                                      size: 24,
                                      color: glowColor,
                                    ),
                                  )
                                : Icon(
                                    Icons.layers_rounded,
                                    size: 26,
                                    color: glowColor,
                                  ),
                          ),
                        ],
                      ),
                    ),
                    // 锁定小徽章
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: AnimatedScale(
                        scale: _state.locked ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutBack,
                        child: AnimatedOpacity(
                          opacity: _state.locked ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 160),
                          child: Container(
                            width: 19,
                            height: 19,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cs.surface,
                              border: Border.all(
                                color: glowColor.withValues(alpha: 0.65),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF000000)
                                      .withValues(alpha: 0.25),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.lock_rounded,
                              size: 11,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedOverlay(
    BuildContext context,
    p.ThemeData theme,
    Brightness brightness,
  ) {
    final media = MediaQuery.of(context);
    final screenW = media.size.width;
    final screenH = media.size.height;
    final isDark = brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context);

    final originDx = (_state.ballCenterX - screenW / 2).clamp(
      -screenW * 0.45,
      screenW * 0.45,
    );
    final originDy = (_state.ballCenterY - screenH / 2).clamp(
      -screenH * 0.45,
      screenH * 0.45,
    );

    final cardWidth = math.min(324.0, math.max(264.0, screenW - 32.0));
    final maxCardHeight = math.max(220.0, screenH - 48.0);

    return AnimatedBuilder(
      animation: _panelController,
      builder: (context, child) {
        final raw = _panelController.value;
        final scaleT = Curves.easeOutBack.transform(raw);
        final moveT = Curves.easeOutCubic.transform(raw);
        final scrimT = Curves.easeOutCubic.transform(raw);
        final opacityT = (raw / 0.55).clamp(0.0, 1.0);

        final scale = ui.lerpDouble(0.28, 1.0, scaleT) ?? 1.0;
        final dx = ui.lerpDouble(originDx, 0.0, moveT) ?? 0.0;
        final dy = ui.lerpDouble(originDy, 0.0, moveT) ?? 0.0;
        final blurSigma = 7.0 * scrimT;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 背景轻度模糊与点击空白收起
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _invoke('overlay.collapse'),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: blurSigma,
                  sigmaY: blurSigma,
                ),
                child: Container(
                  color: const Color(0xFF000000)
                      .withValues(alpha: (isDark ? 0.42 : 0.24) * scrimT),
                ),
              ),
            ),
            // 从悬浮球位置弹簧形变展开的控制面板
            Center(
              child: Transform.translate(
                offset: Offset(dx, dy),
                child: Transform.scale(
                  scale: scale.clamp(0.1, 1.15),
                  child: Opacity(opacity: opacityT, child: child),
                ),
              ),
            ),
          ],
        );
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: cardWidth,
          maxHeight: maxCardHeight,
        ),
        child: _buildPanelCard(cs, l10n),
      ),
    );
  }

  Widget _buildPanelCard(p.ColorScheme cs, AppLocalizations l10n) {
    final running = _state.running;
    final busy = _state.busy || _runnerPending;
    final ready = _state.connection == 'connected';
    final status = busy
        ? l10n.overlayStatusBusy
        : running
        ? l10n.overlayStatusRunning
        : ready
        ? l10n.overlayStatusReady
        : l10n.overlayStatusDisconnected;
    final task = _state.currentTask?.trim() ?? '';
    final instance = _state.instance?.trim() ?? '';
    final action = running ? l10n.overlayStopRunner : l10n.overlayStartRunner;
    final secondary = cs.onSurfaceVariant;
    Widget tool(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool active = false,
    }) {
      final color = active ? cs.primary : secondary;
      return Expanded(
        child: _TactileButton(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 21, color: color),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Builder(
      builder: (context) => DecoratedBox(
        decoration: ShapeDecoration(
          color: p.SurfaceLevel.card.colorOf(cs),
          shape: p.AppShape.all(32),
          shadows: DashShadows.e1(context),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Row(
                  children: [
                    Icon(Icons.layers_rounded, size: 19, color: cs.primary),
                    const SizedBox(width: 7),
                    Text(
                      'AzurPilot',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                        fontSize: 15,
                      ),
                    ),
                    if (instance.isEmpty)
                      const Spacer()
                    else ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          instance,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: secondary),
                        ),
                      ),
                    ],
                    _TactileButton(
                      onTap: () => _invoke('overlay.collapse'),
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 7, 4, 19),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status,
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 21,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              if (running || busy) ...[
                                _MorphActivity(color: cs.primary),
                                const SizedBox(width: 7),
                              ],
                              Expanded(
                                child: Text(
                                  running && task.isNotEmpty
                                      ? l10n.overlayCurrentTask(task)
                                      : action,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      label: action,
                      button: true,
                      enabled: !busy,
                      child: MorphToggleButton(
                        size: 64,
                        active: running,
                        icon: busy
                            ? Icons.sync_rounded
                            : running
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        onTap: busy
                            ? null
                            : () => unawaited(_toggleRunner(l10n)),
                      ),
                    ),
                  ],
                ),
              ),
              if (_runnerError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                  child: Text(
                    _runnerError!,
                    style: TextStyle(color: cs.error, fontSize: 13),
                  ),
                ),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: cs.onSurface.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  tool(Icons.terminal_rounded, l10n.overlayLiveLogs, () {
                    setState(() => _showLogs = !_showLogs);
                  }, active: _showLogs),
                  tool(
                    Icons.bedtime_rounded,
                    l10n.overlayScreensaver,
                    () => _invoke('overlay.openScreenSaver'),
                  ),
                  tool(
                    _state.locked
                        ? Icons.lock_rounded
                        : Icons.lock_open_rounded,
                    _state.locked
                        ? l10n.overlayUnlockPosition
                        : l10n.overlayLockPosition,
                    () => _invoke('overlay.toggleLock'),
                    active: _state.locked,
                  ),
                  tool(
                    Icons.open_in_new_rounded,
                    l10n.overlayBackToApp,
                    () => _invoke('overlay.openApp'),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _showLogs
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: _LiveLogs(
                          key: ValueKey(_state.instance),
                          entries: _state.logs,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveLogs extends StatefulWidget {
  const _LiveLogs({super.key, required this.entries});
  final List<_OverlayLogEntry> entries;
  @override
  State<_LiveLogs> createState() => _LiveLogsState();
}

class _LiveLogsState extends State<_LiveLogs> {
  late final _scroll = ScrollController(keepScrollOffset: false)
    ..addListener(_onScroll);
  List<_OverlayLogEntry>? _history;

  // Keep the same rows under the finger while the native log window rolls over.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final reading = _scroll.offset > 6;
    if (reading != (_history != null)) {
      setState(() => _history = reading ? widget.entries : null);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final rows = _history ?? widget.entries;
    return Container(
      height: rows.isEmpty ? 72 : 171,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        shape: p.AppShape.all(18),
        color: p.SurfaceLevel.block.colorOf(cs),
      ),
      child: rows.isEmpty
          ? Center(
              child: Text(
                l10n.overlayNoLogs,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
            )
          : Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: ListView.builder(
                    reverse: true,
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final row = rows[rows.length - 1 - i];
                      final (level, ink) = switch (row.level) {
                        'ERROR' || 'CRITICAL' => ('ERROR', cs.error),
                        'WARN' || 'WARNING' => ('WARN', cs.onWarningContainer),
                        'TRACE' || 'DEBUG' => ('DEBUG', cs.onSurfaceVariant),
                        _ => ('INFO', cs.primary),
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 45,
                              child: Text(
                                level,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 10.5,
                                  height: 1.65,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                row.text,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: level == 'INFO' ? cs.onSurface : ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                if (_history != null)
                  PositionedDirectional(
                    end: 6,
                    bottom: 4,
                    child: _TactileButton(
                      onTap: () => _scroll.animateTo(
                        0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: ShapeDecoration(
                            shape: p.AppShape.full,
                            color: cs.primary,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.arrow_downward_rounded,
                                size: 16,
                                color: cs.onPrimary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                l10n.latest,
                                style: TextStyle(
                                  color: cs.onPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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

class _MorphActivity extends StatefulWidget {
  const _MorphActivity({required this.color});
  final Color color;
  @override
  State<_MorphActivity> createState() => _MorphActivityState();
}

class _MorphActivityState extends State<_MorphActivity>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
      _loop.value = 0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size.square(18),
      painter: _MorphPainter(_loop, widget.color),
    ),
  );
}

class _MorphPainter extends CustomPainter {
  _MorphPainter(this.loop, this.color) : super(repaint: loop);
  final Animation<double> loop;
  final Color color;
  static final _shapes = [
    MaterialShapes.cookie9Sided,
    RoundedPolygon.rectangle(
      width: 2,
      height: 1.24,
      rounding: const CornerRounding(radius: 0.62),
    ).normalized(),
    MaterialShapes.clover4Leaf,
    RoundedPolygon.fromVerticesNum(
      3,
      rounding: const CornerRounding(radius: 0.29),
    ).normalized(),
    MaterialShapes.cookie6Sided,
    RoundedPolygon.rectangle(rounding: const CornerRounding(radius: 0.48))
        .normalized(),
  ];
  static final _steps = List.generate(
    _shapes.length,
    (i) => Morph(_shapes[i], _shapes[(i + 1) % _shapes.length]),
  );
  @override
  void paint(Canvas canvas, Size size) {
    final phase = loop.value * _steps.length;
    final step = phase.floor();
    final t = Curves.easeInOutCubicEmphasized.transform(phase - step);
    final path = _steps[step % _steps.length].toPath(progress: t);
    final bounds = path.getBounds();
    final scale = size.shortestSide * 0.88 / bounds.longestSide;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(
      (phase * 0.35 + (step + t) * 0.65) * 4 * math.pi / _steps.length,
    );
    canvas.scale(scale);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MorphPainter old) =>
      old.color != color || old.loop != loop;
}

/// 具备轻盈按压缩放反馈的通用触感按钮。
class _TactileButton extends StatefulWidget {
  const _TactileButton({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<_TactileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: Duration(milliseconds: _pressed ? 90 : 200),
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}
