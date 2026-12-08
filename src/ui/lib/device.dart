import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'dashboard_kit.dart';
import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';

/// 设备控制页：本地模式提供虚拟屏实时画面、触控映射、显示配置与电源控制；远程模式提供只读定时预览。
/// Device control page: local mode provides live virtual display, touch mapping, display config,
/// and power controls; remote mode provides read-only preview polling.
class DevicePage extends StatefulWidget {
  const DevicePage({super.key, required this.host});
  final Host host;

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  static const Duration _remotePollInterval = Duration(seconds: 3);
  static Object? _activePreviewToken;

  final Object _previewToken = Object();
  ({Object? target, Object? display, Object? width, Object? height})?
  _previewDisplay;
  int _previewRevision = 0;
  Map? _lastDevice;

  int? texture;
  Uint8List? image;
  String? failure;
  bool attaching = false;
  bool _launchingGame = false;
  int? _activePointer;
  Offset? _pointerOrigin;
  bool _dragStarted = false;
  int _lastMoveSentMs = 0;
  ({int x, int y}) _lastPoint = (x: 0, y: 0);

  // 远程只读预览状态与定时轮询代次，用于在切换目标或销毁时丢弃过期响应。
  Uint8List? _remoteImage;
  String? _remoteCapturedAt;
  bool _remoteLoading = false;
  bool _remoteInFlight = false;
  bool _remoteAutoPoll = true;
  Timer? _remoteTimer;
  int _remoteGeneration = 0;
  String? _remoteIdentity;

  Host get host => widget.host;
  Map get device => dataMap(host.state['device']);
  bool get live =>
      host.local &&
      device['ready'] == true &&
      device['mode'] == 'VIRTUAL_DISPLAY';

  @override
  void initState() {
    super.initState();
    host.addListener(changed);
    changed();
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
    _stopRemotePolling(clearState: false);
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

  void _stopRemotePolling({required bool clearState}) {
    _remoteGeneration++;
    _remoteTimer?.cancel();
    _remoteTimer = null;
    _remoteInFlight = false;
    if (clearState && mounted) {
      setState(() {
        _remoteImage = null;
        _remoteCapturedAt = null;
        _remoteLoading = false;
      });
    } else if (clearState) {
      _remoteImage = null;
      _remoteCapturedAt = null;
      _remoteLoading = false;
    }
  }

  void _syncRemotePolling() {
    if (!mounted ||
        host.local ||
        !host.connected ||
        host.state['instance'] == null ||
        !_remoteAutoPoll) {
      _remoteTimer?.cancel();
      _remoteTimer = null;
      return;
    }
    _remoteTimer ??= Timer.periodic(_remotePollInterval, (_) {
      if (_remoteLoading || _remoteInFlight) return;
      unawaited(_captureRemote(quiet: true));
    });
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
    if (host.local) {
      if (_remoteIdentity != null) {
        _stopRemotePolling(clearState: true);
      }
      _remoteIdentity = null;
      final wasLoginOnPrimary = _lastDevice?['loginOnPrimary'] == true;
      final isLoginOnPrimary = currentDevice['loginOnPrimary'] == true;
      if (displayChanged || !mapEquals(currentDevice, _lastDevice)) {
        setState(() {
          _lastDevice = currentDevice;
        });
      }
      if (!wasLoginOnPrimary && isLoginOnPrimary) {
        _showTip('游戏授权正在主屏进行');
      }
      if (displayChanged && live) unawaited(attach());
      return;
    }

    final nextIdentity =
        '${host.state['target']}|${host.state['instance']}|${host.connected}';
    if (nextIdentity != _remoteIdentity) {
      final prevParts = _remoteIdentity?.split('|');
      final prevTargetKey = prevParts != null && prevParts.length >= 2
          ? '${prevParts[0]}|${prevParts[1]}'
          : null;
      final nextTargetKey = '${host.state['target']}|${host.state['instance']}';
      _remoteIdentity = nextIdentity;

      if (prevTargetKey != nextTargetKey) {
        _stopRemotePolling(clearState: true);
        if (mounted && failure != null) setState(() => failure = null);
      } else if (!host.connected) {
        _stopRemotePolling(clearState: false);
        setState(() => _remoteLoading = false);
      }

      if (host.connected && host.state['instance'] != null) {
        unawaited(_captureRemote(quiet: _remoteImage != null));
      }
      _syncRemotePolling();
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
        _showTip('已更新截图帧');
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

  Future<void> _captureRemote({bool quiet = false}) async {
    final instance = host.state['instance'];
    if (!mounted ||
        host.local ||
        !host.connected ||
        instance == null ||
        _remoteInFlight) {
      return;
    }
    final target = host.state['target'];
    final requestGen = _remoteGeneration;
    _remoteInFlight = true;
    if (!quiet || _remoteImage == null) {
      setState(() {
        _remoteLoading = true;
        if (!quiet) failure = null;
      });
    }
    try {
      final res = await host.apiQuiet('preview.capture', {
        'instance': instance,
      });
      if (!mounted ||
          host.local ||
          !host.connected ||
          host.state['target'] != target ||
          host.state['instance'] != instance ||
          requestGen != _remoteGeneration) {
        return;
      }
      Uint8List? decoded;
      String? capturedAt;
      if (res is Map) {
        final rawImage = res['image'];
        if (rawImage is String && rawImage.isNotEmpty) {
          final comma = rawImage.indexOf(',');
          final payload = comma >= 0 ? rawImage.substring(comma + 1) : rawImage;
          decoded = base64Decode(payload.trim());
        }
        final rawTime = res['capturedAt'];
        if (rawTime is String && rawTime.isNotEmpty) {
          capturedAt = rawTime;
        }
      }
      setState(() {
        if (decoded != null && decoded.isNotEmpty) {
          _remoteImage = decoded;
          _remoteCapturedAt = capturedAt;
        }
        failure = null;
      });
    } catch (e) {
      if (!mounted ||
          host.local ||
          host.state['target'] != target ||
          host.state['instance'] != instance ||
          requestGen != _remoteGeneration) {
        return;
      }
      if (!quiet) {
        setState(() => failure = '$e');
      }
    } finally {
      if (requestGen == _remoteGeneration) {
        _remoteInFlight = false;
        if (mounted && _remoteLoading) {
          setState(() => _remoteLoading = false);
        }
      }
    }
  }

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
              title: '选择游戏版本',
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
                  child: const Text('取消'),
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
            _showTip('游戏已在虚拟屏打开');
          case 'loginOnPrimary':
            _showTip('游戏授权正在主屏进行');
          default:
            _showTip('已发起启动，请查看虚拟屏画面');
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
        _showTip('已关闭游戏');
      }
    } catch (error) {
      _showTip(_errorMessage(error), isError: true);
    }
  }

