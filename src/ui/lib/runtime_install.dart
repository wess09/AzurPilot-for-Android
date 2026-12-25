import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'cloudflare.dart';
import 'dashboard_kit.dart';
import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'management.dart' show MirrorSourceSection;
import 'press_buttons.dart';
import 'update_dialog.dart';
import 'widgets.dart';

final _updateNetworkErrorPattern = RegExp(
  r'UPDATE_NETWORK_ERROR|unable to resolve host|unknownhost|sockettimeout|socketexception|connectexception|sslhandshake|sslexception|failed to connect|connection refused|connection reset|network is unreachable|timed out|unexpected end of stream|temporary failure in name resolution|name or service not known|connectionerror|readtimeout|connecttimeout|urlerror|remotedisconnected|clientexception|http\s*5\d\d',
  caseSensitive: false,
);

/// 将更新流水线或热更新返回的底层网络异常统一映射为当前界面语言的可读提示。
String localizeUpdateError(AppLocalizations l10n, String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (_updateNetworkErrorPattern.hasMatch(trimmed)) {
    return l10n.updateNetworkError;
  }
  return trimmed;
}

/// 运行环境页：展示安装进度，并集中管理运行时的更新、热更新与下载渠道。
/// Runtime page: install progress plus all runtime update and source settings.
class RuntimeInstallPage extends StatefulWidget {
  const RuntimeInstallPage({
    super.key,
    required this.host,
    this.autoStart = false,
  });

  final Host host;

  /// 是否在进入页面后自动开始安装；默认不自动下载，需由用户点击触发。
  /// Whether to start installing on entry; defaults to false so downloads require explicit user action.
  final bool autoStart;

  @override
  State<RuntimeInstallPage> createState() => _RuntimeInstallPageState();
}

