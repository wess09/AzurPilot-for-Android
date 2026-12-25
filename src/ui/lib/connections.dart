import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'host.dart';
import 'l10n.dart';
import 'data.dart';
import 'widgets.dart';
import 'press_buttons.dart';

/// 连接和扫码共用 Core 会话；临时隧道不会成为持久配置。
/// Connections and QR pairing share the Core session and persist stable identities only.
class Connections extends StatefulWidget {
  const Connections({super.key, required this.host});
  final Host host;
  @override
  State<Connections> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<Connections> {
  Future<void> scan() async {
    final granted = await Host.channel.invokeMethod<bool>('camera.permission');
    if (!mounted || granted != true) return;
    await Navigator.of(context).push(
      p.CardPageRoute<void>(builder: (_) => PairingScanner(host: widget.host)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.host,
    builder: (context, _) => _panel(context),
  );

  Widget _panel(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    return Panel(
      icon: Icons.hub_outlined,
      title: l10n.connectionsTitle,
      trailing: StatusBadge(
        label: widget.host.connected
            ? l10n.overviewConnected
            : l10n.notConnectedShort,
        active: widget.host.connected,
        dot: true,
      ),
      children: [
        BentoTile(
          child: Row(
            children: [
              IconBadge(
                icon: widget.host.local
                    ? Icons.smartphone_rounded
                    : Icons.cloud_done_rounded,
                color: widget.host.connected ? cs.primary : cs.outline,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.host.local
                          ? l10n.localDevice
                          : '${widget.host.state['name'] ?? l10n.localDevice}',
                      style: p.AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.transportLabel(widget.host.transport) ?? l10n.connectionsHint,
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
        if (widget.host.state['connectionError'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${widget.host.state['connectionError']}',
              style: TextStyle(color: cs.error, fontSize: 12.5),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            AppFilledButton(
              onPressed: widget.host.state['busy'] == true ? null : scan,
              child: Text(l10n.scanPairQr),
            ),
            if (!widget.host.local) action(widget.host, l10n.backToLocal, 'connectLocal'),
            AppOutlinedButton(
              onPressed: widget.host.state['busy'] == true
                  ? null
                  : () => widget.host.command('reconnect'),
              child: Text(l10n.reconnect),
            ),
          ],
        ),
        for (final target in dataRecords(
          widget.host.state['targets'],
        ).where((item) => item['id'] is String)) ...[
          const SizedBox(height: 12),
          BentoTile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${target['name']}',
                        style: p.AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                    ),
                    if (target['active'] == true)
                      StatusBadge(label: l10n.connectedNow, active: true, dot: true),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    AppOutlinedButton(
                      onPressed: widget.host.state['busy'] == true
                          ? null
                          : () => widget.host.command('connectSaved', {
                              'id': target['id'],
                            }),
                      child: Text(l10n.connectDevice),
                    ),
                    AppTextButton(
                      onPressed: widget.host.state['busy'] == true
                          ? null
                          : () => widget.host.command('forgetTarget', {
                              'id': target['id'],
                            }),
                      child: Text(l10n.removeLocalRecord),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class PairingScanner extends StatefulWidget {
  const PairingScanner({super.key, required this.host});
  final Host host;
  @override
  State<PairingScanner> createState() => _PairingScannerState();
}

class _PairingScannerState extends State<PairingScanner>
    with TickerProviderStateMixin {
  static const _appleWhite = Color(0xFFFFFFFF);
  static const _appleBlue = Color(0xFF007AFF);
  static const _appleRed = Color(0xFFFF3B30);

  StreamSubscription<QrDetection>? subscription;
  late final AnimationController _enterController;
  late final AnimationController _breatheController;
  late final AnimationController _sequenceController;
  late final AnimationController _shakeController;
  QrDetection? _detection;
  bool busy = false;
  bool torchOn = false;
  String? failure;
  int generation = 0;
  double _zoom = 1.0;
  double _pinchBaseZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 4.0;
  int _lastZoomSentMs = 0;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..forward();
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat(reverse: true);
    _sequenceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    unawaited(_loadCameraRanges());

    subscription = widget.host.qrDetections.listen((detection) async {
      if (busy || !mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _detection = detection;
        busy = true;
        failure = null;
      });
      _breatheController.stop();
      // 必须等整套框选 -> 移至中央 -> 白色方圆融化 -> 解析动画播完后再退出页面
      final animFuture = _sequenceController.forward(from: 0).orCancel.catchError((_) {});
      try {
        await Future.wait([
          widget.host.call('pairQr', {'payload': detection.payload}),
          animFuture,
        ]);
        if (mounted) {
          await Future<void>.delayed(const Duration(milliseconds: 140));
          if (mounted) Navigator.of(context).pop();
        }
      } catch (error) {
        await animFuture;
        if (mounted) {
          unawaited(HapticFeedback.heavyImpact());
          setState(() {
            busy = false;
            failure = '$error';
          });
          unawaited(_shakeController.forward(from: 0));
        }
      }
    });
  }

  @override
  void dispose() {
    unawaited(subscription?.cancel());
    _enterController.dispose();
    _breatheController.dispose();
    _sequenceController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _loadCameraRanges() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    try {
      final res = await Host.channel.invokeMethod<Map<Object?, Object?>>(
        'camera.zoomRange',
      );
      if (mounted && res != null) {
        setState(() {
          _minZoom = (res['min'] as num?)?.toDouble() ?? 1.0;
          _maxZoom = (res['max'] as num?)?.toDouble() ?? 4.0;
          _zoom = (res['current'] as num?)?.toDouble() ?? 1.0;
        });
      }
    } catch (_) {}
  }

  Future<void> _applyZoom(double target, {bool throttle = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (throttle && now - _lastZoomSentMs < 32) return;
    _lastZoomSentMs = now;
    final clamped = target.clamp(_minZoom, _maxZoom);
    if (mounted) setState(() => _zoom = clamped);
    try {
      final actual = await Host.channel.invokeMethod<double>(
        'camera.zoom',
        clamped,
      );
      if (mounted && actual != null) {
        setState(() => _zoom = actual);
      }
    } catch (_) {}
  }

  Future<void> _handleTapFocus(TapUpDetails details, Size viewport) async {
    if (_detection != null || viewport.isEmpty) return;
    final pos = details.localPosition;
    try {
      await Host.channel.invokeMethod<bool>('camera.focus', {
        'x': (pos.dx / viewport.width).clamp(0.0, 1.0),
        'y': (pos.dy / viewport.height).clamp(0.0, 1.0),
      });
    } catch (_) {}
  }

  Future<void> _toggleTorch() async {
    unawaited(HapticFeedback.selectionClick());
    final next = !torchOn;
    try {
      final applied = await Host.channel.invokeMethod<bool>(
        'camera.torch',
        next,
      );
      if (mounted && applied != null) {
        setState(() => torchOn = applied);
      }
    } catch (_) {
      // 设备无闪光灯或相机未就绪时静默忽略。
    }
  }

  void _rescan() {
    unawaited(HapticFeedback.selectionClick());
    _sequenceController.reset();
    setState(() {
      generation++;
      _detection = null;
      failure = null;
      torchOn = false;
      _zoom = 1.0;
    });
    unawaited(_loadCameraRanges());
    if (!_breatheController.isAnimating) {
      unawaited(_breatheController.repeat(reverse: true));
    }
  }

  Rect _resolveStartRect(Size viewport, Rect idleRect) {
    final det = _detection;
    if (det == null || !det.hasBounds) return idleRect;
    final raw = Rect.fromLTRB(
      det.left! * viewport.width,
      det.top! * viewport.height,
      det.right! * viewport.width,
      det.bottom! * viewport.height,
    );
    final side = math.max(raw.width, raw.height).clamp(48.0, idleRect.width * 1.15);
    return Rect.fromCenter(center: raw.center, width: side, height: side);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          decoration: TextDecoration.none,
        ),
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: LayoutBuilder(
          builder: (context, constraints) {
            final viewport = constraints.biggest;
            final idleSize = math
                .min(viewport.width * 0.46, 184.0)
                .clamp(150.0, 184.0);
            final centerCardSize = math
                .min(viewport.width * 0.36, 148.0)
                .clamp(124.0, 148.0);
            final centerX = viewport.width / 2;
            final centerY = viewport.height * 0.45;
            final idleRect = Rect.fromCenter(
              center: Offset(centerX, centerY),
              width: idleSize,
              height: idleSize,
            );
            final targetRect = Rect.fromCenter(
              center: Offset(centerX, centerY),
              width: centerCardSize,
              height: centerCardSize,
            );

            return AnimatedBuilder(
              animation: Listenable.merge([
                _enterController,
                _breatheController,
                _sequenceController,
                _shakeController,
              ]),
              builder: (context, _) {
                final enterT = Curves.easeOutBack.transform(
                  _enterController.value,
                );
                final enterFade = Curves.easeOut.transform(
                  _enterController.value,
                );
                final breatheT = Curves.easeInOutSine.transform(
                  _breatheController.value,
                );
                final shakeOffset = _shakeController.isAnimating
                    ? math.sin(_shakeController.value * math.pi * 4) *
                          (1.0 - _shakeController.value) *
                          12.0
                    : 0.0;

                final hasDetection = _detection != null;
                final seq = _sequenceController.value;

                // 四阶段进度：
                // 0.00..0.28: 白色四角标线从待扫框飞向二维码原位并框住，背景开始虚化
                // 0.28..0.60: 二维码实体卡片 + 白色标线飞移到屏幕正中央，标线渐隐
                // 0.60..0.90: 白色像素块随机铺满二维码，并圆角形变为 Apple 白色方圆形
                // 0.86..1.00: 白色方圆形中央弹出解析指示器
                final lockT = Curves.easeOutCubic.transform(
                  (seq / 0.28).clamp(0.0, 1.0),
                );
                final glideT = Curves.easeInOutCubic.transform(
                  ((seq - 0.28) / 0.32).clamp(0.0, 1.0),
                );
                final morphT = Curves.easeInOut.transform(
                  ((seq - 0.60) / 0.30).clamp(0.0, 1.0),
                );
                final iconPopT = Curves.easeOutBack.transform(
                  ((seq - 0.86) / 0.14).clamp(0.0, 1.0),
                );
                final blurProgress = (seq / 0.55).clamp(0.0, 1.0);

                final Rect activeRect;
                final double activeAngle;
                final double bracketOpacity;
                final double cardRadius;

                if (!hasDetection) {
                  final s = (1.12 - 0.12 * enterT) * (1.0 + 0.10 * breatheT);
                  activeRect = Rect.fromCenter(
                    center: Offset(centerX, centerY),
                    width: idleSize * s,
                    height: idleSize * s,
                  );
                  activeAngle = 0.0;
                  bracketOpacity = enterFade * (0.76 + 0.24 * breatheT);
                  cardRadius = 4.0;
                } else {
                  final startRect = _resolveStartRect(viewport, idleRect);
                  final detAngle = _detection?.angle ?? 0.0;
                  if (seq < 0.28) {
                    activeRect = Rect.lerp(idleRect, startRect, lockT)!;
                    activeAngle = detAngle * lockT;
                    bracketOpacity = 1.0;
                  } else {
                    activeRect = Rect.lerp(startRect, targetRect, glideT)!
                        .shift(Offset(shakeOffset, 0));
                    // 飞向中心的同时从倾斜角度平滑回正到 0
                    activeAngle = detAngle * (1.0 - glideT);
                    // 到达中心时标线渐隐消散
                    bracketOpacity = (1.0 - ((seq - 0.42) / 0.18).clamp(0.0, 1.0));
                  }
                  // 形变为 Apple Squircle（约占边长的 24% 圆角）
                  cardRadius = 4.0 + (centerCardSize * 0.24 - 4.0) * morphT;
                }

                return GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onScaleStart: (_) => _pinchBaseZoom = _zoom,
                  onScaleUpdate: (details) {
                    if (hasDetection ||
                        details.pointerCount < 2 ||
                        (details.scale - 1.0).abs() < 0.01) {
                      return;
                    }
                    unawaited(
                      _applyZoom(
                        _pinchBaseZoom * details.scale,
                        throttle: true,
                      ),
                    );
                  },
                  onTapUp: (details) =>
                      unawaited(_handleTapFocus(details, viewport)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // 1. 全屏纯净相机预览（待扫时无遮罩、无暗角）
                      AndroidView(
                        key: ValueKey(generation),
                        viewType: 'azurpilot/qr',
                      ),

                    // 2. 识别后背景渐进毛玻璃虚化
                    if (hasDetection && blurProgress > 0.01)
                      IgnorePointer(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: 24 * blurProgress,
                            sigmaY: 24 * blurProgress,
                          ),
                          child: ColoredBox(
                            color: Color.fromRGBO(0, 0, 0, 0.22 * blurProgress),
                          ),
                        ),
                      ),

                    // 3. 被框住并飞向中央、像素块形变为白色方圆形的二维码卡片
                    if (hasDetection && seq >= 0.14)
                      Positioned.fromRect(
                        rect: activeRect,
                        child: IgnorePointer(
                          child: Transform.rotate(
                            angle: activeAngle,
                            child: Opacity(
                              opacity: ((seq - 0.14) / 0.12).clamp(0.0, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    cardRadius,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color.fromRGBO(
                                        255,
                                        255,
                                        255,
                                        0.28 * (1.0 - morphT),
                                      ),
                                      blurRadius: 18,
                                      spreadRadius: 1,
                                    ),
                                    BoxShadow(
                                      color: Color.fromRGBO(
                                        0,
                                        0,
                                        0,
                                        0.32 * blurProgress,
                                      ),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    cardRadius,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (_detection?.image != null)
                                        Image.memory(
                                          _detection!.image!,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        )
                                      else
                                        const ColoredBox(
                                          color: Color(0xFFE5E5EA),
                                        ),
                                      // 白色像素块随机铺满二维码
                                      if (morphT > 0.001)
                                        CustomPaint(
                                          painter: _QrTileMorphPainter(
                                            progress: morphT,
                                          ),
                                        ),
                                      // 白色方圆形中央弹出解析指示器 / 失败图标
                                      if (iconPopT > 0.01)
                                        Center(
                                          child: Transform.scale(
                                            scale: iconPopT,
                                            child: busy
                                                ? const p.ActivityIndicator(
                                                    size: 32,
                                                    color: _appleBlue,
                                                  )
                                                : const Icon(
                                                    Icons.error_outline_rounded,
                                                    size: 40,
                                                    color: _appleRed,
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

                    // 4. Apple 风格纯白圆角四角标线（待扫呼吸 -> 飞去倾斜框住二维码 -> 飞回中心回正渐隐）
                    if (bracketOpacity > 0.01)
                      Positioned.fromRect(
                        rect: activeRect.inflate(6),
                        child: IgnorePointer(
                          child: Transform.rotate(
                            angle: activeAngle,
                            child: Opacity(
                              opacity: bracketOpacity,
                              child: CustomPaint(
                                painter: _CornerBracketsPainter(
                                  color: _appleWhite,
                                  cornerRadius: 22.0,
                                  strokeWidth: 4.0,
                                  armLength: (activeRect.width * 0.19).clamp(
                                    16.0,
                                    28.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 5. 顶部毛玻璃提示胶囊与关闭按钮（还原 iOS Code Scanner 顶部胶囊）
                    Positioned(
                      left: 16,
                      right: 16,
                      top: 0,
                      child: Opacity(
                        opacity: enterFade,
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    _FrostedCircleButton(
                                      icon: Icons.close_rounded,
                                      semanticsLabel: l10n.back,
                                      onTap: () => Navigator.of(context).pop(),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Center(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            failure != null ? 16 : 999,
                                          ),
                                          child: BackdropFilter(
                                            filter: ImageFilter.blur(
                                              sigmaX: 22,
                                              sigmaY: 22,
                                            ),
                                            child: AnimatedSize(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 9,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: failure != null
                                                      ? const Color(0x993A1214)
                                                      : const Color(0x7A1C1C1E),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        failure != null
                                                            ? 16
                                                            : 999,
                                                      ),
                                                  border: Border.all(
                                                    color: failure != null
                                                        ? const Color(
                                                            0x66FF453A,
                                                          )
                                                        : const Color(
                                                            0x26FFFFFF,
                                                          ),
                                                    width: 0.6,
                                                  ),
                                                ),
                                                child: Text(
                                                  failure ??
                                                      (busy
                                                          ? l10n.pairingNow
                                                          : l10n.scanPairQrTitle),
                                                  textAlign: TextAlign.center,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Color(0xF5FFFFFF),
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w500,
                                                    letterSpacing: -0.1,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 50),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 6. 失败时的重扫按钮
                    if (failure != null)
                      Positioned(
                        left: 28,
                        right: 28,
                        top: targetRect.bottom + 26,
                        child: Center(
                          child: _ApplePillButton(
                            label: l10n.rescan,
                            onTap: _rescan,
                          ),
                        ),
                      ),

                    // 7. 底部变焦倍率胶囊 + 手电筒毛玻璃圆钮
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Opacity(
                        opacity: enterFade * (hasDetection ? 0.0 : 1.0),
                        child: IgnorePointer(
                          ignoring: hasDetection,
                          child: SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _ZoomSelectorPill(
                                    zoom: _zoom,
                                    minZoom: _minZoom,
                                    maxZoom: _maxZoom,
                                    onSelect: (z) {
                                      unawaited(HapticFeedback.selectionClick());
                                      unawaited(_applyZoom(z));
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  _FrostedCircleButton(
                                    size: 54,
                                    iconSize: 24,
                                    active: torchOn,
                                    icon: torchOn
                                        ? Icons.flashlight_on_rounded
                                        : Icons.flashlight_off_rounded,
                                    onTap: _toggleTorch,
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
              },
            );
          },
        ),
      ),
      ),
    );
  }
}

/// 模仿 Apple 扫码器：白色像素方块随机从各处铺满二维码，将其融合成纯白方圆形。
class _QrTileMorphPainter extends CustomPainter {
  const _QrTileMorphPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 7;
    final cellW = size.width / grid;
    final cellH = size.height / grid;
    final paint = Paint()..color = const Color(0xFFFFFFFF);

    for (var row = 0; row < grid; row++) {
      for (var col = 0; col < grid; col++) {
        // 确定性伪随机 + 从左下向右上轻微推进的阈值
        final hash = ((row * 31 + col * 17 + row * col * 7) % 23) / 23.0;
        final wave = ((grid - 1 - row) + (grid - 1 - col)) / (2.0 * (grid - 1));
        final threshold = (hash * 0.55 + wave * 0.25);
        final localT = ((progress - threshold) / 0.22).clamp(0.0, 1.0);
        if (localT <= 0.0) continue;
        final eased = Curves.easeOutCubic.transform(localT);
        final cx = (col + 0.5) * cellW;
        final cy = (row + 0.5) * cellH;
        // 轻微多画 0.6px 消除相邻像素块之间的抗锯齿细缝
        final w = (cellW + 0.6) * eased;
        final h = (cellH + 0.6) * eased;
        canvas.drawRect(
          Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrTileMorphPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 绘制平滑圆角四角取景标线。
class _CornerBracketsPainter extends CustomPainter {
  const _CornerBracketsPainter({
    required this.color,
    required this.cornerRadius,
    required this.strokeWidth,
    required this.armLength,
  });

  final Color color;
  final double cornerRadius;
  final double strokeWidth;
  final double armLength;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final r = cornerRadius;
    final a = armLength;
    final w = size.width;
    final h = size.height;

    final path = Path()
      // 左上角
      ..moveTo(0, a)
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..lineTo(a, 0)
      // 右上角
      ..moveTo(w - a, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, a)
      // 右下角
      ..moveTo(w, h - a)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(w - a, h)
      // 左下角
      ..moveTo(a, h)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, h - a);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.cornerRadius != cornerRadius ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.armLength != armLength;
}

class _FrostedCircleButton extends StatefulWidget {
  const _FrostedCircleButton({
    required this.icon,
    required this.onTap,
    this.size = 40,
    this.iconSize = 20,
    this.active = false,
    this.semanticsLabel,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final bool active;
  final String? semanticsLabel;

  @override
  State<_FrostedCircleButton> createState() => _FrostedCircleButtonState();
}

class _FrostedCircleButtonState extends State<_FrostedCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticsLabel,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.91 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.active
                      ? const Color(0xF2FFFFFF)
                      : (_pressed
                            ? const Color(0x882C2C2E)
                            : const Color(0x661C1C1E)),
                  border: Border.all(
                    color: widget.active
                        ? const Color(0xFFFFFFFF)
                        : const Color(0x33FFFFFF),
                    width: 0.6,
                  ),
                ),
                child: Icon(
                  widget.icon,
                  size: widget.iconSize,
                  color: widget.active
                      ? const Color(0xFF000000)
                      : const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ApplePillButton extends StatefulWidget {
  const _ApplePillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_ApplePillButton> createState() => _ApplePillButtonState();
}

class _ApplePillButtonState extends State<_ApplePillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
          decoration: BoxDecoration(
            color: _pressed
                ? const Color(0xFFD8D8DC)
                : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Color(0xFF000000),
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS 相机风格的底部变焦倍率选择器（自动适配超广角/主摄/长焦倍率）。
class _ZoomSelectorPill extends StatelessWidget {
  const _ZoomSelectorPill({
    required this.zoom,
    required this.minZoom,
    required this.maxZoom,
    required this.onSelect,
  });

  final double zoom;
  final double minZoom;
  final double maxZoom;
  final ValueChanged<double> onSelect;

  @override
  Widget build(BuildContext context) {
    final presets = <double>[
      if (minZoom <= 0.75) double.parse(minZoom.toStringAsFixed(1)),
      1.0,
      if (maxZoom >= 2.0) 2.0,
      if (maxZoom >= 3.0) 3.0,
    ];
    // 找距离当前变焦最近的预设档位高亮显示真实倍率
    var nearestIndex = 0;
    var bestDiff = double.infinity;
    for (var i = 0; i < presets.length; i++) {
      final diff = (presets[i] - zoom).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        nearestIndex = i;
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0x661C1C1E),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x26FFFFFF), width: 0.6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < presets.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => onSelect(presets[i]),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 34,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == nearestIndex
                          ? const Color(0x55000000)
                          : const Color(0x00000000),
                    ),
                    child: Text(
                      _formatZoom(i == nearestIndex ? zoom : presets[i], i == nearestIndex),
                      style: TextStyle(
                        color: i == nearestIndex
                            ? const Color(0xFFFFD60A)
                            : const Color(0xCCFFFFFF),
                        fontSize: 11.5,
                        fontWeight: i == nearestIndex
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatZoom(double value, bool selected) {
    final rounded = value.toStringAsFixed(1);
    final clean = rounded.endsWith('.0')
        ? rounded.substring(0, rounded.length - 2)
        : rounded;
    return selected ? '${clean}x' : clean;
  }
}
