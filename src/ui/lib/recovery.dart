import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'app_font.dart';
import 'l10n.dart';
import 'press_buttons.dart';

typedef _UiReport = ({String message, String stack, bool needsReload});

/// 保留框架错误日志，同时把失败区域替换为可重试的界面。
/// Keeps framework diagnostics while replacing a failed area with retry UI.
void installRecoveryUi([UiDiagnostics? diagnostics]) {
  ErrorWidget.builder = (details) => _FailureView(
    onDetails: diagnostics == null
        ? null
        : () => diagnostics.show(details.exceptionAsString(), details.stack),
  );
}

/// 在当前帧结束后显示首个错误，避免在异常的构建过程中再次改动组件树。
/// Presents the first error after the frame, outside the failing build.
class UiDiagnostics extends ChangeNotifier {
  UiDiagnostics({this.presentFatal, this.fallbackTheme});

  final Future<bool> Function(String message, String stack)? presentFatal;
  final p.ThemeData Function(Brightness brightness)? fallbackTheme;
  p.ThemeData? _appearance;
  _UiReport? _current;
  _UiReport? _queued;
  String? _dismissed;
  bool _nativeFatalShown = false;
  bool _disposed = false;
  Timer? _presentationTimeout;

  /// 保存应用实际使用的主题，供独立恢复界面复用。
  /// Retains the resolved app theme for the independent recovery UI.
  void rememberTheme(p.ThemeData theme) => _appearance = theme;

  void report(String message, StackTrace? stack, {bool needsReload = false}) {
    final existing = _queued ?? _current;
    if (_disposed ||
        _nativeFatalShown ||
        _dismissed == message ||
        (existing != null && (!needsReload || existing.needsReload))) {
      return;
    }
    final report = existing == null
        ? _record(message, stack, needsReload)
        : (message: existing.message, stack: existing.stack, needsReload: true);
    _queued = report;
    _watchPresentation(report);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_disposed || _queued != report) return;
      _queued = null;
      _current = report;
      notifyListeners();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void show(String message, StackTrace? stack, {bool needsReload = false}) {
    if (_disposed || _current != null || _queued != null || _nativeFatalShown)
      return;
    final report = _record(message, stack, needsReload);
    _current = report;
    _watchPresentation(report);
    notifyListeners();
  }

  _UiReport _record(String message, StackTrace? stack, bool needsReload) => (
    message: message,
    stack: stack?.toString() ?? '',
    needsReload: needsReload,
  );

  void _watchPresentation(_UiReport report) {
    _presentationTimeout?.cancel();
    final native = presentFatal;
    if (native == null) return;
    // 只有 Flutter 恢复层始终未能绘制时才打开原生对话框。
    _presentationTimeout = Timer(const Duration(milliseconds: 1500), () async {
      if (_disposed || (_current != report && _queued != report)) return;
      try {
        final shown = await native(report.message, report.stack);
        if (!_disposed) _nativeFatalShown = shown;
      } on PlatformException {
        // Flutter 仍可在后续帧显示错误。
      } on MissingPluginException {
        // 其他平台没有原生恢复入口。
      }
    });
  }

  void _didPaint(_UiReport report) {
    if (_current == report) _presentationTimeout?.cancel();
  }

  void _close() {
    _presentationTimeout?.cancel();
    _dismissed = _current?.message;
    _current = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _presentationTimeout?.cancel();
    super.dispose();
  }
}

/// 错误弹窗独立于应用的 Navigator，主界面损坏时也能重建。
/// Keeps the modal outside the app Navigator so it can rebuild a failed app.
class UiRecoveryHost extends StatefulWidget {
  const UiRecoveryHost({
    super.key,
    required this.diagnostics,
    required this.child,
  });
  final UiDiagnostics diagnostics;
  final Widget child;

  @override
  State<UiRecoveryHost> createState() => _UiRecoveryHostState();
}

class _UiRecoveryHostState extends State<UiRecoveryHost> {
  bool _reloading = false;