class _RuntimeInstallPageState extends State<RuntimeInstallPage> {
  var _started = false;
  var _reinstalling = false;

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
    return '${widget.host.state['installation'] ?? ''}' == 'Extracting' ||
        updates['busy'] == true ||
        '${updates['phase'] ?? ''}'.trim().isNotEmpty;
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
    if (!mounted) return;
    if (widget.host.state['installed'] != true) {
      // command() 会吞掉异常；没装成就必须释放重试按钮。
      // command() swallows errors, so reset the retry gate when install did not land.
      setState(() => _started = false);
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) await Navigator.of(context).maybePop();
  }

  void _retry() {
    if (_started) return;
    unawaited(_begin());
  }

  /// 一键重装：停掉卡住的会话，下载最新运行环境覆盖安装，再重新启动。
  /// One-tap reinstall: stop the stuck session, download the latest runtime,
  /// install it over the old one, then start again.
  Future<void> _reinstallLatest() async {
    if (_reinstalling) return;
    setState(() => _reinstalling = true);
    try {
      // 先停掉可能卡在启动中的会话，避免新旧进程互相抢占。
      await widget.host.command('stopRuntime');
      await widget.host.command('installRuntime');
      if (widget.host.state['installed'] == true) {
        try {
          await widget.host.call('startRuntime');
        } catch (_) {
          // 启动失败由 runtimeError / failure 横幅呈现，不升级为全局崩溃弹窗。
          // A start failure stays on the page as an error, not a Flutter crash dialog.
        }
      }
    } catch (_) {
      // 重装失败由 Host.failure 横幅呈现。
    } finally {
      if (mounted) setState(() => _reinstalling = false);
    }
  }

  /// 解压阶段的副标题只保留进度数字，不加任何解释性文案。
  /// The unpacking detail keeps the numbers only, no explanatory copy.
  String _extractDetail(
    AppLocalizations l10n, {
    required int entries,
    String? percent,
  }) {
    final parts = <String>[
      if (entries > 0) l10n.runtimeInstallEntries(entries),
      if (percent != null) '$percent%',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    return fl.Scaffold(
      title: l10n.runtimeLabel,
      body: ListenableBuilder(
        listenable: host,
        builder: (context, _) {
          final updates = dataMap(host.state['updates']);
          final downloaded = dataNumber(updates['downloadedBytes']).toDouble();
          final total = dataNumber(updates['totalBytes']).toDouble();
          final installed = host.state['installed'] == true;
          final rawError = '${updates['error'] ?? ''}'.trim();
          final error = localizeUpdateError(l10n, rawError);
          // 已安装时，检查/更新失败不应把状态卡写成「安装失败」。
          // Once installed, a failed check must not turn the card into an install failure.
          final failed = error.isNotEmpty && !installed;
          final runtimeError = '${host.state['runtimeError'] ?? ''}'.trim();
          final runtimeState = '${host.state['runtime'] ?? ''}';
          final starting = runtimeState == 'starting';
          final running = runtimeState == 'running';
          // 阶段只认 Core 下发的 phase，UI 不再用字节数或 busy 推断，避免没下完就报「下载完成」。
          // The stage comes from Core only; the UI never infers it from byte counts.
          final phase = '${updates['phase'] ?? ''}'.trim();
          final totalKnown = total > 0;
          final progress = totalKnown
              ? (downloaded / total).clamp(0.0, 1.0)
              : 0.0;
          final downloading = phase == 'downloading';
          // 下载与解压阶段都来自 Core：unpacking 是下载后的安装解包，
          // installation=Extracting 是安装事务里的解包状态，两者合并展示。
          // Both stages come from Core: "unpacking" follows the download, and
          // installation=Extracting reports the install transaction's extraction.
          final extracting =
              phase == 'unpacking' ||
              '${host.state['installation'] ?? ''}' == 'Extracting';
          final entries = dataNumber(host.state['extractionEntries']).toInt();
          final extractDone = dataNumber(host.state['extractionBytes'])
              .toDouble();
          final extractTotal = dataNumber(host.state['extractionTotal'])
              .toDouble();
          final extractProgress = extractTotal > 0
              ? (extractDone / extractTotal).clamp(0.0, 1.0)
              : null;
          final barProgress = downloading
              ? (totalKnown ? progress : null)
              : (extracting ? extractProgress : null);
          final done =
              installed &&
              !downloading &&
              !extracting &&
              updates['busy'] != true;

          // 运行状态标签：与概览页同源，避免运行环境页只显示「已就绪」而无法看出服务是否启动。
          // Mirror the overview status so the page shows whether the service is actually running.
          final status = switch ('${host.state['runtime'] ?? ''}') {
            'running' => (label: l10n.statusRunning, tone: DashChipTone.ok),
            'starting' => (label: l10n.statusStarting, tone: DashChipTone.warn),
            // 服务启动失败不等于安装失败，避免与「已就绪」文案冲突。
            'failed' => (label: l10n.statusNotRunning, tone: DashChipTone.warn),
            _ => (label: l10n.statusNotRunning, tone: DashChipTone.idle),
          };
          // 版本号是 commit hash，chip 里只会被截断成一串乱码，这里只给结论。
          // Runtime versions are commit hashes; truncating one inside the chip
          // produces noise, so the chip states the conclusion only.
          final versionText = done
              ? (updates['runtime'] != null
                    ? l10n.updateAvailable
                    : l10n.upToDate)
              : '';

          final (headline, detail) = switch ((failed, done)) {
            (true, _) => (l10n.runtimeInstallFailed, error),
            // 一行式状态：标题即真实状态，版本放在右侧 chip，不再重复显示。
            // 启动失败时把原因留在卡片里，否则界面只剩「未运行」，用户无从判断。
            // Single-line status: headline is the state, version goes in the chip.
            // A start failure keeps its reason on the card; otherwise the page only
            // says "not running" and the user cannot tell why.
            (_, true) => (status.label, runtimeError),
            _ when downloading => (
              l10n.runtimeInstallDownloading,
              totalKnown
                  ? '${formatBytes(downloaded)} / ${formatBytes(total)}'
                  : '',
            ),
            _ when extracting => (
              l10n.runtimeInstallUnpacking,
              _extractDetail(
                l10n,
                entries: entries,
                percent: extractProgress == null
                    ? null
                    : (extractProgress * 100).toStringAsFixed(0),
              ),
            ),
            _ => (
              _started || updates['busy'] == true
                  ? l10n.runtimeInstallPreparing
                  : l10n.installRuntime,
              '',
            ),
          };

          return ListView(
            padding: fl
                .pageListPadding(context)
                .add(const EdgeInsets.only(top: 18)),
            children: [
              DashCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        // 图标必须与状态一致：启动中用转圈，运行中用对勾，
                        // 失败用警示，安装中显示下载图标。
                        // The icon must match the state: spinner while starting,
                        // check when running, warning on failure, download while installing.
                        if (done && starting)
                          p.ActivityIndicator(size: 30, color: cs.primary)
                        else
                          Icon(
                            failed
                                ? Icons.error_outline_rounded
                                : done && running
                                ? Icons.check_circle_rounded
                                : done
                                ? Icons.pause_circle_outline_rounded
                                : Icons.download_for_offline_outlined,
                            size: 30,
                            color: failed
                                ? cs.error
                                : done && running
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            headline,
                            style: p.AppTextStyle.headline.of(context),
                          ),
                        ),
                        if (done && versionText.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          DashChip(label: versionText, tone: status.tone),
                        ],
                      ],
                    ),
                    // 启动中也要有进度反馈；下载/解包按真实进度推进。
                    // Starting also gets a progress indicator; downloads and
                    // unpacking advance with real progress.
                    if (downloading || extracting || (done && starting)) ...[
                      const SizedBox(height: 12),
                      // 进度未知（总字节数未就绪）时不能构造 end 为 null 的 Tween：
                      // release 下 TweenAnimationBuilder 会先把内部 tween 置空再取值，
                      // 触发 "Null check operator used on a null value" 崩溃。
                      // An unknown total must not produce a Tween with a null end:
                      // in release builds TweenAnimationBuilder clears its internal
                      // tween first and then null-checks it, which crashes the frame.
                      if ((downloading || extracting) && barProgress != null)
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
                        )
                      else
                        const p.LinearProgressIndicator(minHeight: 6),
                    ],
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              detail,
                              style: p.AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                          if (downloading && totalKnown)
                            Text(
                              '${(progress * 100).toStringAsFixed(0)}%',
                              style: p.AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              AppFilledButton(
                // 已安装时主按钮即「一键下载最新版重装」：卡在启动也能一键恢复。
                // Once installed the primary action downloads the latest runtime
                // and reinstalls, which also recovers a session stuck on startup.
                onPressed: _reinstalling || updates['busy'] == true
                    ? null
                    : failed
                    ? _retry
                    : _started
                    ? () => Navigator.of(context).maybePop()
                    : done
                    ? () => unawaited(_reinstallLatest())
                    : () => unawaited(_begin()),
                child: Text(
                  _reinstalling
                      ? l10n.runtimeReinstalling
                      : failed
                      ? l10n.runtimeInstallRetry
                      : _started
                      ? l10n.runtimeInstallBackground
                      : done
                      ? l10n.runtimeReinstallLatest
                      : l10n.runtimeInstallStart,
                ),
              ),
              const SizedBox(height: 18),
              RuntimeUpdatePanel(host: host),
            ],
          );
        },
      ),
    );
  }
}

