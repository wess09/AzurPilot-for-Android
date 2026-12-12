import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/icons/icons.dart' show GlyphIcon, Glyphs;
import 'package:prism_ui/prism_ui.dart' as p;

import 'cloudflare.dart';
import 'config_specials.dart';
import 'data.dart';
import 'dashboard_kit.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'widgets.dart' show copyTextToClipboard, showEditorDialog;
import 'press_buttons.dart';

// Mobile lists mount a row at a time. The two-column layout keeps the
// same grouping and column order, including empty sections during search.
class _SearchSection extends StatelessWidget {
  const _SearchSection({
    super.key,
    required this.query,
    required this.rows,
  });

  final ValueNotifier<String> query;
  final List<Widget> Function(String) rows;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: query,
    builder: (_, text, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows(text),
    ),
  );
}

_SearchSection _searchSection<T>({
  Key? key,
  required ValueNotifier<String> query,
  required String title,
  required List<T> items,
  required String Function(T) id,
  required String Function(T) label,
  required Widget Function(BuildContext, T) buildRow,
}) {
  late final index = [
    for (final item in items)
      (id(item).toLowerCase(), label(item).toLowerCase()),
  ];
  List<T>? previous;
  List<Widget> cached = const [];
  return _SearchSection(
    key: key,
    query: query,
    rows: (text) {
      final matches = text.isEmpty
          ? items
          : [
              for (var i = 0; i < items.length; i++)
                if (index[i].$1.contains(text) || index[i].$2.contains(text))
                  items[i],
            ];
      if (listEquals(previous, matches)) return cached;
      previous = matches;
      return cached = [
        if (matches.isNotEmpty) p.ListHeader(title: title),
        for (var i = 0; i < matches.length; i++)
          p.ItemPositionProvider(
            key: ValueKey((key, id(matches[i]))),
            position: p.ItemPosition.get(i, matches.length),
            child: Builder(builder: (context) => buildRow(context, matches[i])),
          ),
      ];
    },
  );
}

Widget _configList(
  EdgeInsetsGeometry padding,
  ValueNotifier<String> query,
  List<Widget> sections,
) {
  List<Widget>? previous;
  Widget? list;
  return ValueListenableBuilder<String>(
    valueListenable: query,
    builder: (_, text, _) {
      final children = <Widget>[
        for (final section in sections)
          if (section is _SearchSection) ...section.rows(text) else section,
      ];
      if (!listEquals(previous, children)) {
        previous = children;
        list = ListView(
          padding: padding,
          // Keep a small lookahead without mounting several extra controls
          // in the first frame of the route transition.
          scrollCacheExtent: const ScrollCacheExtent.pixels(80),
          children: children,
        );
      }
      return list!;
    },
  );
}

/// 配置页：采用 FlClash 原生 `Scaffold` / `generateSection` / `ListItem` 设置架构。
/// Configuration view styled identically to FlClash settings sections and subpages.
class Configuration extends StatefulWidget {
  const Configuration({super.key, required this.host});
  final Host host;

  @override
  State<Configuration> createState() => _ConfigurationState();
}

class _ConfigurationState extends State<Configuration> {
  Map<String, dynamic>? schema, configuration, settings, startup;
  String? identity, error, feedback;
  bool loading = false, saving = false;
  bool savingStartup = false;
  final _query = ValueNotifier<String>('');
  int generation = 0;
  // 保持 AppBarSearchState 引用稳定，避免 build 重建触发 ScaffoldBar 同步刷新。
  late final fl.AppBarSearchState _searchState;

  Host get host => widget.host;

  static const _hiddenLocalGroups = {'EmulatorInfo'};
  static const _hiddenLocalEmulatorFields = {
    'Serial',
    'ScreenshotMethod',
    'ControlMethod',
    'AdbRestart',
  };

  void _handleSearch(String value) {
    if (mounted) _query.value = value.trim().toLowerCase();
  }

  @override
  void initState() {
    super.initState();
    _searchState = fl.AppBarSearchState(onSearch: _handleSearch);
    host.addListener(changed);
    unawaited(Future.microtask(changed));
  }

  @override
  void dispose() {
    host.removeListener(changed);
    _query.dispose();
    generation++;
    super.dispose();
  }

  bool _wasConnected = false;

  String _schemaCacheKey() =>
      '${host.state['target'] ?? 'local'}@${host.state['localeTag'] ?? ''}';

