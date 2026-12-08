import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:prism_ui/prism_ui.dart' as p;

import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';

/// 内置 Shizuku 的激活、配对与离线重连入口。
/// Embedded Shizuku activation, pairing, and offline reconnection.
class EmbeddedShizukuPage extends StatefulWidget {
  const EmbeddedShizukuPage({super.key, required this.host});
  final Host host;

  @override
  State<EmbeddedShizukuPage> createState() => _EmbeddedShizukuPageState();
}

class _EmbeddedShizukuPageState extends State<EmbeddedShizukuPage> {
  final _pairPort = TextEditingController();
  final _code = TextEditingController();
  final _connectPort = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _pairPort.dispose();
    _code.dispose();
    _connectPort.dispose();
    super.dispose();
  }

  Future<void> _run(
    String command, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (command == 'startAdbPairingNotification' &&
          await widget.host.call('system.notificationPermission') != true) {
        if (mounted) setState(() => _message = l10n.allowNotificationOrSplit);
        return;
      }
      await widget.host.call('setBackend', {'backend': 'SHIZUKU'});
      await widget.host.call(command, args);
      if (mounted)
        setState(
          () => _message = command == 'startAdbPairingNotification'
              ? l10n.pairingNotifyOn
              : l10n.embeddedActivated,
        );
    } catch (error) {
      if (mounted)
        setState(
          () => _message = error is PlatformException
              ? error.message ?? l10n.opFailedRetry
              : l10n.opFailedCheckAdb,
        );
    } finally {
      _code.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _portField(TextEditingController controller, String label) =>
      p.TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: p.InputDecoration(hintText: label),
        onChanged: (_) => setState(() {}),
      );

  int? _port(TextEditingController controller) {
    final value = int.tryParse(controller.text);
    return value != null && value > 0 && value <= 65535 ? value : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.host,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final device = dataMap(widget.host.state['device']);
      final ready = device['embeddedAdbReady'] == true;
      final external = device['shizukuGranted'] == true && !ready;
      final busy = _busy || device['embeddedAdbStatus'] == 'Working';
      final supported = device['wirelessPairingSupported'] == true;
      return fl.Scaffold(
        title: l10n.embeddedShizukuTitle,
        body: ListView(
          padding: fl.pageListPadding(context),
          children: [
            p.generateSection(
              title: ready
                  ? l10n.embeddedActivated
                  : busy
                  ? l10n.connectingShort
                  : external
                  ? l10n.externalShizukuGranted
                  : l10n.notActivated,
              footer: _message,
              items: [
                fl.ListItem(
                  title: Text(l10n.noManagerNeeded),
                  subtitle: Text(l10n.activateBenefit),
                ),
                fl.ListItem(
                  title: Text(ready ? l10n.reconnect : l10n.startOrReconnect),
                  onTap: busy ? null : () => _run('activateAdb'),
                ),
                fl.ListItem(
                  title: Text(l10n.openDebugSettings),
                  onTap: () => widget.host.call('system.developerSettings'),
                ),
                if (ready)
                  fl.ListItem(
                    title: Text(l10n.backToApp),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            p.generateSection(
              title: l10n.devicePairing,
              footer: supported
                  ? l10n.pairingGuide
                  : l10n.legacyAdbGuide,
              items: [
                if (supported)
                  fl.ListItem(
                    title: Text(l10n.notifyQuickPair),
                    onTap: busy
                        ? null
                        : () => _run('startAdbPairingNotification'),
                  ),
              ],
            ),
            if (supported) ...[
              const SizedBox(height: 12),
              _portField(_pairPort, l10n.pairPort),
              const SizedBox(height: 8),
              p.TextFormField(
                controller: _code,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: p.InputDecoration(hintText: l10n.pairCodeHint),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              AppFilledButton(
                onPressed:
                    busy || _port(_pairPort) == null || _code.text.length != 6
                    ? null
                    : () => _run('pairAdb', {
                        'port': _port(_pairPort),
                        'code': _code.text,
                      }),
                child: Text(l10n.pairAndStart),
              ),
            ],
            const SizedBox(height: 20),
            Text(l10n.specifyConnectPort),
            const SizedBox(height: 8),
            _portField(_connectPort, l10n.wirelessConnectPort),
            const SizedBox(height: 8),
            Text(l10n.connectPortExplain),
            const SizedBox(height: 8),
            AppFilledButton(
              onPressed: busy || _port(_connectPort) == null
                  ? null
                  : () => _run('activateAdb', {'port': _port(_connectPort)}),
              child: Text(l10n.connectAndStart),
            ),
          ],
        ),
      );
    },
  );
}
