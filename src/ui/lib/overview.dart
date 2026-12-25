import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:prism_ui/shapes/shapes.dart' show MaterialShapes;

import 'connections.dart';
import 'dashboard_kit.dart';
import 'data.dart';
import 'embedded_shizuku.dart';
import 'host.dart';
import 'l10n.dart';
import 'overview_labels.dart';
import 'press_buttons.dart';
import 'runtime_install.dart';
import 'widgets.dart';

/// 概览主页：精简 FlClash Hero 状态卡、资源概览、中文任务计划（仅跳转配置）与彩色定高实时日志。
class Overview extends StatefulWidget {
  const Overview({
    super.key,
    required this.host,
    this.onOpenHostLogs,
    this.onOpenConfig,
  });
  final Host host;
  final VoidCallback? onOpenHostLogs;
  final VoidCallback? onOpenConfig;

  @override
  State<Overview> createState() => _OverviewState();
}

class _OverviewState extends State<Overview> {
  Map<String, dynamic>? announcement;
  Map<String, dynamic>? translations;
  bool loadingAnnouncement = false;
  bool _loadingTranslations = false;
  bool _wasConnected = false;
  String? lastTargetIdentity;
  List<Object?>? _lastOverviewInputs;
  final Set<String> _hiddenResources = <String>{};
  bool _syncedHiddenResources = false;
  int generation = 0;

  Host get host => widget.host;

  static const _resourceIcons = <String, String>{
    'Oil': 'assets/resources/oil.webp',
    'Coin': 'assets/resources/gold.webp',
    'Gem': 'assets/resources/diamond.webp',
    'Cube': 'assets/resources/cube.webp',
    'Pt': 'assets/resources/pt.webp',
    // 对齐 WebUI：行动力用橙锚，行动力资产才用绿锚。
    'ActionPoint': 'assets/resources/guild_coin.webp',
    'YellowCoin': 'assets/resources/supply_token.webp',
    'PurpleCoin': 'assets/resources/special_token.webp',
    'Core': 'assets/resources/core_data.webp',
    'Medal': 'assets/resources/honor_medal.webp',
    'Merit': 'assets/resources/merit.webp',
    // 对齐 WebUI：舰团币用银锚，橙锚归行动力。
    'GuildCoin': 'assets/resources/stamina.webp',
    'CognitiveChips': 'assets/resources/cognitive_chips.webp',
    'Stamina': 'assets/resources/stamina.webp',
  };

  @override
  void initState() {
    super.initState();
    host.addListener(_onHostChanged);
    unawaited(Future.microtask(_onHostChanged));
  }

  @override
  void dispose() {
    host.removeListener(_onHostChanged);
    super.dispose();
  }

  // Host replaces decoded snapshots. Keep only the inputs painted outside
  // LogLines. Announcement and schema requests already call setState.
  List<Object?> _overviewInputs() {
    final state = host.state;
    final overview = host.overview;
    final updates = state['updates'];
    return [
      host.overviewLoading,
      host.localPrivilegeConfigured,
      updates is Map ? updates['phase'] : null,
      overview['status'],
      overview['resources'],
      overview['tasks'],
      for (final key in const [
        'local', 'loaded', 'connection', 'runtime', 'installation',
        'installed', 'busy', 'runtimeError', 'instance', 'instances',
        'name', 'hiddenResources',
      ])
        state[key],
    ];
  }

