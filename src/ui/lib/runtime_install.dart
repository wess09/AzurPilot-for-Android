import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'dashboard_kit.dart';
import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';
import 'widgets.dart';

/// 运行环境下载页：安装期间展示下载与解压进度，完成后自动回到概览。
/// Shows download and unpack progress for the runtime, then returns to overview.
class RuntimeInstallPage extends StatefulWidget {
  const RuntimeInstallPage({
    super.key,
    required this.host,
    this.autoStart = true,
  });

  final Host host;

  /// 进入即安装；已装好时从概览进来只看状态，不重复安装。
  /// Starts installing on entry unless the user only wants to inspect the state.
  final bool autoStart;

  @override
  State<RuntimeInstallPage> createState() => _RuntimeInstallPageState();
}

class _RuntimeInstallPageState extends State<RuntimeInstallPage> {
  var _started = false;

  @override
  void initState() {
    super.initState();
    // 已经在安装（例如从概览重新进入）就不再重复下发命令，避免反复解压。
    // Never issue a second install while one is already running.
    if (widget.autoStart && !_installInFlight()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_begin()));
    }
  }

  bool _installInFlight() {
    final updates = dataMap(widget.host.state['updates']);
    return updates['busy'] == true || '${updates['phase'] ?? ''}'.trim().isNotEmpty;
  }

  /// 进入页面即开始安装；失败留在本页等待重试。
  /// Starts the install on entry and stays put when it fails.
  Future<void> _begin() async {
    if (_started) return;
    setState(() => _started = true);
    try {
      await widget.host.command('installRuntime');
    } catch (_) {
      // 失败原因由 updates.error 回推，页面继续显示，按钮可再点。
      if (mounted) setState(() => _started = false);
      return;
    }
    if (!mounted || widget.host.state['installed'] != true) return;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) await Navigator.of(context).maybePop();
  }

  void _retry() {
    if (_started) return;
    unawaited(_begin());
  }

  /// 解压阶段的副标题只保留进度数字，不加任何解释性文案。
  /// The unpacking detail keeps the numbers only, no explanatory copy.
  String _extractDetail(
    L10n l10n, {
    required int entries,
    String? percent,
  }) {
    final parts = <String>[
      if (entries > 0)
        l10n.tr('runtime_install_entries').replaceFirst('{n}', '$entries'),
      if (percent != null) '$percent%',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final l10n = L10n.of(context, host.state['localeTag'] as String?);
    final cs = p.Theme.of(context).colorScheme;
    return fl.Scaffold(
      title: l10n.tr('runtime_install_page_title'),
      body: ListenableBuilder(
        listenable: host,
        builder: (context, _) {
          final updates = dataMap(host.state['updates']);
          final downloaded = dataNumber(updates['downloadedBytes']).toDouble();
          final total = dataNumber(updates['totalBytes']).toDouble();
          final installed = host.state['installed'] == true;
          final error = '${updates['error'] ?? ''}'.trim();
          final failed = error.isNotEmpty;
          // 阶段只认 Core 下发的 phase，UI 不再用字节数或 busy 推断，避免没下完就报「下载完成」。
          // The stage comes from Core only; the UI never infers it from byte counts.
          final phase = '${updates['phase'] ?? ''}'.trim();
          final totalKnown = total > 0;
          final progress = totalKnown
              ? (downloaded / total).clamp(0.0, 1.0)
              : 0.0;
          final downloading = phase == 'downloading';
          // 下载解压走 phase；APK 内置 runtime 的本地解包走 installation 状态。
          // Downloads use phase; unpacking a bundled runtime uses the installation state.
          final extracting =
              phase == 'unpacking' || '${host.state['installation'] ?? ''}' == 'Extracting';
          final entries = dataNumber(host.state['extractionEntries']).toInt();
          final extractDone = dataNumber(host.state['extractionBytes']).toDouble();
          final extractTotal = dataNumber(host.state['extractionTotal']).toDouble();
          final extractProgress = extractTotal > 0
              ? (extractDone / extractTotal).clamp(0.0, 1.0)
              : null;
          final barProgress = downloading
              ? (totalKnown ? progress : null)
              : (extracting ? extractProgress : null);
          final done =
              installed && !downloading && !extracting && updates['busy'] != true;

          final (headline, detail) = switch ((failed, done)) {
            (true, _) => (l10n.tr('runtime_install_failed'), error),
            // 完成即自动返回概览，页面上不再堆一句说明。
            // The page pops right after completion, so no extra line is needed.
            (_, true) => (
              l10n.tr(
                _started ? 'runtime_install_done' : 'runtime_install_ready',
              ),
              '',
            ),
            _ when downloading => (
              l10n.tr('runtime_install_downloading'),
              totalKnown ? '${formatBytes(downloaded)} / ${formatBytes(total)}' : '',
            ),
            _ when extracting => (
              l10n.tr('runtime_install_unpacking'),
              _extractDetail(
                l10n,
                entries: entries,
                percent: extractProgress == null
                    ? null
                    : (extractProgress * 100).toStringAsFixed(0),
              ),
            ),
            _ => (l10n.tr('runtime_install_preparing'), ''),
          };

          return ListView(
            padding: fl.pageListPadding(
              context,
            ).add(const EdgeInsets.only(top: 18)),
            children: [
              DashCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          failed
                              ? Icons.error_outline_rounded
                              : done
                              ? Icons.check_circle_rounded
                              : Icons.download_for_offline_outlined,
                          size: 22,
                          color: failed
                              ? cs.error
                              : done
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            headline,
                            style: p.AppTextStyle.headline.of(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (!failed && !done) ...[
                      if (barProgress == null)
                        const p.LinearProgressIndicator(minHeight: 6)
                      else
                        TweenAnimationBuilder<double>(
                          // 下载与解包分别计量，切换阶段时从该阶段已知的进度开始。
                          key: ValueKey(downloading),
                          tween: Tween(end: barProgress),
                          duration: const Duration(milliseconds: 220),
                          builder: (context, value, _) =>
                              p.LinearProgressIndicator(
                                value: value,
                                minHeight: 6,
                              ),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              detail,
                              style: p.AppTextStyle.footnote.of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                          if (downloading && totalKnown)
                            Text(
                              '${(progress * 100).toStringAsFixed(0)}%',
                              style: p.AppTextStyle.footnote.of(context)
                                  .copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                        ],
                      ),
                    ] else if (detail.isNotEmpty)
                      Text(
                        detail,
                        style: p.AppTextStyle.footnote.of(
                          context,
                        ).copyWith(color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              AppFilledButton(
                onPressed: failed
                    ? _retry
                    : _started
                    ? () => Navigator.of(context).maybePop()
                    : () => unawaited(_begin()),
                child: Text(
                  l10n.tr(
                    failed
                        ? 'runtime_install_retry'
                        : _started
                        ? 'runtime_install_background'
                        : 'runtime_install_start',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
