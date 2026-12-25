import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Colors, Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'data.dart';
import 'host.dart';
import 'l10n.dart';
import 'widgets.dart' show formatBytes;

// Runtime archives include the ABI and two hashes. Only the sequence is user-facing.
final _runtimeBuild = RegExp(r'^v?avp2\.[\w-]+\.(\d+)\.');

/// Compact version labels for the confirmation dialog and app downloads.
String formatUpdateVersionLabel(String? raw, {bool prefixV = false}) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return '';
  final build = _runtimeBuild.firstMatch(value);
  if (build != null) return '#${build[1]}';
  if (RegExp(r'^[0-9a-f]{7,40}(-[0-9a-f]{6,40})+$').hasMatch(value)) {
    return value.substring(0, 7);
  }
  final isHexHash =
      value.length >= 12 && RegExp(r'^[0-9a-fA-F]+$').hasMatch(value);
  final display = isHexHash ? value.substring(0, 7) : value;
  if (prefixV &&
      !isHexHash &&
      !display.startsWith('v') &&
      !display.startsWith('V')) {
    return 'v$display';
  }
  return display;
}

/// Visual stage for [UpdateDialogCard].
enum UpdateDialogStage { downloading, ready, error }

/// FlClash-style radial 60-tick circular progress ring with centered percentage
/// and version label.
class UpdateDialProgress extends StatefulWidget {
  const UpdateDialProgress({
    super.key,
    required this.progress,
    required this.color,
    this.versionLabel,
    this.size = 136,
    this.centerLabel,
  });

  /// Normalized progress in `[0.0, 1.0]`, or `null` for an indeterminate sweep.
  final double? progress;

  /// Primary tint color for filled ticks and center percentage.
  final Color color;

  /// Optional version string shown beneath the percentage (e.g. `v0.9.7`).
  final String? versionLabel;

  /// Outer diameter of the tick ring.
  final double size;

  /// Optional override for the center headline (defaults to `XX%` or `…`).
  final String? centerLabel;

  @override
  State<UpdateDialProgress> createState() => _UpdateDialProgressState();
}

