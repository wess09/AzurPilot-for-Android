import 'dart:async';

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
  Widget build(BuildContext context) {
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
                      l10n.connectionsHint,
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

class _PairingScannerState extends State<PairingScanner> {
  StreamSubscription<String>? subscription;
  bool busy = false;
  String? failure;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    subscription = widget.host.qrCodes.listen((payload) async {
      if (busy || !mounted) return;
      setState(() {
        busy = true;
        failure = null;
      });
      try {
        await widget.host.call('pairQr', {'payload': payload});
        if (mounted) Navigator.of(context).pop();
      } catch (error) {
        if (mounted)
          setState(() {
            busy = false;
            failure = '$error';
          });
      }
    });
  }

  @override
  void dispose() {
    unawaited(subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ColoredBox(
    color: p.Theme.of(context).scaffoldBackgroundColor,
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                AppTextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.back),
                ),
                Expanded(child: Text(l10n.scanPairQrTitle)),
              ],
            ),
          ),
          Expanded(
            child: AndroidView(
              key: ValueKey(generation),
              viewType: 'azurpilot/qr',
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  failure ?? (busy ? l10n.pairingNow : l10n.openQrOnOtherDevice),
                ),
                if (failure != null)
                  AppOutlinedButton(
                    onPressed: () => setState(() {
                      generation++;
                      failure = null;
                    }),
                    child: Text(l10n.rescan),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  }
}