  Future<void> _confirmStopGame() => p.showFloatingDialog<void>(
    context: context,
    child: Builder(
      builder: (dialogContext) => p.AlertDialog(
        title: '关闭游戏？',
        child: const Text('将关闭游戏窗口，等待收尾后关闭虚拟屏。正在下载或解包时，请等待完成后再关闭。'),
        actions: [
          AppTextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_confirmForceStop());
            },
            child: const Text('强制结束…'),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          AppTextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_stopGameAndDisplay());
            },
            child: const Text('正常退出'),
          ),
        ],
        destructive: true,
      ),
    ),
  );

  Future<void> _confirmForceStop() => p.showFloatingDialog<void>(
    context: context,
    child: Builder(
      builder: (dialogContext) => p.AlertDialog(
        title: '强制结束游戏？',
        child: const Text('仅在游戏卡死时使用。正在下载或解包资源时，请等待完成。'),
        destructive: true,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          AppTextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_stopGameAndDisplay(force: true));
            },
            child: const Text('强制结束'),
          ),
        ],
      ),
    ),
  );

  Future<void> _runToolTask(String taskKey, String label) async {
    final instance = host.state['instance'];
    if (!host.connected || instance == null) {
      _showTip('请先等待 AzurPilot 服务连接', isError: true);
      return;
    }
    try {
      await host.api('tasks.run', {'instance': instance, 'task': taskKey});
      if (mounted) _showTip('已触发：$label');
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

  String _formatCapturedAt(String raw) {
    final normalized = raw.replaceFirst('T', ' ');
    final dot = normalized.indexOf('.');
    return dot > 0 ? normalized.substring(0, dot) : normalized;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context, host.state['localeTag'] as String?);
    final cs = p.Theme.of(context).colorScheme;
    if (!host.local) {
      return _buildRemoteScaffold(context, l10n, cs);
    }

    final ready = device['ready'] == true;
    final currentMode =
        '${device['mode'] ?? device['savedMode'] ?? 'VIRTUAL_DISPLAY'}';
    final isVirtualDisplay = currentMode == 'VIRTUAL_DISPLAY';
    final rawW = dataNumber(device['width']).toInt();
    final rawH = dataNumber(device['height']).toInt();
    final devW = rawW > 0 && rawW <= 16384 ? rawW : 1280;
    final devH = rawH > 0 && rawH <= 16384 ? rawH : 720;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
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

  Widget _buildRemoteScaffold(
    BuildContext context,
    L10n l10n,
    p.ColorScheme cs,
  ) {
    final instance = host.state['instance'];
    final canRefresh = host.connected && instance != null && !_remoteLoading;

    return fl.Scaffold(
      title: '设备控制',
      isLoading: _remoteLoading && _remoteImage == null,
      actions: [
        if (host.connected && instance != null)
          AppIconButton(
            tooltip: l10n.tr('refresh'),
            onPressed: canRefresh ? () => unawaited(_captureRemote()) : null,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
      ],
      body: ListView(
        padding: fl.pageListPadding(context),
        children: [
          p.Card(
            inert: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(Icons.visibility_outlined, size: 20, color: cs.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${l10n.tr('remote_prefix')} · ${host.state['name'] ?? '远程设备'}',
                        style: p.AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '远程连接仅支持画面预览，触控控制请在宿主设备使用',
                        style: p.AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          p.generateSection(
            title: '远程画面预览',
            items: [
              fl.ListItem(
                title: Text(instance != null ? '当前实例：$instance' : '未选择实例'),
                subtitle: Text(
                  _remoteCapturedAt != null
                      ? '更新于 ${_formatCapturedAt(_remoteCapturedAt!)}'
                      : (host.connected ? '运行任务时自动回传最近截图' : '等待远程连接恢复…'),
                ),
                trailing: DashChip(
                  label: !host.connected
                      ? '未连接'
                      : _remoteImage != null
                      ? '预览中'
                      : '等待画面',
                  tone: !host.connected
                      ? DashChipTone.idle
                      : _remoteImage != null
                      ? DashChipTone.ok
                      : DashChipTone.warn,
                  dot: host.connected,
                ),
              ),
              fl.ListItem.toggle(
                title: const Text('自动刷新预览'),
                subtitle: const Text('每 3 秒通过 preview.capture 拉取最新帧'),
                value: _remoteAutoPoll,
                onChanged: (next) {
                  setState(() => _remoteAutoPoll = next);
                  _syncRemotePolling();
                },
              ),
              fl.ListItem(
                title: const Text('立即刷新画面'),
                trailing: Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: canRefresh ? cs.primary : cs.onSurfaceVariant,
                ),
                onTap: canRefresh ? () => unawaited(_captureRemote()) : null,
              ),
            ],
            footer: failure,
          ),
          p.Card(
            inert: true,
            padding: const EdgeInsets.all(10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: _remoteImage != null
                    ? Image.memory(
                        _remoteImage!,
                        gaplessPlayback: true,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Center(child: Text('画面解码失败，请刷新')),
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.monitor_rounded,
                                size: 32,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                !host.connected
                                    ? '远程设备未连接，请先检查连接状态'
                                    : instance == null
                                    ? '请先在概览或配置中选择实例'
                                    : '暂无预览画面，宿主运行任务后将在此显示',
                                textAlign: TextAlign.center,
                                style: p.AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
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

  Widget _buildSideIconBar(
    BuildContext context,
    p.ColorScheme cs, {
    required bool ready,
  }) {
    return SizedBox(
      width: 44,
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconButton(
                tooltip: '启动游戏',
                onPressed: _launchingGame
                    ? null
                    : () => unawaited(_launchGame()),
                icon: Icon(
                  Icons.play_arrow_rounded,
                  size: 22,
                  color: cs.primary,
                ),
              ),
              AppIconButton(
                tooltip: device['loginOnPrimary'] == true ? '返回虚拟屏' : '在主屏登录',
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
              if (ready)
                AppIconButton(
                  tooltip: '关闭游戏',
                  onPressed: _launchingGame
                      ? null
                      : () => unawaited(_confirmStopGame()),
                  icon: Icon(Icons.stop_rounded, size: 22, color: cs.error),
                ),
              const SizedBox(height: 8),
              AppIconButton(
                tooltip: '半自动点击',
                onPressed: () => unawaited(_runToolTask('SemiAuto', '半自动点击')),
                icon: const Icon(Icons.touch_app_outlined, size: 20),
              ),
              const SizedBox(height: 8),
              AppIconButton(
                tooltip: '活动剧情',
                onPressed: () => unawaited(_runToolTask('EventStory', '活动剧情')),
                icon: const Icon(Icons.auto_stories_outlined, size: 20),
              ),
            ],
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
    final aspect = (devW > 0 && devH > 0) ? devW / devH : 16 / 9;
    final hasFeed =
        isVirtualDisplay && ((ready && texture != null) || image != null);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: aspect,
        child: !isVirtualDisplay
            ? p.Card(
                inert: true,
                fill: DashColors.of(context).tone,
                padding: const EdgeInsets.all(20),
                child: Center(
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
                        '当前为主屏无障碍模式，任务直接在手机主屏运行',
                        textAlign: TextAlign.center,
                        style: p.AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            : !hasFeed
            ? p.Card(
                inert: true,
                fill: DashColors.of(context).tone,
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
                          ready ? '虚拟屏已就绪，等待游戏画面' : '游戏未启动，点击下方启动游戏与虚拟屏',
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
                            AppFilledButton(
                              onPressed: _launchingGame
                                  ? null
                                  : () => unawaited(_launchGame()),
                              child: const Text('启动游戏'),
                            ),
                            if (ready)
                              AppOutlinedButton(
                                onPressed: () => unawaited(capture()),
                                child: const Text('刷新画面'),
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
                  onPointerDown: !ready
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
                  onPointerMove: (event) {
                    if (event.pointer != _activePointer) return;
                    if (!_dragStarted) {
                      if (!ready || _pointerOrigin == null) return;
                      if ((event.localPosition - _pointerOrigin!).distance <=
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
                  onPointerUp: (event) {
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
                      unawaited(host.command('click', {'x': pt.x, 'y': pt.y}));
                    }
                  },
                  onPointerCancel: (event) {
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
                  child: (ready && texture != null)
                      ? Texture(textureId: texture!)
                      : Image.memory(
                          image!,
                          gaplessPlayback: true,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Center(child: Text('画面暂不可用，请刷新')),
                        ),
                ),
              ),
      ),
    );
  }
}