  /// 仅在连接目标或实例切换时清空配置；短暂断线重连只静默刷新，避免已打开的子页面所在行被销毁。
  /// Clears data only when the target/instance changes; reconnects refresh silently so open
  /// sub-page rows are never torn down underneath their routes.
  void changed() {
    if (!mounted) return;
    final next = '${host.state['target']}/${host.state['instance']}';
    final schemaKey = _schemaCacheKey();
    final previousIdentity = identity;
    final targetChanged = next != identity;
    final reconnected = host.connected && !_wasConnected;
    final disconnected = !host.connected && _wasConnected;
    _wasConnected = host.connected;
    if (disconnected || targetChanged) {
      generation++;
      setState(() => loading = false);
    }
    if (!targetChanged && !reconnected) return;
    identity = next;
    if (targetChanged) {
      // 目标切换时先关闭基于旧配置打开的子页面，再从会话缓存回填（有缓存则秒开，无缓存则置空）。
      if (previousIdentity != null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      setState(() {
        configuration = host.configCache[next];
        settings = null;
        savingStartup = false;
        startup = host.startupCache[next];
        schema = host.schemaCache[schemaKey];
        feedback = null;
        // 目标切换会把 searchState 置空并收起搜索栏，同步清空本地过滤词避免新配置仍被旧词过滤。
        if (previousIdentity != null) _query.value = '';
      });
    }
    if (host.connected) unawaited(load());
  }

  Future<void> load() async {
    if (!mounted || !host.connected) return;
    final request = ++generation;
    final configKey = '${host.state['target']}/${host.state['instance']}';
    final schemaKey = _schemaCacheKey();
    final cachedSchema = host.schemaCache[schemaKey];
    if (mounted && (configuration == null || schema == null)) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      if (host.state['instance'] != null) {
        final apiLang = L10n.upstreamApiLanguage(
          host.state['localeTag'] as String?,
        );
        final schemaFuture = cachedSchema != null
            ? Future<dynamic>.value(cachedSchema)
            : host.fetchSchema(schemaKey, apiLang);
        Object? startupError;
        final result = await Future.wait([
          schemaFuture,
          host.api('config.get', {'instance': host.state['instance']}),
          host
              .api('startup.get', {'instance': host.state['instance']})
              .catchError((Object failure) {
                startupError = failure;
                return null;
              }),
        ]);
        final nextSchema = requireDataMap(result[0]);
        final nextConfiguration = requireDataMap(result[1]);
        final nextStartup = result[2] is Map
            ? Map<String, dynamic>.from(result[2] as Map)
            : null;
        host.schemaCache[schemaKey] = nextSchema;
        host.configCache[configKey] = nextConfiguration;
        if (nextStartup != null) {
          host.startupCache[configKey] = nextStartup;
        }
        if (mounted && request == generation) {
          setState(() {
            schema = nextSchema;
            configuration = nextConfiguration;
            startup = nextStartup;
            if (startupError != null) error = '$startupError';
          });
        }
      }
    } catch (failure) {
      if (mounted && request == generation) setState(() => error = '$failure');
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  String label(String group, String field, [dynamic fallback]) {
    final translations = schema?['translations'];
    final value = translations is Map ? translations[group] : null;
    final entry = value is Map ? value[field] : null;
    return entry is Map
        ? '${entry['name'] ?? fallback ?? field}'
        : '${fallback ?? field}';
  }

  String helpOf(String group, String field) {
    final translations = schema?['translations'];
    final value = translations is Map ? translations[group] : null;
    final entry = value is Map ? value[field] : null;
    if (entry is! Map) return '';
    final raw = '${entry['help'] ?? ''}';
    if (raw == 'help' || raw == field) return '';
    return stripHtmlHelp(raw);
  }

  String optionLabel(String group, String field, dynamic rawOption) {
    if (rawOption is Map) {
      final val = rawOption['value'];
      final direct = rawOption['label'];
      if (direct != null && '$direct'.isNotEmpty && '$direct' != '$val') {
        return _stripPackageSuffix('$direct');
      }
      return optionLabel(group, field, val);
    }
    final key = '$rawOption';
    final translations = schema?['translations'];
    final groupMap = translations is Map ? translations[group] : null;
    final fieldMap = groupMap is Map ? groupMap[field] : null;
    if (fieldMap is Map && fieldMap[key] != null) {
      return _stripPackageSuffix('${fieldMap[key]}');
    }
    return _stripPackageSuffix(key);
  }

  static final _packageSuffix = RegExp(r'\s+com\.[a-zA-Z0-9_.]+$');
  static String _stripPackageSuffix(String text) =>
      text.replaceAll(_packageSuffix, '');

  Future<void> create() async {
    final value = await p.showFloatingDialog<String>(
      context: context,
      child: p.InputDialog(title: AppLocalizations.of(context).newInstanceDialog, value: ''),
    );
    final result = value?.trim();
    if (result == null || result.isEmpty || !mounted) return;
    try {
      await host.api('instances.create', {'name': result});
      await host.call('refresh');
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    }
  }

  Future<void> deleteCurrent() async {
    final inst = dataString(configuration?['instance']);
    final rev = dataString(configuration?['revision']);
    if (inst == null || rev == null) return;
    final confirmed = await p.showFloatingDialog<bool>(
      context: context,
      child: p.AlertDialog(
        title: AppLocalizations.of(context).deleteInstance,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              AppLocalizations.of(context).deleteLabel,
              style: TextStyle(color: p.Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        child: Text(AppLocalizations.of(context).confirmDeleteInstance(inst)),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await host.api('instances.delete', {'instance': inst, 'revision': rev});
      await host.call('refresh');
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    }
  }

  Future<void> exportConfig() async {
    final inst = host.state['instance'];
    if (inst == null) return;
    try {
      final exported = await host.api('config.export', {'instance': inst});
      final jsonText = const JsonEncoder.withIndent('  ').convert(exported);
      final fileName = '$inst.json';
      final saved = await host.exportConfigFile(
        fileName: fileName,
        content: jsonText,
      );
      if (saved && mounted) {
        setState(
          () => feedback = AppLocalizations.of(context).exportedConfigFile(fileName),
        );
      }
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    }
  }

  Future<void> resetCurrentConfig(AppLocalizations l10n) async {
    final inst = host.state['instance'];
    if (inst == null) return;
    final confirmed = await showEditorDialog<bool>(
      context: context,
      child: p.AlertDialog(
        title: l10n.resetConfig,
        child: Text(l10n.resetConfigConfirm),
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final res = await host.call('resetConfig', {
        'instance': inst,
        'language': L10n.upstreamApiLanguage(host.state['language'] as String?),
      });
      await load();
      if (!mounted) return;
      final count = dataNumber(res['resetChanges']).toInt();
      setState(() => feedback = AppLocalizations.of(context).resetConfigDone(count));
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    }
  }

  Future<void> openImportSanitize(AppLocalizations l10n) async {
    final disclaimerAccepted = await showEditorDialog<bool>(
      context: context,
      child: p.AlertDialog(
        title: l10n.importDisclaimerTitle,
        child: Text(l10n.importDisclaimerBody),
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.continueImport),
          ),
        ],
      ),
    );
    if (disclaimerAccepted != true || !mounted) return;

    String formatError(Object err) =>
        err is PlatformException ? (err.message ?? l10n.importInvalidJson) : '$err';

    bool isValidAzurPilotConfig(String fileName, String content) {
      if (!fileName.toLowerCase().endsWith('.json')) return false;
      try {
        final decoded = jsonDecode(content);
        if (decoded is! Map || decoded.isEmpty) return false;
        // AzurPilot / ALAS 配置为三层结构：Task -> Group -> Arg。
        return decoded.values.any(
          (task) =>
              task is Map &&
              task.values.any((group) => group is Map && group.isNotEmpty),
        );
      } catch (_) {
        return false;
      }
    }

    final defaultPresetName = '${host.state['instance'] ?? 'imported'}_copy';
    final name = TextEditingController(text: defaultPresetName);
    String? selectedFileName;
    String? pickedFileContent;
    String? modalResult;
    String? modalError;
    bool busy = false;
    await showEditorDialog<void>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setLocal) {
          final cs = p.Theme.of(context).colorScheme;
          // 仅允许通过 JSON 文件导入，不提供手动粘贴/填写。
          final effectiveContent = pickedFileContent ?? '';
          final hasContent = effectiveContent.trim().isNotEmpty;
          return p.AlertDialog(
            title: l10n.importConfig,
            actions: [
              AppTextButton(
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: Text(l10n.close),
              ),
              if (!host.local)
                AppTextButton(
                  onPressed: busy || !hasContent
                      ? null
                      : () async {
                          setLocal(() {
                            busy = true;
                            modalError = null;
                            modalResult = null;
                          });
                          try {
                            await host.call('importSanitizedConfig', {
                              'name': name.text.trim(),
                              'content': effectiveContent,
                            });
                            if (!context.mounted) return;
                            setLocal(() {
                              modalError = null;
                              modalResult = AppLocalizations.of(context)
                                  .sanitizedSavedTo(name.text.trim());
                            });
                          } catch (e) {
                            if (!context.mounted) return;
                            setLocal(() => modalError = formatError(e));
                          } finally {
                            if (context.mounted) setLocal(() => busy = false);
                          }
                        },
                  child: Text(l10n.importCreateNamed),
                ),
              if (host.state['instance'] != null)
                AppTextButton(
                  onPressed: busy || !hasContent
                      ? null
                      : () async {
                          setLocal(() {
                            busy = true;
                            modalError = null;
                            modalResult = null;
                          });
                          try {
                            final res = await host.call('patchSanitizedConfig', {
                              'instance': host.state['instance'],
                              'content': effectiveContent,
                            });
                            if (!context.mounted) return;
                            final changes =
                                dataNumber(res['appliedChanges']).toInt();
                            final batches = dataNumber(res['batches']).toInt();
                            final removed =
                                dataNumber(res['removedUnsupported']).toInt();
                            final l10nNow = AppLocalizations.of(context);
                            setLocal(() {
                              modalError = null;
                              modalResult = removed > 0
                                  ? l10nNow.sanitizedAppliedWithRemoved(
                                      changes,
                                      batches,
                                      removed,
                                    )
                                  : l10nNow.sanitizedApplied(changes, batches);
                            });
                            await load();
                          } catch (e) {
                            if (!context.mounted) return;
                            setLocal(() => modalError = formatError(e));
                          } finally {
                            if (context.mounted) setLocal(() => busy = false);
                          }
                        },
                  child: Text(l10n.importPatchCurrent),
                ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppFilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          try {
                            final picked = await host.pickConfigFile();
                            if (picked == null || !context.mounted) return;
                            if (!isValidAzurPilotConfig(picked.name, picked.content)) {
                              setLocal(() {
                                selectedFileName = null;
                                pickedFileContent = null;
                                modalResult = null;
                                modalError = AppLocalizations.of(context).importInvalidJson;
                              });
                              return;
                            }
                            setLocal(() {
                              selectedFileName = picked.name;
                              pickedFileContent = picked.content;
                              modalError = null;
                              modalResult = null;
                              if (!host.local) {
                                final stem = picked.name
                                    .replaceFirst(
                                      RegExp(r'\.json$', caseSensitive: false),
                                      '',
                                    )
                                    .trim();
                                if (stem.isNotEmpty) name.text = stem;
                              }
                            });
                          } catch (e) {
                            if (!context.mounted) return;
                            setLocal(() => modalError = formatError(e));
                          }
                        },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.upload_file, size: 18),
                      const SizedBox(width: 6),
                      Text(l10n.importPickFile),
                    ],
                  ),
                ),
                if (selectedFileName != null && pickedFileContent != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.importSelectedFile(selectedFileName!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        AppIconButton(
                          onPressed: busy
                              ? null
                              : () => setLocal(() {
                                    selectedFileName = null;
                                    pickedFileContent = null;
                                  }),
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                      ],
                    ),
                  ),
                ],
                if (modalError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    modalError!,
                    style: TextStyle(color: cs.error),
                  ),
                ],
                if (modalResult != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    modalResult!,
                    style: TextStyle(color: cs.primary),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
    name.dispose();
  }

  ({
    List<({String title, List<String> tasks})> sections,
    Set<String> toolTasks,
  }) _buildSections(Map values) {
    final menu = schema?['menu'];
    final sections = <({String title, List<String> tasks})>[];
    final toolTasks = <String>{};
    final seen = <String>{};
    if (menu is Map) {
      for (final entry in menu.entries) {
        final key = '${entry.key}';
        final meta = entry.value;
        if (meta is! Map) continue;
        final page = meta['page'];
        if (page != 'setting' && page != 'tool') continue;
        final rawTasks = dataList(meta['tasks']);
        final tasks = <String>[];
        for (final t in rawTasks) {
          final tk = '$t';
          if (tk == 'Dashboard') continue;
          if (page == 'tool') toolTasks.add(tk);
          if (tk != 'FleetInfo' && !values.containsKey(tk)) continue;
          tasks.add(tk);
          seen.add(tk);
        }
        if (tasks.isNotEmpty) {
          sections.add((title: label('Menu', key, key), tasks: tasks));
        }
      }
    }
    final remaining = [
      for (final k in values.keys)
        if ('$k' != 'Dashboard' && !seen.contains('$k')) '$k',
    ];
    if (remaining.isNotEmpty) {
      sections.add((title: AppLocalizations.of(context).otherConfigSection, tasks: remaining));
    }
    return (sections: sections, toolTasks: toolTasks);
  }

  Future<void> _setStartup(bool enabled) async {
    if (savingStartup || !host.connected) return;
    final key = identity!;
    final instance = host.state['instance'];
    final failure = AppLocalizations.of(context).opFailedRetry;
    setState(() {
      savingStartup = true;
      error = null;
    });
    try {
      await host.api('startup.set', {'instance': instance, 'enabled': enabled});
      if (!mounted || identity != key) return;
      final saved = requireDataMap(
        await host.api('startup.get', {'instance': instance}),
      );
      if (!mounted || identity != key) return;
      if (saved['enabled'] is! bool) throw FormatException(failure);
      host.startupCache[key] = saved;
      setState(() {
        startup = saved;
        if (saved['enabled'] != enabled) error = failure;
      });
    } catch (e) {
      if (mounted && identity == key) setState(() => error = '$e');
    } finally {
      if (mounted && identity == key) setState(() => savingStartup = false);
    }
  }

  Widget _buildServiceSection(AppLocalizations l10n) {
    return p.generateSection(
      title: AppLocalizations.of(context).serviceRemoteSection,
      items: [
        if (startup != null)
          fl.ListItem.toggle(
            title: Text(l10n.startupRemember),
            value: startup?['enabled'] == true,
            onChanged: savingStartup || loading ? null : _setStartup,
          ),
        fl.ListItem.open(
          title: Text(AppLocalizations.of(context).deploySettings),
          subtitle: Text(AppLocalizations.of(context).deploySettingsDesc),
          widget: _DeploySettingsSubPage(host: host),
        ),
      ],
    );
  }

  Widget _buildSectionGrid(BuildContext context, List<Widget> sections) {
    final cs = p.Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final pagePadding = fl.pageListPadding(context);
        final wide = constraints.maxWidth >= 600;
        if (!wide) {
          return _configList(pagePadding, _query, [
            if (feedback != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(feedback!),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: p.SelectableText(
                  error!,
                  style: TextStyle(color: cs.error),
                ),
              ),
            ...sections,
          ]);
        }
        final left = <Widget>[];
        final right = <Widget>[];
        for (var i = 0; i < sections.length; i++) {
          if (i.isEven) {
            left.add(sections[i]);
          } else {
            right.add(sections[i]);
          }
        }
        return SingleChildScrollView(
          padding: pagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (feedback != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(feedback!),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: p.SelectableText(
                    error!,
                    style: TextStyle(color: cs.error),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: left,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: right,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final values = dataMap(configuration?['values']);
    final built = _buildSections(values);
    final sections = built.sections;
    final toolTasks = built.toolTasks;

    final menuItems = <p.PopupMenuItem>[
      if (host.connected) ...[
        if (configuration != null) ...[
          p.PopupMenuItem(
            label: l10n.importConfig,
            onPressed: () => unawaited(openImportSanitize(l10n)),
          ),
          p.PopupMenuItem(
            label: l10n.exportConfig,
            onPressed: () => unawaited(exportConfig()),
          ),
          p.PopupMenuItem(
            label: l10n.resetConfig,
            danger: true,
            onPressed: () => unawaited(resetCurrentConfig(l10n)),
          ),
        ],
        if (!host.local) ...[
          p.PopupMenuItem(label: AppLocalizations.of(context).newInstance, onPressed: () => unawaited(create())),
          if (dataList(host.state['instances']).length > 1)
            p.PopupMenuItem(
              label: l10n.deleteInstance,
              danger: true,
              onPressed: () => unawaited(deleteCurrent()),
            ),
        ],
        p.PopupMenuItem(label: AppLocalizations.of(context).reloadConfig, onPressed: () => unawaited(load())),
      ],
    ];

    final loadedConfig = configuration;
    Widget body;
    if (loadedConfig == null) {
      body = ListView(
        padding: fl.pageListPadding(context),
        children: [
          if (host.connected) _buildServiceSection(l10n),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: p.SelectableText(
                error!,
                style: TextStyle(color: cs.error),
              ),
            ),
          p.generateSection(
            title: !host.connected ? AppLocalizations.of(context).waitingConnectService : AppLocalizations.of(context).readingConfigs,
            items: [
              for (var i = 0; i < 4; i++)
                fl.ListItem(
                  title: Container(
                    height: 14,
                    width: 140,
                    decoration: ShapeDecoration(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.14),
                      shape: p.AppShape.full,
                    ),
                  ),
                  subtitle: Container(
                    margin: const EdgeInsets.only(top: 6),
                    height: 11,
                    width: 90,
                    decoration: ShapeDecoration(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.10),
                      shape: p.AppShape.full,
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    } else {
      final sectionWidgets = <Widget>[
        _buildServiceSection(l10n),
        for (final section in sections)
          _searchSection<String>(
            key: ValueKey('section_${section.title}'),
            query: _query,
            items: section.tasks,
            id: (tk) => tk,
            label: (tk) => label('Task', tk, tk),
            title: section.title,
            buildRow: (context, tk) {
              final taskMap = values[tk];
              final sched = taskMap is Map
                  ? dataMap(taskMap['Scheduler'])
                  : const {};
              final enabled = sched['Enable'] == true;
              return fl.ListItem.open(
                key: ValueKey('task_open_$tk'),
                title: Text(label('Task', tk, tk)),
                subtitle: tk == 'FleetInfo'
                    ? Text(AppLocalizations.of(context).viewFleetsHint)
                    : sched.isNotEmpty
                    ? Text(
                        enabled ? l10n.enabledLabel : l10n.disabledLabel,
                        style: TextStyle(
                          color: enabled
                              ? colors.ok
                              : cs.onSurfaceVariant,
                        ),
                      )
                    : null,
                builder: (_) => tk == 'FleetInfo'
                    ? FleetInfoSubPage(
                        host: host,
                        title: label('Task', tk, tk),
                        initialConfiguration: configuration ?? loadedConfig,
                      )
                    : _TaskSubPage(
                        host: host,
                        taskKey: tk,
                        title: label('Task', tk, tk),
                        isTool: toolTasks.contains(tk),
                        initialConfiguration: configuration ?? loadedConfig,
                        schema: schema,
                        labelOf: label,
                        helpOf: helpOf,
                        optionLabelOf: optionLabel,
                        onConfigurationUpdated: (updated, refreshRow) {
                          final key =
                              '${host.state['target']}/${updated['instance'] ?? host.state['instance']}';
                          host.configCache[key] = updated;
                          if (mounted && identity == key) {
                            // Only the scheduler switch changes the task row.
                            // Other edits just update the next route's snapshot.
                            configuration = updated;
                            if (refreshRow) setState(() {});
                          }
                        },
                      ),
              );
            },
          ),
      ];
      body = _buildSectionGrid(context, sectionWidgets);
    }

    return fl.Scaffold(
      title: l10n.configTitle,
      isLoading: loading && configuration == null,
      searchState: loadedConfig != null ? _searchState : null,
      menuItems: menuItems,
      body: body,
    );
  }
}

class _TaskSubPage extends StatefulWidget {
  const _TaskSubPage({
    required this.host,
    required this.taskKey,
    required this.title,
    required this.isTool,
    required this.initialConfiguration,
    required this.schema,
    required this.labelOf,
    required this.helpOf,
    required this.optionLabelOf,
    this.onConfigurationUpdated,
  });

  final Host host;
  final String taskKey;
  final String title;
  final bool isTool;
  final Map<String, dynamic> initialConfiguration;
  final Map<String, dynamic>? schema;
  final String Function(String group, String field, [dynamic fallback]) labelOf;
  final String Function(String group, String field) helpOf;
  final String Function(String group, String field, dynamic rawOption)
  optionLabelOf;
  final void Function(Map<String, dynamic> updated, bool refreshRow)?
      onConfigurationUpdated;

  @override
  State<_TaskSubPage> createState() => _TaskSubPageState();
}

class _TaskSubPageState extends State<_TaskSubPage> {
  late final target = widget.host.state['target'];
  // Edits replace the path to the field, so opening a task only needs
  // a reference to the current snapshot.
  late Map<String, dynamic> configuration = widget.initialConfiguration;

  bool saving = false;
  final _query = ValueNotifier<String>('');
  String? error;
  // 保持 AppBarSearchState 引用稳定，避免子页重建引发顶栏操作重复挂载。
  late final fl.AppBarSearchState _searchState;

  void _handleSearch(String value) {
    if (mounted) _query.value = value.trim().toLowerCase();
  }

  @override
  void initState() {
    super.initState();
    _searchState = fl.AppBarSearchState(onSearch: _handleSearch);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _saveField(
    String groupKey,
    String fieldKey,
    dynamic value,
  ) async {
    if (!mounted ||
        saving ||
        !widget.host.connected ||
        widget.host.state['target'] != target) {
      return;
    }
    final path = '${widget.taskKey}.$groupKey.$fieldKey';
    final previous = configuration;
    setState(() {
      saving = true;
      error = null;
      configuration = withConfigField(
        previous, widget.taskKey, groupKey, fieldKey, value,
      );
    });
    try {
      final res = requireDataMap(
        await widget.host.call('api', {
          'target': target,
          'method': 'config.patch',
          'params': {
            'instance': configuration['instance'],
            'revision': configuration['revision'],
            'changes': [
              {'path': path, 'value': value},
            ],
          },
        }),
      );
      if (res['revision'] == null) {
        throw mounted
            ? FormatException(AppLocalizations.of(context).saveResultError)
            : const FormatException('unexpected save result');
      }
      if (widget.host.state['target'] == target) {
        configuration['revision'] = res['revision'];
        widget.onConfigurationUpdated?.call(
          configuration,
          groupKey == 'Scheduler' && fieldKey == 'Enable',
        );
      }
    } catch (e) {
      // 调用方均为 unawaited，失败只回滚并展示错误，不再向上抛出未处理异常。
      if (mounted) {
        setState(() {
          configuration = previous;
          error = '$e';
        });
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final values = configuration['values'];
    final groups = dataMap(values is Map ? values[widget.taskKey] : null);
    final args = widget.schema?['args'];
    final definitions = args is Map ? args[widget.taskKey] : null;
    final options = configuration['options'];

    final taskHelp = widget.helpOf('Task', widget.taskKey);

    Future<void> runToolTask() async {
      final confirmed = await p.showFloatingDialog<bool>(
        context: Navigator.of(context, rootNavigator: true).context,
        child: Builder(
          builder: (dialogContext) => p.AlertDialog(
            title: AppLocalizations.of(context).runTool(widget.title),
            actions: [
              AppTextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(AppLocalizations.of(context).cancel),
              ),
              AppTextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(AppLocalizations.of(context).confirmRun),
              ),
            ],
            child: Text(AppLocalizations.of(context).confirmRunBody),
          ),
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await widget.host.call('api', {
          'target': target,
          'method': 'tasks.run',
          'params': {
            'instance': configuration['instance'],
            'task': widget.taskKey,
          },
        });
      } catch (e) {
        if (mounted) setState(() => error = '$e');
      }
    }

    Widget fieldSection(String groupKey, Map group) {
      final fields = definitions is Map ? definitions[groupKey] : null;
      Map<String, dynamic> metadata(Object? key) {
        final def = fields is Map ? fields[key] : null;
        return def is Map<String, dynamic> ? def : dataMap(def);
      }

      final candidates = group.entries.where((f) {
        if (widget.host.local &&
            groupKey == 'Emulator' &&
            _ConfigurationState._hiddenLocalEmulatorFields.contains(
              '${f.key}',
            )) {
          return false;
        }
        return metadata('${f.key}')['display'] != 'hide';
      }).toList();
      return _searchSection(
        key: ValueKey(groupKey),
        title: widget.labelOf(groupKey, '_info', groupKey),
        query: _query,
        items: candidates,
        id: (field) => '${field.key}',
        label: (field) => widget.labelOf(groupKey, '${field.key}'),
        buildRow: (context, field) => _buildSettingListItem(
          context: context,
          taskKey: widget.taskKey,
          groupKey: groupKey,
          fieldKey: '${field.key}',
          label: widget.labelOf(groupKey, '${field.key}'),
          taskLabelOf: (tk) => widget.labelOf('Task', tk, tk),
          metadata: metadata(field.key),
          value: field.value,
          options: options is Map
              ? options['${widget.taskKey}.$groupKey.${field.key}']
              : null,
          optionLabel: (opt) =>
              widget.optionLabelOf(groupKey, '${field.key}', opt),
          disabled: saving,
          save: (val) => _saveField(groupKey, '${field.key}', val),
        ),
      );
    }

    final groupSections = <Widget>[
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: p.SelectableText(error!, style: TextStyle(color: cs.error)),
        ),
      if (taskHelp.isNotEmpty)
        p.generateSection(
          items: [
            fl.ListItem(
              title: Text(
                taskHelp,
                style: p.AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      if (widget.taskKey == 'MeowfficerScore')
        MeowfficerScoreSection(host: widget.host),
      if (widget.taskKey == 'OpsiSimulator')
        OpsiSimulatorSection(host: widget.host),
      if (widget.isTool && widget.taskKey != 'OpsiSimulator')
        p.generateSection(
          title: AppLocalizations.of(context).toolExecution,
          items: [
            fl.ListItem(
              title: Text(AppLocalizations.of(context).runTool(widget.title)),
              subtitle: Text(AppLocalizations.of(context).runToolOnceDesc),
              trailing: Icon(Icons.play_arrow_rounded, color: cs.primary),
              onTap: () => unawaited(runToolTask()),
            ),
          ],
        ),
      for (final group in groups.entries)
        if (group.value is Map &&
            !(widget.host.local &&
                _ConfigurationState._hiddenLocalGroups.contains(
                  '${group.key}',
                )))
          fieldSection(group.key, group.value as Map),
    ];

    return fl.Scaffold(
      title: widget.title,
      searchState: _searchState,
      searchInBar: true,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final pagePadding = fl.pageListPadding(context);
          if (constraints.maxWidth < 600) {
            return _configList(pagePadding, _query, groupSections);
          }
          final left = <Widget>[];
          final right = <Widget>[];
          var col = 0;
          for (final w in groupSections) {
            if (col.isEven) {
              left.add(w);
            } else {
              right.add(w);
            }
            col++;
          }
          return SingleChildScrollView(
            padding: pagePadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: left,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: right,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DeploySettingsSubPage extends StatefulWidget {
  const _DeploySettingsSubPage({required this.host});
  final Host host;

  @override
  State<_DeploySettingsSubPage> createState() => _DeploySettingsSubPageState();
}

class _DeploySettingsSubPageState extends State<_DeploySettingsSubPage> {
  late final target = widget.host.state['target'];
  Map<String, dynamic>? settings;
  bool loading = true;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<Map<String, dynamic>?> _load() async {
    if (!mounted || widget.host.state['target'] != target) return null;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.host.api('settings.get');
      final next = requireDataMap(result);
      if (mounted && widget.host.state['target'] == target) {
        setState(() => settings = next);
        return next;
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
    return null;
  }

  Future<void> _save(String path, dynamic value) async {
    if (!mounted || saving || widget.host.state['target'] != target) return;
    setState(() => saving = true);
    try {
      await widget.host.call('api', {
        'target': target,
        'method': 'settings.patch',
        'params': {
          'values': {path: value},
        },
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final items = <Widget>[
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: p.SelectableText(error!, style: TextStyle(color: cs.error)),
        ),
      if (settings != null) ...[
        for (final group in dataRecords(settings!['groups']))
          if (group['key'] != 'RemoteAccess')
            p.generateSection(
              title:
                  '${group['label'] ?? group['title'] ?? group['name'] ?? AppLocalizations.of(context).settingsLabel}',
              items: [
                for (final field in dataRecords(group['fields']))
                  _buildSettingListItem(
                    context: context,
                    taskKey: '',
                    groupKey: '${group['key'] ?? ''}',
                    fieldKey: '${field['key']}',
                    label: '${field['label'] ?? field['key']}',
                    taskLabelOf: (tk) => tk,
                    value: field['value'],
                    metadata: {
                      ...field,
                      if (widget.host.state['local'] == true &&
                          const {
                            'Repository', 'Branch', 'UseMirrorChyan', 'MirrorChyanCdk',
                            'EnableReload', 'WebuiHost', 'WebuiSSLKey', 'WebuiSSLCert',
                          }.contains(field['key']))
                        'readonly': true,
                    },
                    disabled: saving || loading,
                    save: (val) => _save('${field['key']}', val),
                  ),
              ],
            ),
        CloudflarePanel(host: widget.host, settings: settings!, reload: _load),
      ],
    ];

    return fl.Scaffold(
      title: AppLocalizations.of(context).deploySettings,
      isLoading: loading && settings == null,
      body: ListView(padding: fl.pageListPadding(context), children: items),
    );
  }
}

final _filterFieldName = RegExp(
  r'(?:^|[._])\w*(?:filter|priority|order)$',
  caseSensitive: false,
);
final _filterSeparator = RegExp(r'[>＞›»→➜]');

String _formatValueText(dynamic value) => value is Map || value is List
    ? const JsonEncoder.withIndent('  ').convert(value)
    : '${value ?? ''}';

/// 按照 FlClash `ListItem` 与上游 WebUI `FieldInput` 语义构造每个设置行。
Widget _buildSettingListItem({
  required BuildContext context,
  required String taskKey,
  required String groupKey,
  required String fieldKey,
  required String label,
  required String Function(String taskKey) taskLabelOf,
  required Map<String, dynamic> metadata,
  required dynamic value,
  dynamic options,
  String Function(dynamic option)? optionLabel,
  required bool disabled,
  required Future<void> Function(dynamic value) save,
}) {
  final cs = p.Theme.of(context).colorScheme;
  final type = '${metadata['type'] ?? ''}'.toLowerCase();
  final mode = '${metadata['mode'] ?? ''}'.toLowerCase();
  final isStorage = type == 'storage';
  final isTaskPriority = type == 'task_priority';
  final isNextRun = groupKey == 'Scheduler' && fieldKey == 'NextRun';
  final isClearProgress =
      (taskKey == 'OpsiExplore' &&
          groupKey == 'OpsiExplore' &&
          fieldKey == 'ExploreProgress') ||
      (taskKey == 'OpsiScheduling' &&
          groupKey == 'OpsiSmartExplore' &&
          fieldKey == 'Progress');
  final readOnly =
      metadata['display'] == 'readonly' ||
      metadata['display'] == 'disabled' ||
      metadata['readonly'] == true ||
      metadata['disabled'] == true ||
      type == 'stored' ||
      type == 'state' ||
      type == 'lock' ||
      isStorage;
  final rawOptions = options ?? metadata['option'] ?? metadata['options'];
  final optionList = rawOptions is List ? rawOptions : const [];
  final isBoolean = type == 'checkbox' || type == 'bool' || value is bool;
  final isNumber =
      mode != 'text' &&
      (value is num || metadata['value'] is num || metadata['default'] is num ||
          type == 'int' || type == 'number' || type == 'float');
  // The schema's type wins over an incorrectly stored integer value.
  final repairFraction = fieldKey == 'RepairPackThreshold';
  final decimalNumber = repairFraction || type == 'float' ||
      metadata['value'] is double || metadata['default'] is double || value is double;

  String labelForOption(dynamic opt) {
    if (optionLabel != null) return optionLabel(opt);
    if (opt is Map) return '${opt['label'] ?? opt['value']}';
    return '$opt';
  }

  if (isBoolean) {
    return fl.ListItem.toggle(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      value: value == true,
      onChanged: (disabled || readOnly)
          ? null
          : (next) => unawaited(save(next)),
    );
  }

  if (isTaskPriority) {
    final raw = _formatValueText(value);
    return fl.ListItem.open(
      key: ValueKey('field_$fieldKey'),
      title: Row(
        children: [
          Flexible(child: Text(label)),
          const SizedBox(width: 8),
          DashChip(label: AppLocalizations.of(context).dragToSort, tone: DashChipTone.ok),
        ],
      ),
      subtitle: raw.isEmpty
          ? Text(AppLocalizations.of(context).notSet)
          : Text.rich(
              _FilterHighlightController.buildHighlightedSpan(
                context: context,
                text: raw,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
      widget: TaskPrioritySubPage(
        title: label,
        value: raw,
        defaultValue: metadata['value'] is String ? metadata['value'] as String : null,
        taskLabelOf: taskLabelOf,
        onSave: (next) => save(next),
      ),
    );
  }

  if (isStorage) {
    final displayText = _formatValueText(value);
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      subtitle: Text(
        displayText.isEmpty || displayText == '{}' ? AppLocalizations.of(context).emptyStorage : displayText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: cs.onSurfaceVariant,
        ),
      ),
      trailing: DashChip(label: AppLocalizations.of(context).storageChip, tone: DashChipTone.idle),
      onTap: () => unawaited(
        _showStorageDialog(
          context: context,
          title: label,
          value: displayText.isEmpty ? '{}' : displayText,
          onClear: disabled ? null : () => save(<String, dynamic>{}),
        ),
      ),
    );
  }

  if (readOnly) {
    final displayText = type == 'password'
        ? '••••••••'
        : type == 'datetime'
        ? _formatValueText(value).replaceAll('T', ' ')
        : _formatValueText(value);
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      subtitle: Text(
        displayText.isEmpty ? '—' : displayText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: cs.onSurfaceVariant,
        ),
      ),
      trailing: DashChip(label: AppLocalizations.of(context).readOnly, tone: DashChipTone.idle),
      onTap: displayText.isEmpty
          ? null
          : () => unawaited(_showReadOnlyDialog(context, label, displayText)),
    );
  }

  if (type == 'multiselect' && optionList.isNotEmpty) {
    final selectedList = value is List ? value : const [];
    final summary = selectedList.isEmpty
        ? AppLocalizations.of(context).noneSelected
        : [for (final item in selectedList) labelForOption(item)].join('、');
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      subtitle: Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const GlyphIcon(Glyphs.chevronForward),
      onTap: disabled
          ? null
          : () => unawaited(
              _openMultiSelectDialog(
                context: context,
                title: label,
                options: optionList,
                selected: selectedList,
                optionLabel: labelForOption,
                onSave: save,
              ),
            ),
    );
  }

  if (optionList.isNotEmpty) {
    final normalized = <dynamic>[];
    final originals = <dynamic, dynamic>{};
    for (final opt in optionList) {
      final raw = opt is Map ? opt['value'] : opt;
      normalized.add(raw);
      originals.putIfAbsent(raw, () => opt);
    }
    if (value != null && !originals.containsKey(value)) {
      normalized.insert(0, value);
    }
    return fl.ListItem<dynamic>.options(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      options: normalized,
      value: value ?? (normalized.isNotEmpty ? normalized.first : null),
      textBuilder: (optValue) => labelForOption(originals[optValue] ?? optValue),
      onChanged: (next) {
        if (!disabled) unawaited(save(next));
      },
    );
  }

  if (type == 'datetime') {
    final formatted = _formatValueText(value).replaceAll('T', ' ');
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      subtitle: Text(
        formatted.isEmpty ? AppLocalizations.of(context).notSet : formatted,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const GlyphIcon(Glyphs.chevronForward),
      onTap: disabled
          ? null
          : () => unawaited(
              _openDatetimeDialog(
                context: context,
                title: label,
                initialValue: formatted,
                isNextRun: isNextRun,
                onSave: (v) => save(v),
              ),
            ),
    );
  }

  if (type == 'password') {
    final raw = _formatValueText(value);
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Text(label),
      subtitle: Text(
        fieldKey == 'Password' && taskKey.isEmpty
            ? AppLocalizations.of(context).apPasswordHint
            : raw.isEmpty && taskKey.isNotEmpty
            ? AppLocalizations.of(context).notSet
            : '••••••••',
      ),
      trailing: const GlyphIcon(Glyphs.chevronForward),
      onTap: disabled
          ? null
          : () => unawaited(
              _openPasswordDialog(
                context: context,
                title: label,
                initialValue: taskKey.isEmpty ? '' : raw,
                onSave: (v) async {
                  if (taskKey.isNotEmpty || v.isNotEmpty) await save(v);
                },
              ),
            ),
    );
  }

  final isFilter = mode == 'filter' ||
      type == 'filter' ||
      _filterFieldName.hasMatch(fieldKey) ||
      (value is String && _filterSeparator.hasMatch(value));
  final isYaml = mode == 'yaml' || type == 'yaml';
  if (isFilter || isYaml || type == 'textarea' || value is Map || value is List) {
    final raw = _formatValueText(value);
    return fl.ListItem(
      key: ValueKey('field_$fieldKey'),
      title: Row(
        children: [
          Flexible(child: Text(label)),
          if (isFilter) ...[
            const SizedBox(width: 8),
            DashChip(label: AppLocalizations.of(context).filterSyntax, tone: DashChipTone.ok),
          ] else if (isYaml) ...[
            const SizedBox(width: 8),
            const DashChip(label: 'YAML', tone: DashChipTone.idle),
          ],
        ],
      ),
      subtitle: raw.isEmpty
          ? Text(AppLocalizations.of(context).notSet)
          : isFilter
          ? Text.rich(
              _FilterHighlightController.buildHighlightedSpan(
                context: context,
                text: raw,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            )
          : isYaml
          ? Text.rich(
              _YamlHighlightController.buildHighlightedSpan(
                context: context,
                text: raw,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            )
          : Text(
              raw,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: const GlyphIcon(Glyphs.chevronForward),
      onTap: disabled
          ? null
          : () => unawaited(
              _openRichEditorDialog(
                context: context,
                title: label,
                initialValue: raw,
                isFilter: isFilter,
                isYaml: isYaml,
                parseJson: value is Map || value is List || type == 'json',
                onSave: save,
              ),
            ),
    );
  }

  final raw = _formatValueText(value);
  return fl.ListItem.input(
    key: ValueKey('field_$fieldKey'),
    title: Text(label),
    subtitle: Text(
      raw.isEmpty ? AppLocalizations.of(context).notSet : raw,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    dialogTitle: label,
    value: raw,
    resetValue: isClearProgress ? '' : null,
    keyboardType: isNumber
        ? const TextInputType.numberWithOptions(signed: true, decimal: true)
        : TextInputType.text,
    validator: (input) {
      final text = input ?? '';
      if (taskKey.isEmpty && fieldKey == 'WebuiPort') {
        final port = int.tryParse(text.trim());
        if (port == null || port < 1 || port > 65535) return '1–65535';
      }
      if (value is int && !decimalNumber && int.tryParse(text) == null) {
        return AppLocalizations.of(context).enterInteger;
      }
      if ((value is num && value is! int) || decimalNumber) {
        final parsed = double.tryParse(text);
        if (parsed == null || !parsed.isFinite) return AppLocalizations.of(context).enterNumber;
        if (repairFraction && (parsed < 0 || parsed > 1)) return AppLocalizations.of(context).enterFraction;
      }
      return null;
    },
    onChanged: (next) {
      if (next == null || disabled) return;
      dynamic parsed = next;
      if (decimalNumber) {
        parsed = double.tryParse(next.trim());
      } else if (value is int) {
        parsed = int.tryParse(next.trim());
      } else if (value is num || isNumber) {
        final t = next.trim();
        parsed = int.tryParse(t) ?? double.tryParse(t);
      }
      if (parsed == null) return;
      unawaited(save(parsed));
    },
  );
}

Future<void> _showReadOnlyDialog(
  BuildContext context,
  String title,
  String value,
) {
  return p.showFloatingDialog<void>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: Builder(
      builder: (dialogContext) => p.AlertDialog(
        title: title,
        actions: [
          AppTextButton(
            onPressed: () {
              unawaited(copyTextToClipboard(value));
              Navigator.of(dialogContext).pop();
            },
            child: Text(AppLocalizations.of(context).copy),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: p.Theme.of(dialogContext).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: p.SelectableText(
                value,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _openMultiSelectDialog({
  required BuildContext context,
  required String title,
  required List<dynamic> options,
  required List<dynamic> selected,
  required String Function(dynamic option) optionLabel,
  required Future<void> Function(dynamic value) onSave,
}) async {
  final picked = <dynamic>[...selected];
  final confirmed = await p.showFloatingDialog<bool>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: StatefulBuilder(
      builder: (dialogContext, setLocal) => p.AlertDialog(
        title: title,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: p.generateSection(
              items: [
                for (final opt in options)
                  Builder(
                    builder: (_) {
                      final rawVal = opt is Map ? opt['value'] : opt;
                      final checked = picked.contains(rawVal);
                      return fl.ListItem.checkbox(
                        title: Text(optionLabel(opt)),
                        value: checked,
                        onChanged: (_) => setLocal(() {
                          if (checked) {
                            picked.remove(rawVal);
                          } else {
                            picked.add(rawVal);
                          }
                        }),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (confirmed == true) {
    await onSave(picked);
  }
}

Future<void> _showStorageDialog({
  required BuildContext context,
  required String title,
  required String value,
  Future<void> Function()? onClear,
}) {
  return p.showFloatingDialog<void>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: Builder(
      builder: (dialogContext) => p.AlertDialog(
        title: title,
        actions: [
          if (onClear != null)
            AppTextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(onClear());
              },
              child: Text(
                AppLocalizations.of(context).clearAction,
                style: TextStyle(
                  color: p.Theme.of(dialogContext).colorScheme.error,
                ),
              ),
            ),
          AppTextButton(
            onPressed: () {
              unawaited(copyTextToClipboard(value));
              Navigator.of(dialogContext).pop();
            },
            child: Text(AppLocalizations.of(context).copy),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: p.SelectableText(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openDatetimeDialog({
  required BuildContext context,
  required String title,
  required String initialValue,
  bool isNextRun = false,
  required Future<void> Function(String value) onSave,
}) async {
  final controller = TextEditingController(text: initialValue);
  void fillNow() {
    final now = DateTime.now();
    controller.text =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}';
  }

  final confirmed = await showEditorDialog<bool>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: Builder(
      builder: (dialogContext) => p.AlertDialog(
        title: title,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
        child: p.TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(fontSize: 13),
          decoration: p.InputDecoration(
            hintText: 'YYYY-MM-DD HH:MM:SS',
            suffixIcon: p.PopupAnchor(
              targetBuilder: (open) => AppIconButton(
                tooltip: AppLocalizations.of(context).quickTime,
                onPressed: open,
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
              ),
              popupBuilder: (_) => p.PopupMenu(
                items: [
                  if (isNextRun)
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).runNow,
                      onPressed: () {
                        // An overdue timestamp is immediately due; an empty
                        // string fails the Runtime's datetime validation.
                        controller.text = '2020-01-01 00:00:00';
                        Navigator.of(dialogContext).pop(true);
                      },
                    ),
                  p.PopupMenuItem(
                    label: AppLocalizations.of(context).setNow,
                    onPressed: fillNow,
                  ),
                  p.PopupMenuItem(
                    label: AppLocalizations.of(context).resetTime,
                    onPressed: () => controller.text = '2020-01-01 00:00:00',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final next = controller.text.trim();
  controller.dispose();
  if (confirmed == true) {
    await onSave(next);
  }
}

Future<void> _openPasswordDialog({
  required BuildContext context,
  required String title,
  required String initialValue,
  required Future<void> Function(String value) onSave,
}) async {
  final controller = TextEditingController(text: initialValue);
  var obscure = true;
  final confirmed = await showEditorDialog<bool>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: StatefulBuilder(
      builder: (dialogContext, setLocal) => p.AlertDialog(
        title: title,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
        child: Row(
          children: [
            Expanded(
              child: p.TextField(
                controller: controller,
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ),
            const SizedBox(width: 6),
            AppIconButton(
              onPressed: () => setLocal(() => obscure = !obscure),
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  final next = controller.text;
  controller.dispose();
  if (confirmed == true) {
    await onSave(next);
  }
}

Future<void> _openRichEditorDialog({
  required BuildContext context,
  required String title,
  required String initialValue,
  required bool isFilter,
  required bool isYaml,
  required bool parseJson,
  required Future<void> Function(dynamic value) onSave,
}) async {
  final controller = isFilter
      ? _FilterHighlightController(text: initialValue)
      : isYaml
      ? _YamlHighlightController(text: initialValue)
      : TextEditingController(text: initialValue);
  String? errorText;
  dynamic parsedResult;

  final confirmed = await showEditorDialog<bool>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: StatefulBuilder(
      builder: (dialogContext, setLocal) => p.AlertDialog(
        title: title,
        actions: [
          AppTextButton(
            onPressed: () => controller.clear(),
            child: Text(AppLocalizations.of(context).clearAction),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          AppTextButton(
            onPressed: () {
              final raw = controller.text;
              if (parseJson) {
                try {
                  parsedResult = jsonDecode(raw);
                } catch (e) {
                  setLocal(() => errorText = AppLocalizations.of(context).jsonError('$e'));
                  return;
                }
              } else {
                parsedResult = raw;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            p.TextField(
              controller: controller,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
              ),
            ),
            if (errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                errorText!,
                style: TextStyle(
                  color: p.Theme.of(dialogContext).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
  controller.dispose();
  if (confirmed == true) {
    await onSave(parsedResult);
  }
}

class _FilterHighlightController extends TextEditingController {
  _FilterHighlightController({super.text});

  static final _tokenRegex = RegExp(r'[>＞﹥›˃ᐳ❯]+|[^\s>＞﹥›˃ᐳ❯]+|\s+');
  static final _arrowRegex = RegExp(r'^[>＞﹥›˃ᐳ❯]+$');
  static final _resetRegex = RegExp(r'^reset$', caseSensitive: false);
  static final _strategyRegex = RegExp(
    r'^(tier|shortest|cheapest|first|second|third|skip|all|workerjuu)$',
    caseSensitive: false,
  );
  static final _dormFoodRegex = RegExp(
    r'^(20000|10000|5000|3000|2000|1000|\d{1,2}:\d{2})$',
  );
  static final _rarityRegex = RegExp(
    r'^(ultra|super_rare|elite|rare|common|ur|ssr|sr|r|n|dr|pry|pr|s[1-9])$',
    caseSensitive: false,
  );
  static final _tacticalRegex = RegExp(
    r'^(?:same-?)?(?:red|blue|yellow)?-?t[1-4]$',
    caseSensitive: false,
  );
  static final _fleetStageRegex = RegExp(
    r'^(fleet-?[1-6]|callsubmarine|submarine|[a-d][1-4]|sp\d*|ex|esp|\d{1,2}-\d{1,2}|easy|normal|hard)$',
    caseSensitive: false,
  );
  static final _commissionShopRegex = RegExp(
    r'^(major|daily|extra|urgent|night|resource|chip|event|drill|part|cube|oil|book|retrofit|box|gem|ship|array|bulin|cat|coin|food|pr|dr|specializedcore|logger|tuning|fragment|equip|gachaticket|meta|skinbox|medal|merit|actionpoint|purplecoins|operationcoins|augment|expbook|oxycola|coolant)(?:-|$)',
    caseSensitive: false,
  );
  static final _systemTaskRegex = RegExp(
    r'^(restart|opsicrossmonth|commission|tactical|research|exercise|dorm|meowfficer|guild|gacha|reward|storagestatistics|shopfrequent|shoponce|shipyard|freebies|privatequarters|opsiexplore|opsiashbeacon|opsidaily|opsishop|opsivoucher|eventshop|opsiabyssal|opsistronghold|opsiobscure|opsiarchive|daily|limitchallenge|hard|opsimonthboss|sos|eventsp|event[a-d]|raiddaily|coalitionsp|wararchives|maritimeescort|event\d*|raid|coalition|main\d*|opsischeduling)$',
    caseSensitive: false,
  );

  static TextSpan buildHighlightedSpan({
    required BuildContext context,
    required String text,
    TextStyle? style,
  }) {
    final cs = p.Theme.of(context).colorScheme;
    final dc = DashColors.of(context);
    final base = style ?? const TextStyle(fontSize: 13);
    final spans = <InlineSpan>[];
    for (final m in _tokenRegex.allMatches(text)) {
      final tok = m.group(0)!;
      if (tok.trim().isEmpty) {
        spans.add(TextSpan(text: tok, style: base));
        continue;
      }
      TextStyle tokStyle = base;
      if (_arrowRegex.hasMatch(tok)) {
        tokStyle = base.copyWith(
          color: cs.primary,
          fontWeight: FontWeight.w800,
        );
      } else if (_resetRegex.hasMatch(tok)) {
        tokStyle = base.copyWith(color: cs.error, fontWeight: FontWeight.w700);
      } else if (_strategyRegex.hasMatch(tok)) {
        tokStyle = base.copyWith(
          color: dc.onWarnContainer,
          fontWeight: FontWeight.w700,
        );
      } else if (_dormFoodRegex.hasMatch(tok) ||
          _rarityRegex.hasMatch(tok) ||
          _commissionShopRegex.hasMatch(tok)) {
        tokStyle = base.copyWith(
          color: cs.tertiary,
          fontWeight: FontWeight.w600,
        );
      } else if (_tacticalRegex.hasMatch(tok) ||
          _fleetStageRegex.hasMatch(tok) ||
          _systemTaskRegex.hasMatch(tok)) {
        tokStyle = base.copyWith(color: dc.ok, fontWeight: FontWeight.w600);
      }
      spans.add(TextSpan(text: tok, style: tokStyle));
    }
    return TextSpan(style: base, children: spans);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => buildHighlightedSpan(context: context, text: text, style: style);
}

class _YamlHighlightController extends TextEditingController {
  _YamlHighlightController({super.text});

  static final _lineRegex = RegExp(r'[^\n]+|\n');
  static final _keyRegex = RegExp(r'^(\s*[\w.-]+:)(\s*.*)$');

  static TextSpan buildHighlightedSpan({
    required BuildContext context,
    required String text,
    TextStyle? style,
  }) {
    final cs = p.Theme.of(context).colorScheme;
    final base = style ?? const TextStyle(fontSize: 13);
    final spans = <InlineSpan>[];
    for (final m in _lineRegex.allMatches(text)) {
      final line = m.group(0)!;
      if (line == '\n') {
        spans.add(TextSpan(text: line, style: base));
      } else if (line.trimLeft().startsWith('#')) {
        spans.add(
          TextSpan(
            text: line,
            style: base.copyWith(color: cs.onSurfaceVariant),
          ),
        );
      } else {
        final km = _keyRegex.firstMatch(line);
        if (km != null) {
          spans.add(
            TextSpan(
              text: km.group(1),
              style: base.copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
          spans.add(TextSpan(text: km.group(2), style: base));
        } else {
          spans.add(TextSpan(text: line, style: base));
        }
      }
    }
    return TextSpan(style: base, children: spans);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => buildHighlightedSpan(context: context, text: text, style: style);
}
