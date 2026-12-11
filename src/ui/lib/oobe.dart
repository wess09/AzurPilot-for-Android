import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'app_font.dart';
import 'embedded_shizuku.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';
import 'widgets.dart';

/// OS3.0.305.0 圆角视图启动弹簧（497ms）。
class _OobeWelcomeEasing extends Curve {
  const _OobeWelcomeEasing();

  @override
  double transformInternal(double t) {
    if (t >= 1.0) return 1.0;
    const damping = 0.95;
    const omega = 2.0 * math.pi / 0.39;
    final decay = -damping * omega;
    final frequency = omega * math.sqrt(1.0 - damping * damping);
    final seconds = 0.497 * t;
    return (1.0 +
            math.exp(decay * seconds) *
                (-math.cos(frequency * seconds) +
                    decay / frequency * math.sin(frequency * seconds)))
        .clamp(0.0, 1.0);
  }
}

/// 临界阻尼标准阶跃响应（875ms，无回弹），对齐 OS3 整页滑动。
class _HyperOsPageEasing extends Curve {
  const _HyperOsPageEasing();

  @override
  double transformInternal(double t) {
    final time = t * 9.24;
    final end = 1.0 - 10.24 * math.exp(-9.24);
    return ((1.0 - (1.0 + time) * math.exp(-time)) / end).clamp(0.0, 1.0);
  }
}

/// 原版 HyperOS 3 风格七步激活引导（OOBE）：
/// 欢迎入场 -> 语言 -> 使用须知 -> 外观与偏好 -> 运行权限 -> 快速上手 -> 准备就绪。
class OobeWizard extends StatefulWidget {
  const OobeWizard({super.key, required this.host, this.onDismiss});
  final Host host;
  final VoidCallback? onDismiss;

  @override
  State<OobeWizard> createState() => _OobeWizardState();
}

class _OobeWizardState extends State<OobeWizard> with TickerProviderStateMixin {
  static const int _stepCount = 7;
  static const _welcomeRevealDuration = Duration(milliseconds: 497);
  static const _welcomeOverlayDuration = Duration(milliseconds: 600);
  static const _pageSlideDuration = Duration(milliseconds: 875);
  static const _glyphAssets = <String, String>{
    'language': 'assets/resources/oobe_os3_language.json',
    'terms': 'assets/resources/oobe_os3_terms.json',
    'settings': 'assets/resources/oobe_os3_settings.json',
    'password': 'assets/resources/oobe_os3_password.json',
    'tour': 'assets/resources/oobe_tour.json',
  };

  int step = 0;
  int _previousStep = 0;
  bool _forward = true;
  bool communityAck = false;
  String legalDoc = 'terms';
  String legalContent = '';
  bool loadingLegal = false;
  String _selectedPrivilege = 'SHIZUKU';
  bool _granting = false;

  final GlobalKey _welcomeNextKey = GlobalKey();
  Rect? _welcomeNextBounds;

  late final AnimationController _bgTimeController;
  late final AnimationController _welcomeEntranceController;
  late final AnimationController _revealController;
  late final AnimationController _overlayController;
  late final AnimationController _pageSlideController;
  final _glyphCompositions = <String, LottieComposition>{};
  final _glyphControllers = <String, AnimationController>{};
  final _glyphCompleteProgress = <String, double>{};

  /// 每页各自的滚动位置；内容超出时「下一步」先滚到底。
  /// One scroll position per page so "Next" can reveal the rest first.
  final _pageScrolls = <int, ScrollController>{};
  final _pagesReachedBottom = <int>{};

  late final Animation<double> _brandAlpha;
  late final Animation<double> _brandScale;
  late final Animation<double> _buttonReveal;
  late final Animation<double> _revealAnim;
  late final Animation<double> _overlayAnim;
  late final Animation<double> _pageSlideAnim;

  Host get host => widget.host;