  void _onHostChanged() {
    if (!mounted) return;
    if (!_syncedHiddenResources && host.state['hiddenResources'] is List) {
      _syncedHiddenResources = true;
      _hiddenResources
        ..clear()
        ..addAll((host.state['hiddenResources'] as List).map((e) => '$e'));
    }
    final id = _translationCacheKey();
    final targetChanged = id != lastTargetIdentity;
    final reconnected = host.connected && !_wasConnected;
    final disconnected = !host.connected && _wasConnected;
    _wasConnected = host.connected;

    if (disconnected) {
      generation++;
      loadingAnnouncement = false;
      _loadingTranslations = false;
    }

    if (targetChanged) {
      lastTargetIdentity = id;
      generation++;
      setState(() {
        announcement = null;
        // 有缓存时直接回填，异步刷新只会静默更新；无缓存才允许短暂回退。
        // Prime from cache when present; only show fallback while the first fetch is in flight.
        final cachedTranslations = host.schemaCache[id]?['translations'];
        translations = cachedTranslations is Map
            ? Map<String, dynamic>.from(cachedTranslations)
            : null;
        loadingAnnouncement = false;
        _loadingTranslations = false;
      });
      _lastOverviewInputs = _overviewInputs();
    } else {
      final inputs = _overviewInputs();
      if (!reconnected && _sameSnapshot(inputs, _lastOverviewInputs)) return;
      _lastOverviewInputs = inputs;
      setState(() {});
    }

    if (host.connected && (targetChanged || reconnected)) {
      unawaited(_loadAnnouncement());
      unawaited(_loadTranslations());
    } else if (host.connected && translations == null && !_loadingTranslations) {
      unawaited(_loadTranslations());
    }
  }

  String _translationCacheKey() =>
      '${host.state['target'] ?? 'local'}@${host.state['localeTag'] ?? ''}';

  Future<void> _loadTranslations() async {
    if (!host.connected || _loadingTranslations) return;
    final request = generation;
    final cacheKey = _translationCacheKey();
    _loadingTranslations = true;
    try {
      final apiLang = L10n.upstreamApiLanguage(
        host.state['localeTag'] as String?,
      );
      final res = await host.fetchSchema(cacheKey, apiLang);
      if (mounted &&
          request == generation &&
          res is Map &&
          res['translations'] is Map &&
          (res['translations'] as Map).isNotEmpty) {
        final fullSchema = Map<String, dynamic>.from(res);
        host.schemaCache[cacheKey] = fullSchema;
        final value = Map<String, dynamic>.from(res['translations'] as Map);
        setState(() => translations = value);
      }
    } catch (_) {
      /* schema translations remain optional fallback */
    } finally {
      if (request == generation) {
        _loadingTranslations = false;
      }
    }
  }

  Future<void> _loadAnnouncement([bool force = false]) async {
    if (!mounted || !host.connected || loadingAnnouncement) return;
    final request = generation;
    setState(() => loadingAnnouncement = true);
    try {
      final res = await host.api('announcement.get', {'force': force});
      if (mounted && request == generation) {
        setState(() {
          announcement = res is Map ? Map<String, dynamic>.from(res) : null;
        });
      }
    } catch (_) {
      /* optional announcement failures stay silent */
    } finally {
      if (mounted && request == generation)
        setState(() => loadingAnnouncement = false);
    }
  }

  String _resourceLabel(Map resource) {
    final l10n = AppLocalizations.of(context);
    final key = '${resource['name'] ?? ''}'.trim();
    final local = switch (key) {
      'CognitiveChips' || 'Chip' => l10n.resChip,
      'Food' => l10n.resFood,
      'FurnitureCoin' => l10n.resFurnitureCoin,
      'GachaTicket' => l10n.resGachaTicket,
      _ => overviewName(overviewResourceNames[key], l10n.localeName),
    };
    if (local != null) return local;
    final gui = dataMap(translations?['Gui']);
    final label = dataMap(gui['Overview'])[key] ?? resource['label'];
    if (label is String && label.trim().isNotEmpty && label != 'name') {
      return label.trim();
    }
    return key.isNotEmpty && key != 'name' ? key : '—';
  }

  Future<void> _scanPairQr() async {
    final granted = await Host.channel.invokeMethod<bool>('camera.permission');
    if (!mounted || granted != true) return;
    await Navigator.of(context).push(
      p.CardPageRoute<void>(builder: (_) => PairingScanner(host: host)),
    );
  }

  /// 打开运行环境下载页，安装过程与进度都在那里展示。
  /// Opens the runtime download page that owns the install progress.
  void _openRuntimeInstall({bool autoStart = false}) {
    Navigator.of(context).push(
      p.CardPageRoute<void>(
        builder: (_) => RuntimeInstallPage(host: host, autoStart: autoStart),
      ),
    );
  }