/// 运行环境相关配置：版本检查、完整更新、热更新、下载渠道与重启。
/// Runtime-specific settings grouped on the runtime page.
class RuntimeUpdatePanel extends StatelessWidget {
  const RuntimeUpdatePanel({super.key, required this.host});
  final Host host;

  Future<void> _rollback(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final version = host.state['previousRuntimeVersion'];
    final revision = host.state['runtimeSwitchRevision'];
    final confirmed = await p.showFloatingDialog<bool>(
      context: context,
      child: Builder(
        builder: (dialogContext) => p.AlertDialog(
          title: l10n.rollbackRuntime,
          child: Text(l10n.rollbackRuntimePrompt),
          actions: [
            AppTextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            AppTextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.rollbackRuntime),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true)
      await host.command('rollbackRuntime', {'version': version, 'revision': revision});
  }

  Future<void> _confirmHotUpdate(BuildContext context, AppLocalizations l10n) async {
    final confirmed = await showUpdateConfirmation(
      context, title: l10n.hotUpdatePrompt, confirmLabel: l10n.hotUpdateApply,
    );
    if (confirmed == true && context.mounted) {
      await host.command('hotUpdateApply');
    }
  }

  static String _shortHash(Object? raw) {
    final value = '${raw ?? ''}'.trim();
    if (value.isEmpty) return '';
    return value.length > 8 ? value.substring(0, 7) : value;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final cs = p.Theme.of(context).colorScheme;
        final updates = dataMap(host.state['updates']);
        final hotUpdate = dataMap(host.state['hotUpdate']);
        final installed = host.state['installed'] == true;
        final hotUpdateRunning = hotUpdate['busy'] == true;
        final hotUpdateFullRequired =
            hotUpdate['requiresRuntimeUpdate'] == true;
        final hotUpdateAvailable =
            hotUpdate['available'] == true &&
            hotUpdate['enabled'] == true &&
            !hotUpdateRunning &&
            !hotUpdateFullRequired;
        // 摘要行已删除：状态由操作行本身表达，不再多占一行。
        // The summary row is gone; the action row alone carries the state.
        final rawHotUpdateError = (hotUpdate['error'] as String?)?.trim();
        final hotUpdateError = rawHotUpdateError == null
            ? null
            : localizeUpdateError(l10n, rawHotUpdateError);
        // 完整更新与热更新各自合并为一个智能按钮：有更新就更新，否则检查。
        // One smart action per update type: update when available, check otherwise.
        final runtimeUpdateAvailable = updates['runtime'] != null;
        // 只看更新自身的忙碌态，运行环境启动不应禁用检查更新。
        // Only the updater's own busy flag gates the action; runtime start must not.
        final updateBusy = updates['busy'] == true;
        final runtimeState = '${host.state['runtime'] ?? ''}';
        final hotUpdateBusyNow =
            hotUpdateRunning || hotUpdate['hostBusy'] == true;
        // 依赖变更时必须走完整更新，点击热更新行原本会静默失败，直接禁用并给原因。
        // A full update is required; disable the row instead of silently ignoring taps.
        final hotUpdateActionReady =
            runtimeState == 'running' &&
            !updateBusy &&
            !hotUpdateBusyNow &&
            !hotUpdateFullRequired;
        final String? hotUpdateHint = hotUpdateFullRequired
            ? l10n.hotUpdateFullRequired
            : runtimeState != 'running'
            ? l10n.hotUpdateRuntimeRequired
            : null;
        final phase = '${updates['phase'] ?? ''}'.trim();
        // 优先展示热更新提交，缺省时仅显示可识别的运行环境构建号。
        final installedVersion = formatUpdateVersionLabel(
          '${updates['installedRuntime'] ?? host.state['runtimeVersion'] ?? ''}',
        );
        final localHead = _shortHash(hotUpdate['localHead']);
        final runningHash = localHead.isNotEmpty
            ? localHead
            : installedVersion.startsWith('#') ? installedVersion : '';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            p.generateSection(
              title: l10n.versionCheck,
              footer: updates['error'] != null
                  ? localizeUpdateError(l10n, '${updates['error']}')
                  : null,
              items: [
                fl.ListItem(
                  leading: const Icon(Icons.restore_rounded, size: 20),
                  title: Text(l10n.rollbackRuntime),
                  subtitle: Text(
                    host.state['previousRuntimeVersion']?.toString() ??
                        l10n.noPreviousRuntime,
                  ),
                  onTap:
                      host.state['local'] == true &&
                          host.state['hasPreviousRuntime'] == true &&
                          host.state['previousRuntimeVersion'] != null &&
                          !updateBusy &&
                          !hotUpdateRunning &&
                          host.state['busy'] != true
                      ? () => unawaited(_rollback(context))
                      : null,
                ),
                fl.ListItem(
                  title: Text(l10n.runtimeLabel),
                  subtitle: runningHash.isEmpty ? null : Text(runningHash),
                  // 右侧保持结论文案，短哈希放在副标题避免被截断。
                  trailing: Text(
                    // 更新操作进行中不显示缓存的「可更新」，装完由后端清掉标记后显示已是最新。
                    // Hide the cached "update available" while an install runs; the
                    // backend clears the flag after success and the row shows up-to-date.
                    updateBusy || phase.isNotEmpty
                        ? switch (phase) {
                            'downloading' => l10n.runtimeInstallDownloading,
                            'unpacking' => l10n.runtimeInstallUnpacking,
                            _ => l10n.runtimeInstallPreparing,
                          }
                        : runtimeUpdateAvailable
                        ? l10n.updateAvailable
                        : updates['checked'] == true
                        ? l10n.upToDate
                        : l10n.notChecked,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
                fl.ListItem(
                  // 合并「检查更新 / 更新 Runtime」，点击后立即显示检查中与转圈，
                  // 不依赖运行环境状态，避免以前点了毫无反馈。
                  // Merge check/update into one smart action with instant busy feedback.
                  leading: updateBusy
                      ? p.ActivityIndicator(size: 20)
                      : Icon(
                          runtimeUpdateAvailable
                              ? Icons.download_rounded
                              : Icons.system_update_alt_rounded,
                          size: 20,
                        ),
                  title: Text(
                    updateBusy
                        ? switch (phase) {
                            'downloading' => l10n.runtimeInstallDownloading,
                            'unpacking' => l10n.runtimeInstallUnpacking,
                            _ => l10n.runtimeInstallPreparing,
                          }
                        : runtimeUpdateAvailable
                        ? l10n.updateRuntime
                        : l10n.checkUpdates,
                  ),
                  onTap: updateBusy
                      ? null
                      : () => unawaited(
                          runtimeUpdateAvailable
                              ? confirmAvailableUpdate(
                                  context,
                                  host: host,
                                  command: 'updateRuntime',
                                  currentVersion: installedVersion,
                                  targetVersion:
                                      '${updates['runtime'] ?? updates['latestRuntime'] ?? ''}',
                                  formatError: localizeUpdateError,
                                )
                              : checkThenPromptDialog(
                                  context,
                                  host: host,
                                  checkCommand: 'checkUpdates',
                                  applyCommand: 'updateRuntime',
                                  // 命令载荷优先，回读状态兜底：真实链路里状态推送可能晚于命令返回。
                                  // Command payload first, state as fallback: the
                                  // state push may lag behind the command return.
                                  found: (response) =>
                                      response['runtime'] != null ||
                                      dataMap(
                                            host.state['updates'],
                                          )['runtime'] !=
                                          null,
                                  upToDate: (_) => l10n.upToDate,
                                  prompt: (_) => l10n.runtimeUpdatePrompt,
                                  confirmLabel: l10n.updateInstallButton,
                                  onPrompt: (dialogContext, response) {
                                    final latest = dataMap(
                                      host.state['updates'],
                                    );
                                    final target =
                                        '${response['runtime'] ?? latest['runtime'] ?? latest['latestRuntime'] ?? ''}';
                                    return showUpdateReadyDialog(
                                      dialogContext,
                                      currentVersion: installedVersion,
                                      targetVersion: target,
                                      description: l10n.updateRuntimeReadyHint,
                                    );
                                  },
                                  onApply: (dialogContext, response) {
                                    final latest = dataMap(
                                      host.state['updates'],
                                    );
                                    final target =
                                        '${response['runtime'] ?? latest['runtime'] ?? latest['latestRuntime'] ?? ''}';
                                    return startUpdateWithDialog(
                                      dialogContext,
                                      host: host,
                                      command: 'updateRuntime',
                                      currentVersion: installedVersion,
                                      targetVersion: target,
                                      formatError: localizeUpdateError,
                                    );
                                  },
                                ),
                        ),
                ),
              ],
            ),
            if (installed) ...[
              const SizedBox(height: 14),
              p.generateSection(
                title: l10n.hotUpdate,
                footer: hotUpdateError?.isNotEmpty == true
                    ? hotUpdateError
                    : null,
                items: [
                  fl.ListItem(
                    // 只保留一个操作行：可用就应用，否则检查；忙碌时显示转圈，
                    // 不可用时置灰，避免看起来像「点了没反应」。
                    // One action row only: apply when available, check otherwise.
                    // Busy shows a spinner; disabled rows dim so taps are not dead-looking.
                    // 与「版本与检查」里的检查更新行同款图标，两个区块视觉一致。
                    // Same icon set as the check-updates row so both sections match.
                    leading: hotUpdateBusyNow
                        ? p.ActivityIndicator(size: 20)
                        : Icon(
                            hotUpdateAvailable
                                ? Icons.download_rounded
                                : Icons.system_update_alt_rounded,
                            size: 20,
                          ),
                    title: Text(
                      hotUpdateBusyNow
                          ? l10n.hotUpdateWorking
                          : hotUpdateAvailable
                          ? l10n.hotUpdateApply
                          : l10n.hotUpdateCheck,
                      style: hotUpdateActionReady
                          ? null
                          : TextStyle(color: cs.onSurfaceVariant),
                    ),
                    subtitle: hotUpdateHint == null
                        ? null
                        : Text(hotUpdateHint),
                    onTap: hotUpdateActionReady
                        ? () => unawaited(
                            hotUpdateAvailable
                                ? _confirmHotUpdate(context, l10n)
                                : checkThenPromptDialog(
                                    context,
                                    host: host,
                                    checkCommand: 'hotUpdateStatus',
                                    applyCommand: 'hotUpdateApply',
                                    found: (response) {
                                      final latest = response.isNotEmpty
                                          ? response
                                          : dataMap(host.state['hotUpdate']);
                                      return latest['available'] == true &&
                                          latest['enabled'] == true &&
                                          latest['requiresRuntimeUpdate'] !=
                                              true &&
                                          latest['busy'] != true;
                                    },
                                    upToDate: (response) =>
                                        response['requiresRuntimeUpdate'] ==
                                            true
                                        ? l10n.hotUpdateFullRequired
                                        : l10n.hotUpdateLatest,
                                    prompt: (_) => l10n.hotUpdatePrompt,
                                    confirmLabel: l10n.hotUpdateApply,
                                  ),
                          )
                        : null,
                  ),
                  fl.ListItem.toggle(
                    leading: const Icon(Icons.schedule_rounded, size: 20),
                    title: Text(l10n.hotUpdateAuto),
                    value: host.state['autoHotUpdateEnabled'] == true,
                    onChanged: (value) => unawaited(
                      host.command('setReleaseSource', {
                        'autoHotUpdateEnabled': value,
                      }),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            p.generateSection(
              // 宿主每 10 分钟检查一次宿主版本与运行环境，开关就在这里。
              // The host re-checks app and runtime releases every ten minutes.
              title: l10n.autoCheck,
              items: [
                fl.ListItem.toggle(
                  leading: const Icon(Icons.schedule_rounded, size: 20),
                  title: Text(l10n.dailyCheckUpdates),
                  value: host.state['autoUpdateEnabled'] == true,
                  onChanged: (value) => unawaited(
                    host.command('setReleaseSource', {
                      'autoUpdateEnabled': value,
                    }),
                  ),
                ),
                // 通知只在后台占用通知栏，前台由启动弹窗提示，因此可以独立关闭。
                // Notifications only cover the background case, so they toggle separately.
                fl.ListItem.toggle(
                  leading: const Icon(
                    Icons.notifications_active_rounded,
                    size: 20,
                  ),
                  title: Text(l10n.updateNotify),
                  subtitle: Text(l10n.updateNotifyDesc),
                  value: host.state['updateNotifyEnabled'] == true,
                  onChanged: (value) => unawaited(
                    host.command('setReleaseSource', {
                      'updateNotifyEnabled': value,
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MirrorSourceSection(host: host),
            if (installed && host.local) ...[
              const SizedBox(height: 14),
              if (host.connected && runtimeState == 'running')
                LocalRemoteSettings(
                  key: ValueKey(host.state['target']),
                  host: host,
                )
              else
                p.generateSection(
                  title: l10n.serviceRemoteSection,
                  items: [
                    fl.ListItem(
                      title: Text(
                        runtimeState == 'running' || runtimeState == 'starting'
                            ? l10n.connectingLocalService
                            : l10n.hotUpdateRuntimeRequired,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              p.generateSection(
                title: l10n.runtimeLabel,
                items: [
                  fl.ListItem(
                    leading: const Icon(Icons.refresh_rounded, size: 20),
                    title: Text(
                      runtimeState == 'stopped'
                          ? l10n.startRuntime
                          : l10n.restartLocalRuntime,
                    ),
                    onTap: host.state['busy'] == true || runtimeState == 'starting'
                        ? null
                        : () => unawaited(() async {
                            try {
                              if (runtimeState != 'stopped') {
                                await host.call('stopRuntime');
                              }
                              if (host.local) await host.command('startRuntime');
                            } catch (_) {
                              // Host displays failures. Never start after a failed stop.
                            }
                          }()),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
