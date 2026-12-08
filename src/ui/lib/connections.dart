import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'host.dart';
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
    final cs = p.Theme.of(context).colorScheme;
    return Panel(
      icon: Icons.hub_outlined,
      title: 'AzurPilot 连接',
      trailing: StatusBadge(
        label: '${widget.host.state['connection'] ?? 'disconnected'}',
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
                      '${widget.host.state['name'] ?? '本机'}',
                      style: p.AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '扫码配对后，优先尝试直连，再尝试 P2P 和 Cloudflare',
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
              child: const Text('扫描配对二维码'),
            ),
            if (!widget.host.local) action(widget.host, '切回本机', 'connectLocal'),
            AppOutlinedButton(
              onPressed: widget.host.state['busy'] == true
                  ? null
                  : () => widget.host.command('reconnect'),
              child: const Text('重新连接'),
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
                      const StatusBadge(label: '当前连接', active: true, dot: true),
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
                      child: const Text('连接此设备'),
                    ),
                    AppTextButton(
                      onPressed: widget.host.state['busy'] == true
                          ? null
                          : () => widget.host.command('forgetTarget', {
                              'id': target['id'],
                            }),
                      child: const Text('移除本地记录'),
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
  Widget build(BuildContext context) => ColoredBox(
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
                  child: const Text('返回'),
                ),
                const Expanded(child: Text('扫描 AzurPilot 配对二维码')),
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
                  failure ?? (busy ? '正在配对…' : '在另一台设备的 AzurPilot 中打开配对二维码'),
                ),
                if (failure != null)
                  AppOutlinedButton(
                    onPressed: () => setState(() {
                      generation++;
                      failure = null;
                    }),
                    child: const Text('重新扫描'),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