  void _reload() {
    if (_reloading) return;
    setState(() => _reloading = true);
    // 让旧 Host 完成通道解绑，再挂载使用同一原生通道的新界面。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _reloading = false);
      widget.diagnostics._close();
      widget.diagnostics._dismissed = null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.diagnostics,
    builder: (context, _) {
      final report = widget.diagnostics._current;
      final theme =
          widget.diagnostics._appearance ??
          widget.diagnostics.fallbackTheme?.call(
            MediaQuery.platformBrightnessOf(context),
          ) ??
          p.Theme.of(context);
      return Stack(
        fit: StackFit.expand,
        textDirection: TextDirection.ltr,
        children: [
          if (!_reloading && report?.needsReload != true)
            ExcludeFocus(excluding: report != null, child: widget.child),
          if (report != null)
            p.Theme(
              data: theme,
              child: _DiagnosticDialog(
                key: ValueKey(report),
                report: report,
                onPainted: () => widget.diagnostics._didPaint(report),
                onClose: widget.diagnostics._close,
                onReload: _reload,
              ),
            ),
        ],
      );
    },
  );
}

class _PresentationProbe extends SingleChildRenderObjectWidget {
  const _PresentationProbe({required this.onPainted, required super.child});
  final VoidCallback onPainted;

  @override
  _PresentationRenderBox createRenderObject(BuildContext context) =>
      _PresentationRenderBox(onPainted);

  @override
  void updateRenderObject(
    BuildContext context,
    _PresentationRenderBox renderObject,
  ) {
    renderObject.onPainted = onPainted;
  }
}

class _PresentationRenderBox extends RenderProxyBox {
  _PresentationRenderBox(this.onPainted);
  VoidCallback onPainted;
  bool _painted = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_painted || size.isEmpty) return;
    _painted = true;
    SchedulerBinding.instance.addPostFrameCallback((_) => onPainted());
  }
}

class _DiagnosticDialog extends StatefulWidget {
  const _DiagnosticDialog({
    super.key,
    required this.report,
    required this.onPainted,
    required this.onClose,
    required this.onReload,
  });
  final _UiReport report;
  final VoidCallback onPainted;
  final VoidCallback onClose;
  final VoidCallback onReload;

  @override
  State<_DiagnosticDialog> createState() => _DiagnosticDialogState();
}

/// 降级界面文案：Localizations 不可用（早期构建异常或裸环境）时回退中文，
/// 避免错误页自身再抛空指针。
class _RecoveryText {
  const _RecoveryText(this._l10n);

  final AppLocalizations? _l10n;

  String get recoveryTitle => _l10n?.recoveryTitle ?? '界面发生错误';
  String get close => _l10n?.close ?? '关闭';
  String get reloadUi => _l10n?.reloadUi ?? '重新加载界面';
  String get copyStack => _l10n?.copyStack ?? '复制堆栈';
  String get viewStack => _l10n?.viewStack ?? '查看堆栈';
  String get collapseStack => _l10n?.collapseStack ?? '收起堆栈';
  String get noStackAvailable => _l10n?.noStackAvailable ?? '无可用堆栈';
  String get copiedDetails => _l10n?.copiedDetails ?? '已复制错误详情';
  String get clipboardUnavailable => _l10n?.clipboardUnavailable ?? '无法访问剪贴板';
}

class _DiagnosticDialogState extends State<_DiagnosticDialog> {
  String? _copyStatus;

  Future<void> _copy() async {
    final report = widget.report;
    final l10n = _RecoveryText(
      Localizations.of<AppLocalizations>(context, AppLocalizations),
    );
    String status;
    try {
      await Clipboard.setData(
        ClipboardData(text: '${report.message}\n\n${report.stack}'),
      );
      status = l10n.copiedDetails;
    } on PlatformException {
      status = l10n.clipboardUnavailable;
    } on MissingPluginException {
      status = l10n.clipboardUnavailable;
    }
    if (mounted) setState(() => _copyStatus = status);
  }

