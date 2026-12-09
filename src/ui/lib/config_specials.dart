import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, ReorderableListView;
import 'package:prism_ui/prism_ui.dart' as p;

import 'dashboard_kit.dart';
import 'data.dart';
import 'l10n.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'press_buttons.dart';

/// 剥离 WebUI 帮助文案中的简单 HTML 标签并折叠多余空白。
String stripHtmlHelp(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  return raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .trim();
}

/// 舰队信息专项页：对应 WebUI `FleetInfoPage.tsx`（6 支水面舰队 + 2 支潜艇编队 + FleetScan 扫描控制）。
class FleetInfoSubPage extends StatefulWidget {
  const FleetInfoSubPage({
    super.key,
    required this.host,
    required this.title,
    required this.initialConfiguration,
  });

  final Host host;
  final String title;
  final Map<String, dynamic> initialConfiguration;

  @override
  State<FleetInfoSubPage> createState() => _FleetInfoSubPageState();
}

class _FleetInfoSubPageState extends State<FleetInfoSubPage> {
  late Map<String, dynamic> configuration = widget.initialConfiguration;
  bool busy = false;
  String? error;
  Timer? _pollTimer;

  bool get _isScanning {
    final tasks = dataList(widget.host.state['tasks']);
    final status = widget.host.state['status'];
    return status == 'running' &&
        tasks.any(
          (t) =>
              t is Map &&
              t['name'] == 'FleetScan' &&
              t['state'] == 'running',
        );
  }

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _isScanning) unawaited(_reload());
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    final inst = configuration['instance'];
    if (inst == null) return;
    try {
      final res = await widget.host.api('config.get', {'instance': inst});
      if (mounted && res is Map) {
        setState(() => configuration = Map<String, dynamic>.from(res));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _setUpdateEmotion(bool next) async {
    final prev = _updateEmotion;
    final fi = _fleetInfo;
    if (fi != null) {
      setState(() {
        fi['UpdateEmotion'] = next;
        error = null;
      });
    }
    try {
      final res = await widget.host.api('config.patch', {
        'instance': configuration['instance'],
        'revision': configuration['revision'],
        'changes': [
          {'path': 'FleetInfo.FleetInfo.UpdateEmotion', 'value': next},
        ],
      });
      if (mounted && res is Map && res['revision'] != null) {
        configuration['revision'] = res['revision'];
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (fi != null) fi['UpdateEmotion'] = prev;
          error = '$e';
        });
      }
    }
  }

  Future<void> _toggleScan() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final inst = configuration['instance'];
      if (_isScanning) {
        await widget.host.api('scheduler.stop', {'instance': inst});
      } else {
        await widget.host.api('tasks.run', {
          'instance': inst,
          'task': 'FleetScan',
        });
      }
      await _reload();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map? get _fleetInfo {
    final values = dataMap(configuration['values']);
    final info = dataMap(values['FleetInfo'])['FleetInfo'];
    return info is Map ? info : null;
  }

  bool get _updateEmotion => _fleetInfo?['UpdateEmotion'] != false;

  Map<String, dynamic> _parseResult() {
    final raw = _fleetInfo?['Result'];
    if (raw is Map) return dataMap(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return dataMap(decoded);
      } catch (_) {}
    }
    return const {};
  }

  List<Widget> _buildFleetColumnItems(
    BuildContext context,
    String columnLabel,
    dynamic rawList,
  ) {
    final cs = p.Theme.of(context).colorScheme;
    final list = rawList is List ? rawList : const [];
    if (list.isEmpty) {
      return [
        fl.ListItem(
          title: Text(columnLabel),
          subtitle: Text(
            AppLocalizations.of(context).notAssigned,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ),
      ];
    }
    return [
      for (final ship in list)
        Builder(
          builder: (_) {
            if (ship is String) {
              return fl.ListItem(
                title: Text(ship),
                subtitle: Text(columnLabel),
              );
            }
            if (ship is Map) {
              final name = '${ship['name'] ?? AppLocalizations.of(context).unknownShip}';
              final level = ship['level'];
              final emotion = ship['emotion'];
              final slot = ship['slot'];
              final parts = <String>[
                columnLabel,
                if (slot != null) '#$slot',
                if (level != null) 'Lv.$level',
                if (emotion != null) AppLocalizations.of(context).moodValue(dataNumber(emotion).toInt()),
              ];
              return fl.ListItem(
                title: Text(name),
                subtitle: Text(parts.join(' · ')),
              );
            }
            return fl.ListItem(title: Text('$ship'));
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final fleets = _parseResult();
    final vanguard = dataMap(fleets['vanguard']);
    final main = dataMap(fleets['main']);
    final sub = dataMap(fleets['submarine']);

    return fl.Scaffold(
      title: widget.title,
      body: ListView(
        padding: fl.pageListPadding(context),
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: p.SelectableText(error!, style: TextStyle(color: cs.error)),
            ),
          p.generateSection(
            title: AppLocalizations.of(context).scanControl,
            items: [
              fl.ListItem.toggle(
                title: Text(AppLocalizations.of(context).scanUpdateMood),
                value: _updateEmotion,
                onChanged: busy ? null : _setUpdateEmotion,
              ),
              fl.ListItem(
                title: Text(_isScanning ? AppLocalizations.of(context).stopFleetScan : AppLocalizations.of(context).runFleetScan),
                subtitle: Text(_isScanning ? AppLocalizations.of(context).scanningFleets : AppLocalizations.of(context).fleetScanDesc),
                trailing: busy
                    ? Text(AppLocalizations.of(context).processing)
                    : Icon(
                        _isScanning
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        color: cs.primary,
                      ),
                onTap: busy ? null : () => unawaited(_toggleScan()),
              ),
            ],
            footer: AppLocalizations.of(context).fleetScanFooter,
          ),
          for (var n = 1; n <= 6; n++)
            p.generateSection(
              title: AppLocalizations.of(context).fleetN(n),
              items: [
                ..._buildFleetColumnItems(
                  context,
                  AppLocalizations.of(context).vanguard,
                  vanguard['$n'],
                ),
                ..._buildFleetColumnItems(
                  context,
                  AppLocalizations.of(context).mainFleet,
                  main['$n'],
                ),
              ],
            ),
          for (var n = 1; n <= 2; n++)
            p.generateSection(
              title: AppLocalizations.of(context).subFleetN(n),
              items: _buildFleetColumnItems(
                context,
                AppLocalizations.of(context).submarine,
                sub['$n'],
              ),
            ),
        ],
      ),
    );
  }
}

/// 指挥喵评分结果面板：对应 WebUI `MeowfficerScorePanel.tsx`。
class MeowfficerScoreSection extends StatefulWidget {
  const MeowfficerScoreSection({super.key, required this.host});
  final Host host;

  @override
  State<MeowfficerScoreSection> createState() => _MeowfficerScoreSectionState();
}

class _MeowfficerScoreSectionState extends State<MeowfficerScoreSection> {
  Map<String, dynamic>? report;
  bool loading = true;
  bool clearing = false;
  String? error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final inst = widget.host.state['instance'];
    if (inst == null) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await widget.host.api('meowfficer.scoreReport', {
        'instance': inst,
      });
      if (mounted && res is Map) {
        setState(() => report = Map<String, dynamic>.from(res));
      }
    } catch (e) {
      final msg = '$e';
      if (mounted) {
        if (msg.contains('NOT_FOUND')) {
          setState(() => report = null);
        } else {
          setState(() => error = msg);
        }
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _clear() async {
    final inst = widget.host.state['instance'];
    if (inst == null || clearing) return;
    setState(() => clearing = true);
    try {
      await widget.host.api('meowfficer.clearReport', {'instance': inst});
      if (mounted) setState(() => report = null);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final cats = dataRecords(report?['cats']).toList();
    return p.generateSection(
      title: AppLocalizations.of(context).meowReport,
      items: [
        fl.ListItem(
          title: Text(
            loading
                ? AppLocalizations.of(context).loadingMeowReport
                : cats.isEmpty
                ? AppLocalizations.of(context).noMeowResults
                : AppLocalizations.of(context).meowCount(cats.length),
          ),
          subtitle: report?['generatedAt'] != null
              ? Text(AppLocalizations.of(context).generatedAt('${report!['generatedAt']}'))
              : null,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cats.isNotEmpty)
                AppTextButton(
                  onPressed: clearing ? null : () => unawaited(_clear()),
                  child: Text(AppLocalizations.of(context).clearAction, style: TextStyle(color: cs.error)),
                ),
              AppTextButton(
                onPressed: loading ? null : () => unawaited(_load()),
                child: Text(AppLocalizations.of(context).refresh),
              ),
            ],
          ),
        ),
        for (final cat in cats.take(30))
            Builder(
              builder: (_) {
                final rubrics = dataRecords(cat['rubrics']);
                final primary = rubrics.firstWhere(
                  (r) => r['primary'] == true,
                  orElse: () => rubrics.firstOrNull ?? const {},
                );
                final tier = '${primary['tier'] ?? ''}';
                final score = primary['score'];
                final advice = dataMap(cat['advice'])['headline'];
                final subtitleParts = <String>[
                  if (cat['level'] != null) 'Lv.${cat['level']}',
                  if (tier.isNotEmpty) tier,
                  if (score != null) AppLocalizations.of(context).scorePoints(dataNumber(score).toInt()),
                  if (advice != null && '$advice'.isNotEmpty) '$advice',
                ];
                return fl.ListItem(
                  title: Text('${cat['cat'] ?? AppLocalizations.of(context).meowDefault}'),
                  subtitle: subtitleParts.isEmpty
                      ? null
                      : Text(
                          subtitleParts.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                );
              },
            ),
      ],
      footer: error,
    );
  }
}

/// 大世界模拟器状态与启停面板：对应 WebUI `OpsiSimulatorPanel.tsx`。
class OpsiSimulatorSection extends StatefulWidget {
  const OpsiSimulatorSection({super.key, required this.host});
  final Host host;

  @override
  State<OpsiSimulatorSection> createState() => _OpsiSimulatorSectionState();
}

class _OpsiSimulatorSectionState extends State<OpsiSimulatorSection> {
  Map<String, dynamic>? data;
  bool busy = false;
  String? error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted && !busy) unawaited(_poll());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final inst = widget.host.state['instance'];
    if (inst == null) return;
    try {
      final res = await widget.host.api('opsi.simulator.status', {
        'instance': inst,
        'after': 0,
      });
      if (mounted && res is Map) {
        final next = Map<String, dynamic>.from(res);
        if (jsonEncode(next) != jsonEncode(data)) {
          setState(() => data = next);
        }
      }
    } catch (e) {
      if (mounted && data == null) setState(() => error = '$e');
    }
  }

  Future<void> _toggle() async {
    final inst = widget.host.state['instance'];
    if (inst == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final running = data?['running'] == true;
      final res = await widget.host.api(
        running ? 'opsi.simulator.stop' : 'opsi.simulator.start',
        {'instance': inst},
      );
      if (mounted && res is Map) {
        setState(() => data = Map<String, dynamic>.from(res));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final running = data?['running'] == true;
    final completed = data?['completedSamples'];
    final total = data?['totalSamples'];
    final result = dataMap(data?['result']);

    return p.generateSection(
      title: AppLocalizations.of(context).opsiSimulator,
      items: [
        fl.ListItem(
          title: Text(running ? AppLocalizations.of(context).simRunning : AppLocalizations.of(context).simState('${data?['state'] ?? ''}')),
          subtitle: (total != null && total != 0)
              ? Text(AppLocalizations.of(context).simProgress(dataNumber(completed).toInt(), dataNumber(total).toInt()))
              : null,
          trailing: busy
              ? Text(AppLocalizations.of(context).processing)
              : Icon(
                  running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  color: cs.primary,
                ),
          onTap: (busy || data == null) ? null : () => unawaited(_toggle()),
        ),
        if (result.isNotEmpty)
          fl.ListItem(
            title: Text(AppLocalizations.of(context).simOutputEstimate),
            subtitle: Text(
              AppLocalizations.of(context).simOutputFull(
                '${result['cl1Count'] ?? '-'}',
                '${result['meowCount'] ?? '-'}',
                '${result['ap'] ?? '-'}',
                '${result['coin'] ?? '-'}',
              ),
            ),
          ),
      ],
      footer: error,
    );
  }
}

/// 任务优先级可视拖拽排序页面：对应 WebUI `TaskPriorityEditor.tsx` (`type == 'task_priority'`)。
class TaskPrioritySubPage extends StatefulWidget {
  const TaskPrioritySubPage({
    super.key,
    required this.title,
    required this.value,
    this.defaultValue,
    required this.taskLabelOf,
    required this.onSave,
  });

  final String title;
  final String value;
  final String? defaultValue;
  final String Function(String taskKey) taskLabelOf;
  final Future<void> Function(String nextValue) onSave;

  @override
  State<TaskPrioritySubPage> createState() => _TaskPrioritySubPageState();
}

class _TaskPrioritySubPageState extends State<TaskPrioritySubPage> {
  late List<String> tasks;
  bool rawMode = false;
  late TextEditingController rawController;
  bool saving = false;
  String? error;

  List<String> _parse(String input) => [
    for (final part in input.split(RegExp(r'[>＞›»→➜\n,]+')))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  @override
  void initState() {
    super.initState();
    tasks = _parse(widget.value);
    rawController = TextEditingController(text: widget.value);
  }

  @override
  void dispose() {
    rawController.dispose();
    super.dispose();
  }

  String _format(List<String> list) => list.join(' > ');

  Future<void> _commit(List<String> next) async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final formatted = _format(next);
      await widget.onSave(formatted);
      if (mounted) {
        setState(() {
          tasks = next;
          rawController.text = formatted;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return fl.Scaffold(
      title: widget.title,
      actions: [
        AppIconButton(
          tooltip: rawMode ? AppLocalizations.of(context).listSort : AppLocalizations.of(context).rawText,
          onPressed: () => setState(() {
            if (!rawMode) rawController.text = _format(tasks);
            rawMode = !rawMode;
          }),
          icon: Icon(
            rawMode ? Icons.format_list_numbered_rounded : Icons.code_rounded,
            size: 20,
          ),
        ),
        if (widget.defaultValue != null)
          AppIconButton(
            tooltip: AppLocalizations.of(context).restoreDefaults,
            onPressed: saving
                ? null
                : () => unawaited(_commit(_parse(widget.defaultValue!))),
            icon: const Icon(Icons.restart_alt_rounded, size: 20),
          ),
      ],
      body: rawMode
          ? ListView(
              padding: fl.pageListPadding(context),
              children: [
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(error!, style: TextStyle(color: cs.error)),
                  ),
                p.generateSection(
                  title: AppLocalizations.of(context).rawPriorityExpr,
                  items: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          p.TextField(
                            controller: rawController,
                            minLines: 4,
                            maxLines: 10,
                            style: const TextStyle(
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          AppFilledButton(
                            onPressed: saving
                                ? null
                                : () => unawaited(
                                    _commit(_parse(rawController.text)),
                                  ),
                            child: Text(saving ? AppLocalizations.of(context).saving : AppLocalizations.of(context).applyAndSave),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            )
          : ReorderableListView.builder(
              padding: fl.pageListPadding(context),
              itemCount: tasks.length,
              onReorderItem: (oldIndex, newIndex) {
                final next = [...tasks];
                final moved = next.removeAt(oldIndex);
                next.insert(newIndex, moved);
                unawaited(_commit(next));
              },
              itemBuilder: (context, index) {
                final tk = tasks[index];
                return Padding(
                  key: ValueKey('prio_$tk\_$index'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DashBlock(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${index + 1}',
                          style: p.AppTextStyle.caption1
                              .of(context, emphasized: true)
                              .copyWith(color: cs.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.taskLabelOf(tk),
                                style: p.AppTextStyle.subheadline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                              if (widget.taskLabelOf(tk) != tk)
                                Text(
                                  tk,
                                  style: p.AppTextStyle.caption2
                                      .of(context)
                                      .copyWith(color: cs.onSurfaceVariant),
                                ),
                            ],
                          ),
                        ),
                        if (index > 0)
                          AppIconButton(
                            tooltip: AppLocalizations.of(context).pinToTop,
                            onPressed: saving
                                ? null
                                : () {
                                    final next = [...tasks];
                                    final item = next.removeAt(index);
                                    next.insert(0, item);
                                    unawaited(_commit(next));
                                  },
                            icon: Icon(
                              Icons.vertical_align_top_rounded,
                              size: 18,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        Icon(
                          Icons.drag_handle_rounded,
                          size: 20,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
