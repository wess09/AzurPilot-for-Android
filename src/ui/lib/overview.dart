import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:prism_ui/shapes/shapes.dart' show MaterialShapes;

import 'dashboard_kit.dart';
import 'data.dart';
import 'host.dart';
import 'l10n.dart';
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
  String? lastTargetIdentity;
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
    'ActionPoint': 'assets/resources/action_asset.webp',
    'YellowCoin': 'assets/resources/supply_token.webp',
    'PurpleCoin': 'assets/resources/special_token.webp',
    'Core': 'assets/resources/core_data.webp',
    'Medal': 'assets/resources/honor_medal.webp',
    'Merit': 'assets/resources/merit.webp',
    'GuildCoin': 'assets/resources/guild_coin.webp',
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

  void _onHostChanged() {
    if (!mounted) return;
    if (!_syncedHiddenResources && host.state['hiddenResources'] is List) {
      _syncedHiddenResources = true;
      _hiddenResources
        ..clear()
        ..addAll((host.state['hiddenResources'] as List).map((e) => '$e'));
    }
    final id =
        '${host.state['target']}/${host.connected}/${host.state['localeTag']}';
    if (id == lastTargetIdentity) {
      setState(() {});
      return;
    }
    lastTargetIdentity = id;
    generation++;
    setState(() {
      announcement = null;
      translations = null;
      loadingAnnouncement = false;
    });
    if (host.connected) {
      unawaited(_loadAnnouncement());
      unawaited(_loadTranslations());
    }
  }

  Future<void> _loadTranslations() async {
    if (!host.connected) return;
    final request = generation;
    try {
      final apiLang = L10n.upstreamApiLanguage(
        host.state['localeTag'] as String?,
      );
      final res = await host.api('schema.get', {'language': apiLang});
      if (mounted &&
          request == generation &&
          res is Map &&
          res['translations'] is Map) {
        setState(
          () => translations = Map<String, dynamic>.from(
            res['translations'] as Map,
          ),
        );
      }
    } catch (_) {
      /* schema translations remain optional fallback */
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
    final rawName = '${resource['name'] ?? ''}'.trim();
    final gui = translations?['Gui'];
    final overviewI18n = gui is Map ? gui['Overview'] : null;
    if (overviewI18n is Map && overviewI18n[rawName] != null) {
      return '${overviewI18n[rawName]}';
    }
    final rawLabel = '${resource['label'] ?? ''}'.trim();
    if (rawLabel.isNotEmpty && rawLabel != 'name') return rawLabel;
    return rawName.isNotEmpty && rawName != 'name' ? rawName : '—';
  }

  /// 打开运行环境下载页，安装过程与进度都在那里展示。
  /// Opens the runtime download page that owns the install progress.
  void _openRuntimeInstall({bool autoStart = true}) {
    Navigator.of(context).push(
      p.CardPageRoute<void>(
        builder: (_) => RuntimeInstallPage(host: host, autoStart: autoStart),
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
    final rawName = '${task['name'] ?? ''}'.trim();
    final taskSection = translations?['Task'];
    if (taskSection is Map && taskSection[rawName] is Map) {
      final name = (taskSection[rawName] as Map)['name'];
      if (name != null && '$name'.trim().isNotEmpty) return '$name';
    }
    final top = translations?[rawName];
    if (top is Map && top['_info'] is Map) {
      final name = (top['_info'] as Map)['name'];
      if (name != null && '$name'.trim().isNotEmpty) return '$name';
    }
    final rawTitle = '${task['title'] ?? ''}'.trim();
    if (rawTitle.isNotEmpty) return rawTitle;
    return rawName.isNotEmpty ? rawName : '—';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final overviewStatus = '${host.overview['status'] ?? ''}';
    final running = overviewStatus == 'running';
    final runtimeState = '${host.state['runtime'] ?? ''}';
    final runtimeStarting =
        runtimeState == 'starting' ||
        overviewStatus == 'starting' ||
        host.state['connection'] == 'connecting';
    final installed = host.state['installed'] == true;
    final busy = host.state['busy'] == true;
    final resources = dataList(host.overview['resources']);
    final tasks = dataList(host.overview['tasks']);
    final remoteInstances = dataList(host.state['instances']);

    final active = running;
    // 安装入口不该被全局 pending（例如正在等授权/连服务）挡住，否则没装好就永远点不进去。
    // The install entry must not be blocked by unrelated pending work, or it becomes unreachable.
    final updatesBusy = dataMap(host.state['updates'])['busy'] == true;
    VoidCallback? heroAction;
    if (host.local && !installed) {
      heroAction = _openRuntimeInstall;
    } else if (!busy && !runtimeStarting && host.connected && host.state['instance'] != null) {
      heroAction = () => host.command(running ? 'stopRunner' : 'startRunner');
    }

    final (chipLabel, chipTone) = running
        ? (l10n.statusRunning, DashChipTone.ok)
        : (runtimeStarting || busy)
        ? (l10n.statusStarting, DashChipTone.warn)
        : host.connected
        ? (l10n.statusReady, DashChipTone.ok)
        : (l10n.statusNotRunning, DashChipTone.idle);

    return Sheet(
      title: l10n.navOverview,
      subtitle: host.local
          ? ''
          : '${l10n.remotePrefix} · ${host.state['name']}',
      children: [
        // 1. 状态 Hero 卡
        DashCard(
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
                                child: Text(
                                  host.local ? 'AP' : 'CF',
                                  style: p.AppTextStyle.caption1.of(
                                    context,
                                    emphasized: true,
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
                                          : host.connected
                                          ? (tasks.isEmpty
                                                ? l10n.tapToStart
                                                : l10n.readyWithTasks(tasks.length))
                                          : runtimeStarting
                                          ? l10n.connectingLocalService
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
                          if (host.state['runtimeError'] != null) ...[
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
                          icon: active
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 2. 本机常驻运行环境卡：未安装时进入即安装，已安装时可重新进入查看或重装。
        // Always present on local devices: install first time, inspect or reinstall later.
        if (host.local)
          DashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.download_for_offline_outlined,
                  title: l10n.runtimeLabel,
                ),
                const SizedBox(height: 12),
                AppFilledButton(
                  // 安装进行中也可以进去看进度，脚本不该把入口锁死。
                  // Entry stays tappable while installing so progress remains reachable.
                  onPressed: () =>
                      _openRuntimeInstall(autoStart: !installed && !updatesBusy),
                  child: Text(
                    installed ? l10n.runtimeReinstall : l10n.installRuntime,
                  ),
                ),
              ],
            ),
          ),

        // 3. 仅远程且存在多实例时显示实例切换（本机严格单实例）
        if (!host.local && remoteInstances.length > 1)
          DashCard(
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
          ),

        // 4. 资源概览（WebUI i18n + 官方资源图标 + 可自定义显示；未连接时展示占位骨架）
        if (resources.isNotEmpty || !host.connected)
          DashCard(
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
                      final columns = constraints.maxWidth >= 280 ? 2 : 1;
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
                                    Container(
                                      width: 52,
                                      height: 12,
                                      decoration: ShapeDecoration(
                                        color: cs.onSurfaceVariant.withValues(
                                          alpha: 0.14,
                                        ),
                                        shape: p.AppShape.full,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      width: 76,
                                      height: 20,
                                      decoration: ShapeDecoration(
                                        color: cs.onSurfaceVariant.withValues(
                                          alpha: 0.10,
                                        ),
                                        shape: p.AppShape.full,
                                      ),
                                    ),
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
                      final columns = constraints.maxWidth >= 280 ? 2 : 1;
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
          ),

        // 5. 系统公告
        if (announcement != null &&
            '${announcement!['content'] ?? ''}'.isNotEmpty)
          DashCard(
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
          ),

        // 6. 任务计划（中文任务名 + > 跳转设置，未连接时展示占位骨架）
        if (tasks.isNotEmpty || !host.connected)
          DashCard(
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
                            Expanded(
                              child: Container(
                                height: 14,
                                decoration: ShapeDecoration(
                                  color: cs.onSurfaceVariant.withValues(
                                    alpha: 0.14,
                                  ),
                                  shape: p.AppShape.full,
                                ),
                              ),
                            ),
                            const SizedBox(width: 48),
                            Container(
                              width: 18,
                              height: 18,
                              decoration: ShapeDecoration(
                                color: cs.onSurfaceVariant.withValues(
                                  alpha: 0.10,
                                ),
                                shape: p.AppShape.full,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ] else
                  for (final task in tasks)
                    if (task is Map)
                      p.PressSurface(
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
                          subtitle: Text(
                            '${task['nextRun'] ?? task['state'] ?? ''}',
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
              ],
            ),
          ),

        // 7. 实时日志（定高滚动、清理重复前缀与长分隔线、按级别着色，启动时占位）
        DashCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashHeader(
                icon: Icons.terminal_rounded,
                title: l10n.liveLogs,
              ),
              const SizedBox(height: 10),
              DashBlock(
                padding: const EdgeInsets.all(12),
                child: host.connected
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
        ),
      ],
    );
  }
}

class LogLines extends StatelessWidget {
  const LogLines({super.key, required this.host});
  final Host host;

  static final _levelPrefix = RegExp(
    r'^(TRACE|DEBUG|INFO|WARNING|WARN|ERROR|CRITICAL)\s+',
    caseSensitive: false,
  );
  static final _ruleLine = RegExp(r'^[=\-─━]{8,}$');

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final data = dataMap(host.state['topics'])['logs'];
    final raw = data is Map
        ? dataList(data['entries'])
        : data is List
        ? data
        : [];
    final entries = raw.length > 100 ? raw.sublist(raw.length - 100) : raw;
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
          height: 240,
          child: ListView.builder(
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
