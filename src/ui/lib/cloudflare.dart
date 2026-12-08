import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' show GlyphIcon, Glyphs;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';

import 'fl_ui/fl_ui.dart' as fl;
import 'data.dart';
import 'host.dart';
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
    if (!mounted || widget.host.state['target'] != target) {
      throw StateError('连接目标已改变，请重新操作');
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
        if (result is! List) throw const FormatException('客户端列表暂不可用，请重试');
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
    await api('settings.patch', {
      'values': {
        'EnableRemoteAccess': enabled,
        'RemoteAccessMode': 'cloudflare',
      },
    });
    if (!mounted) return;
    setState(() => message = '设置已保存，重启此 AzurPilot 后生效。');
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
      throw const FormatException('AP 返回了无效配对信息');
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
        throw const FormatException('AP 返回了无效配对状态');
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
    final next = await p.showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: const p.InputDialog(
        title: '保存 AP 访问密码',
        value: '',
        labelText: 'AzurPilot 访问密码（留空保持原值）',
        obscureText: true,
      ),
    );
    if (next == null || next.isEmpty || !mounted) return;
    await run(() async {
      await api('settings.patch', {
        'values': {'Password': next},
      });
      if (mounted) {
        setState(() => message = '密码已保存，重启此 AzurPilot 后生效。');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final statusText = remote['state'] == 'cloudflare_ready'
        ? 'Cloudflare 隧道已就绪'
        : canPair
        ? '设备已注册，连接时建立 Cloudflare 隧道'
        : '当前状态：${remote['state'] ?? 'stopped'}';
    final address = '${remote['address'] ?? ''}';
    final remoteError = '${remote['error'] ?? ''}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        p.generateSection(
          title: 'Cloudflare 远程访问',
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
                child: const Text('刷新状态'),
              ),
            ),
            fl.ListItem(
              title: Text(
                remote['enabled'] == true ? '关闭远程访问' : '启用 Cloudflare',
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
                title: const Text('重启本机运行环境'),
                trailing: const GlyphIcon(Glyphs.chevronForward),
                onTap: busy
                    ? null
                    : () => run(() async {
                        await widget.host.call('stopRuntime');
                        await widget.host.call('startRuntime');
                      }),
              ),
            fl.ListItem(
              title: const Text('保存 AP 访问密码'),
              subtitle: const Text('AzurPilot 访问密码（留空保持原值）'),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onTap: busy ? null : () => unawaited(_editPassword()),
            ),
            fl.ListItem(
              title: Text(pairing == null ? '生成配对二维码' : '重新生成二维码'),
              subtitle: state == 'claimed'
                  ? const Text('配对成功')
                  : state == 'expired'
                  ? const Text('二维码已过期，请重新生成。')
                  : pairing != null && state == 'pending'
                  ? const Text('用另一台设备扫码配对，二维码五分钟内有效。')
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
                      semanticsLabel: 'AzurPilot 一次性配对二维码',
                    ),
                  ),
                ),
              ),
          ],
          footer: error.isNotEmpty ? error : null,
        ),
        p.generateSection(
          title: '已授权客户端',
          items: [
            if (clients.isEmpty)
              const fl.ListItem(title: Text('暂无已授权客户端'))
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
                    child: Text('撤销授权', style: TextStyle(color: cs.error)),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}