  @override
  void initState() {
    super.initState();
    final device = host.state['device'] as Map?;
    _selectedPrivilege = device?['savedPrivilege'] == 'ROOT' ? 'ROOT' : 'SHIZUKU';
    _bgTimeController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..repeat();

    _welcomeEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1790),
    );
    _brandAlpha = CurvedAnimation(
      parent: _welcomeEntranceController,
      curve: const Interval(60 / 1790, 360 / 1790, curve: Curves.linear),
    );
    _brandScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.5, end: 0.95).chain(
          CurveTween(curve: _SineOutCurve()),
        ),
        weight: 440,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.95, end: 1.0).chain(
          CurveTween(curve: Curves.easeOutCubic),
        ),
        weight: 700,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 650,
      ),
    ]).animate(_welcomeEntranceController);
    _buttonReveal = CurvedAnimation(
      parent: _welcomeEntranceController,
      curve: const Interval(1340 / 1790, 1.0, curve: Curves.easeOutCubic),
    );
    _welcomeEntranceController.forward();

    _revealController = AnimationController(
      vsync: this,
      duration: _welcomeRevealDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && step > 0) {
          _bgTimeController.stop();
          _startActiveGlyph();
        } else if (!_bgTimeController.isAnimating) {
          _bgTimeController.repeat();
        }
      });
    _revealAnim = CurvedAnimation(
      parent: _revealController,
      curve: const _OobeWelcomeEasing(),
    );

    _overlayController = AnimationController(
      vsync: this,
      duration: _welcomeOverlayDuration,
    );
    _overlayAnim = CurvedAnimation(
      parent: _overlayController,
      curve: Curves.easeInOut,
    );

    _pageSlideController = AnimationController(
      vsync: this,
      duration: _pageSlideDuration,
      value: 1.0,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _startActiveGlyph();
      });
    _pageSlideAnim = CurvedAnimation(
      parent: _pageSlideController,
      curve: const _HyperOsPageEasing(),
    );

    for (final glyph in _glyphAssets.keys) {
      _glyphControllers[glyph] = AnimationController(vsync: this);
      unawaited(_loadGlyph(glyph));
    }
    unawaited(Future.microtask(_loadLegal));
  }

  Future<void> _loadGlyph(String glyph) async {
    try {
      final composition = await AssetLottie(_glyphAssets[glyph]!).load();
      if (!mounted) return;
      final span = composition.durationFrames;
      final complete = span > 0
          ? ((composition.endFrame - 1 - composition.startFrame) / span)
              .clamp(0.0, 1.0)
          : 1.0;
      _glyphCompleteProgress[glyph] = complete;
      setState(() => _glyphCompositions[glyph] = composition);
      _startActiveGlyph();
    } catch (_) {
      // 资源加载失败时保留矢量图标占位，不阻断激活流程。
    }
  }

  void _startActiveGlyph() {
    if (step < 1 || step > 5 ||
        _revealController.isAnimating ||
        _pageSlideController.isAnimating) {
      return;
    }
    final glyph = switch (step) {
      1 => 'language',
      2 => 'terms',
      3 => 'settings',
      4 => 'password',
      _ => 'tour',
    };
    final composition = _glyphCompositions[glyph];
    final controller = _glyphControllers[glyph];
    final complete = _glyphCompleteProgress[glyph] ?? 1.0;
    if (composition != null &&
        controller != null &&
        !controller.isAnimating &&
        controller.value < complete) {
      final remaining = composition.duration * (complete - controller.value);
      controller.animateTo(complete, duration: remaining);
    }
  }

  void _stopGlyphAnimations() {
    for (final controller in _glyphControllers.values) {
      controller.stop();
    }
  }

  @override
  void dispose() {
    for (final controller in _glyphControllers.values) {
      controller.dispose();
    }
    for (final controller in _pageScrolls.values) {
      controller.dispose();
    }
    _bgTimeController.dispose();
    _welcomeEntranceController.dispose();
    _revealController.dispose();
    _overlayController.dispose();
    _pageSlideController.dispose();
    super.dispose();
  }

  Future<void> _loadLegal() async {
    setState(() => loadingLegal = true);
    try {
      final lang = '${host.state['localeTag'] ?? 'zh-CN'}';
      final normalized = lang == 'system' ? 'zh-CN' : lang;
      final text = await host.readLegalDocument(normalized, legalDoc);
      if (mounted) setState(() => legalContent = text);
    } catch (_) {
      if (mounted) setState(() => legalContent = '');
    } finally {
      if (mounted) setState(() => loadingLegal = false);
    }
  }

  Future<void> _finish() async {
    await host.command('setUiPrefs', {
      'oobeCompleted': true,
      'communityNoticeAccepted': true,
    });
  }

  void _captureWelcomeButtonBounds() {
    final box = _welcomeNextKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final offset = box.localToGlobal(Offset.zero);
      _welcomeNextBounds = offset & box.size;
    }
  }

  /// 页面还有没露出来的内容就先滚到底，避免「下一步」跳过下方选项。
  /// Reveals the rest of an overflowing page before advancing.
  bool _revealRestOfPage() {
    if (_pagesReachedBottom.contains(step)) return false;
    final scroll = _pageScrolls[step];
    if (scroll == null || !scroll.hasClients) return false;
    final position = scroll.position;
    if (!position.hasContentDimensions || position.extentAfter <= 1) {
      return false;
    }
    unawaited(
      scroll.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ),
    );
    return true;
  }

  /// 重新进入一页前清除本次阅读进度，避免延迟复位打断拖动。
  /// Resets progress before re-entry so a deferred reset cannot interrupt a drag.
  void _preparePage(int target) {
    final scroll = _pageScrolls[target];
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
    _pagesReachedBottom.remove(target);
  }

  void _next() {
    if (step == 2 && !communityAck) return;
    if (_revealRestOfPage()) return;
    _stopGlyphAnimations();
    if (step == 0) {
      _captureWelcomeButtonBounds();
      _preparePage(1);
      setState(() {
        _previousStep = 0;
        _forward = true;
        step = 1;
      });
      _pageSlideController.value = 1.0;
      _revealController.forward(from: 0.0);
      _overlayController.forward(from: 0.0);
      return;
    }
    if (step < _stepCount - 1) {
      _preparePage(step + 1);
      setState(() {
        _previousStep = step;
        _forward = true;
        step++;
      });
      _pageSlideController.forward(from: 0.0);
    } else {
      unawaited(_finish());
    }
  }

  void _previous() {
    _stopGlyphAnimations();
    if (step == 1) {
      setState(() {
        _previousStep = 1;
        _forward = false;
        step = 0;
      });
      _pageSlideController.value = 1.0;
      _revealController.reverse(from: 1.0);
      _overlayController.value = 0.0;
      return;
    }
    if (step > 1) {
      _preparePage(step - 1);
      setState(() {
        _previousStep = step;
        _forward = false;
        step--;
      });
      _pageSlideController.forward(from: 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final bg = p.Theme.of(context).scaffoldBackgroundColor;

    return DefaultTextStyle.merge(
      style: const TextStyle(decoration: TextDecoration.none),
      child: PopScope(
        canPop: step == 0 && widget.onDismiss != null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && step > 0) {
            _previous();
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final screenSize = constraints.biggest;
            return AnimatedBuilder(
              animation: Listenable.merge([_revealAnim, _overlayAnim]),
              builder: (context, _) {
                final reveal = _revealAnim.value;
                final showWelcome = step == 0 || reveal < 1.0;
                final showPaged = step > 0 || reveal > 0.0;
                final activePagedStep = step > 0 ? step : _previousStep.clamp(1, _stepCount - 1);

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (showWelcome) _buildWelcomeLayer(context, l10n, cs, reveal),
                    if (showPaged)
                      _buildRevealTransformedPagedLayer(
                        context: context,
                        l10n: l10n,
                        cs: cs,
                        bg: bg,
                        screenSize: screenSize,
                        reveal: reveal,
                        overlayFade: 1.0 - _overlayAnim.value,
                        activeStep: activePagedStep,
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildWelcomeLayer(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
    double reveal,
  ) {
    final blurSigma = 20.0 * reveal;
    final isDark = p.Theme.of(context).brightness == Brightness.dark;
    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _bgTimeController,
          builder: (context, _) => CustomPaint(
            painter: _BgEffectPainter(
              elapsedSeconds: _bgTimeController.value * 60.0,
              isDark: isDark,
              surface: cs.surface,
            ),
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final maxH = box.maxHeight;
              final compact = maxH < 320;
              final compactGap = (maxH - 128).clamp(0.0, 24.0);
              final brandY = compact
                  ? ((maxH - 128 - compactGap) / 2).clamp(0.0, maxH)
                  : maxH * 0.40;
              final nextY = compact
                  ? brandY + 58 + compactGap
                  : (maxH * 0.80 - 70).clamp(0.0, maxH - 70);

              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: brandY,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: FadeTransition(
                        opacity: _brandAlpha,
                        child: ScaleTransition(
                          scale: _brandScale,
                          child: AnimatedBuilder(
                            animation: _bgTimeController,
                            builder: (context, _) => _OobeWordmark(
                              elapsedSeconds: _bgTimeController.value * 60.0,
                              isDark: isDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: nextY,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _buttonReveal,
                        builder: (context, _) {
                          final v = _buttonReveal.value;
                          final s = 0.9 + 0.1 * v;
                          return Opacity(
                            opacity: step == 0 ? v : 0.0,
                            child: Transform.scale(
                              scale: s,
                              child: KeyedSubtree(
                                key: _welcomeNextKey,
                                child: _OobeNextButton(
                                  label: l10n.oobeContinue,
                                  enabled: step == 0 && v >= 0.99,
                                  onPressed: _next,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (widget.onDismiss != null)
                    Positioned(
                      top: 12,
                      left: 12,
                      child: AppTextButton(
                        onPressed: widget.onDismiss,
                        child: Text(l10n.close),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (reveal > 0.0)
          IgnorePointer(
            child: ColoredBox(
              color: Color.fromRGBO(0, 0, 0, 0.5 * reveal),
            ),
          ),
      ],
    );

    if (blurSigma > 0.5) {
      content = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: content,
      );
    }
    return content;
  }

  Widget _buildRevealTransformedPagedLayer({
    required BuildContext context,
    required AppLocalizations l10n,
    required p.ColorScheme cs,
    required Color bg,
    required Size screenSize,
    required double reveal,
    required double overlayFade,
    required int activeStep,
  }) {
    final paged = ColoredBox(
      color: bg,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: _pageSlideAnim,
              builder: (context, _) {
                final t = _pageSlideAnim.value;
                final sliding = _pageSlideController.isAnimating &&
                    _previousStep > 0 &&
                    _previousStep != activeStep;
                final incomingDx = sliding
                    ? (_forward ? (1.0 - t) : -(1.0 - t))
                    : 0.0;
                final outgoingDx = sliding ? (_forward ? -t : t) : 0.0;

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (sliding)
                      FractionalTranslation(
                        key: ValueKey(_previousStep),
                        translation: Offset(outgoingDx, 0.0),
                        child: ColoredBox(
                          color: bg,
                          child: _buildPagedStep(context, l10n, cs, _previousStep),
                        ),
                      ),
                    FractionalTranslation(
                      key: ValueKey(activeStep),
                      translation: Offset(incomingDx, 0.0),
                      child: ColoredBox(
                        color: bg,
                        child: _buildPagedStep(context, l10n, cs, activeStep),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (step == 1 && overlayFade > 0.01 && reveal < 1.0)
              IgnorePointer(
                child: ColoredBox(
                  color: bg.withValues(alpha: overlayFade.clamp(0.0, 1.0)),
                ),
              ),
          ],
        ),
      ),
    );

    if (reveal >= 0.999 || _welcomeNextBounds == null || screenSize.isEmpty) {
      return paged;
    }

    final frame = _oobeWelcomeFrame(
      button: _welcomeNextBounds!,
      size: screenSize,
      progress: reveal,
      closing: step == 0,
    );
    final windowAlpha = reveal < 0.2 ? (reveal / 0.2).clamp(0.0, 1.0) : 1.0;

    return Opacity(
      opacity: windowAlpha,
      child: Transform.translate(
        offset: frame.bounds.topLeft,
        child: Transform.scale(
          scale: frame.scale,
          alignment: Alignment.topLeft,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(frame.radius),
            child: SizedBox(
              width: frame.crop.width,
              height: frame.crop.height,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: screenSize.width,
                maxWidth: screenSize.width,
                minHeight: screenSize.height,
                maxHeight: screenSize.height,
                child: paged,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPagedStep(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
    int currentStep,
  ) {
    final canAdvance = currentStep != 2 || communityAck;
    final nextLabel = currentStep == _stepCount - 1 ? l10n.done : l10n.next;

    return SafeArea(
      key: ValueKey('oobe_step_$currentStep'),
      child: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      button: true,
                      label: l10n.back,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _previous,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: CustomPaint(
                              size: const Size(22, 16),
                              painter: _Os3BackArrowPainter(
                                color: cs.onSurface.withValues(alpha: 0.8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Builder(
                  builder: (context) {
                    final body = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildStepHeader(context, l10n, cs, currentStep),
                        const SizedBox(height: 12),
                        switch (currentStep) {
                          1 => _buildLanguageBody(context, l10n, cs),
                          2 => _buildAgreementBody(context, l10n, cs),
                          3 => _buildPreferencesBody(context, l10n, cs),
                          4 => _buildPrivilegedBody(context, l10n, cs),
                          5 => _buildTutorialBody(context, l10n, cs),
                          _ => _buildReadyBody(context, l10n, cs),
                        },
                      ],
                    );
                    final padding = EdgeInsets.fromLTRB(16, 10, 16, 8);
                    // 内容超出可用高度才滚动；不足时不可拖动，避免空滑。
                    // Scrolls only when the content overflows; no idle dragging otherwise.
                    return NotificationListener<ScrollNotification>(
                      onNotification: (event) {
                        if (event.depth == 0 &&
                            currentStep == step &&
                            event.metrics.maxScrollExtent > 0 &&
                            event.metrics.extentAfter <= 1) {
                          _pagesReachedBottom.add(currentStep);
                        }
                        return false;
                      },
                      child: SingleChildScrollView(
                        padding: padding,
                        controller: _pageScrolls.putIfAbsent(
                          currentStep,
                          () => ScrollController(keepScrollOffset: false),
                        ),
                        physics: const ClampingScrollPhysics(),
                        child: body,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                child: Center(
                  child: _OobeNextButton(
                    label: nextLabel,
                    enabled: canAdvance,
                    onPressed: _next,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepHeader(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
    int currentStep,
  ) {
    final (glyph, title) = switch (currentStep) {
      1 => ('language', l10n.oobeLangTitle),
      2 => ('terms', l10n.oobeTermsTitle),
      3 => ('settings', l10n.oobePreferencesTitle),
      4 => ('password', l10n.oobePrivilegeTitle),
      5 => ('tour', l10n.oobeTutorialTitle),
      _ => (null, l10n.oobeReadyTitle),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (glyph != null) ...[
            _OobeHyperOsGlyph(
              glyph: glyph,
              color: cs.primary,
              composition: _glyphCompositions[glyph],
              controller: _glyphControllers[glyph],
            ),
            const SizedBox(height: 8),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 32,
              height: 40 / 32,
              fontWeight: FontWeight.w400,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    final current = '${host.state['localeTag'] ?? 'system'}';
    final cardColor = cs.surfaceContainerLow;
    return Column(
      children: [
        for (final lang in [
          ('system', l10n.oobeFollowSystem),
          ('zh-CN', '简体中文'),
          ('en', 'English'),
          ('ja', '日本語'),
          ('zh-TW', '繁體中文'),
        ]) ...[
          Semantics(
            inMutuallyExclusiveGroup: true,
            selected: current == lang.$1,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => host.command('setUiPrefs', {'localeTag': lang.$1}),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        lang.$2,
                        style: TextStyle(
                          fontSize: 18,
                          height: 24 / 18,
                          fontWeight: FontWeight.w400,
                          color: current == lang.$1 ? cs.primary : cs.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: current == lang.$1
                          ? Center(
                              child: CustomPaint(
                                size: const Size(20, 20),
                                painter: _Os3SelectedPainter(),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _buildAgreementBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        p.generateSection(
          items: [
            fl.ListItem(
              title: Text(l10n.oobeTerms),
              trailing: Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              onTap: () => _openLegalModal(
                context,
                'terms',
                l10n.oobeTerms,
              ),
            ),
            fl.ListItem(
              title: Text(l10n.oobePrivacy),
              trailing: Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              onTap: () => _openLegalModal(
                context,
                'privacy',
                l10n.oobePrivacy,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Semantics(
          checked: communityAck,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => communityAck = !communityAck),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.oobeAgreementAck,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w400,
                      ).copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: communityAck ? cs.primary : null,
                      border: Border.all(
                        color: communityAck ? cs.primary : cs.outline,
                        width: 2,
                      ),
                    ),
                    child: communityAck
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: cs.onPrimary,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openLegalModal(
    BuildContext context,
    String doc,
    String title,
  ) async {
    if (legalDoc != doc || legalContent.isEmpty) {
      legalDoc = doc;
      await _loadLegal();
    }
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    await p.showFloatingDialog<void>(
      context: context,
      child: Builder(
        builder: (ctx) => p.AlertDialog(
          title: title,
          child: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: _buildLegalContent(ctx, l10n),
            ),
          ),
          actions: [
            AppTextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegalContent(BuildContext context, AppLocalizations l10n) {
    if (loadingLegal) {
      return Text(l10n.loading, style: p.AppTextStyle.body.of(context));
    }
    if (legalContent.isEmpty) {
      return Text(l10n.oobeNoLegal, style: p.AppTextStyle.body.of(context));
    }
    return Text(legalContent, style: p.AppTextStyle.body.of(context));
  }

  Widget _buildPreferencesBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    // 主题与镜像都由宿主回推，订阅 state 才能在点击后刷新勾选。
    // Theme and mirrors come back from the host; follow its state to repaint the checks.
    return AnimatedBuilder(
      animation: host,
      builder: (context, _) {
        final themeMode = '${host.state['theme'] ?? 'system'}';
        final mirrorId = '${host.state['mirrorId'] ?? 'direct'}';
        final mirrorChyan = host.state['mirrorChyanEnabled'] == true;
        final hasCdk = host.state['hasMirrorChyanCdk'] == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            p.generateSection(
              title: l10n.oobeThemeMode,
              items: [
                for (final mode in [
                  ('system', l10n.themeSystem),
                  ('light', l10n.themeLight),
                  ('dark', l10n.themeDark),
                ])
                  fl.ListItem(
                    title: Text(mode.$2),
                    trailing: themeMode == mode.$1
                        ? CustomPaint(
                            size: const Size(20, 20),
                            painter: _Os3SelectedPainter(),
                          )
                        : null,
                    onTap: () =>
                        host.command('setUiPrefs', {'theme': mode.$1}),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            p.generateSection(
              title: l10n.oobeMirrorSource,
              items: [
                for (final m in [
                  ('direct', 'GitHub'),
                  ('cnb', l10n.oobeMirrorCnb),
                  ('mirrorchyan', l10n.oobeMirrorChyan),
                ])
                  fl.ListItem(
                    title: Text(m.$2),
                    trailing: (!mirrorChyan && mirrorId == m.$1) ||
                            (mirrorChyan && m.$1 == 'mirrorchyan')
                        ? CustomPaint(
                            size: const Size(20, 20),
                            painter: _Os3SelectedPainter(),
                          )
                        : null,
                    onTap: () => _selectMirror(m.$1, context, l10n),
                  ),
                // 选中 Mirror酱才需要 CDK，就地给出填写入口。
                // The CDK only matters with MirrorChyan selected, so offer it inline.
                if (mirrorChyan)
                  fl.ListItem(
                    title: Text(l10n.oobeMirrorCdk),
                    subtitle: Text(
                      hasCdk
                          ? l10n.oobeMirrorCdkSet
                          : l10n.oobeMirrorCdkUnset,
                    ),
                    onTap: () => _openCdkDialog(context, l10n),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// 切换下载镜像源；选 Mirror酱时顺带补 CDK。
  /// Switches the download mirror, asking for a CDK when MirrorChyan is picked.
  Future<void> _selectMirror(
    String id,
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    if (id == 'mirrorchyan') {
      if (host.state['hasMirrorChyanCdk'] != true) {
        if (context.mounted) await _openCdkDialog(context, l10n);
      } else {
        await host.command('setReleaseSource', {'mirrorChyanEnabled': true});
      }
      return;
    }
    await host.command('setReleaseSource', {
      'mirrorId': id,
      'mirrorChyanEnabled': false,
    });
  }

  /// Mirror酱 CDK 的购买入口。
  /// Where a MirrorChyan CDK is bought.
  static const _mirrorChyanSite =
      'https://mirrorchyan.com/zh/get-start?source=azurpilot_for_android';

  /// 弹出 Mirror酱 CDK 输入框；无 CDK 时框下直接给出领取入口。
  /// Prompts for the MirrorChyan CDK, with the place to get one right below.
  Future<void> _openCdkDialog(BuildContext context, AppLocalizations l10n) async {
    final value = await p.showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: CdkDialog(
        title: l10n.oobeMirrorCdk,
        hintText: l10n.oobeMirrorCdkHint,
        tip: l10n.oobeMirrorCdkTip,
        getLabel: l10n.oobeMirrorCdkGet,
        cancelLabel: l10n.cancel,
        submitLabel: l10n.save,
        onGet: () => unawaited(host.openUrl(_mirrorChyanSite)),
      ),
    );
    if (!mounted || value == null) return;
    await host.command('setReleaseSource', {
      'mirrorChyanEnabled': true,
      'mirrorChyanCdk': value.trim(),
    });
  }

  Widget _buildPrivilegedBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    // 授权结果由宿主异步推回，订阅 state 才能把「待授权」换成已授权。
    // The grant lands asynchronously through the host, so follow its state.
    return AnimatedBuilder(
      animation: host,
      builder: (context, _) {
        final device = (host.state['device'] as Map?) ?? const {};
        final grantedKey = _selectedPrivilege == 'ROOT'
            ? 'rootGranted'
            : 'shizukuGranted';
        final granted = device[grantedKey] == true;
        final statusText = granted ? l10n.oobeGranted : l10n.oobePending;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            p.generateSection(
              title: l10n.oobeBackendTitle,
              items: [
                fl.ListItem(
                  title: Text(l10n.oobeBackendShizuku),
                  trailing: _selectedPrivilege == 'SHIZUKU'
                      ? CustomPaint(
                          size: const Size(20, 20),
                          painter: _Os3SelectedPainter(),
                        )
                      : null,
                  onTap: () {
                    setState(() => _selectedPrivilege = 'SHIZUKU');
                    host.command('setBackend', {'backend': 'SHIZUKU'});
                  },
                ),
                fl.ListItem(
                  title: Text(l10n.oobeBackendRoot),
                  trailing: _selectedPrivilege == 'ROOT'
                      ? CustomPaint(
                          size: const Size(20, 20),
                          painter: _Os3SelectedPainter(),
                        )
                      : null,
                  onTap: () {
                    setState(() => _selectedPrivilege = 'ROOT');
                    host.command('setBackend', {'backend': 'ROOT'});
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            p.generateSection(
              items: [
                if (_selectedPrivilege == 'SHIZUKU')
                  fl.ListItem.open(
                    title: Text(AppLocalizations.of(context).embeddedShizukuTitle),
                    builder: (_) => EmbeddedShizukuPage(host: host),
                  ),
                fl.ListItem(
                  title: Text(
                    granted
                        ? l10n.oobePrivilegeReady
                        : '${l10n.oobePrivilegeStatus}: $statusText',
                  ),
                  trailing: granted
                      ? Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: cs.primary,
                        )
                      : AppFilledButton(
                          // 首次授权要拉起内置 ADB（可能要等系统调试确认），期间禁用并提示进行中。
                          // The first grant may start the embedded ADB runtime; keep it disabled meanwhile.
                          onPressed: _granting
                              ? null
                              : () async {
                                  setState(() => _granting = true);
                                  await host.command(
                                    'requestPrivilege',
                                    {'backend': _selectedPrivilege},
                                  );
                                  if (!mounted) return;
                                  setState(() => _granting = false);
                                },
                          child: Text(
                            _granting
                                ? l10n.oobeGranting
                                : l10n.oobeGrantNow,
                          ),
                        ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildTutorialBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    return p.generateSection(
      items: [
        for (final item in [
          (Icons.screenshot_monitor_outlined, l10n.oobeTutorial1Title),
          (Icons.playlist_play_rounded, l10n.oobeTutorial2Title),
          (Icons.layers_outlined, l10n.oobeTutorial3Title),
          (Icons.bedtime_outlined, l10n.oobeTutorial4Title),
        ])
          fl.ListItem(
            leading: Icon(item.$1, size: 22, color: cs.primary),
            title: Text(item.$2),
          ),
      ],
    );
  }

  Widget _buildReadyBody(
    BuildContext context,
    AppLocalizations l10n,
    p.ColorScheme cs,
  ) {
    // 同上：后端授权状态随宿主异步更新，须订阅 state。
    // Same as above: the grant state arrives asynchronously, so follow it.
    return AnimatedBuilder(
      animation: host,
      builder: (context, _) {
        final lang = '${host.state['localeTag'] ?? 'system'}';
        final theme = '${host.state['theme'] ?? 'system'}';
        final device = (host.state['device'] as Map?) ?? const {};
        final grantedKey = _selectedPrivilege == 'ROOT'
            ? 'rootGranted'
            : 'shizukuGranted';
        final granted = device[grantedKey] == true;
        final langLabel = lang == 'system'
            ? l10n.oobeFollowSystem
            : lang;
        final themeLabel = switch (theme) {
          'system' => l10n.themeSystem,
          'light' => l10n.themeLight,
          'dark' => l10n.themeDark,
          _ => theme,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            p.generateSection(
              title: l10n.oobeSummaryTitle,
              items: [
                fl.ListItem(
                  title: Text(l10n.oobeSummaryLanguage),
                  trailing: Text(langLabel),
                ),
                fl.ListItem(
                  title: Text(l10n.oobeSummaryTheme),
                  trailing: Text(themeLabel),
                ),
                fl.ListItem(
                  title: Text(l10n.oobeSummaryBackend),
                  trailing: Text(
                    '$_selectedPrivilege (${granted ? l10n.oobeGranted : l10n.oobePending})',
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SineOutCurve extends Curve {
  @override
  double transformInternal(double t) => math.sin(t * math.pi / 2);
}

class _OobeWelcomeFrame {
  const _OobeWelcomeFrame({
    required this.bounds,
    required this.scale,
    required this.crop,
    required this.radius,
  });

  final Rect bounds;
  final double scale;
  final Size crop;
  final double radius;
}

_OobeWelcomeFrame _oobeWelcomeFrame({
  required Rect button,
  required Size size,
  required double progress,
  bool closing = false,
}) {
  final fraction = progress.clamp(0.0, 1.0);
  final width = button.width + (size.width - button.width) * fraction;
  final buttonRatio = button.width / math.max(1.0, button.height);
  final targetRatio = size.width / math.max(1.0, size.height);
  final ratio = buttonRatio + (targetRatio - buttonRatio) * fraction;
  final height = width / math.max(0.01, ratio);
  final centerX = button.center.dx + (size.width * 0.5 - button.center.dx) * fraction;
  final centerY = button.center.dy + (size.height * 0.5 - button.center.dy) * fraction;
  final widthScale = width / math.max(1.0, size.width);
  final heightScale = height / math.max(1.0, size.height);
  final scale = math.max(widthScale, heightScale);
  final buttonRadius = math.min(button.width, button.height) * 0.5;
  final radius = closing
      ? math.sqrt(width * width + height * height) *
          (buttonRadius / math.max(1.0, math.sqrt(button.width * button.width + button.height * button.height)) *
              (1.0 - fraction))
      : buttonRadius *
          (1.0 - (height - button.height) / math.max(1.0, size.height - button.height));
  return _OobeWelcomeFrame(
    bounds: Rect.fromCenter(
      center: Offset(centerX, centerY),
      width: width,
      height: height,
    ),
    scale: scale.clamp(0.01, 2.0),
    crop: widthScale > heightScale
        ? Size(size.width, (height / math.max(0.01, scale)).floorToDouble())
        : Size((width / math.max(0.01, scale)).floorToDouble(), size.height),
    radius: (radius / math.max(0.01, scale)).clamp(0.0, 1000.0),
  );
}

/// 还原 HyperOS 3 流光字标（MiSans + SrcIn 移动色域）。
class _OobeWordmark extends StatelessWidget {
  const _OobeWordmark({required this.elapsedSeconds, required this.isDark});
  final double elapsedSeconds;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final colors = isDark
        ? const [
            Color(0xFFC7D3FF),
            Color(0xFFE1B7E1),
            Color(0xFF95B8FF),
            Color(0xFFC7D3FF),
          ]
        : const [
            Color(0xFF3C3F86),
            Color(0xFF764A73),
            Color(0xFF4867B5),
            Color(0xFF3C3F86),
          ];

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        final center = bounds.width * (0.5 + 0.6 * math.sin(elapsedSeconds * 0.7));
        return LinearGradient(
          colors: colors,
        ).createShader(
          Rect.fromLTRB(
            center - bounds.width,
            -bounds.height,
            center + bounds.width,
            bounds.height * 2,
          ),
        );
      },
      child: Text(
        'AzurPilot',
        style: appFont.copyWith(
          fontSize: 48,
          height: 58 / 48,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.8,
          decoration: TextDecoration.none,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

/// 还原 HyperOS 3 动态流光背景（BgEffectConfig 4 点径向渐变混合）。
class _BgEffectPainter extends CustomPainter {
  _BgEffectPainter({
    required this.elapsedSeconds,
    required this.isDark,
    required this.surface,
  });

  final double elapsedSeconds;
  final bool isDark;
  final Color surface;

  static const _points = [
    0.8, 0.2, 1.0,
    0.8, 0.9, 1.0,
    0.2, 0.9, 1.0,
    0.2, 0.2, 1.0,
  ];
  static const _lightColors1 = [
    1.0, 0.9, 0.94, 1.0, 1.0, 0.84, 0.89, 1.0, 0.97, 0.73, 0.82, 1.0, 0.64, 0.65, 0.98, 1.0,
  ];
  static const _lightColors2 = [
    0.58, 0.74, 1.0, 1.0, 1.0, 0.9, 0.93, 1.0, 0.74, 0.76, 1.0, 1.0, 0.97, 0.77, 0.84, 1.0,
  ];
  static const _lightColors3 = [
    0.98, 0.86, 0.9, 1.0, 0.6, 0.73, 0.98, 1.0, 0.92, 0.93, 1.0, 1.0, 0.56, 0.69, 1.0, 1.0,
  ];
  static const _darkColors1 = [
    0.2, 0.06, 0.88, 0.4, 0.3, 0.14, 0.55, 0.5, 0.0, 0.64, 0.96, 0.5, 0.11, 0.16, 0.83, 0.4,
  ];
  static const _darkColors2 = [
    0.07, 0.15, 0.79, 0.5, 0.62, 0.21, 0.67, 0.5, 0.06, 0.25, 0.84, 0.5, 0.0, 0.2, 0.78, 0.5,
  ];
  static const _darkColors3 = [
    0.58, 0.3, 0.74, 0.4, 0.27, 0.18, 0.6, 0.5, 0.66, 0.26, 0.62, 0.5, 0.12, 0.16, 0.7, 0.6,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = surface);
    final period = isDark ? 8.0 : 5.0;
    final pointOffset = isDark ? 0.4 : 0.2;
    final stage = elapsedSeconds / period;
    final base = stage.floor();
    final fraction = (1.0 - math.cos((stage - base) * math.pi)) * 0.5;

    List<double> cycleColors(int index) {
      final m = index % 4;
      if (isDark) {
        return switch (m) {
          1 => _darkColors1,
          3 => _darkColors3,
          _ => _darkColors2,
        };
      }
      return switch (m) {
        1 => _lightColors1,
        3 => _lightColors3,
        _ => _lightColors2,
      };
    }

    final start = cycleColors(base);
    final end = cycleColors(base + 1);
    final radius = size.longestSide * 0.65;

    for (var i = 0; i < 4; i++) {
      final px = _points[i * 3] +
          math.sin(elapsedSeconds + _points[i * 3 + 1]) * pointOffset;
      final py = _points[i * 3 + 1] +
          math.cos(elapsedSeconds + px) * pointOffset;

      double ch(int off) {
        final idx = i * 4 + off;
        return start[idx] + (end[idx] - start[idx]) * fraction;
      }

      final color = Color.fromRGBO(
        (ch(0) * 255).round().clamp(0, 255),
        (ch(1) * 255).round().clamp(0, 255),
        (ch(2) * 255).round().clamp(0, 255),
        (ch(3) * 0.65).clamp(0.0, 1.0),
      );
      final center = Offset(px * size.width, py * size.height * 0.8);
      final rect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [color, color.withValues(alpha: 0.0)],
        );
      canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BgEffectPainter oldDelegate) =>
      oldDelegate.elapsedSeconds != elapsedSeconds ||
      oldDelegate.isDark != isDark ||
      oldDelegate.surface != surface;
}

/// 还原 HyperOS 3 圆形 70x70 下一步按钮（oobe_os3_next_arrow）。
class _OobeNextButton extends StatelessWidget {
  const _OobeNextButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final isLight = p.Theme.of(context).brightness == Brightness.light;
    final bg = isLight
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.9)
        : cs.surfaceContainerHigh;
    final tint = cs.onSurface.withValues(alpha: enabled ? 0.8 : 0.38);

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            boxShadow: isLight
                ? [
                    BoxShadow(
                      color: const Color(0xFF000000).withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(29, 20),
              painter: _Os3NextArrowPainter(color: tint),
            ),
          ),
        ),
      ),
    );
  }
}

class _Os3NextArrowPainter extends CustomPainter {
  _Os3NextArrowPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 31.0;
    final sy = size.height / 22.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(1.8 * sx, 11.0 * sy)
      ..lineTo(28.5 * sx, 11.0 * sy)
      ..moveTo(20.0 * sx, 2.2 * sy)
      ..lineTo(28.8 * sx, 11.0 * sy)
      ..lineTo(20.0 * sx, 19.8 * sy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _Os3NextArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Os3BackArrowPainter extends CustomPainter {
  _Os3BackArrowPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 22.0;
    final sy = size.height / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(21.0 * sx, 8.0 * sy)
      ..lineTo(1.5 * sx, 8.0 * sy)
      ..moveTo(8.0 * sx, 1.3 * sy)
      ..lineTo(1.3 * sx, 8.0 * sy)
      ..lineTo(8.0 * sx, 14.7 * sy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _Os3BackArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Os3SelectedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 20.0;
    final sy = size.height / 20.0;
    final paint = Paint()
      ..color = const Color(0xFF3482FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(4.6 * sx, 10.1 * sy)
      ..lineTo(8.9 * sx, 14.5 * sy)
      ..lineTo(16.5 * sx, 5.5 * sy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _Os3SelectedPainter oldDelegate) => false;
}

/// 直接在 Flutter 图层绘制 HyperOS 3 Lottie，避免转场中重建原生平台视图。
/// 资源尚未加载时回退为矢量图标。
class _OobeHyperOsGlyph extends StatelessWidget {
  const _OobeHyperOsGlyph({
    required this.glyph,
    required this.color,
    required this.composition,
    required this.controller,
  });
  final String glyph;
  final Color color;
  final LottieComposition? composition;
  final Animation<double>? controller;

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = switch (glyph) {
      'language' => Icons.translate_rounded,
      'terms' => Icons.description_outlined,
      'settings' => Icons.tune_rounded,
      'password' => Icons.verified_user_outlined,
      'tour' => Icons.explore_outlined,
      _ => Icons.auto_awesome_rounded,
    };
    final loaded = composition;

    return SizedBox(
      width: 70,
      height: 70,
      child: loaded == null
          ? Center(child: Icon(fallbackIcon, size: 46, color: color))
          : Lottie(
              composition: loaded,
              controller: controller,
              width: 70,
              height: 70,
              fit: BoxFit.contain,
              animate: false,
              repeat: false,
            ),
    );
  }
}
