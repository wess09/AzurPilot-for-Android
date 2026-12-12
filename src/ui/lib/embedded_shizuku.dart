import 'dart:async';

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
import 'widgets.dart' show copyTextToClipboard;

/// 提权授权页：标准选项列表切换 Shizuku / Root，支持无线调试一键配对与电脑 ADB 授权。
/// Privilege setup page: standard options switcher for Shizuku / Root, one-tap pairing, and PC ADB auth.
class EmbeddedShizukuPage extends StatefulWidget {
  const EmbeddedShizukuPage({super.key, required this.host});
  final Host host;

  @override
  State<EmbeddedShizukuPage> createState() => _EmbeddedShizukuPageState();
}

class _EmbeddedShizukuPageState extends State<EmbeddedShizukuPage> {
  static const _defaultPcAdbCommand =
      'adb shell sh /storage/emulated/0/Android/data/com.azurpilot.ghio/files/start.sh';

  String _pcAdbCommand = _defaultPcAdbCommand;
  bool _busy = false;
  bool _isError = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_preparePcScript());
  }

  Future<void> _preparePcScript() async {
    try {
      final res = await widget.host.call('preparePcAdbScript');
      final cmd = (res is Map ? res['command'] : null) as String?;
      if (mounted && cmd != null && cmd.isNotEmpty) {
        setState(() => _pcAdbCommand = cmd);
      }
    } catch (_) {
      // 离线/测试环境保留默认路径命令即可。
    }
  }

  Future<void> _switchBackend(String backend) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _isError = false;
      _message = null;
    });
    try {
      await widget.host.call('setBackend', {'backend': backend});
    } catch (error) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _isError = true;
          _message = error is PlatformException
              ? error.message ?? l10n.opFailedRetry
              : l10n.opFailedCheckAdb;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(
    String command, {
    String backend = 'SHIZUKU',
    Map<String, dynamic> args = const {},
  }) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _isError = false;
      _message = null;
    });
    try {
      if (command == 'startAdbPairingNotification' &&
          await widget.host.call('system.notificationPermission') != true) {
        if (mounted) {
          setState(() {
            _isError = true;
            _message = l10n.allowNotificationOrSplit;
          });
        }
        return;
      }
      await widget.host.call('setBackend', {'backend': backend});
      await widget.host.call(command, args);
      if (mounted) {
        setState(() {
          _isError = false;
          _message = command == 'startAdbPairingNotification'
              ? l10n.pairingNotifyOn
              : null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isError = true;
          _message = error is PlatformException
              ? error.message ?? l10n.opFailedRetry
              : l10n.opFailedCheckAdb;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.host,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final cs = p.Theme.of(context).colorScheme;
      final device = dataMap(widget.host.state['device']);
      final selectedBackend = '${device['savedPrivilege'] ?? 'SHIZUKU'}';
      final isRoot = selectedBackend == 'ROOT';
      final ready = device['embeddedAdbReady'] == true;
      final external = device['shizukuGranted'] == true && !ready;
      final rootGranted = device['rootGranted'] == true;
      final granted = isRoot ? rootGranted : (ready || external);
      final busy = _busy || (!isRoot && device['embeddedAdbStatus'] == 'Working');
      final supported = device['wirelessPairingSupported'] == true;

      final (chipLabel, chipTone) = isRoot
          ? (
              rootGranted
                  ? (l10n.rootGrantedLabel, DashChipTone.ok)
                  : (l10n.notActivated, DashChipTone.idle)
            )
          : ready
          ? (l10n.embeddedActivated, DashChipTone.ok)
          : busy
          ? (l10n.connectingShort, DashChipTone.warn)
          : external
          ? (l10n.externalShizukuGranted, DashChipTone.ok)
          : (l10n.notActivated, DashChipTone.idle);

      return fl.Scaffold(
        title: l10n.embeddedShizukuTitle,
        body: Builder(
          builder: (innerContext) => ListView(
            padding: fl
                .pageListPadding(innerContext)
                .add(const EdgeInsets.only(top: 18)),
            children: [
              // 1. 标准切换列表（Shizuku / Root）
              p.generateSection(
                title: l10n.privilegeBackendTitle,
                items: [
                  fl.ListItem<String>.options(
                    leading: Icon(
                      granted
                          ? Icons.verified_user_outlined
                          : Icons.shield_outlined,
                      size: 20,
                    ),
                    title: Text(l10n.privilegeBackendTitle),
                    subtitle: Text(chipLabel),
                    options: const ['SHIZUKU', 'ROOT'],
                    value: isRoot ? 'ROOT' : 'SHIZUKU',
                    textBuilder: (v) => v == 'ROOT'
                        ? l10n.oobeBackendRoot
                        : l10n.oobeBackendShizuku,
                    onChanged: (v) {
                      if (!busy) unawaited(_switchBackend(v));
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. 状态与授权操作卡片（已授权时仅保留状态展示）
              DashCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashHeader(
                      icon: granted
                          ? Icons.verified_user_outlined
                          : Icons.shield_outlined,
                      title: isRoot
                          ? l10n.oobeBackendRoot
                          : l10n.oobeBackendShizuku,
                      trailing: [
                        DashChip(
                          label: chipLabel,
                          tone: chipTone,
                          dot: granted || busy,
                        ),
                      ],
                    ),
                    if (_message != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: (_isError
                                  ? cs.errorContainer
                                  : cs.primaryContainer)
                              .withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _isError
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 18,
                              color: _isError
                                  ? cs.onErrorContainer
                                  : cs.onPrimaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _message!,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _isError
                                      ? cs.onErrorContainer
                                      : cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (!granted) ...[
                      const SizedBox(height: 14),
                      if (isRoot)
                        AppFilledButton(
                          onPressed: busy
                              ? null
                              : () => _run(
                                    'requestPrivilege',
                                    backend: 'ROOT',
                                    args: const {'backend': 'ROOT'},
                                  ),
                          child: Text(l10n.authorizeRoot),
                        )
                      else ...[
                        AppFilledButton(
                          onPressed: busy ? null : () => _run('activateAdb'),
                          child: Text(l10n.startLabel),
                        ),
                        const SizedBox(height: 8),
                        AppOutlinedButton(
                          onPressed: () =>
                              widget.host.call('system.developerSettings'),
                          child: Text(l10n.openDeveloperOptions),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              if (!isRoot && !granted) ...[
                const SizedBox(height: 12),
                // 3. 无线调试一键配对 + 电脑 ADB 授权
                DashCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (supported) ...[
                        DashHeader(
                          icon: Icons.wifi_tethering_rounded,
                          title: l10n.devicePairing,
                        ),
                        const SizedBox(height: 12),
                        AppFilledButton(
                          onPressed: busy
                              ? null
                              : () => _run('startAdbPairingNotification'),
                          child: Text(l10n.oneTapPair),
                        ),
                        const SizedBox(height: 16),
                      ],
                      DashHeader(
                        icon: Icons.computer_rounded,
                        title: l10n.pcAdbAuthTitle,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _pcAdbCommand,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppTextButton(
                              onPressed: () async {
                                await _preparePcScript();
                                await copyTextToClipboard(_pcAdbCommand);
                                if (!mounted) return;
                                setState(() {
                                  _isError = false;
                                  _message = l10n.copiedAdbCommand;
                                });
                              },
                              child: Text(l10n.copyAdbCommand),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
