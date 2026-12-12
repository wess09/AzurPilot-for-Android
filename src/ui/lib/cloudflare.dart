import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' show GlyphIcon, Glyphs;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';

import 'fl_ui/fl_ui.dart' as fl;
import 'data.dart';
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';
import 'widgets.dart' show copyTextToClipboard;

/// Mounted only for a connected local runtime. Reconnects discard stale requests.
class LocalRemoteSettings extends StatefulWidget {
  const LocalRemoteSettings({super.key, required this.host});
  final Host host;

  @override
  State<LocalRemoteSettings> createState() => _LocalRemoteSettingsState();
}

class _LocalRemoteSettingsState extends State<LocalRemoteSettings> {
  late final target = widget.host.state['target'];
  Map<String, dynamic>? settings;
  String? error;
  int request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(reload());
  }

  bool get active =>
      mounted &&
      widget.host.local &&
      widget.host.connected &&
      widget.host.state['target'] == target;

  Future<Map<String, dynamic>?> reload() async {
    if (!active) return null;
    final current = ++request;
    try {
      final next = requireDataMap(await widget.host.apiQuiet('settings.get'));
      if (!mounted || !active || current != request) return null;
      if (next['remote'] is! Map) {
        throw FormatException(AppLocalizations.of(context).opFailedRetry);
      }
      setState(() {
        settings = next;
        error = null;
      });
      return next;
    } catch (failure) {
      if (active && current == request) setState(() => error = '$failure');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (settings != null && error == null) {
      return CloudflarePanel(
        host: widget.host,
        settings: settings!,
        reload: reload,
        runtimeOnly: true,
      );
    }
    return p.generateSection(
      title: l10n.cfRemoteAccess,
      items: [
        fl.ListItem(
          title: Text(error ?? l10n.loading),
          trailing: error == null
              ? null
              : AppTextButton(
                  onPressed: reload,
                  child: Text(l10n.refreshStatus),
                ),
        ),
      ],
    );
  }
}

/// 发布、配对和撤销全部调用 AP 自身 API，不在宿主另存业务设置。
/// Publishing, pairing, and revocation use AP APIs without separate host business settings.
class CloudflarePanel extends StatefulWidget {
  const CloudflarePanel({
    super.key,
    required this.host,
    required this.settings,
    required this.reload,
    this.runtimeOnly = false,
  });
  final Host host;
  final Map<String, dynamic> settings;
  final Future<Map<String, dynamic>?> Function() reload;
  final bool runtimeOnly;
  @override
  State<CloudflarePanel> createState() => _CloudflarePanelState();
}

class _CloudflarePanelState extends State<CloudflarePanel> {
  List<dynamic> clients = [];
  Map<String, dynamic>? pairing;
  String state = '', error = '', message = '';
  bool busy = false, polling = false;
  Timer? timer;
  Timer? runtimePollTimer;
  int generation = 0;
  late final target = widget.host.state['target'];

  Future<dynamic> api(String method, [Map<String, dynamic> params = const {}]) {
    if (widget.host.state['target'] != target) {
      // 目标已切换才提示;未挂载时无 UI 可展示,直接给占位错误即可。
      throw mounted
          ? StateError(AppLocalizations.of(context).targetChangedError)
          : StateError('connection target changed');
    }
    return widget.host.call('api', {
      'target': target,
      'method': method,
      'params': params,
    });
  }

  Map get remote => dataMap(widget.settings['remote']);
  bool configured(Map<String, dynamic> settings) {
    for (final group in dataRecords(settings['groups'])) {
      if (group['key'] != 'RemoteAccess') continue;
      for (final field in dataRecords(group['fields'])) {
        if (field['key'] == 'EnableRemoteAccess' && field['value'] is bool) {
          return field['value'] as bool;
        }
      }
    }
    return dataMap(settings['remote'])['enabled'] == true;
  }

