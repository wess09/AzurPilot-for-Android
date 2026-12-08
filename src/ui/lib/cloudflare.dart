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

/// 发布、配对和撤销全部调用 AP 自身 API，不在宿主另存业务设置。
/// Publishing, pairing, and revocation use AP APIs without separate host business settings.
class CloudflarePanel extends StatefulWidget {
  const CloudflarePanel({
    super.key,
    required this.host,
    required this.settings,
    required this.reload,
  });
  final Host host;
  final Map<String, dynamic> settings;
  final Future<void> Function() reload;
  @override
  State<CloudflarePanel> createState() => _CloudflarePanelState();
}

class _CloudflarePanelState extends State<CloudflarePanel> {
  List<dynamic> clients = [];
  Map<String, dynamic>? pairing;
  String state = '', error = '', message = '';
  bool busy = false, polling = false;
  Timer? timer;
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
  bool get canPair =>
      remote['enabled'] == true &&
      ['registered', 'cloudflare_ready'].contains(remote['state']) &&
      '${remote['address'] ?? ''}'.isNotEmpty;

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  Future<void> readClients() async {
    final current = generation;
    try {
      final result = await api('remote.clients');
      if (mounted && current == generation) {
        if (result is! List) throw FormatException(AppLocalizations.of(context).clientsUnavailable);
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

  Future<void> configure(bool enabled) => run(() async {
    final l10n = AppLocalizations.of(context);
    await api('settings.patch', {
      'values': {
        'EnableRemoteAccess': enabled,
        'RemoteAccessMode': 'cloudflare',
      },
    });
    if (!mounted) return;
    setState(() => message = l10n.settingsSavedRestart);
    await widget.reload();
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
    final statusText = remote['state'] == 'cloudflare_ready'
        ? l10n.cfTunnelReady
        : canPair
        ? l10n.cfDeviceRegistered
        : l10n.cfCurrentState('${remote['state'] ?? 'stopped'}');
    final address = '${remote['address'] ?? ''}';
    final remoteError = '${remote['error'] ?? ''}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        p.generateSection(
          title: l10n.cfRemoteAccess,
          items: [
            fl.ListItem(
              title: Text(statusText),
              subtitle: address.isNotEmpty
                  ? p.SelectableText(address)
                  : remoteError.isNotEmpty
                  ? Text(remoteError, style: TextStyle(color: cs.error))
                  : null,
              trailing: AppTextButton(
                onPressed: busy ? null : widget.reload,
                child: Text(l10n.refreshStatus),
              ),
            ),
            fl.ListItem(
              title: Text(
                remote['enabled'] == true ? l10n.disableRemote : l10n.enableCloudflare,
              ),
              subtitle: message.isNotEmpty ? Text(message) : null,
              trailing: p.Switch(
                value: remote['enabled'] == true,
                onChanged: busy ? null : configure,
              ),
              onTap: busy ? null : () => configure(remote['enabled'] != true),
            ),
            if (message.isNotEmpty && widget.host.local)
              fl.ListItem(
                title: Text(l10n.restartLocalRuntime),
                trailing: const GlyphIcon(Glyphs.chevronForward),
                onTap: busy
                    ? null
                    : () => run(() async {
                        await widget.host.call('stopRuntime');
                        await widget.host.call('startRuntime');
                      }),
              ),
            fl.ListItem(
              title: Text(l10n.saveApPassword),
              subtitle: Text(l10n.apPasswordHint),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onTap: busy ? null : () => unawaited(_editPassword()),
            ),
            fl.ListItem(
              title: Text(pairing == null ? l10n.createPairQr : l10n.recreatePairQr),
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
                    child: Text(l10n.revokeAuth, style: TextStyle(color: cs.error)),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