class _UpdateDialProgressState extends State<UpdateDialProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.progress == null) {
      _spinController.repeat();
    }
  }

  @override
  void didUpdateWidget(UpdateDialProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress == null && !_spinController.isAnimating) {
      _spinController.repeat();
    } else if (widget.progress != null && _spinController.isAnimating) {
      _spinController.stop();
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = p.Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final percentColor = isDark
        ? Color.lerp(widget.color, Colors.white, 0.30)!
        : Color.lerp(widget.color, Colors.black, 0.48)!;
    final versionColor = percentColor.withValues(alpha: isDark ? 0.80 : 0.72);
    final clamped = widget.progress?.clamp(0.0, 1.0);
    final version = widget.versionLabel?.trim() ?? '';

    Widget ring(double? value, double headPhase) => CustomPaint(
      size: Size.square(widget.size),
      painter: _RadialTickProgressPainter(
        progress: value,
        sweepHead: headPhase,
        activeColor: widget.color,
        inactiveColor: widget.color.withValues(alpha: isDark ? 0.28 : 0.24),
      ),
    );

    final displayLabel =
        widget.centerLabel ??
        (clamped == null ? '…' : '${(clamped * 100).round()}%');

    return SizedBox.square(
      dimension: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (clamped == null)
            AnimatedBuilder(
              animation: _spinController,
              builder: (_, _) => ring(null, _spinController.value),
            )
          else
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: clamped),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              builder: (_, value, _) => ring(value, 0),
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                displayLabel,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.08,
                  letterSpacing: -0.5,
                  color: percentColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (version.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  version,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    color: versionColor,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RadialTickProgressPainter extends CustomPainter {
  const _RadialTickProgressPainter({
    required this.progress,
    required this.sweepHead,
    required this.activeColor,
    required this.inactiveColor,
  });

  final double? progress;
  final double sweepHead;
  final Color activeColor;
  final Color inactiveColor;

  static const int _tickCount = 60;
  static const int _majorStep = 15;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 2;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final activeTicks = progress == null
        ? 0
        : (progress!.clamp(0.0, 1.0) * _tickCount).round();
    final sweepIndex = sweepHead * _tickCount;

    for (var i = 0; i < _tickCount; i++) {
      final isMajor = i % _majorStep == 0;
      final tickLength = isMajor ? 14.0 : 10.5;
      final strokeWidth = isMajor ? 2.6 : 2.1;
      final angle = -math.pi / 2 + (2 * math.pi * i) / _tickCount;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);

      final start = Offset(
        center.dx + cosA * (outerRadius - tickLength),
        center.dy + sinA * (outerRadius - tickLength),
      );
      final end = Offset(
        center.dx + cosA * outerRadius,
        center.dy + sinA * outerRadius,
      );

      paint.strokeWidth = strokeWidth;
      if (progress != null) {
        paint.color = i < activeTicks ? activeColor : inactiveColor;
      } else {
        // Indeterminate mode: 16-tick fading arc sweeping clockwise.
        final distance = (sweepIndex - i + _tickCount) % _tickCount;
        const tailLength = 16.0;
        if (distance <= tailLength) {
          final t = 1.0 - (distance / tailLength);
          paint.color = Color.lerp(inactiveColor, activeColor, t)!;
        } else {
          paint.color = inactiveColor;
        }
      }
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(_RadialTickProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.sweepHead != sweepHead ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor;
}

/// FlClash-style rounded update dialog card supporting downloading, ready,
/// and error states for both App and Runtime updates.
class UpdateDialogCard extends StatelessWidget {
  const UpdateDialogCard({
    super.key,
    required this.stage,
    required this.title,
    required this.subtitle,
    this.description,
    this.progress,
    this.accentColor,
    this.currentVersion,
    this.targetVersion,
    required this.actionLabel,
    this.onAction,
    this.onClose,
    this.centerLabel,
    this.onKeepDownloading,
  });

  final VoidCallback? onKeepDownloading;
  final UpdateDialogStage stage;
  final String title;
  final String subtitle;
  final String? description;
  final double? progress;

  /// Optional override for the progress ring tint (defaults to theme primary).
  final Color? accentColor;
  final String? currentVersion;
  final String? targetVersion;
  final String actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;
  final String? centerLabel;

  @override
  Widget build(BuildContext context) {
    final theme = p.Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final cardColor = p.SurfaceLevel.card.colorOf(cs);
    final primaryAccent = accentColor ?? cs.primary;

    final bannerAccent = switch (stage) {
      UpdateDialogStage.downloading => primaryAccent,
      UpdateDialogStage.ready => cs.primary,
      UpdateDialogStage.error => cs.error,
    };
    final bannerColor = Color.alphaBlend(
      bannerAccent.withValues(alpha: isDark ? 0.22 : 0.14),
      cardColor,
    );

    final isReady = stage == UpdateDialogStage.ready;
    final buttonBg = isReady
        ? cs.primary
        : Color.alphaBlend(
            cs.onSurface.withValues(alpha: isDark ? 0.10 : 0.055),
            cardColor,
          );
    final buttonFg = isReady ? cs.onPrimary : cs.onSurface;
    final desc = description?.trim() ?? '';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 384),
        child: SingleChildScrollView(
          child: DefaultTextStyle.merge(
            style: const TextStyle(decoration: TextDecoration.none),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(32),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.06),
                    blurRadius: 32,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top tinted hero banner
                  Container(
                    height: 184,
                    decoration: BoxDecoration(
                      color: bannerColor,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (onClose != null &&
                            stage != UpdateDialogStage.downloading)
                          Positioned(
                            top: 10,
                            right: 10,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onClose,
                              child: Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: cs.onSurface.withValues(alpha: 0.0),
                                ),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: cs.onSurface.withValues(alpha: 0.68),
                                ),
                              ),
                            ),
                          ),
                        switch (stage) {
                          UpdateDialogStage.downloading => UpdateDialProgress(
                            progress: progress,
                            color: primaryAccent,
                            versionLabel: targetVersion,
                            centerLabel: centerLabel,
                          ),
                          UpdateDialogStage.ready => _ReadyBannerContent(
                            successColor: cs.primary,
                            currentVersion: currentVersion,
                            targetVersion: targetVersion,
                            iconColor: cs.onPrimary,
                            surfaceColor: isDark
                                ? cs.surfaceContainerHighest
                                : Colors.white,
                            onSurfaceVariant: cs.onSurfaceVariant,
                          ),
                          UpdateDialogStage.error => Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cs.error,
                            ),
                            child: const Icon(
                              Icons.priority_high_rounded,
                              size: 36,
                              color: Colors.white,
                            ),
                          ),
                        },
                      ],
                    ),
                  ),
                  // Text content block
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            letterSpacing: -0.2,
                            color: cs.onSurface,
                          ),
                        ),
                        if (subtitle.trim().isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              height: 1.4,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (desc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                              height: 1.4,
                              color: cs.onSurfaceVariant.withValues(
                                alpha: 0.90,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onKeepDownloading != null) ...[
                    _UpdatePillButton(
                      label: AppLocalizations.of(context).keepDownloading,
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      onPressed: onKeepDownloading,
                    ),
                    const SizedBox(height: 8),
                  ],
                  _UpdatePillButton(
                    label: actionLabel,
                    backgroundColor: buttonBg,
                    foregroundColor: onKeepDownloading == null
                        ? buttonFg
                        : cs.error,
                    onPressed: onAction,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadyBannerContent extends StatelessWidget {
  const _ReadyBannerContent({
    required this.successColor,
    required this.currentVersion,
    required this.targetVersion,
    required this.iconColor,
    required this.surfaceColor,
    required this.onSurfaceVariant,
  });

  final Color successColor;
  final String? currentVersion;
  final String? targetVersion;
  final Color iconColor;
  final Color surfaceColor;
  final Color onSurfaceVariant;

  @override
  Widget build(BuildContext context) {
    final from = formatUpdateVersionLabel(currentVersion);
    final to = formatUpdateVersionLabel(targetVersion);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: successColor,
          ),
          child: Icon(
            Icons.system_update_alt_rounded,
            size: 38,
            color: iconColor,
          ),
        ),
        if (from.isNotEmpty || to.isNotEmpty) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (from.isNotEmpty)
                    _VersionPill(
                      label: from,
                      backgroundColor: surfaceColor,
                      foregroundColor: onSurfaceVariant,
                    ),
                  if (from.isNotEmpty && to.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: successColor,
                      ),
                    ),
                  if (to.isNotEmpty)
                    _VersionPill(
                      label: to,
                      backgroundColor: surfaceColor,
                      foregroundColor: successColor,
                      bold: true,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.bold = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
          height: 1.25,
          color: foregroundColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _UpdatePillButton extends StatefulWidget {
  const _UpdatePillButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onPressed;

  @override
  State<_UpdatePillButton> createState() => _UpdatePillButtonState();
}

class _UpdatePillButtonState extends State<_UpdatePillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: enabled ? (_pressed ? 0.88 : 1.0) : 0.55,
          duration: const Duration(milliseconds: 110),
          child: Container(
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.backgroundColor,
              borderRadius: BorderRadius.circular(25),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: widget.foregroundColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the green FlClash-style "Update ready" card and returns `true` when
/// the user taps the install action button.
Future<bool?> showUpdateReadyDialog(
  BuildContext context, {
  required String currentVersion,
  required String targetVersion,
  required String description,
  String? title,
  String? subtitle,
  String? actionLabel,
}) {
  final rootContext = Navigator.of(context, rootNavigator: true).context;
  final l10n = AppLocalizations.of(context);
  return p.showFloatingDialog<bool>(
    context: rootContext,
    child: Builder(
      builder: (dialogContext) => UpdateDialogCard(
        stage: UpdateDialogStage.ready,
        title: title ?? l10n.updateReadyTitle,
        subtitle: subtitle ?? l10n.updateReadySubtitle,
        description: description,
        currentVersion: currentVersion,
        targetVersion: targetVersion,
        actionLabel: actionLabel ?? l10n.updateInstallButton,
        onClose: () => Navigator.of(dialogContext).pop(false),
        onAction: () => Navigator.of(dialogContext).pop(true),
      ),
    ),
  );
}

/// A cached update still requires explicit consent before the host starts work.
Future<void> confirmAvailableUpdate(
  BuildContext context, {
  required Host host,
  required String command,
  required String currentVersion,
  required String targetVersion,
  required String Function(AppLocalizations, String) formatError,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showUpdateReadyDialog(
    context,
    currentVersion: currentVersion,
    targetVersion: targetVersion,
    description: command == 'updateRuntime'
        ? l10n.updateRuntimeReadyHint
        : l10n.updateAppReadyHint,
  );
  if (confirmed != true ||
      !context.mounted ||
      dataMap(host.state['updates'])['busy'] == true) {
    return;
  }
  await startUpdateWithDialog(
    context,
    host: host,
    command: command,
    currentVersion: currentVersion,
    targetVersion: targetVersion,
    formatError: formatError,
  );
}

/// Opens the live FlClash-style downloading dialog bound to [host] and
/// dispatches [command] (`updateApp` or `updateRuntime`).
Future<void> startUpdateWithDialog(
  BuildContext context, {
  required Host host,
  required String command,
  String? targetVersion,
  String? currentVersion,
  required String Function(AppLocalizations l10n, String rawError) formatError,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final l10n = AppLocalizations.of(context);
  final completer = Completer<Object?>();

  unawaited(
    host
        .call(command)
        .then((_) {
          if (!completer.isCompleted) completer.complete(null);
        })
        .catchError((Object err) {
          if (!completer.isCompleted) completer.complete(err);
        }),
  );

  await p.showFloatingDialog<void>(
    context: navigator.context,
    dismissible: false,
    child: Builder(
      builder: (dialogContext) => _LiveUpdateProgressDialog(
        host: host,
        commandFuture: completer.future,
        isRuntime: command == 'updateRuntime',
        targetVersion: targetVersion,
        currentVersion: currentVersion,
        l10n: l10n,
        formatError: formatError,
        onDismiss: () {
          if (Navigator.of(dialogContext).canPop()) {
            Navigator.of(dialogContext).pop();
          }
        },
      ),
    ),
  );
}

class _LiveUpdateProgressDialog extends StatefulWidget {
  const _LiveUpdateProgressDialog({
    required this.host,
    required this.commandFuture,
    required this.isRuntime,
    required this.l10n,
    required this.formatError,
    required this.onDismiss,
    this.targetVersion,
    this.currentVersion,
  });

  final Host host;
  final Future<Object?> commandFuture;
  final bool isRuntime;
  final String? targetVersion;
  final String? currentVersion;
  final AppLocalizations l10n;
  final String Function(AppLocalizations l10n, String rawError) formatError;
  final VoidCallback onDismiss;

  @override
  State<_LiveUpdateProgressDialog> createState() =>
      _LiveUpdateProgressDialogState();
}

class _LiveUpdateProgressDialogState extends State<_LiveUpdateProgressDialog> {
  String? _error;
  bool _finished = false;
  bool _confirmStop = false;
  bool _stopping = false;

  Future<void> _requestStop() async {
    if (_stopping || _finished) return;
    if (!_confirmStop) {
      setState(() => _confirmStop = true);
      return;
    }
    setState(() => _stopping = true);
    try {
      await widget.host.call('cancelUpdateDownload');
    } catch (error) {
      if (mounted && !_finished) {
        p.BannerHost.maybeOf(context)?.show(
          widget.formatError(widget.l10n, '$error'),
          level: p.BannerLevel.error,
        );
      }
    } finally {
      if (mounted)
        setState(() {
          _confirmStop = false;
          _stopping = false;
        });
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_watch());
  }

  Future<void> _watch() async {
    final result = await widget.commandFuture;
    if (!mounted) return;
    if (result != null) {
      final raw = '$result'.trim();
      final localized = widget.formatError(widget.l10n, raw);
      setState(() {
        _error = localized.isEmpty ? raw : localized;
        _finished = true;
      });
      return;
    }
    final stateError = '${dataMap(widget.host.state['updates'])['error'] ?? ''}'
        .trim();
    if (stateError.isNotEmpty) {
      setState(() {
        _error = widget.formatError(widget.l10n, stateError);
        _finished = true;
      });
      return;
    }
    _finished = true;
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    if (_finished && _error != null) {
      return UpdateDialogCard(
        stage: UpdateDialogStage.error,
        title: l10n.updateFailedTitle,
        subtitle: _error!,
        actionLabel: l10n.close,
        onClose: widget.onDismiss,
        onAction: widget.onDismiss,
      );
    }

    return ListenableBuilder(
      listenable: widget.host,
      builder: (context, _) {
        final updates = dataMap(widget.host.state['updates']);
        final phase = '${updates['phase'] ?? ''}'.trim();
        final downloaded = dataNumber(updates['downloadedBytes']).toDouble();
        final total = dataNumber(updates['totalBytes']).toDouble();
        final totalKnown = total > 0;
        final downloading = phase == 'downloading';
        final unpacking =
            phase == 'unpacking' ||
            '${widget.host.state['installation'] ?? ''}' == 'Extracting';
        final installing = phase == 'installing';

        final extractDone = dataNumber(widget.host.state['extractionBytes'])
            .toDouble();
        final extractTotal = dataNumber(widget.host.state['extractionTotal'])
            .toDouble();
        final entries = dataNumber(widget.host.state['extractionEntries'])
            .toInt();

        final double? progress = downloading
            ? (totalKnown ? (downloaded / total).clamp(0.0, 1.0) : null)
            : unpacking
            ? (extractTotal > 0
                  ? (extractDone / extractTotal).clamp(0.0, 1.0)
                  : null)
            : installing
            ? 1.0
            : null;

        final title = switch ((downloading, unpacking, installing)) {
          (true, _, _) => l10n.updateDownloadingTitle,
          (_, true, _) => l10n.runtimeInstallUnpacking,
          (_, _, true) => l10n.statusInstalling,
          _ => l10n.runtimeInstallPreparing,
        };

        final subtitle = switch ((downloading, unpacking, installing)) {
          (true, _, _) =>
            totalKnown
                ? '${formatBytes(downloaded)} / ${formatBytes(total)}'
                : downloaded > 0
                ? formatBytes(downloaded)
                : '',
          (_, true, _) =>
            entries > 0 ? l10n.runtimeInstallEntries(entries) : '',
          (_, _, true) => l10n.updateAppReadyHint,
          _ => '',
        };

        final appVersion = widget.targetVersion ?? '${updates['app'] ?? ''}';
        final versionLabel =
            !widget.isRuntime &&
                RegExp(r'^[vV]?\d+\.\d+\.\d+$').hasMatch(appVersion.trim())
            ? formatUpdateVersionLabel(appVersion, prefixV: true)
            : null;

        final asking = downloading && _confirmStop;
        return UpdateDialogCard(
          stage: UpdateDialogStage.downloading,
          title: asking ? l10n.stopDownloadTitle : title,
          subtitle: asking ? l10n.stopDownloadHint : subtitle,
          progress: progress,
          targetVersion: versionLabel,
          actionLabel: !downloading
              ? l10n.hideProgress
              : asking
              ? l10n.stopDownload
              : l10n.cancel,
          onKeepDownloading: asking && !_stopping
              ? () => setState(() => _confirmStop = false)
              : null,
          onAction: !downloading
              ? widget.onDismiss
              : _stopping
              ? null
              : _requestStop,
        );
      },
    );
  }
}