  bool get canPair =>
      configured(widget.settings) &&
      remote['enabled'] == true &&
      ['registered', 'cloudflare_ready'].contains(remote['state']) &&
      '${remote['address'] ?? ''}'.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.runtimeOnly) {
      runtimePollTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) {
          if (!mounted || busy) return;
          if (configured(widget.settings) &&
              '${remote['address'] ?? ''}'.isEmpty) {
            unawaited(widget.reload());
          }
        },
      );
      return;
    }
    unawaited(readClients());
    timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(poll()),
    );
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    runtimePollTimer?.cancel();
    super.dispose();
  }

  Future<void> readClients() async {
    final current = generation;
    try {
      final result = await api('remote.clients');
      if (mounted && current == generation) {
        if (result is! List)
          throw FormatException(
            AppLocalizations.of(context).clientsUnavailable,
          );
        setState(
          () =>
              clients = dataRecords(result)
                  .where((client) => client['id'] is String)
                  .toList(),
        );
      }
    } catch (failure) {
      if (mounted && current == generation) setState(() => error = '$failure');
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool? savedLan;

  Future<void> configureLan(bool enabled) => run(() async {
    final l10n = AppLocalizations.of(context);
    if (!widget.host.local || widget.host.state['target'] != target) {
      throw StateError(l10n.targetChangedError);
    }
    final result = await widget.host.call('setLanAccess', {
      'target': target,
      'enabled': enabled,
    });
    if (!mounted) return;
    if (result != enabled) throw StateError(l10n.opFailedRetry);
    setState(() {
      savedLan = enabled;
      message = l10n.settingsSavedRestart;
    });
  });

  Future<void> configure(bool enabled) => run(() async {
    final l10n = AppLocalizations.of(context);
    await api('settings.patch', {
      'values': {
        'EnableRemoteAccess': enabled,
        'RemoteAccessMode': 'cloudflare',
      },
    });
    if (!mounted) return;
    final saved = await widget.reload();
    if (!mounted) return;
    if (saved == null || configured(saved) != enabled) {
      setState(() {
        message = '';
        error = l10n.opFailedRetry;
      });
      return;
    }
    setState(() => message = l10n.settingsSavedRestart);
  });

  Future<void> createPairing() => run(() async {
    final current = ++generation;
    final old = pairing;
    if (old != null && state != 'claimed') {
      await api('remote.revoke', {'id': old['client_id']});
    }
    final result = requireDataMap(await api('remote.pair.create'));
    if (!mounted || current != generation) return;
    // AP 仍沿用此字段名；只把其内容编码为标准二维码，不加载旧自定义编码器。
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch('${result['particle_secret']}') ||
        result['id'] is! String ||
        result['client_id'] is! String ||
        result['expires_at'] is! num ||
        !(result['expires_at'] as num).isFinite) {
      throw FormatException(AppLocalizations.of(context).invalidPairInfo);
    }
    setState(() {
      pairing = result;
      state = 'pending';
    });
    await readClients();
  });

  Future<void> poll() async {
    if (polling || busy || !mounted || pairing == null || state != 'pending') {
      return;
    }
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 >=
        (pairing!['expires_at'] as num)) {
      setState(() => state = 'expired');
      return;
    }
    polling = true;
    final current = generation;
    try {
      final result = requireDataMap(
        await api('remote.pair.status', {'id': pairing!['id']}),
      );
      if (!mounted || current != generation) return;
      final next = '${result['state']}';
      if (!['pending', 'claimed', 'expired'].contains(next)) {
        throw FormatException(AppLocalizations.of(context).invalidPairState);
      }
      setState(() {
        state = next;
        error = '';
      });
      if (next == 'claimed') await readClients();
    } catch (failure) {
      if (mounted && current == generation) setState(() => error = '$failure');
    } finally {
      polling = false;
    }
  }

  Future<void> _copyAddress(String address) async {
    final l10n = AppLocalizations.of(context);
    try {
      await copyTextToClipboard(address);
      if (mounted) p.BannerHost.maybeOf(context)?.show(l10n.infoCopied);
    } catch (_) {
      if (mounted) setState(() => error = l10n.clipboardUnavailable);
    }
  }

  Future<void> _editPassword() async {
    final l10n = AppLocalizations.of(context);
    final next = await p.showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: p.InputDialog(
        title: l10n.saveApPassword,
        value: '',
        labelText: l10n.apPasswordHint,
        obscureText: true,
      ),
    );
    if (next == null || next.isEmpty || !mounted) return;
    await run(() async {
      await api('settings.patch', {
        'values': {'Password': next},
      });
      if (mounted) {
        setState(() => message = l10n.passwordSavedRestart);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final enabled = configured(widget.settings);
    final statusText = remote['state'] == 'cloudflare_ready'
        ? l10n.cfTunnelReady
        : canPair
        ? l10n.cfDeviceRegistered
        : l10n.cfCurrentState('${remote['state'] ?? 'stopped'}');
    final address = '${remote['address'] ?? ''}';
    final remoteError = '${remote['error'] ?? ''}';

    final passwordRow = fl.ListItem(
      title: Text(l10n.saveApPassword),
      trailing: const GlyphIcon(Glyphs.chevronForward),
      onTap: busy ? null : () => unawaited(_editPassword()),
    );
    if (widget.runtimeOnly) {
      final lanOn = savedLan ?? widget.host.state['lanAccessEnabled'] == true;
      final lanUrl = '${widget.host.state['lanAccessUrl'] ?? ''}';
      return p.generateSection(
        title: l10n.serviceRemoteSection,
        footer: error.isNotEmpty
            ? error
            : message.isEmpty
            ? null
            : message,
        items: [
          fl.ListItem.toggle(
            title: Text(l10n.lanAccess),
            value: lanOn,
            onChanged: busy ? null : configureLan,
          ),
          if (lanOn && lanUrl.isNotEmpty)
            fl.ListItem(
              title: p.SelectableText(lanUrl),
              trailing: AppTextButton(
                onPressed: () => _copyAddress(lanUrl),
                child: Text(l10n.copy),
              ),
            ),
          fl.ListItem.toggle(
            title: Text(l10n.cfRemoteAccess),
            subtitle: address.isEmpty ? Text(statusText) : null,
            value: enabled,
            onChanged: busy ? null : configure,
          ),
          if (address.isNotEmpty)
            fl.ListItem(
              title: p.SelectableText(address),
              trailing: AppTextButton(
                onPressed: () => _copyAddress(address),
                child: Text(l10n.copy),
              ),
            ),
          if (enabled && address.isEmpty && remoteError.isNotEmpty)
            fl.ListItem(
              title: Text(remoteError, style: TextStyle(color: cs.error)),
            ),
          passwordRow,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        p.generateSection(
          title: l10n.cfRemoteAccess,
          items: [
            fl.ListItem(
              title: Text(statusText),
              subtitle: address.isEmpty && remoteError.isNotEmpty
                  ? Text(remoteError, style: TextStyle(color: cs.error))
                  : null,
              trailing: AppTextButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        await widget.reload();
                        if (mounted) await readClients();
                      }),
                child: Text(l10n.refreshStatus),
              ),
            ),
            if (address.isNotEmpty)
              fl.ListItem(
                title: p.SelectableText(address),
                trailing: AppTextButton(
                  onPressed: () => _copyAddress(address),
                  child: Text(l10n.copy),
                ),
              ),
            fl.ListItem(
              title: Text(enabled ? l10n.disableRemote : l10n.enableCloudflare),
              subtitle: message.isNotEmpty ? Text(message) : null,
              trailing: p.Switch(
                value: enabled,
                onChanged: busy ? null : configure,
              ),
              onTap: busy ? null : () => configure(!enabled),
            ),
            passwordRow,
            fl.ListItem(
              title: Text(
                pairing == null ? l10n.createPairQr : l10n.recreatePairQr,
              ),
              subtitle: state == 'claimed'
                  ? Text(l10n.pairSuccess)
                  : state == 'expired'
                  ? Text(l10n.qrExpired)
                  : pairing != null && state == 'pending'
                  ? Text(l10n.pairWithOtherDevice)
                  : null,
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onTap: canPair && !busy ? () => unawaited(createPairing()) : null,
            ),
            if (pairing != null && state == 'pending')
              fl.ListItem(
                title: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: QrImageView(
                      data:
                          'azurpilot://pair?secret=${pairing!['particle_secret']}',
                      size: 232,
                      padding: const EdgeInsets.all(20),
                      backgroundColor: const Color(0xffffffff),
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                      semanticsLabel: l10n.pairQrSemantic,
                    ),
                  ),
                ),
              ),
          ],
          footer: error.isNotEmpty ? error : null,
        ),
        p.generateSection(
          title: l10n.authorizedClients,
          items: [
            if (clients.isEmpty)
              fl.ListItem(title: Text(l10n.noAuthorizedClients))
            else
              for (final client in clients)
                fl.ListItem(
                  title: Text('${client['id']}'),
                  trailing: AppTextButton(
                    onPressed: busy
                        ? null
                        : () => run(() async {
                            await api('remote.revoke', {'id': client['id']});
                            if (pairing?['client_id'] == client['id']) {
                              generation++;
                              pairing = null;
                              state = '';
                            }
                            await readClients();
                          }),
                    child: Text(
                      l10n.revokeAuth,
                      style: TextStyle(color: cs.error),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