  /// 未配置特权服务时直接跳转到对应的授权页面（Shizuku/内置 ADB 或系统无障碍设置）。
  void _openPrivilegeSetup() {
    final dev = dataMap(host.state['device']);
    if ('${dev['savedMode'] ?? 'VIRTUAL_DISPLAY'}' == 'ACCESSIBILITY') {
      unawaited(host.command('system.accessibility'));
      return;
    }
    Navigator.of(context).push(
      p.CardPageRoute<void>(
        builder: (_) => EmbeddedShizukuPage(host: host),
      ),
    );
  }

  Future<void> _openResourceCustomizer(List resources) async {
    await p.showFloatingDialog<void>(
      context: context,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 540),
            child: StatefulBuilder(
              builder: (context, setLocal) {
                final l10n = AppLocalizations.of(context);
                return p.Card(
                inert: true,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.customResourceDisplay,
                            style: p.AppTextStyle.headline.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                        ),
                        AppTextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(l10n.finish),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final r in resources)
                              if (r is Map && r['name'] != null)
                                Builder(
                                  builder: (_) {
                                    final key = '${r['name']}';
                                    final iconPath = _resourceIcons[key];
                                    final visible = !_hiddenResources.contains(
                                      key,
                                    );
                                    return p.ListRow(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      leading: iconPath == null
                                          ? null
                                          : Image.asset(
                                              iconPath,
                                              width: 24,
                                              height: 24,
                                              errorBuilder: (_, _, _) =>
                                                  const SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                  ),
                                            ),
                                      title: Text(_resourceLabel(r)),
                                      trailing: p.Switch(
                                        value: visible,
                                        onChanged: (next) {
                                          setLocal(() {});
                                          setState(() {
                                            if (next) {
                                              _hiddenResources.remove(key);
                                            } else {
                                              _hiddenResources.add(key);
                                            }
                                          });
                                          unawaited(
                                            host.command('setUiPrefs', {
                                              'hiddenResources':
                                                  _hiddenResources.toList(),
                                            }),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
              },
            ),
          ),
        ),
      ),
    );
  }

  String _taskLabel(Map task) {
    final key = '${task['name'] ?? ''}'.trim();
    final locale = AppLocalizations.of(context).localeName;
    final local = overviewName(overviewTaskNames[key], locale);
    // The shared schema is requested in zh-CN. Prefer fresh Chinese task names
    // when available, but never replace a localized name with an English ID.
    if (locale != 'zh' && local != null) return local;
    final section = translations?['Task'];
    final entry = section is Map ? section[key] : null;
    final top = translations?[key];
    for (final name in [
      if (entry is Map) entry['name'],
      if (top is Map && top['_info'] is Map) top['_info']['name'],
      task['title'],
    ]) {
      if (name is! String || name.trim().isEmpty || name == key) continue;
      if (local == null || RegExp(r'[一-鿿]').hasMatch(name)) return name.trim();
    }
    return local ?? (key.isEmpty ? '—' : key);
  }

