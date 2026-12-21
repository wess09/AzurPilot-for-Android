import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'dashboard_kit.dart';
import 'data.dart';
import 'embedded_shizuku.dart';
import 'emulator_player.dart';
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';

/// 本地虚拟屏、远程预览与独立的模拟器操控会话。
class DevicePage extends StatefulWidget {
  const DevicePage({super.key, required this.host});
  final Host host;

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> with WidgetsBindingObserver {
  static Object? _activePreviewToken;

  final Object _previewToken = Object();
  ({Object? target, Object? display, Object? width, Object? height})?
  _previewDisplay;
  int _previewRevision = 0;
  Map? _lastDevice;

  int? texture;
  Uint8List? image;
  bool attaching = false;
  bool _launchingGame = false;
  int? _activePointer;
  Offset? _pointerOrigin;
  bool _dragStarted = false;
  int _lastMoveSentMs = 0;
  ({int x, int y}) _lastPoint = (x: 0, y: 0);

  EmulatorPlayer? _player;
  ({Object? target, String instance})? _remote;
  bool _foreground = true;

  Host get host => widget.host;
  Map get device => dataMap(host.state['device']);
  bool get live =>
      host.local &&
      device['ready'] == true &&
      device['mode'] == 'VIRTUAL_DISPLAY';

  bool _initialSyncDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    host.addListener(changed);
    // changed() 内部提示文案依赖 Localizations（inherited），
    // 首次同步放到 didChangeDependencies 中执行，避免 initState 期间访问。
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialSyncDone) {
      _initialSyncDone = true;
      changed();
    }
  }

  @override
  void didUpdateWidget(DevicePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      oldWidget.host.removeListener(changed);
      widget.host.addListener(changed);
      changed();
    }
  }

  @override
  void dispose() {
    host.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    _player?.close();
    if (_dragStarted && host.local) {
      unawaited(
        host.command('touchUp', {'x': _lastPoint.x, 'y': _lastPoint.y}),
      );
    }
    _activePointer = null;
    _pointerOrigin = null;
    _dragStarted = false;
    unawaited(_detachIfOwner());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    changed();
  }

  void _play(bool start) {
    _player?.close();
    final selected = _remote;
    _player = null;
    if (start && selected != null) {
      final player = EmulatorPlayer(() {
        if (mounted) setState(() {});
      });
      _player = player;
      unawaited(player.open(selected.instance));
    }
    setState(() {});
  }

  void changed() {
    if (!mounted) return;
    final currentDevice = device;
    final nextDisplay = live
        ? (
            target: host.state['target'],
            display: currentDevice['displayId'],
            width: currentDevice['width'],
            height: currentDevice['height'],
          )
        : null;
    final displayChanged = nextDisplay != _previewDisplay;
    if (displayChanged) {
      _previewDisplay = nextDisplay;
      _previewRevision++;
      texture = null;
      image = null;
      unawaited(_detachIfOwner());
    }
    final instance = host.state['instance'];
    final locked =
        host.state['appLockEnabled'] == true &&
        host.state['appLockSupported'] == true &&
        host.state['appLockUnlocked'] != true;
    final next =
        !host.local &&
            _foreground &&
            !locked &&
            host.connected &&
            instance is String
        ? (target: host.state['target'] as Object?, instance: instance)
        : null;
    if (_remote != next) {
      _remote = next;
      _play(next != null);
    }
    if (host.local) {
      final wasLoginOnPrimary = _lastDevice?['loginOnPrimary'] == true;
      final isLoginOnPrimary = currentDevice['loginOnPrimary'] == true;
      if (displayChanged || !mapEquals(currentDevice, _lastDevice)) {
        setState(() {
          _lastDevice = currentDevice;
        });
      }
      if (mounted && !wasLoginOnPrimary && isLoginOnPrimary) {
        _showTip(AppLocalizations.of(context).authOnPrimaryTip);
      }
      if (displayChanged && live) unawaited(attach());
    }
  }

  Future<void> _detachIfOwner() async {
    if (!identical(_activePreviewToken, _previewToken)) return;
    _activePreviewToken = null;
    try {
      await Host.channel.invokeMethod<void>('device.preview.detach');
    } on PlatformException catch (_) {}
  }

  Future<void> attach() async {
    if (!mounted || !live || attaching) return;
    final revision = _previewRevision;
    attaching = true;
    _activePreviewToken = _previewToken;
    try {
      final id = await Host.channel.invokeMethod<int>('device.preview.attach');
      if (mounted &&
          revision == _previewRevision &&
          identical(_activePreviewToken, _previewToken)) {
        setState(() {
          texture = id != null && id >= 0 ? id : null;
        });
      }
    } catch (error) {
      if (mounted &&
          revision == _previewRevision &&
          identical(_activePreviewToken, _previewToken)) {
        _activePreviewToken = null;
        setState(() {
          texture = null;
        });
        _showTip(_errorMessage(error), isError: true);
      }
    } finally {
      attaching = false;
      if (mounted && live && revision != _previewRevision) unawaited(attach());
    }
  }

  Future<void> capture() async {
    final revision = _previewRevision;
    await attach();
    if (!mounted || !live || revision != _previewRevision || texture != null) {
      return;
    }
    try {
      final data = await host.screenshot();
      if (mounted &&
          revision == _previewRevision &&
          data != null &&
          data.isNotEmpty) {
        setState(() {
          image = data;
        });
        _showTip(AppLocalizations.of(context).captureUpdatedTip);
      }
    } catch (error) {
      if (mounted && revision == _previewRevision) {
        _showTip(_errorMessage(error), isError: true);
      }
    }
  }

  void _showTip(String message, {bool isError = false}) {
    final target = host.state['target'];
    // 初始化和页面切换也会触发提示，等当前构建完成再更新横幅。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || host.state['target'] != target) return;
      p.BannerHost.maybeOf(context)?.show(
        message,
        level: isError ? p.BannerLevel.error : p.BannerLevel.info,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  String _errorMessage(Object error) =>
      error is PlatformException ? error.message ?? error.code : '$error';

  Future<void> _launchGame({
    bool primaryLogin = false,
    bool returnToVirtual = false,
  }) async {
    if (_launchingGame) return;
    setState(() {
      _launchingGame = true;
    });
    try {
      final target = host.state['target'];
      final instance = host.state['instance'];
      final args = <String, dynamic>{
        if (primaryLogin) 'primaryLogin': true,
        if (returnToVirtual) 'returnToVirtual': true,
      };
      var verified = await host.callQuiet('launchGame', args);
      if (verified is Map && verified['packages'] is List && mounted) {
        final packages = (verified['packages'] as List)
            .whereType<String>()
            .toList();
        final selected = await p.showFloatingDialog<String>(
          context: context,
          child: Builder(
            builder: (dialogContext) => p.AlertDialog(
              title: AppLocalizations.of(context).selectGameVersion,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final package in packages)
                    AppTextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(package),
                      child: Text(package),
                    ),
                ],
              ),
              actions: [
                AppTextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(AppLocalizations.of(context).cancel),
                ),
              ],
            ),
          ),
        );
        if (!mounted ||
            selected == null ||
            host.state['target'] != target ||
            host.state['instance'] != instance)
          return;
        verified = await host.callQuiet('launchGame', {
          ...args,
          'package': selected,
        });
      }
      if (mounted) {
        switch (verified) {
          case true:
            _showTip(AppLocalizations.of(context).gameLaunchedTip);
          case 'loginOnPrimary':
            _showTip(AppLocalizations.of(context).authOnPrimaryTip);
          default:
            _showTip(AppLocalizations.of(context).launchRequestedTip);
        }
      }
    } catch (e) {
      if (mounted) _showTip(_errorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _launchingGame = false);
    }
  }

  Future<void> _stopGameAndDisplay({bool force = false}) async {
    try {
      await host.callQuiet(force ? 'stopTargetApp' : 'stopDevice');
      if (mounted) {
        setState(() {
          texture = null;
          image = null;
        });
        _showTip(AppLocalizations.of(context).gameClosedTip);
      }
    } catch (error) {
      _showTip(_errorMessage(error), isError: true);
    }
  }

  Future<void> _confirmStopGame() {
    final l10n = AppLocalizations.of(context);
    return p.showFloatingDialog<void>(
      context: context,
      child: Builder(
        builder: (dialogContext) => p.AlertDialog(
          title: l10n.closeGameTitle,
          child: Text(l10n.closeGameBody),
          actions: [
            AppTextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_confirmForceStop());
              },
              child: Text(l10n.forceQuitEllipsis),
            ),
            AppTextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            AppTextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_stopGameAndDisplay());
              },
              child: Text(l10n.exitNormally),
            ),
          ],
          destructive: true,
        ),
      ),
    );
  }

  Future<void> _confirmForceStop() {
    final l10n = AppLocalizations.of(context);
    return p.showFloatingDialog<void>(
      context: context,
      child: Builder(
        builder: (dialogContext) => p.AlertDialog(
          title: l10n.forceQuitTitle,
          child: Text(l10n.forceQuitBody),
          destructive: true,
          actions: [
            AppTextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            AppTextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_stopGameAndDisplay(force: true));
              },
              child: Text(l10n.forceQuit),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runToolTask(String taskKey, String label) async {
    final instance = host.state['instance'];
    if (!host.connected || instance == null) {
      _showTip(
        AppLocalizations.of(context).connectServiceFirstTip,
        isError: true,
      );
      return;
    }
    try {
      await host.api('tasks.run', {'instance': instance, 'task': taskKey});
      if (mounted)
        _showTip(AppLocalizations.of(context).taskTriggeredTip(label));
    } catch (e) {
      if (mounted) _showTip('$e', isError: true);
    }
  }

  ({int x, int y}) _mapPoint(
    Offset local,
    double boxWidth,
    int devW,
    int devH,
  ) {
    if (!boxWidth.isFinite ||
        boxWidth <= 0 ||
        devW <= 0 ||
        devH <= 0 ||
        !local.dx.isFinite ||
        !local.dy.isFinite) {
      return (x: 0, y: 0);
    }
    final boxHeight = boxWidth * devH / devW;
    if (!boxHeight.isFinite || boxHeight <= 0) {
      return (x: 0, y: 0);
    }
    return (
      x: (local.dx / boxWidth * devW).floor().clamp(0, devW - 1),
      y: (local.dy / boxHeight * devH).floor().clamp(0, devH - 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final ready = host.local ? device['ready'] == true : _player?.ready == true;
    final currentMode =
        '${device['mode'] ?? device['savedMode'] ?? 'VIRTUAL_DISPLAY'}';
    final isVirtualDisplay = !host.local || currentMode == 'VIRTUAL_DISPLAY';
    final rawW = host.local
        ? dataNumber(device['width']).toInt()
        : _player?.width ?? 0;
    final rawH = host.local
        ? dataNumber(device['height']).toInt()
        : _player?.height ?? 0;
    final devW = rawW > 0 && rawW <= 16384 ? rawW : 1280;
    final devH = rawH > 0 && rawH <= 16384 ? rawH : 720;

    final bottomInset = p.BottomInsetScope.of(context);
    final bottomPad = bottomInset > 0 ? bottomInset + 6.0 : 6.0;

    // 横屏设备页使用沉浸式隐藏系统栏，仅保留左右安全区避开挖孔与侧栏。
    // Immersive mode hides system bars on the landscape device page; keep left/right insets for cutouts.
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(6, 6, 6, bottomPad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: _buildViewportCanvas(
                  context,
                  cs,
                  ready: ready,
                  isVirtualDisplay: isVirtualDisplay,
                  devW: devW,
                  devH: devH,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _buildSideIconBar(context, cs, ready: ready),
          ],
        ),
      ),
    );
  }

  Widget _buildSideIconBar(
    BuildContext context,
    p.ColorScheme cs, {
    required bool ready,
  }) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: 48,
      child: Center(
        child: DashCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!host.local) ...[
                  AppIconButton(
                    tooltip: ready ? _player!.label : l10n.reconnect,
                    icon: Icon(
                      ready ? Icons.monitor_rounded : Icons.refresh_rounded,
                      size: 22,
                      color: cs.primary,
                    ),
                    onPressed: ready
                        ? () => _showTip(_player!.label)
                        : _remote == null ||
                              (_player != null && _player!.error == null)
                        ? null
                        : () => _play(true),
                  ),
                  for (final (key, title, icon) in const [
                    (4, '返回', Icons.arrow_back_rounded),
                    (3, '主页', Icons.home_rounded),
                    (187, '最近任务', Icons.apps_rounded),
                  ]) ...[
                    const SizedBox(height: 4),
                    AppIconButton(
                      tooltip: title,
                      icon: Icon(icon, size: 20),
                      onPressed: ready ? () => _player?.send(key: key) : null,
                    ),
                  ],
                  if (_player != null && _player!.error == null) ...[
                    const SizedBox(height: 4),
                    AppIconButton(
                      tooltip: '停止操控',
                      icon: Icon(Icons.stop_rounded, size: 22, color: cs.error),
                      onPressed: () => _play(false),
                    ),
                  ],
                ] else ...[
                  AppIconButton(
                    tooltip: l10n.launchGame,
                    onPressed: _launchingGame
                        ? null
                        : () => unawaited(_launchGame()),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      size: 22,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  AppIconButton(
                    tooltip: l10n.embeddedShizukuTitle,
                    icon: const Icon(Icons.shield_outlined, size: 22),
                    onPressed: () => Navigator.of(context).push(
                      p.CardPageRoute<void>(
                        builder: (_) => EmbeddedShizukuPage(host: host),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  AppIconButton(
                    tooltip: device['loginOnPrimary'] == true
                        ? l10n.backToVirtual
                        : l10n.loginOnPrimary,
                    onPressed: _launchingGame
                        ? null
                        : () {
                            final returning = device['loginOnPrimary'] == true;
                            unawaited(
                              _launchGame(
                                primaryLogin: !returning,
                                returnToVirtual: returning,
                              ),
                            );
                          },
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  ),
                  if (ready) ...[
                    const SizedBox(height: 4),
                    AppIconButton(
                      tooltip: l10n.closeGame,
                      onPressed: _launchingGame
                          ? null
                          : () => unawaited(_confirmStopGame()),
                      icon: Icon(Icons.stop_rounded, size: 22, color: cs.error),
                    ),
                  ],
                ],
                if (host.local ||
                    _player == null ||
                    _player!.error != null) ...[
                  const SizedBox(height: 4),
                  AppIconButton(
                    tooltip: l10n.semiAuto,
                    onPressed: () =>
                        unawaited(_runToolTask('SemiAuto', l10n.semiAuto)),
                    icon: const Icon(Icons.touch_app_outlined, size: 20),
                  ),
                  const SizedBox(height: 4),
                  AppIconButton(
                    tooltip: l10n.eventStory,
                    onPressed: () =>
                        unawaited(_runToolTask('EventStory', l10n.eventStory)),
                    icon: const Icon(Icons.auto_stories_outlined, size: 20),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildViewportCanvas(
    BuildContext context,
    p.ColorScheme cs, {
    required bool ready,
    required bool isVirtualDisplay,
    required int devW,
    required int devH,
  }) {
    final l10n = AppLocalizations.of(context);
    final aspect = (devW > 0 && devH > 0) ? devW / devH : 16 / 9;
    final feed = host.local ? texture : _player?.texture;
    final hasFeed =
        isVirtualDisplay &&
        ((ready && feed != null) || (host.local && image != null));
    final remoteHint = !host.connected
        ? l10n.waitingRemoteReconnect
        : _remote == null
        ? l10n.connectServiceFirstTip
        : _player?.error ?? (_player == null ? '操控已停止' : '正在连接模拟器…');

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: aspect,
        child: !isVirtualDisplay
            ? p.Card(
                inert: true,
                fill: DashColors.of(context).card,
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.touch_app_rounded,
                          size: 36,
                          color: cs.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.primaryAccessibilityHint,
                          textAlign: TextAlign.center,
                          style: p.AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : !hasFeed
            ? p.Card(
                inert: true,
                fill: DashColors.of(context).card,
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ready
                              ? Icons.monitor_rounded
                              : Icons.phonelink_setup_rounded,
                          size: 30,
                          color: cs.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          !host.local
                              ? remoteHint
                              : ready
                              ? l10n.vdReadyWaiting
                              : l10n.gameNotStartedHint,
                          textAlign: TextAlign.center,
                          style: p.AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (!host.local) ...[
                              if (_remote != null &&
                                  (_player == null || _player!.error != null))
                                AppFilledButton(
                                  onPressed: () => _play(true),
                                  child: Text(l10n.reconnect),
                                ),
                            ] else
                              AppFilledButton(
                                onPressed: _launchingGame
                                    ? null
                                    : () => unawaited(_launchGame()),
                                child: Text(l10n.launchGame),
                              ),
                            if (host.local && ready)
                              AppOutlinedButton(
                                onPressed: () => unawaited(capture()),
                                child: Text(l10n.refreshFrame),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) => Listener(
                  behavior: HitTestBehavior.opaque,
                  // 使用原始指针状态机严格区分短按 click 与拖拽 touchDown/Move/Up，避免 GestureArena 取消时误发 touchUp。
                  onPointerDown: !host.local
                      ? (event) => _player?.touch(event, constraints.biggest)
                      : !ready
                      ? null
                      : (event) {
                          if (_activePointer != null) return;
                          _activePointer = event.pointer;
                          _pointerOrigin = event.localPosition;
                          _dragStarted = false;
                          _lastPoint = _mapPoint(
                            event.localPosition,
                            constraints.maxWidth,
                            devW,
                            devH,
                          );
                        },
                  onPointerMove: !host.local
                      ? (event) => _player?.touch(event, constraints.biggest)
                      : (event) {
                          if (event.pointer != _activePointer) return;
                          if (!_dragStarted) {
                            if (!ready || _pointerOrigin == null) return;
                            if ((event.localPosition - _pointerOrigin!)
                                    .distance <=
                                kTouchSlop) {
                              return;
                            }
                            _dragStarted = true;
                            final downPt = _mapPoint(
                              _pointerOrigin!,
                              constraints.maxWidth,
                              devW,
                              devH,
                            );
                            _lastPoint = downPt;
                            _lastMoveSentMs = 0;
                            unawaited(
                              host.command('touchDown', {
                                'x': downPt.x,
                                'y': downPt.y,
                              }),
                            );
                          }
                          final now = DateTime.now().millisecondsSinceEpoch;
                          if (now - _lastMoveSentMs < 16) return;
                          _lastMoveSentMs = now;
                          final pt = _mapPoint(
                            event.localPosition,
                            constraints.maxWidth,
                            devW,
                            devH,
                          );
                          _lastPoint = pt;
                          unawaited(
                            host.command('touchMove', {'x': pt.x, 'y': pt.y}),
                          );
                        },
                  onPointerUp: !host.local
                      ? (event) => _player?.touch(event, constraints.biggest)
                      : (event) {
                          if (event.pointer != _activePointer) return;
                          final pt = _mapPoint(
                            event.localPosition,
                            constraints.maxWidth,
                            devW,
                            devH,
                          );
                          final wasDrag = _dragStarted;
                          _activePointer = null;
                          _pointerOrigin = null;
                          _dragStarted = false;
                          _lastPoint = pt;
                          if (wasDrag) {
                            unawaited(
                              host.command('touchUp', {'x': pt.x, 'y': pt.y}),
                            );
                          } else if (ready) {
                            unawaited(
                              host.command('click', {'x': pt.x, 'y': pt.y}),
                            );
                          }
                        },
                  onPointerCancel: !host.local
                      ? (event) => _player?.touch(event, constraints.biggest)
                      : (event) {
                          if (event.pointer != _activePointer) return;
                          final wasDrag = _dragStarted;
                          final pt = _lastPoint;
                          _activePointer = null;
                          _pointerOrigin = null;
                          _dragStarted = false;
                          // 仅在已经发出 touchDown 的拖拽取消时补发 touchUp，短按取消不发任何触控指令。
                          if (wasDrag) {
                            unawaited(
                              host.command('touchUp', {'x': pt.x, 'y': pt.y}),
                            );
                          }
                        },
                  child: (ready && feed != null)
                      ? Texture(textureId: feed)
                      : Image.memory(
                          image!,
                          gaplessPlayback: true,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              Center(child: Text(l10n.frameUnavailable)),
                        ),
                ),
              ),
      ),
    );
  }
}