  bool _detailsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = _RecoveryText(
      Localizations.of<AppLocalizations>(context, AppLocalizations),
    );
    final colors = p.Theme.of(context).colorScheme;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: BlockSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ModalBarrier(
              dismissible: false,
              color: widget.report.needsReload
                  ? colors.surfaceContainerLow
                  : colors.scrim.withValues(alpha: .48),
            ),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    primary: false,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: FocusScope(
                        autofocus: true,
                        child: Semantics(
                          scopesRoute: true,
                          explicitChildNodes: true,
                          child: p.AlertDialog(
                            title: l10n.recoveryTitle,
                            trailing: Icon(
                              Icons.error_outline_rounded,
                              color: colors.error,
                            ),
                            actions: [
                              if (!widget.report.needsReload)
                                AppTextButton(
                                  onPressed: widget.onClose,
                                  child: Text(l10n.close),
                                ),
                              AppTextButton(
                                onPressed: widget.onReload,
                                child: Text(l10n.reloadUi),
                              ),
                            ],
                            child: _PresentationProbe(
                              onPainted: widget.onPainted,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    widget.report.message,
                                    maxLines: 5,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      AppTextButton(
                                        onPressed: () => setState(
                                          () => _detailsExpanded =
                                              !_detailsExpanded,
                                        ),
                                        child: Text(
                                          _detailsExpanded ? l10n.collapseStack : l10n.viewStack,
                                        ),
                                      ),
                                      AppTextButton(
                                        onPressed: _copy,
                                        child: Text(l10n.copyStack),
                                      ),
                                    ],
                                  ),
                                  if (_copyStatus case final status?)
                                    Semantics(
                                      liveRegion: true,
                                      child: Text(status),
                                    ),
                                  if (_detailsExpanded)
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxHeight: 200,
                                        ),
                                        child: SingleChildScrollView(
                                          primary: false,
                                          padding: const EdgeInsets.all(12),
                                          child: Text(
                                            widget.report.stack.isEmpty
                                                ? l10n.noStackAvailable
                                                : widget.report.stack,
                                            style: TextStyle(
                                              fontSize: 12,
                                              height: 1.45,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecoveryBoundary extends StatefulWidget {
  const RecoveryBoundary({super.key, required this.child});
  final Widget child;

  @override
  State<RecoveryBoundary> createState() => _RecoveryBoundaryState();
}

class _RecoveryBoundaryState extends State<RecoveryBoundary> {
  int revision = 0;

  @override
  Widget build(BuildContext context) => _RecoveryScope(
    retry: () => setState(() => revision++),
    child: KeyedSubtree(key: ValueKey(revision), child: widget.child),
  );
}

class _RecoveryScope extends InheritedWidget {
  const _RecoveryScope({required this.retry, required super.child});
  final VoidCallback retry;

  @override
  bool updateShouldNotify(_RecoveryScope oldWidget) => retry != oldWidget.retry;
}

class _FailureView extends StatelessWidget {
  const _FailureView({this.onDetails});
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final retry = context
        .dependOnInheritedWidgetOfExactType<_RecoveryScope>()
        ?.retry;
    // 降级恢复页刻意用可空本地化查找:本地化层自身故障时仍能显示兜底文案。
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final colors = p.Theme.of(context).colorScheme;
    // 错误页只依赖基础组件，避免主题或本地化本身失败时再次抛错。
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: colors.surface,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 140 || constraints.maxHeight < 80) {
              return const SizedBox.shrink();
            }
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: DefaultTextStyle(
                  style: appFont.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 22,
                        color: colors.error,
                      ),
                      const SizedBox(height: 8),
                      Text(l10n?.failureViewText ?? '此处暂时无法显示，请重试。', textAlign: TextAlign.center),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          if (retry != null)
                            _RecoveryAction(
                              label: l10n?.reloadAction ?? '重新加载',
                              onTap: retry,
                              color: colors.primary,
                            ),
                          if (onDetails case final show?)
                            _RecoveryAction(
                              label: l10n?.viewError ?? '查看错误',
                              onTap: show,
                              color: colors.primary,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RecoveryAction extends StatelessWidget {
  const _RecoveryAction({
    required this.label,
    required this.onTap,
    required this.color,
  });
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    ),
  );
}