  String _taskTime(Map task) {
    final next = '${task['nextRun'] ?? ''}'.trim();
    if (next.isNotEmpty) return next;
    final state = '${task['state'] ?? ''}'.trim();
    return overviewName(
      overviewTaskStates[state.toLowerCase()],
      AppLocalizations.of(context).localeName,
    ) ?? state;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final overviewStatus = '${host.overview['status'] ?? ''}';
    final loaded = host.state['loaded'] == true;
    final remote = loaded && !host.local;
    final loading = host.overviewLoading;
    final running = host.connected && !loading && overviewStatus == 'running';
    final runtimeState = '${host.state['runtime'] ?? ''}';
    final installation = '${host.state['installation'] ?? ''}';
    final updatePhase = '${dataMap(host.state['updates'])['phase'] ?? ''}';
    final installed = host.state['installed'] == true;
    final busy = host.state['busy'] == true;
    // APK 更新也复用 updates.phase；只有尚未安装时才算运行环境安装。
    // APK updates share updates.phase; only count it as runtime install before first install.
    final runtimeInstalling = host.local && (installation == 'Extracting' ||
        (!installed &&
            const {'preparing', 'downloading', 'unpacking', 'installing'}
                .contains(updatePhase)));
    final connecting = host.state['connection'] == 'connecting';
    final runtimeStarting = !loaded ||
        (host.local && runtimeState == 'starting') ||
        (host.connected && !loading && overviewStatus == 'starting');
    final canReconnect =
        (!host.connected &&
            !connecting &&
            (remote || (installed && runtimeState == 'running'))) ||
        (host.connected && !loading && host.state['instance'] == null);
    final resources = loading || !host.connected ? const [] : dataList(host.overview['resources']);
    final tasks = loading || !host.connected ? const [] : dataList(host.overview['tasks']);
    final remoteInstances = dataList(host.state['instances']);

    final active = running;
    final privilegeMissing =
        host.local && !running && !host.localPrivilegeConfigured;
    VoidCallback? heroAction;
    if (canReconnect && !busy) {
      heroAction = () => host.command('reconnect');
    } else if (runtimeInstalling) {
      heroAction = () => _openRuntimeInstall(autoStart: false);
    } else if (host.local && !installed) {
      heroAction = _openRuntimeInstall;
    } else if (privilegeMissing) {
      heroAction = _openPrivilegeSetup;
    } else if (!busy &&
        !loading &&
        !runtimeStarting &&
        host.connected &&
        host.state['instance'] != null) {
      heroAction = () => host.command(running ? 'stopRunner' : 'startRunner');
    }

    final (chipLabel, chipTone) = running
        ? (l10n.statusRunning, DashChipTone.ok)
        : runtimeInstalling
        ? (l10n.statusInstalling, DashChipTone.warn)
        : remote && (!host.connected || loading)
        ? switch (host.state['connection']) {
            'connected' => (l10n.overviewConnected, DashChipTone.ok),
            'connecting' => (l10n.connectingShort, DashChipTone.warn),
            'failed' => (l10n.connectionFailed, DashChipTone.warn),
            'authenticationRequired' => (l10n.connectionAuthRequired, DashChipTone.warn),
            _ => (l10n.notConnectedShort, DashChipTone.idle),
          }
        : (runtimeStarting || connecting || loading)
        ? (l10n.statusStarting, DashChipTone.warn)
        : privilegeMissing
        ? (l10n.privilegeRequiredChip, DashChipTone.warn)
        : host.connected
        ? (l10n.statusReady, DashChipTone.ok)
        : (l10n.statusNotRunning, DashChipTone.idle);

    final statusCard = DashCard(
      padding: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Stack(
            children: [
              PositionedDirectional(
                end: -60,
                top: -66,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: active ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (_, progress, _) => Transform.rotate(
                    angle: (2 * math.pi / 12) * progress,
                    child: Transform.scale(
                      scale: 1 + 0.12 * progress,
                      child: ShapeBadge(
                        shape: MaterialShapes.cookie12Sided,
                        color: Color.lerp(
                          colors.tone,
                          Color.alphaBlend(
                            cs.primary.withValues(alpha: 0.10),
                            colors.card,
                          ),
                          progress.clamp(0, 1),
                        )!,
                        size: 240,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 16, 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DashHeader(
                            icon: Icons.monitor_heart_outlined,
                            title: l10n.statusLabel,
                            leading: [
                              DashChip(
                                label: chipLabel,
                                tone: chipTone,
                                dot: active || runtimeStarting,
                              ),
                            ],
                            trailing: [
                              if (host.local)
                                AppIconButton(
                                  tooltip: l10n.screenSaverNow,
                                  onPressed: host.showScreenSaver,
                                  icon: const Icon(
                                    Icons.bedtime_outlined,
                                    size: 18,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              ShapeBadge(
                                shape: MaterialShapes.clover4Leaf,
                                color: colors.tone,
                                size: 46,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    !remote ? 'AP' : switch (host.transport) {
                                      'P2P' => 'P2P',
                                      'Relay' => l10n.connectionRelay,
                                      'EasyTier' => 'EasyTier',
                                      'Cloudflare Tunnel' => 'CF',
                                      'IPv4' => 'IPv4',
                                      'IPv6' => 'IPv6',
                                      _ => '…',
                                    },
                                    style: p.AppTextStyle.caption1.of(
                                      context,
                                      emphasized: true,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      running ? l10n.statusRunning : 'AzurPilot',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: p.AppTextStyle.title2.of(
                                        context,
                                        emphasized: true,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      running
                                          ? l10n.tapToPause
                                          : runtimeInstalling
                                          ? l10n.statusInstalling
                                          : canReconnect
                                          ? l10n.reconnect
                                          : remote && loading
                                          ? '${host.state['name'] ?? l10n.remotePrefix}'
                                          : loading || runtimeStarting
                                          ? l10n.connectingLocalService
                                          : host.connected
                                          ? (tasks.isEmpty
                                                ? l10n.tapToStart
                                                : l10n.readyWithTasks(tasks.length))
                                          : l10n.waitingService,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: p.AppTextStyle.caption1
                                          .of(context)
                                          .copyWith(color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (host.local && host.state['runtimeError'] != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${host.state['runtimeError']}',
                              style: TextStyle(color: cs.error, fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 86,
                      child: Center(
                        child: MorphToggleButton(
                          active: active,
                          size: 82,
                          onTap: heroAction,
                          icon: canReconnect
                              ? Icons.refresh_rounded
                              : active
                              ? Icons.pause_rounded
                              : privilegeMissing
                              ? Icons.shield_outlined
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        // 2. 仅远程且存在多实例时显示实例切换（本机严格单实例）
        final instancesCard =
            !(remote && host.connected && remoteInstances.length > 1)
            ? null
            : DashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.layers_outlined,
                  title: l10n.instances,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final instance in remoteInstances)
                      Builder(
                        builder: (_) {
                          final name = instance is Map
                              ? '${instance['name']}'
                              : '$instance';
                          final selected = host.state['instance'] == name;
                          return p.Chip(
                            label: name,
                            selected: selected,
                            onPressed: () =>
                                host.command('selectInstance', {'name': name}),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          );

        // 4. 资源概览（WebUI i18n + 官方资源图标 + 可自定义显示；加载时展示占位骨架）
        final resourcesCard = !(resources.isNotEmpty || loading)
            ? null
            : DashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.inventory_2_outlined,
                  title: l10n.resourcesSummary,
                  trailing: [
                    if (resources.isNotEmpty)
                      AppTextButton(
                        onPressed: () => _openResourceCustomizer(resources),
                        child: Text(l10n.customize),
                      )
                    else
                      DashChip(label: l10n.loading, tone: DashChipTone.idle),
                  ],
                ),
                const SizedBox(height: 12),
                if (resources.isEmpty)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 820
                          ? 4
                          : constraints.maxWidth >= 560
                          ? 3
                          : constraints.maxWidth >= 280
                          ? 2
                          : 1;
                      final tileW =
                          (constraints.maxWidth - 10 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < 4; i++)
                            SizedBox(
                              width: tileW,
                              child: DashBlock(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _PlaceholderBar(width: 52, height: 12),
                                    const SizedBox(height: 10),
                                    const _PlaceholderBar(width: 76, height: 20),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final visibleResources = [
                        for (final r in resources)
                          if (r is Map &&
                              !_hiddenResources.contains('${r['name'] ?? ''}'))
                            r,
                      ];
                      if (visibleResources.isEmpty) {
                        return Text(
                          l10n.allHiddenHint,
                          style: p.AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        );
                      }
                      final columns = constraints.maxWidth >= 820
                          ? 4
                          : constraints.maxWidth >= 560
                          ? 3
                          : constraints.maxWidth >= 280
                          ? 2
                          : 1;
                      final tileW =
                          (constraints.maxWidth - 10 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final resource in visibleResources)
                            Builder(
                              builder: (_) {
                                final iconPath =
                                    _resourceIcons['${resource['name'] ?? ''}'];
                                return SizedBox(
                                  width: tileW,
                                  child: DashBlock(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            if (iconPath != null) ...[
                                              Image.asset(
                                                iconPath,
                                                width: 20,
                                                height: 20,
                                                errorBuilder: (_, _, _) =>
                                                    const SizedBox.shrink(),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            Expanded(
                                              child: Text(
                                                _resourceLabel(resource),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: p.AppTextStyle.caption1
                                                    .of(context)
                                                    .copyWith(
                                                      color:
                                                          cs.onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${resource['value'] ?? '—'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: p.AppTextStyle.title2.of(
                                            context,
                                            emphasized: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          );

        // 5. 系统公告
        final announcementCard =
            !(!loading &&
                announcement != null &&
                '${announcement!['content'] ?? ''}'.isNotEmpty)
            ? null
            : DashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.campaign_outlined,
                  title: '${announcement!['title'] ?? l10n.announcement}',
                  trailing: [
                    AppTextButton(
                      onPressed: loadingAnnouncement
                          ? null
                          : () => _loadAnnouncement(true),
                      child: Text(l10n.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                p.SelectableText('${announcement!['content']}'),
              ],
            ),
          );

        // 6. 任务计划（中文任务名 + > 跳转设置，加载时展示占位骨架）
        final tasksCard = !(tasks.isNotEmpty || loading)
            ? null
            : DashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.schedule_rounded,
                  title: l10n.tasksSchedule,
                  trailing: [
                    if (tasks.isEmpty)
                      DashChip(label: l10n.loading, tone: DashChipTone.idle),
                  ],
                ),
                const SizedBox(height: 8),
                if (tasks.isEmpty) ...[
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DashBlock(
                        child: Row(
                          children: [
                            const Expanded(
                              child: _PlaceholderBar(width: double.infinity, height: 14),
                            ),
                            const SizedBox(width: 48),
                            const _PlaceholderBar(width: 18, height: 18),
                          ],
                        ),
                      ),
                    ),
                ] else
                  for (final task in tasks)
                    if (task is Map)
                      Builder(
                        builder: (context) {
                          final taskTime = _taskTime(task);
                          return p.PressSurface(
                            fill: const Color(0x00000000),
                            shape: p.AppShape.all(16),
                            onPressed: widget.onOpenConfig,
                            childFills: true,
                            child: p.ListRow(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              title: Text(
                                _taskLabel(task),
                                style: p.AppTextStyle.subheadline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                              subtitle:
                                  taskTime.isEmpty ? null : Text(taskTime),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
          );

        // 7. 实时日志（定高滚动、清理重复前缀与长分隔线、按级别着色，启动时占位）
        final logsCard = DashCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashHeader(
                icon: Icons.terminal_rounded,
                title: l10n.liveLogs,
                trailing: [
                  if (loading)
                    DashChip(label: l10n.loading, tone: DashChipTone.idle),
                ],
              ),
              const SizedBox(height: 10),
              DashBlock(
                padding: const EdgeInsets.all(12),
                child: loading
                    ? const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PlaceholderBar(width: 260, height: 12),
                          SizedBox(height: 10),
                          _PlaceholderBar(width: 180, height: 12),
                          SizedBox(height: 10),
                          _PlaceholderBar(width: 220, height: 12),
                        ],
                      )
                    : host.connected
                    ? LogLines(host: host)
                    : Text(
                        l10n.waitingScheduler,
                        style: p.AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
              ),
            ],
          ),
        );

    List<Widget> spaceCards(List<Widget> cards) => [
      for (var i = 0; i < cards.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        cards[i],
      ],
    ];

    return Sheet(
      title: l10n.navOverview,
      subtitle: remote
          ? '${l10n.remotePrefix} · ${host.state['name'] ?? 'AzurPilot'}'
          : '',
      // 扫码入口放页面顶栏右上角，避免在窄屏状态卡内挤占标题/状态。
      // Keep the QR shortcut in the page toolbar so narrow status cards stay uncluttered.
      trailing: CircleAction(
        icon: Icons.qr_code_scanner_rounded,
        onPressed: host.state['busy'] == true ? null : _scanPairQr,
        size: 30,
      ),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 700) {
              final left = <Widget>[
                statusCard,
                if (instancesCard != null) instancesCard,
                if (tasksCard != null) tasksCard,
                if (announcementCard != null) announcementCard,
              ];
              final right = <Widget>[
                if (resourcesCard != null) resourcesCard,
                logsCard,
              ];
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: spaceCards(left),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: spaceCards(right),
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: spaceCards([
                statusCard,
                if (instancesCard != null) instancesCard,
                if (resourcesCard != null) resourcesCard,
                if (announcementCard != null) announcementCard,
                if (tasksCard != null) tasksCard,
                logsCard,
              ]),
            );
          },
        ),
      ],
    );
  }
}

class _PlaceholderBar extends StatelessWidget {
  const _PlaceholderBar({required this.width, required this.height});
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: ShapeDecoration(
      color: p.Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.12),
      shape: p.AppShape.full,
    ),
  );
}

// Compare decoded values without serializing them. Check the tail first
// because a new log line usually changes the last entry.
bool _sameSnapshot(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = a.length - 1; i >= 0; i--) {
      if (!_sameSnapshot(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_sameSnapshot(a[key], b[key])) return false;
    }
    return true;
  }
  return a.runtimeType == b.runtimeType && a == b;
}

class LogLines extends StatefulWidget {
  const LogLines({super.key, required this.host});
  final Host host;

  @override
  State<LogLines> createState() => _LogLinesState();
}

class _LogLinesState extends State<LogLines> {
  final ScrollController _scroll = ScrollController();

  /// 跟随新日志自动贴底；用户向上翻阅历史时暂停，回到底部附近后恢复。
  /// Auto-follow new logs at the bottom; pause while the user reads history
  /// and resume once they scroll back near the bottom.
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_handleScroll);
    _entries = _readEntries();
    widget.host.addListener(_onLogsChanged);
  }

  late List<dynamic> _entries;

  List<dynamic> _readEntries() {
    final topics = widget.host.state['topics'];
    final logs = topics is Map ? topics['logs'] : null;
    final raw = dataList(logs is Map ? logs['entries'] : logs);
    return raw.length > 100 ? raw.sublist(raw.length - 100) : raw;
  }

  void _onLogsChanged() {
    final next = _readEntries();
    if (!_sameSnapshot(next, _entries)) setState(() => _entries = next);
  }

  @override
  void didUpdateWidget(LogLines oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      oldWidget.host.removeListener(_onLogsChanged);
      widget.host.addListener(_onLogsChanged);
      _entries = _readEntries();
    }
  }

  void _handleScroll() {
    if (!_scroll.hasClients) return;
    final atBottom =
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 24;
    if (atBottom != _follow && mounted) setState(() => _follow = atBottom);
  }

  /// 新日志到达后贴底；推迟到帧后再跳，等布局量出最新高度。
  /// Jump after the frame so the freshly appended entries are laid out.
  void _scheduleFollow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !_follow) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    widget.host.removeListener(_onLogsChanged);
    _scroll.dispose();
    super.dispose();
  }

  static final _levelPrefix = RegExp(
    r'^(TRACE|DEBUG|INFO|WARNING|WARN|ERROR|CRITICAL)\s+',
    caseSensitive: false,
  );
  static final _ruleLine = RegExp(r'^[=\-─━]{8,}$');

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    if (_follow) _scheduleFollow();
    final entries = _entries;
    if (entries.isEmpty) {
      return Text(
        AppLocalizations.of(context).noLogs,
        style: p.AppTextStyle.caption1
            .of(context)
            .copyWith(color: cs.onSurfaceVariant),
      );
    }

    return SizedBox(
      height: 240,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: 680,
          height: 176,
          child: ListView.builder(
            controller: _scroll,
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              final level = entry is Map
                  ? '${entry['level'] ?? 'INFO'}'.toUpperCase()
                  : 'INFO';
              var text = entry is Map
                  ? '${entry['text'] ?? entry['message'] ?? ''}'.trim()
                  : '$entry'.trim();
              text = text.replaceFirst(_levelPrefix, '').trim();

              if (_ruleLine.hasMatch(text)) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Container(
                    height: 1,
                    color: cs.outlineVariant.withValues(alpha: 0.45),
                  ),
                );
              }

              final color = switch (level) {
                'ERROR' || 'CRITICAL' => cs.error,
                'WARNING' || 'WARN' => colors.onWarnContainer,
                'DEBUG' || 'TRACE' => cs.onSurfaceVariant,
                _ => cs.onSurface,
              };

              final levelColor = switch (level) {
                'ERROR' || 'CRITICAL' => cs.error,
                'WARNING' || 'WARN' => colors.onWarnContainer,
                'DEBUG' || 'TRACE' => cs.onSurfaceVariant,
                _ => cs.primary,
              };

              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        level.length > 5 ? level.substring(0, 5) : level,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: levelColor,
                          height: 1.4,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        text,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: color,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
