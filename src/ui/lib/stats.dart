import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/icons/icons.dart' show GlyphIcon, Glyphs;
import 'package:prism_ui/prism_ui.dart' as p;

import 'dashboard_kit.dart';
import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'stats_charts.dart';
import 'widgets.dart' show copyTextToClipboard, showEditorDialog;
import 'press_buttons.dart';

/// 数据统计页面：对齐 AzurPilot WebUI 的 8 类统计报表、资源收支流水与油量控制、
/// 仓库盘点与单品历史、指挥喵多口径评分，并统一采用 `fl_ui` + `prism_ui` + `dashboard_kit` 风格。
/// Statistics page aligned with AzurPilot WebUI across reports, resource flows,
/// storage inventory, and Meowfficer score panels using unified `fl_ui`/`prism_ui`.
/// 紧凑筛选芯片：替代 `p.Chip`。prism `Card` 强制 64×40 最小尺寸并外扩
/// 触控区，每个芯片实际占宽比文字多约 64px，资源快筛行尾出现大片留空。
/// Compact filter chip replacing `p.Chip`: the underlying prism Card
/// enforces a 64×40 minimum plus expanded tap padding (~64px extra width
/// per chip), which left large blanks at the end of quick-filter rows.
class _CompactChip extends StatelessWidget {
  const _CompactChip({
    required this.label,
    this.selected = false,
    this.onPressed,
    this.onDeleted,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final foreground = selected ? cs.onPrimary : cs.onSurface;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDeleted ?? onPressed,
      child: Container(
        height: 32,
        padding: EdgeInsets.only(left: 12, right: onDeleted != null ? 6 : 12),
        decoration: ShapeDecoration(
          color: selected ? cs.primary : cs.surfaceContainerHighest,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p.AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: foreground),
            ),
            if (onDeleted != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDeleted,
                child: GlyphIcon(
                  Glyphs.close,
                  size: 14,
                  color: cs.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.host});

  final Host host;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> with WidgetsBindingObserver {
  String section = 'charts';
  String resource = 'Oil';
  int trendDays = 7; // 1 | 7 | 30 | 90（严格遵守 StatisticsParams 1..90）

  // 报表筛选状态（对齐 WebUI Statistics.tsx / use-statistics-prefs.ts）
  String category = 'resources';
  int reportDays = 7; // 1 | 7 | 30 | 90 | 365（报表支持到 365 天）
  String period = 'day'; // day | week | month
  String month = _currentMonth();
  String researchSeries = '9'; // 1..9 | consumable
  String lootTask = '';
  String? selectedReportSeriesKey;
  String chartsViewMode = 'line'; // line | candlestick | stackedRise

  // 报表布局与展示选项（对齐 WebUI statisticsLayout.ts）
  List<String> _categoryOrder = [for (final c in _categories) c];
  final Set<String> _hiddenCategories = {};
  bool _metricsAsTable = false;
  bool _showReportChart = true;
  bool _showReportRawTable = true;
  bool _refreshingLoot = false;
  final Map<String, List<String>> _savedSeriesByCategory = {};
  String _reportRangeFrom = '';
  String _reportRangeTo = '';

  // 资源流水筛选与分页状态（对齐 WebUI ResourceManagement.tsx）
  int flowDays = 7; // 1 | 7 | 30（严格遵守 protocol.py >= 1）
  bool flowCustomRange = false;
  String flowStart = '';
  String flowEnd = '';
  String flowResource = '';
  String flowTask = '';
  String flowInventoryQuery = '';
  int flowOffset = 0;
  int? flowThroughId;
  static const int _flowLimit = 100;
  bool exportingFlows = false;

  // 油量控制草稿（带脏标记保护，防止刷新覆盖正在编辑的值）
  bool? oilEnableDraft;
  int? oilTargetDraft;
  bool oilDirty = false;
  bool savingOil = false;

  // 指挥喵评分筛选与 5 秒可见性感知轮询
  String _meowQuery = '';
  String _meowSort = 'default'; // default | score | level
  bool _clearingMeow = false;
  bool _appResumed = true;
  Timer? _meowPollTimer;

  bool loading = false;
  bool demoMode = false;
  String? error;
  String? copiedHint;
  String? lastIdentity;
  int generation = 0;

  Map<String, dynamic>? chartData;
  int chartRevision = 0;
  Map<String, dynamic>? reportData;
  int reportChartRevision = 0;
  Map<String, dynamic>? flowData;
  Map<String, dynamic>? meowData;

  Host get host => widget.host;

  static String _currentMonth() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static List<String> _recentMonths() {
    final now = DateTime.now();
    final out = <String>[];
    for (var i = 0; i < 12; i++) {
      final dt = DateTime(now.year, now.month - i, 1);
      out.add('${dt.year}-${dt.month.toString().padLeft(2, '0')}');
    }
    return out;
  }

  /// 严格对齐 `protocol.py` `StatisticsParams.resource` 12 项枚举（不含 Chip）。
  // 仅保留枚举 key，显示名统一走 _resourceLabel 等本地化函数。
  static const _trendResources = [
    'Oil', 'Coin', 'Gem', 'Cube', 'Pt', 'ActionPoint',
    'Core', 'Medal', 'Merit', 'GuildCoin', 'YellowCoin', 'PurpleCoin',
  ];

  static const _categories = [
    'resources', 'action', 'opsi', 'commission',
    'ships', 'loot', 'research', 'storage',
  ];

  static const _periods = ['day', 'week', 'month'];

  static const _researchSeriesOptions = [
    '1', '2', '3', '4', '5', '6', '7', '8', '9', 'consumable',
  ];

  /// 资源枚举 key → 本地化显示名；Pt/URPt 为拉丁字面量，其余匹配不到时回退原 key。
  static String _resourceLabel(AppLocalizations l10n, String key) => switch (key) {
    'Oil' => l10n.resOil,
    'Coin' => l10n.resCoin,
    'Gem' => l10n.resGem,
    'Cube' => l10n.resCube,
    'Pt' => 'PT',
    'ActionPoint' => l10n.resActionPoint,
    'Core' => l10n.resCore,
    'Medal' => l10n.resMedal,
    'Merit' => l10n.resMerit,
    'GuildCoin' => l10n.resGuildCoin,
    'YellowCoin' => l10n.resYellowCoin,
    'PurpleCoin' => l10n.resPurpleCoin,
    'Chip' => l10n.resChip,
    'Food' => l10n.resFood,
    'URPt' => 'UR Pt',
    'FurnitureCoin' => l10n.resFurnitureCoin,
    'GachaTicket' => l10n.resGachaTicket,
    _ => key,
  };

  /// 资源展示名：已知枚举 key 直接用界面语言本地化名，保证与流水账本列一致；
  /// 未知 key 回退后端 label 并按 glossary 翻译，避免英文界面下漏出中文原名。
  /// Resource display name: localized label for known enum keys (consistent
  /// with the flow ledger), otherwise the backend label via the glossary.
  String _resourceDisplayName(
    AppLocalizations l10n,
    String key,
    String? backendLabel,
    Map<String, dynamic>? glossary,
  ) {
    final local = _resourceLabel(l10n, key);
    if (local != key) return local;
    if (backendLabel != null && backendLabel.isNotEmpty) {
      return _translateWithGlossary(backendLabel, glossary);
    }
    return local;
  }

  /// 报表分类 key → 本地化显示名。
  static String _categoryLabel(AppLocalizations l10n, String key) => switch (key) {
    'resources' => l10n.catResources,
    'action' => l10n.catAction,
    'opsi' => l10n.catOpsi,
    'commission' => l10n.catCommission,
    'ships' => l10n.catShips,
    'loot' => l10n.catLoot,
    'research' => l10n.catResearch,
    'storage' => l10n.catStorage,
    _ => key,
  };

  /// 周期 key → 本地化显示名；day 在资源/库存报表下为「近 d 天」，其余为「今日」。
  static String _periodLabel(AppLocalizations l10n, String key, String cat, int d) {
    if (key == 'day') {
      return (cat == 'resources' || cat == 'storage')
          ? l10n.nearNDays(d)
          : l10n.todayLabel;
    }
    return switch (key) {
      'week' => l10n.periodWeek,
      'month' => l10n.periodMonth,
      _ => key,
    };
  }

  /// 科研期数 key → 本地化显示名。
  static String _researchSeriesLabel(AppLocalizations l10n, String key) => switch (key) {
    '1' => l10n.researchPhase1,
    '2' => l10n.researchPhase2,
    '3' => l10n.researchPhase3,
    '4' => l10n.researchPhase4,
    '5' => l10n.researchPhase5,
    '6' => l10n.researchPhase6,
    '7' => l10n.researchPhase7,
    '8' => l10n.researchPhase8,
    '9' => l10n.researchPhase9,
    'consumable' => l10n.researchConsumable,
    _ => key,
  };

  /// 流水证据类型 key → 本地化显示名。
  static String _evidenceLabel(AppLocalizations l10n, String key) => switch (key) {
    'confirmed' => l10n.evConfirmed,
    'recognition' => l10n.evRecognition,
    'observed' => l10n.evObserved,
    'adjustment' => l10n.evAdjustment,
    _ => key,
  };

  /// 已知任务 key → 本地化显示名。
  static String _taskLabel(AppLocalizations l10n, String key) => switch (key) {
    'Unattributed' => l10n.taskUnattributed,
    'OilControl' => l10n.taskOilControl,
    _ => key,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    host.addListener(_changed);
    unawaited(Future.microtask(_changed));
  }

  @override
  void dispose() {
    generation++;
    _stopMeowPolling();
    WidgetsBinding.instance.removeObserver(this);
    host.removeListener(_changed);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    _syncMeowPolling();
  }

  void _syncMeowPolling() {
    final shouldPoll =
        mounted &&
        !demoMode &&
        section == 'meow' &&
        _appResumed &&
        !_clearingMeow &&
        host.connected &&
        host.state['instance'] != null;
    if (!shouldPoll) {
      _stopMeowPolling();
      return;
    }
    _meowPollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          section != 'meow' ||
          !_appResumed ||
          _clearingMeow ||
          loading) {
        return;
      }
      unawaited(_pollMeowQuiet());
    });
  }

  void _stopMeowPolling() {
    _meowPollTimer?.cancel();
    _meowPollTimer = null;
  }

  Future<void> _pollMeowQuiet() async {
    final instance = host.state['instance'];
    if (!mounted || !host.connected || instance == null || _clearingMeow) {
      return;
    }
    final request = generation;
    try {
      final res = await host.apiQuiet('meowfficer.scoreReport', {
        'instance': instance,
        'limit': 100,
      });
      final data = requireDataMap(res);
      if (mounted && request == generation && !_clearingMeow) {
        if (jsonEncode(data) != jsonEncode(meowData)) {
          setState(() => meowData = data);
        }
      }
    } catch (e) {
      final msg = '$e';
      if ((msg.contains('NOT_FOUND') || msg.contains('尚未生成')) &&
          mounted &&
          request == generation &&
          !_clearingMeow) {
        setState(() => meowData = {'cats': const [], 'count': 0});
      }
    }
  }

  void _changed() {
    if (!mounted) return;
    final next =
        '${host.state['target']}/${host.state['instance']}/${host.connected}';
    if (next == lastIdentity) return;
    lastIdentity = next;
    generation++;
    setState(() {
      loading = false;
      error = null;
      chartData = reportData = flowData = meowData = null;
      oilEnableDraft = null;
      oilTargetDraft = null;
      oilDirty = false;
      flowOffset = 0;
      flowThroughId = null;
    });
    _syncMeowPolling();
    if (host.connected && host.state['instance'] != null) {
      unawaited(load());
    }
  }

  Future<void> load() async {
    if (demoMode) {
      setState(() {
        chartData = _demoChartData(resource);
        chartRevision++;
        reportData = _demoReportData(AppLocalizations.of(context), category);
        reportChartRevision++;
        final series = _unpackReportSeries(reportData);
        selectedReportSeriesKey = series.isNotEmpty ? series.first.key : null;
        flowData = _demoFlowData(flowResource, flowTask);
        final oil = dataMap(flowData?['oilControl']);
        if (!oilDirty) {
          oilEnableDraft = oil['enable'] == true;
          final t = oil['target'];
          if (t is num) oilTargetDraft = t.toInt();
        }
        meowData = _demoMeowData();
        loading = false;
        error = null;
      });
      return;
    }
    final instance = host.state['instance'];
    if (!mounted || !host.connected || instance == null) return;
    final request = ++generation;
    String cacheKeyFor(String sec, Map<String, dynamic> params) =>
        '${host.state['target']}/$instance:$sec:${jsonEncode(params)}';

    // 先计算请求参数并检查会话缓存：命中时立即回填渲染，随后在后台静默刷新。
    late final String cacheKey;
    Map<String, dynamic>? cached;
    Map<String, dynamic>? chartParams;
    Map<String, dynamic>? reportParams;
    Map<String, dynamic>? flowParams;
    Map<String, dynamic>? meowParams;
    switch (section) {
      case 'charts':
        final safeDays = trendDays.clamp(1, 90);
        final safeResource = _trendResources.contains(resource)
            ? resource
            : 'Oil';
        chartParams = {
          'instance': instance,
          'days': safeDays,
          'resource': safeResource,
        };
        cacheKey = cacheKeyFor('charts', chartParams);
        cached = host.statsCache[cacheKey];
        if (cached != null) {
          setState(() {
            chartData = cached;
            chartRevision++;
            loading = false;
            error = null;
          });
        }
        break;
      case 'report':
        final isStorageInventory = category == 'storage';
        final researchScope =
            researchSeries == 'consumable' ? 'consumable' : 'series';
        final researchNum = researchScope == 'series'
            ? (int.tryParse(researchSeries) ?? 9)
            : 0;
        final includeSeries =
            !isStorageInventory && (_showReportChart || _showReportRawTable);
        reportParams = <String, dynamic>{
          'instance': instance,
          'category': category,
          'days': isStorageInventory ? 7 : reportDays.clamp(1, 365),
          'month': isStorageInventory
              ? null
              : (month.isEmpty ? null : month),
          'period': isStorageInventory ? 'day' : period,
          'series': researchNum,
          'scope': researchScope,
          'task': category == 'loot' && lootTask.isNotEmpty ? lootTask : null,
          'include_series': includeSeries,
        };
        cacheKey = cacheKeyFor('report', reportParams);
        cached = host.statsCache[cacheKey];
        if (cached != null) {
          setState(() {
            reportData = cached;
            reportChartRevision++;
            final series = _unpackReportSeries(cached);
            if (series.isEmpty) {
              selectedReportSeriesKey = null;
            } else if (selectedReportSeriesKey == null ||
                !series.any((s) => s.key == selectedReportSeriesKey)) {
              selectedReportSeriesKey = series.first.key;
            }
            loading = false;
            error = null;
          });
        }
        break;
      case 'flows':
        flowParams = <String, dynamic>{
          'instance': instance,
          'days': flowDays,
          if (flowCustomRange && flowStart.isNotEmpty) 'start': flowStart,
          if (flowCustomRange && flowEnd.isNotEmpty) 'end': flowEnd,
          if (flowResource.isNotEmpty) 'resource': flowResource,
          if (flowTask.isNotEmpty) 'task': flowTask,
          'offset': flowOffset,
          'limit': _flowLimit,
          if (flowOffset > 0 && flowThroughId != null)
            'through_id': flowThroughId,
        };
        cacheKey = cacheKeyFor('flows', flowParams);
        cached = host.statsCache[cacheKey];
        if (cached != null) {
          setState(() {
            flowData = cached;
            final tid = cached!['throughId'];
            if (tid is num) flowThroughId = tid.toInt();
            final oil = dataMap(cached['oilControl']);
            if (oil.isNotEmpty && !oilDirty) {
              oilEnableDraft = oil['enable'] == true;
              final t = oil['target'];
              if (t is num) oilTargetDraft = t.toInt();
            }
            loading = false;
            error = null;
          });
        }
        break;
      case 'meow':
        meowParams = {
          'instance': instance,
          'limit': 100,
        };
        cacheKey = cacheKeyFor('meow', meowParams);
        cached = host.statsCache[cacheKey];
        if (cached != null) {
          setState(() {
            meowData = cached;
            loading = false;
            error = null;
          });
        }
        break;
    }

    if (cached == null) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      switch (section) {
        case 'charts':
          final res = await host.api('statistics.resources', chartParams!);
          final data = requireDataMap(res);
          host.statsCache[cacheKey] = data;
          if (mounted && request == generation) {
            setState(() {
              chartData = data;
              chartRevision++;
            });
          }
          break;
        case 'report':
          final res = await host.api('statistics.report', reportParams!);
          final data = requireDataMap(res);
          host.statsCache[cacheKey] = data;
          if (mounted && request == generation) {
            setState(() {
              reportData = data;
              reportChartRevision++;
              final series = _unpackReportSeries(data);
              if (series.isEmpty) {
                selectedReportSeriesKey = null;
              } else if (selectedReportSeriesKey == null ||
                  !series.any((s) => s.key == selectedReportSeriesKey)) {
                selectedReportSeriesKey = series.first.key;
              }
            });
          }
          break;
        case 'flows':
          final res = await host.api('statistics.resourceFlows', flowParams!);
          final data = requireDataMap(res);
          host.statsCache[cacheKey] = data;
          if (mounted && request == generation) {
            setState(() {
              flowData = data;
              final tid = data['throughId'];
              if (tid is num) flowThroughId = tid.toInt();
              final oil = dataMap(data['oilControl']);
              if (oil.isNotEmpty && !oilDirty) {
                oilEnableDraft = oil['enable'] == true;
                final t = oil['target'];
                if (t is num) oilTargetDraft = t.toInt();
              }
            });
          }
          break;
        case 'meow':
          try {
            final res = await host.apiQuiet(
              'meowfficer.scoreReport',
              meowParams!,
            );
            final data = requireDataMap(res);
            host.statsCache[cacheKey] = data;
            if (mounted && request == generation) {
              setState(() => meowData = data);
            }
          } catch (e) {
            final msg = '$e';
            if (msg.contains('NOT_FOUND') || msg.contains('尚未生成')) {
              final empty = <String, dynamic>{'cats': const [], 'count': 0};
              host.statsCache[cacheKey] = empty;
              if (mounted && request == generation) {
                setState(() => meowData = empty);
              }
            } else {
              rethrow;
            }
          }
          break;
      }
    } catch (e) {
      if (mounted && request == generation) setState(() => error = '$e');
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
      _syncMeowPolling();
    }
  }

  List<double> _extractSeriesValues(Map<String, dynamic>? raw) {
    if (raw == null) return const [];
    final list = dataList(raw['series'] ?? raw['points'] ?? raw['values']);
    final out = <double>[];
    for (final item in list) {
      if (item is num && item.isFinite) {
        out.add(item.toDouble());
      } else if (item is Map) {
        final v = item['value'] ?? item['y'] ?? item['amount'] ?? item['count'];
        if (v is num && v.isFinite) out.add(v.toDouble());
      }
    }
    return out;
  }

  List<TrendPoint> _extractChartTrendPoints(Map<String, dynamic>? raw) {
    if (raw == null) return const [];
    final list = dataList(raw['series'] ?? raw['points'] ?? raw['values']);
    final out = <TrendPoint>[];
    for (final item in list) {
      if (item is num && item.isFinite) {
        out.add(TrendPoint(value: item.toDouble()));
      } else if (item is Map) {
        final v = item['value'] ?? item['y'] ?? item['amount'] ?? item['count'];
        if (v is num && v.isFinite) {
          final ts = item['timestamp'];
          final timeStr = item['time'] ?? '';
          String lbl = '$timeStr';
          DateTime? dt;
          if (ts is num && ts.isFinite) {
            final ms = ts > 1e12 ? ts.round() : (ts * 1000).round();
            dt = DateTime.fromMillisecondsSinceEpoch(ms);
            if (lbl.isEmpty) lbl = _formatDateTime(dt);
          } else if (lbl.isNotEmpty) {
            dt = DateTime.tryParse(lbl.replaceFirst(' ', 'T'));
          }
          out.add(TrendPoint(value: v.toDouble(), time: dt, label: lbl));
        }
      }
    }
    return out;
  }

  static String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }

  static String _formatAxisTime(dynamic rawMicros) {
    if (rawMicros is! num || !rawMicros.isFinite) return '';
    final ms = (rawMicros / 1000).round();
    final dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    return _formatDateTime(dt);
  }

  /// 利用后端 `glossary` 按当前界面语言翻译中文条目名；缺省回退原文。
  /// Translates Chinese report labels using backend `glossary` when available.
  String _translateWithGlossary(String text, Map<String, dynamic>? glossary) {
    if (glossary == null || glossary.isEmpty) return text;
    final apiLang = L10n.upstreamApiLanguage(
      host.state['localeTag'] as String?,
    );
    if (apiLang == 'zh-CN') return text;
    final entry = glossary[text];
    if (entry is Map && entry[apiLang] != null && '${entry[apiLang]}'.isNotEmpty) {
      return '${entry[apiLang]}';
    }
    return text;
  }

  /// 解包 WebUI `StatisticsReportWire`（支持 `axis`+`values`+`sources` 列式与 `{t, v, s}` 紧凑格式）。
  /// Unpacks WebUI `StatisticsReportWire` supporting columnar and compact point formats.
  List<TrendSeries> _unpackReportSeries(Map<String, dynamic>? raw) {
    if (raw == null) return const [];
    final axis = dataList(raw['axis']);
    final glossary = raw['glossary'] is Map
        ? Map<String, dynamic>.from(raw['glossary'] as Map)
        : null;
    final rawSeries = dataRecords(raw['series']).toList();
    final out = <TrendSeries>[];
    for (final item in rawSeries) {
      final key = '${item['key'] ?? item['label'] ?? out.length}';
      final rawLabel = '${item['label'] ?? key}';
      final label = _translateWithGlossary(rawLabel, glossary);
      final icon = dataString(item['icon']);
      final points = <TrendPoint>[];
      if (item['values'] is List) {
        final vals = dataList(item['values']);
        final sources = dataList(item['sources']);
        for (var i = 0; i < vals.length; i++) {
          final v = vals[i];
          if (v is num && v.isFinite) {
            final lbl = i < axis.length ? _formatAxisTime(axis[i]) : '';
            final src = i < sources.length && sources[i] != null
                ? _translateWithGlossary('${sources[i]}', glossary)
                : '';
            points.add(
              TrendPoint(
                value: v.toDouble(),
                time: lbl.isNotEmpty
                    ? DateTime.tryParse(lbl.replaceFirst(' ', 'T'))
                    : null,
                label: lbl,
                source: src,
              ),
            );
          }
        }
      } else if (item['points'] is List) {
        for (final pt in dataList(item['points'])) {
          if (pt is Map) {
            final v = pt['v'] ?? pt['value'] ?? pt['y'];
            if (v is num && v.isFinite) {
              final lbl = pt['t'] != null
                  ? _formatAxisTime(pt['t'])
                  : '${pt['time'] ?? ''}';
              final src = pt['s'] ?? pt['source'] ?? '';
              points.add(
                TrendPoint(
                  value: v.toDouble(),
                  time: lbl.isNotEmpty
                      ? DateTime.tryParse(lbl.replaceFirst(' ', 'T'))
                      : null,
                  label: lbl,
                  source: '$src'.isNotEmpty
                      ? _translateWithGlossary('$src', glossary)
                      : '',
                ),
              );
            }
          } else if (pt is num && pt.isFinite) {
            points.add(TrendPoint(value: pt.toDouble()));
          }
        }
      }
      out.add(TrendSeries(key: key, label: label, points: points, icon: icon));
    }
    return out;
  }

  Future<void> _saveOilControl(bool enable, int target) async {
    final l10n = AppLocalizations.of(context);
    final instance = host.state['instance'];
    if (instance == null || savingOil) return;
    if (target < 1000 || target > 24999) {
      setState(() => error = l10n.oilTargetInvalid);
      return;
    }
    setState(() {
      savingOil = true;
      error = null;
      copiedHint = null;
    });
    try {
      final cfg = requireDataMap(
        await host.api('config.get', {'instance': instance}),
      );
      await host.api('config.patch', {
        'instance': instance,
        'revision': cfg['revision'],
        'changes': [
          {'path': 'General.OilControl.Enable', 'value': enable},
          {'path': 'General.OilControl.Target', 'value': target},
        ],
      });
      if (!mounted) return;
      setState(() {
        oilEnableDraft = enable;
        oilTargetDraft = target;
        oilDirty = false;
        copiedHint = l10n.oilControlSaved;
      });
      await load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => savingOil = false);
    }
  }

  Future<void> _exportAllFlowsCsv() async {
    final l10n = AppLocalizations.of(context);
    final instance = host.state['instance'];
    if (exportingFlows || flowData == null) return;
    if (demoMode) {
      final entries = dataRecords(flowData?['entries']).toList();
      final csv = buildCsvText([
        [
          l10n.colTime,
          l10n.colResource,
          l10n.colTask,
          l10n.colOperation,
          l10n.colNetChange,
          l10n.colEvidence,
        ],
        for (final e in entries)
          [
            '${e['ts'] ?? ''}',
            _resourceLabel(l10n, '${e['resource'] ?? ''}'),
            _taskLabel(l10n, '${e['task'] ?? ''}'),
            '${e['operation'] ?? ''}',
            dataNumber(e['amount']).toInt(),
            _evidenceLabel(l10n, '${e['evidence'] ?? ''}'),
          ],
      ]);
      await copyTextToClipboard(csv);
      if (mounted) setState(() => copiedHint = l10n.copiedDemoFlows(entries.length));
      return;
    }
    if (instance == null) return;
    final ownerIdentity = lastIdentity;
    setState(() {
      exportingFlows = true;
      error = null;
      copiedHint = null;
    });
    try {
      final sourceStart = dataString(flowData?['start']);
      final sourceEnd = dataString(flowData?['end']);
      final tid = dataNumberOrNull(flowData?['throughId'])?.toInt() ?? flowThroughId;
      final rows = <Map<String, dynamic>>[];
      for (var off = 0; ; off += 1000) {
        final res = await host.api('statistics.resourceFlows', {
          'instance': instance,
          'days': flowDays,
          if (sourceStart != null && sourceStart.isNotEmpty) 'start': sourceStart,
          if (sourceEnd != null && sourceEnd.isNotEmpty) 'end': sourceEnd,
          if (flowResource.isNotEmpty) 'resource': flowResource,
          if (flowTask.isNotEmpty) 'task': flowTask,
          'offset': off,
          'limit': 1000,
          if (tid != null) 'through_id': tid,
        });
        if (!mounted || lastIdentity != ownerIdentity) return;
        final page = requireDataMap(res);
        final pageEntries = dataRecords(page['entries']).toList();
        rows.addAll(pageEntries);
        final pageTotal = dataNumber(page['total'], rows.length).toInt();
        if (off + pageEntries.length >= pageTotal || pageEntries.isEmpty) {
          break;
        }
      }
      final csv = buildCsvText([
        [
          l10n.colTime,
          l10n.colResource,
          l10n.colTask,
          l10n.colOperation,
          l10n.colNetChange,
          l10n.colEvidence,
        ],
        for (final e in rows)
          [
            '${e['ts'] ?? ''}',
            _resourceLabel(l10n, '${e['resource'] ?? ''}'),
            _taskLabel(l10n, '${e['task'] ?? ''}'),
            '${e['operation'] ?? ''}',
            dataNumber(e['amount']).toInt(),
            _evidenceLabel(l10n, '${e['evidence'] ?? ''}'),
          ],
      ]);
      await copyTextToClipboard(csv);
      if (mounted) {
        setState(() => copiedHint = l10n.copiedAllFlowsCsv(rows.length));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => exportingFlows = false);
    }
  }

  Future<void> _exportReportCsv() async {
    final l10n = AppLocalizations.of(context);
    final data = reportData;
    if (data == null) return;
    final metrics = dataRecords(data['metrics']).toList();
    final tables = dataRecords(data['tables']).toList();
    final series = _unpackReportSeries(data);
    final notes = dataList(data['notes']).map((e) => '$e').toList();

    final rows = <List<dynamic>>[
      [l10n.colMetric, l10n.colValue, l10n.colUnit],
      for (final m in metrics) [m['label'], m['value'], m['unit'] ?? ''],
      for (final t in tables) ...[
        [],
        [t['title'] ?? l10n.tableDetailFallback],
        dataList(t['columns']).map((e) => '$e').toList(),
        ...dataList(t['rows']).whereType<List>(),
      ],
      for (final s in series) ...[
        [],
        [s.label],
        [l10n.colTime, l10n.colValue, l10n.colSource],
        for (final pt in s.points) [pt.label, pt.value, pt.source],
      ],
      if (notes.isNotEmpty) ...[
        [],
        [l10n.colNote],
        for (final n in notes) [n],
      ],
    ];
    await copyTextToClipboard(buildCsvText(rows));
    if (mounted) setState(() => copiedHint = l10n.copiedReportCsv);
  }

  Future<void> _openCategoryManager() async {
    final l10n = AppLocalizations.of(context);
    await p.showFloatingDialog<void>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: StatefulBuilder(
        builder: (dialogCtx, setLocal) => p.AlertDialog(
          title: l10n.reportManagerTitle,
          actions: [
            AppTextButton(
              onPressed: () {
                setState(() {
                  _categoryOrder = [for (final c in _categories) c];
                  _hiddenCategories.clear();
                  _showReportChart = true;
                  _showReportRawTable = true;
                });
                setLocal(() {});
              },
              child: Text(l10n.restoreDefaults),
            ),
            AppTextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(l10n.doneLabel),
            ),
          ],
          child: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                p.generateSection(
                  items: [
                    fl.ListItem.toggle(
                      title: Text(l10n.showTrendChart),
                      value: _showReportChart,
                      onChanged: (next) {
                        setState(() => _showReportChart = next);
                        setLocal(() {});
                        unawaited(load());
                      },
                    ),
                    fl.ListItem.toggle(
                      title: Text(l10n.showRawTable),
                      value: _showReportRawTable,
                      onChanged: (next) {
                        setState(() => _showReportRawTable = next);
                        setLocal(() {});
                        unawaited(load());
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < _categoryOrder.length; i++)
                  Builder(
                    builder: (_) {
                      final cat = _categoryOrder[i];
                      final enabled = !_hiddenCategories.contains(cat);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: DashBlock(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _categoryLabel(l10n, cat),
                                  style: p.AppTextStyle.subheadline.of(
                                    dialogCtx,
                                    emphasized: true,
                                  ),
                                ),
                              ),
                              AppIconButton(
                                tooltip: l10n.moveUp,
                                onPressed: i == 0
                                    ? null
                                    : () {
                                        setState(() {
                                          final prev = _categoryOrder[i - 1];
                                          _categoryOrder[i - 1] = cat;
                                          _categoryOrder[i] = prev;
                                        });
                                        setLocal(() {});
                                      },
                                icon: const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 16,
                                ),
                              ),
                              AppIconButton(
                                tooltip: l10n.moveDown,
                                onPressed: i + 1 >= _categoryOrder.length
                                    ? null
                                    : () {
                                        setState(() {
                                          final next = _categoryOrder[i + 1];
                                          _categoryOrder[i + 1] = cat;
                                          _categoryOrder[i] = next;
                                        });
                                        setLocal(() {});
                                      },
                                icon: const Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 16,
                                ),
                              ),
                              p.Switch(
                                value: enabled,
                                onChanged: (val) {
                                  if (!val &&
                                      _hiddenCategories.length >=
                                          _categoryOrder.length - 1) {
                                    return;
                                  }
                                  setState(() {
                                    if (val) {
                                      _hiddenCategories.remove(cat);
                                    } else {
                                      _hiddenCategories.add(cat);
                                      if (category == cat) {
                                        category = _categoryOrder.firstWhere(
                                          (c) => !_hiddenCategories.contains(c),
                                          orElse: () => 'resources',
                                        );
                                        unawaited(load());
                                      }
                                    }
                                  });
                                  setLocal(() {});
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCustomFlowRangeDialog() async {
    final l10n = AppLocalizations.of(context);
    final startCtrl = TextEditingController(text: flowStart);
    final endCtrl = TextEditingController(text: flowEnd);
    final applied = await showEditorDialog<bool>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: Builder(
        builder: (dialogCtx) => p.AlertDialog(
          title: l10n.customFlowRangeTitle,
          hasFields: true,
          actions: [
            AppTextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.cancel),
            ),
            AppTextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(l10n.applyLabel),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              p.TextField(
                controller: startCtrl,
                decoration: p.InputDecoration(hintText: l10n.startTimeHint),
              ),
              const SizedBox(height: 10),
              p.TextField(
                controller: endCtrl,
                decoration: p.InputDecoration(hintText: l10n.endTimeHint),
              ),
            ],
          ),
        ),
      ),
    );
    final s = startCtrl.text.trim();
    final e = endCtrl.text.trim();
    startCtrl.dispose();
    endCtrl.dispose();
    if (applied != true || !mounted) return;
    if (s.isEmpty || e.isEmpty) {
      setState(() => error = l10n.customRangeBothRequired);
      return;
    }
    setState(() {
      flowCustomRange = true;
      flowStart = s;
      flowEnd = e;
      flowOffset = 0;
      flowThroughId = null;
      error = null;
    });
    unawaited(load());
  }

  Future<void> _confirmClearMeowReport() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await p.showFloatingDialog<bool>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: p.AlertDialog(
        title: l10n.clearMeowReportTitle,
        destructive: true,
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(context, rootNavigator: true).pop(false),
            child: Text(l10n.cancel),
          ),
          AppTextButton(
            onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
            child: Text(l10n.confirmClear),
          ),
        ],
        child: Text(l10n.clearMeowReportBody),
      ),
    );
    if (confirmed != true || !mounted) return;
    if (demoMode) {
      setState(() {
        meowData = {'cats': const [], 'count': 0};
        copiedHint = l10n.demoReportCleared;
      });
      return;
    }
    final instance = host.state['instance'];
    if (instance == null) return;
    // 递增代号作废此前在途轮询，避免清空完成后被旧响应回写。
    final clearGen = ++generation;
    setState(() {
      _clearingMeow = true;
      error = null;
    });
    _syncMeowPolling();
    try {
      await host.api('meowfficer.clearReport', {'instance': instance});
      host.statsCache.removeWhere(
        (key, _) => key.startsWith('${host.state['target']}/$instance:meow:'),
      );
      if (!mounted || clearGen != generation) return;
      generation++;
      setState(() {
        meowData = {'cats': const [], 'count': 0};
        copiedHint = l10n.meowReportCleared;
      });
    } catch (e) {
      if (mounted && clearGen == generation) setState(() => error = '$e');
    } finally {
      if (mounted) {
        setState(() => _clearingMeow = false);
        _syncMeowPolling();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final instance = host.state['instance'];
    final compact = MediaQuery.sizeOf(context).width < 840;

    return fl.Scaffold(
      title: l10n.statsTitle,
      isLoading: loading,
      actions: [
        if (kDebugMode)
          AppIconButton(
            tooltip: demoMode ? l10n.exitDemoPreview : l10n.demoDataPreview,
            onPressed: _toggleDemoMode,
            icon: Icon(
              demoMode ? Icons.science : Icons.science_outlined,
              size: 20,
            ),
          ),
        if (host.connected && instance != null)
          AppIconButton(
            tooltip: l10n.refresh,
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
      ],
      body: Builder(
        builder: (context) {
          final basePadding = fl.pageListPadding(context);
          return ListView(
            padding: basePadding.copyWith(top: basePadding.top + 14),
            children: [
              if (!demoMode && (!host.connected || instance == null))
                p.generateSection(
                  title: l10n.statsTitle,
                  items: [
                    fl.ListItem(title: Text(l10n.noData)),
                    if (kDebugMode)
                      fl.ListItem(
                        title: Text(l10n.previewDemoData),
                        subtitle: Text(l10n.previewDemoDesc),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onTap: _toggleDemoMode,
                      ),
                  ],
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Align(
                    alignment: compact
                        ? AlignmentDirectional.center
                        : AlignmentDirectional.centerStart,
                    child: p.SegmentedControl<String>(
                      size: p.TonalButtonSize.section,
                      stretches: compact,
                      segments: [
                        ('charts', l10n.tabCharts),
                        ('report', l10n.tabReport),
                        ('flows', l10n.tabFlows),
                        ('meow', l10n.tabMeow),
                      ],
                      value: section,
                      onChanged: (next) {
                        setState(() {
                          section = next;
                          copiedHint = null;
                        });
                        _syncMeowPolling();
                        unawaited(load());
                      },
                    ),
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: p.Card(
                      inert: true,
                      isError: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Text(error!),
                    ),
                  ),
                if (copiedHint != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DashBlock(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Text(
                        copiedHint!,
                        style: p.AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: cs.primary),
                      ),
                    ),
                  ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  child: KeyedSubtree(
                    key: ValueKey(section),
                    child: switch (section) {
                      'report' => _buildReport(l10n, cs),
                      'flows' => _buildFlows(l10n, cs),
                      'meow' => _buildMeow(l10n, cs),
                      _ => _buildCharts(l10n, cs),
                    },
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _toggleDemoMode() {
    if (!kDebugMode) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      demoMode = !demoMode;
      copiedHint = demoMode ? l10n.demoPreviewOn : null;
      if (!demoMode) {
        chartData = reportData = flowData = meowData = null;
        oilEnableDraft = null;
        oilTargetDraft = null;
        oilDirty = false;
      }
    });
    _syncMeowPolling();
    unawaited(load());
  }

  List<double> _genWave(double start, double step, double amp, int count) {
    return [
      for (var i = 0; i < count; i++)
        math.max(
          0.0,
          (start +
                  i * step +
                  math.sin(i * 0.7) * amp +
                  ((i % 3) - 1) * amp * 0.55)
              .roundToDouble(),
        ),
    ];
  }

  List<int> _genAxis(int count) {
    final now = DateTime.now().subtract(Duration(hours: count));
    return [
      for (var i = 0; i < count; i++)
        now.add(Duration(hours: i)).millisecondsSinceEpoch * 1000,
    ];
  }

  Map<String, dynamic> _demoChartData(String res) {
    final base = switch (res) {
      'Coin' => 76000.0,
      'Gem' => 1240.0,
      'Cube' => 298.0,
      'ActionPoint' => 140.0,
      _ => 15200.0,
    };
    final step = switch (res) {
      'Coin' => 280.0,
      'Gem' => 1.5,
      'Cube' => 0.4,
      'ActionPoint' => 1.2,
      _ => -145.0,
    };
    final amp = switch (res) {
      'Coin' => 2200.0,
      'Gem' => 10.0,
      'Cube' => 3.0,
      'ActionPoint' => 22.0,
      _ => 1850.0,
    };
    final vals = _genWave(base, step, amp, 72);
    final axis = _genAxis(72);
    return {
      'series': [
        for (var i = 0; i < vals.length; i++)
          {'value': vals[i].round(), 'time': _formatAxisTime(axis[i])},
      ],
    };
  }

  Map<String, dynamic> _demoReportData(AppLocalizations l10n, String cat) {
    final axis = _genAxis(48);
    if (cat == 'storage') {
      return {
        'instance': 'Alas',
        'category': 'storage',
        'month': month,
        'metrics': [
          {'label': '在库存物品', 'value': 19, 'unit': '种'},
          {'label': '物品分类', 'value': 6, 'unit': '类'},
          {'label': 'UR 图纸总数', 'value': 3349, 'unit': '张'},
        ],
        'series': const [],
        'axis': const [],
        'tables': [
          {
            'title': '库存物品',
            'columns': ['图标', '物品名称', '分类', '数量', '状态'],
            'rows': [
              ['storage:Bulins', '特装型布里改造部件', '突破部件', 735, '在库'],
              ['storage:UR1', '驱逐舰研发图纸 UR型', '装备研发图纸', 801, '在库'],
              ['storage:UR2', '巡洋舰研发图纸 UR型', '装备研发图纸', 756, '在库'],
              ['storage:UR3', '战列舰研发图纸 UR型', '装备研发图纸', 466, '在库'],
              ['storage:UR4', '航空母舰研发图纸 UR型', '装备研发图纸', 858, '在库'],
              ['storage:UR5', '潜艇研发图纸 UR型', '装备研发图纸', 466, '在库'],
              ['storage:Chip1', '心智单元', '心智单元', 592, '在库'],
              ['storage:Chip2', '心智单元 II', '心智单元', 228, '在库'],
              ['storage:Plate1', '通用部件 T4', '强化部件', 693, '在库'],
              ['storage:Plate2', '主炮部件 T4', '强化部件', 843, '在库'],
              ['storage:Plate3', '鱼雷部件 T4', '强化部件', 559, '在库'],
              ['storage:Plate4', '防空炮部件 T4', '强化部件', 101, '在库'],
              ['storage:Plate5', '舰载机部件 T4', '强化部件', 93, '在库'],
              ['storage:Steel', '特种钢材', '兵装研发材料', 686, '在库'],
              ['storage:Elec', '军工级电子元件', '兵装研发材料', 147, '在库'],
              ['storage:HBX', 'HBX炸药', '兵装研发材料', 257, '在库'],
              ['storage:Ener', '高能剂', '兵装研发材料', 277, '在库'],
              ['storage:Cr', '铬马钢', '材料', 386, '在库'],
              ['storage:Ti', '钛合金', '材料', 542, '在库'],
            ],
          },
        ],
      };
    }

    if (cat == 'opsi') {
      return {
        'instance': 'Alas',
        'category': 'opsi',
        'month': month,
        'axis': axis,
        'metrics': [
          {'label': '行动力', 'value': 210, 'unit': ''},
          {'label': '行动力资产', 'value': 11900, 'unit': ''},
          {'label': '购买行动力', 'value': 180, 'unit': ''},
          {'label': '循环效率', 'value': 94.2, 'unit': '%'},
        ],
        'series': [
          {'key': 'ap', 'label': '行动力', 'values': _genWave(195, 0.3, 18, 48)},
          {
            'key': 'asset',
            'label': '行动力资产',
            'values': _genWave(11200, 14, 420, 48),
          },
          {
            'key': 'yellow_coins',
            'label': '作战补给凭证',
            'values': _genWave(370, 1.5, 16, 48),
          },
          {
            'key': 'purple_coins',
            'label': '特别兑换凭证',
            'values': _genWave(27, 0.25, 4, 48),
          },
        ],
        'tables': [
          {
            'title': '大型作战明细',
            'columns': ['海域/任务', '次数', '作战补给凭证', '特别兑换凭证', '耗时'],
            'rows': [
              ['侵蚀1自律', 42, 168, 12, '42m'],
              ['大世界猫点', 18, 96, 8, '19m'],
              ['深渊海域 Lv.6', 6, 124, 15, '14m'],
              ['每日隐秘海域', 12, 54, 6, '21m'],
            ],
          },
        ],
      };
    }

    return {
      'instance': 'Alas',
      'category': cat,
      'month': month,
      'axis': axis,
      'metrics': [
        {'label': '战斗次数', 'value': 128, 'unit': '次'},
        {'label': '石油', 'value': -11162, 'unit': ''},
        {'label': '物资', 'value': 78100, 'unit': ''},
        {'label': '心智魔方', 'value': 304, 'unit': ''},
      ],
      'series': [
        {
          'key': 'oil',
          'label': '石油',
          'values': _genWave(15200, -180, 1850, 48),
        },
        {
          'key': 'coin',
          'label': '物资',
          'values': _genWave(78100, 190, 2400, 48),
        },
        {
          'key': 'cube',
          'label': '心智魔方',
          'values': _genWave(304, 0.2, 2, 48),
        },
        {
          'key': 'core',
          'label': '核心数据',
          'values': _genWave(1840, 12, 30, 48),
        },
      ],
      'tables': [
        {
          'title': '${_categoryLabel(l10n, cat)} · 原始明细',
          'columns': ['时间', '任务', '石油', '物资', '说明'],
          'rows': [
            ['15:18', 'OpsiDaily', '+0', '+1,200', '隐秘海域宝箱'],
            ['14:42', 'Commission', '+420', '+1,650', '紧急委托收菜'],
            ['14:05', 'Campaign 12-4', '-360', '+3,420', '自律 3 轮'],
            ['13:20', 'Research', '+0', '-3,000', '定向研发 D-054'],
            ['12:35', 'Daily', '+0', '+2,400', '商船护送挑战'],
            ['11:50', 'GuildDonate', '-180', '-600', '大舰队捐献'],
          ],
        },
      ],
      'taskOptions': [
        {'key': 'opsi_meow', 'label': '大世界猫点', 'count': 18},
        {'key': 'opsi_hazard1', 'label': '侵蚀1自律', 'count': 42},
        {'key': 'opsi_abyssal', 'label': '深渊海域', 'count': 6},
      ],
    };
  }

  Map<String, dynamic> _demoFlowData(String resFilter, String taskFilter) {
    final allEntries = [
      {
        'id': 1,
        'ts': '2026-12-06 15:18:00',
        'resource': 'Oil',
        'task': 'Commission',
        'operation': '紧急委托收菜',
        'amount': 480,
        'evidence': 'confirmed',
      },
      {
        'id': 2,
        'ts': '2026-12-06 14:40:00',
        'resource': 'Oil',
        'task': 'Campaign',
        'operation': '12-4 周回出击 ×3',
        'amount': -360,
        'evidence': 'confirmed',
      },
      {
        'id': 3,
        'ts': '2026-12-06 14:15:00',
        'resource': 'Coin',
        'task': 'Campaign',
        'operation': '12-4 关卡结算',
        'amount': 3420,
        'evidence': 'recognition',
      },
      {
        'id': 4,
        'ts': '2026-12-06 13:50:00',
        'resource': 'Cube',
        'task': 'Research',
        'operation': '定向研发 D-054',
        'amount': -3,
        'evidence': 'confirmed',
      },
      {
        'id': 5,
        'ts': '2026-12-06 12:30:00',
        'resource': 'ActionPoint',
        'task': 'OpsiDaily',
        'operation': '每日隐秘海域清理',
        'amount': -45,
        'evidence': 'observed',
      },
      {
        'id': 6,
        'ts': '2026-12-06 11:10:00',
        'resource': 'Coin',
        'task': 'Daily',
        'operation': '商船护送挑战',
        'amount': 2400,
        'evidence': 'confirmed',
      },
    ];
    final filtered = allEntries.where((e) {
      if (resFilter.isNotEmpty && e['resource'] != resFilter) return false;
      if (taskFilter.isNotEmpty && e['task'] != taskFilter) return false;
      return true;
    }).toList();
    return {
      'total': filtered.length,
      'throughId': 6,
      'oilControl': {'enable': true, 'target': 24000},
      'tasks': [
        'Commission',
        'Campaign',
        'Research',
        'OpsiDaily',
        'GuildDonate',
        'Daily',
        'Unattributed',
      ],
      'resources': [
        {
          'key': 'Oil',
          'label': '石油',
          'current': 3814,
          'observedAt': '2026-12-06 15:18',
          'income': 11437,
          'expense': 33116,
          'adjustment': -120,
        },
        {
          'key': 'Coin',
          'label': '物资',
          'current': 86400,
          'observedAt': '2026-12-06 15:18',
          'income': 24500,
          'expense': 11200,
          'adjustment': 0,
        },
        {
          'key': 'Cube',
          'label': '心智魔方',
          'current': 312,
          'observedAt': '2026-12-06 15:15',
          'income': 18,
          'expense': 9,
          'adjustment': 0,
        },
        {
          'key': 'ActionPoint',
          'label': '行动力',
          'current': 210,
          'observedAt': '2026-12-06 14:40',
          'income': 180,
          'expense': 140,
          'adjustment': 15,
        },
      ],
      'entries': filtered,
      'flows': [
        {
          'resource': 'Oil',
          'task': 'Unattributed',
          'operation': '待归因',
          'income': 21385,
          'expense': 0,
          'count': 14,
        },
        {
          'resource': 'Oil',
          'task': 'Commission',
          'operation': '委托',
          'income': 2380,
          'expense': 0,
          'count': 12,
        },
        {
          'resource': 'Oil',
          'task': 'Research',
          'operation': '科研',
          'income': 0,
          'expense': 6319,
          'count': 7,
        },
        {
          'resource': 'Oil',
          'task': 'Campaign',
          'operation': '出击',
          'income': 0,
          'expense': 15275,
          'count': 19,
        },
        {
          'resource': 'Coin',
          'task': 'Campaign',
          'operation': '出击',
          'income': 18400,
          'expense': 0,
          'count': 18,
        },
        {
          'resource': 'Coin',
          'task': 'Research',
          'operation': '科研',
          'income': 0,
          'expense': 9200,
          'count': 6,
        },
      ],
    };
  }

  Map<String, dynamic> _demoMeowData() {
    return {
      'generatedAt': '2026-12-06 15:10:00',
      'cats': [
        {
          'cat': '克雷喵',
          'level': 30,
          'maxed': true,
          'fixed': true,
          'tags': ['战列', '主力'],
          'pointsSpent': 4,
          'source': 'meow_01.png',
          'note': '双彩输出天赋已成型',
          'rubrics': [
            {
              'key': 'bb_general',
              'label': '通用炮击口径',
              'tier': '完美毕业',
              'score': 96,
              'xLabel': '彩天赋',
              'x': 2,
              'yLabel': '有效词条',
              'y': 3.5,
              'xHits': ['一发入魂 Lv1', '苍狼之牙 Lv1'],
              'yHits': ['炮术·战列 Lv3', '精准·战列 Lv2'],
              'notes': ['双彩均命中主力炮击轴'],
              'source': '社区综合评分表 v3',
              'primary': true,
            },
            {
              'key': 'bb_spec',
              'label': '战列专项口径',
              'tier': '毕业',
              'score': 92,
              'xLabel': '装填',
              'x': 2,
              'yLabel': '命中',
              'y': 2,
              'xHits': ['苍狼之牙 Lv1'],
              'yHits': ['装填·主力 Lv2'],
            },
          ],
          'talents': [
            {'name': '一发入魂', 'level': 1, 'kind': 'special'},
            {'name': '苍狼之牙', 'level': 1, 'kind': 'special'},
            {'name': '炮术·战列', 'level': 3},
            {'name': '精准·战列', 'level': 2},
          ],
          'advice': {
            'verdict': 'keep',
            'headline': '锁定保留，无需洗点',
            'reason': '双彩天赋叠加战列炮击核心词条，已达到毕业标准。',
            'costText': '预计消耗：0 物资',
            'targets': ['保持当前锁定配置'],
          },
        },
        {
          'cat': '伯克喵',
          'level': 30,
          'maxed': true,
          'tags': ['雷暴', '潜艇'],
          'pointsSpent': 3,
          'source': 'meow_02.png',
          'rubrics': [
            {
              'key': 'torp',
              'label': '雷击/航母口径',
              'tier': '准毕业',
              'score': 89,
              'xLabel': '彩天赋',
              'x': 1,
              'yLabel': '雷击',
              'y': 3.0,
              'xHits': ['一发入魂 Lv1'],
              'yHits': ['雷击·驱逐 Lv3', '航海家 Lv2'],
              'primary': true,
            },
          ],
          'talents': [
            {'name': '一发入魂', 'level': 1, 'kind': 'special'},
            {'name': '雷击·驱逐', 'level': 3},
            {'name': '航海家', 'level': 2, 'inferred': true},
          ],
          'advice': {
            'verdict': 'use',
            'headline': '推荐上阵，可作副喵',
            'reason': '雷击词条完整且带有一发入魂，适合雷暴队与大世界潜艇/驱逐编队。',
          },
        },
        {
          'cat': '莫里喵',
          'level': 24,
          'tags': ['过渡'],
          'pointsSpent': 2,
          'source': 'meow_03.png',
          'rubrics': [
            {
              'key': 'general',
              'label': '通用炮击口径',
              'tier': '过渡',
              'score': 61,
              'xLabel': '彩天赋',
              'x': 0,
              'yLabel': '有效词条',
              'y': 1.5,
              'xHits': <String>[],
              'yHits': ['防空·巡洋 Lv2'],
              'primary': true,
            },
          ],
          'talents': [
            {'name': '防空·巡洋', 'level': 2},
            {'name': '耐久·轻巡', 'level': 1},
          ],
          'advice': {
            'verdict': 'reroll',
            'headline': '建议重置洗点',
            'reason': '缺少输出核心天赋，建议在物资充足时重置。',
            'costText': '预估洗点成本：约 2,000 物资',
            'targets': ['一发入魂', '火之意志'],
          },
        },
      ],
    };
  }

  Widget _buildCharts(AppLocalizations l10n, p.ColorScheme cs) {
    final values = _extractSeriesValues(chartData);
    final points = _extractChartTrendPoints(chartData);
    final hasData = values.isNotEmpty;
    final chartValues = hasData
        ? (values.length == 1 ? [values.first, values.first] : values)
        : const <double>[];
    final maxVal = hasData ? values.fold<double>(0.0, math.max) : 0.0;
    final latestVal = hasData ? values.last : 0.0;

    final filterSection = p.generateSection(
      title: l10n.filterConditions,
          items: [
            fl.ListItem<String>.options(
              title: Text(l10n.resourceType),
              options: _trendResources,
              value: _trendResources.contains(resource)
                  ? resource
                  : 'Oil',
              textBuilder: (v) => _resourceLabel(l10n, v),
              onChanged: (next) {
                setState(() => resource = next);
                unawaited(load());
              },
            ),
            fl.ListItem<int>.options(
              title: Text(l10n.statPeriod),
              options: const [1, 7, 30, 90],
              value: const [1, 7, 30, 90].contains(trendDays) ? trendDays : 7,
              textBuilder: (d) => l10n.daysUnit(d),
              onChanged: (next) {
                setState(() => trendDays = next);
                unawaited(load());
              },
            ),
            fl.ListItem<String>.options(
              title: Text(l10n.chartStyle),
              options: const ['line', 'candlestick', 'stackedRise'],
              value: chartsViewMode,
              textBuilder: (m) => switch (m) {
                'candlestick' => l10n.chartCandlestick,
                'stackedRise' => l10n.chartStackedRise,
                _ => l10n.chartLine,
              },
              onChanged: (next) => setState(() => chartsViewMode = next),
            ),
          ],
        );

    final chartDetail = !hasData
        ? p.generateSection(
            title: l10n.categoryTrendDetail(_resourceLabel(l10n, resource)),
            items: [
              fl.ListItem(
                title: Text(
                  l10n.noTrendData,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          )
        : chartsViewMode != 'line'
        ? TrendChartPanel(
            title: l10n.categoryTrendDetail(_resourceLabel(l10n, resource)),
            multiSelect: false,
            initialMode: chartsViewMode,
            series: [
              TrendSeries(
                key: resource,
                label: _resourceLabel(l10n, resource),
                points: points,
              ),
            ],
          )
        : DashCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.trending_up_rounded,
                  title: l10n.categoryTrendDetail(_resourceLabel(l10n, resource)),
                  trailing: [
                    DashChip(
                      label: l10n.pointsCount(values.length),
                      tone: DashChipTone.idle,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DashBlock(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.latestNow,
                              style: p.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              formatStatNumber(latestVal),
                              style: p.AppTextStyle.headline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DashBlock(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.rangePeak,
                              style: p.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              formatStatNumber(maxVal),
                              style: p.AppTextStyle.headline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 180,
                  child: p.LineChart(
                    values: chartValues,
                    revision: chartRevision,
                    capacity: math.max(chartValues.length, 16),
                    minScale: math.max(10.0, maxVal * 1.1),
                    color: cs.primary,
                    baselineRatio: 0.9,
                  ),
                ),
              ],
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 300, child: filterSection),
              const SizedBox(width: 16),
              Expanded(child: chartDetail),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filterSection,
            const SizedBox(height: 12),
            chartDetail,
          ],
        );
      },
    );
  }

  Widget _buildReport(AppLocalizations l10n, p.ColorScheme cs) {
    final glossary = reportData?['glossary'] is Map
        ? Map<String, dynamic>.from(reportData!['glossary'] as Map)
        : null;
    final metrics = dataRecords(reportData?['metrics']).toList();
    final seriesList = _unpackReportSeries(reportData);
    final tables = dataRecords(reportData?['tables']).toList();
    final topNote = reportData?['note'];
    final notes = [
      if (topNote != null && '$topNote'.trim().isNotEmpty) '$topNote',
      ...dataList(reportData?['notes'])
          .map((e) => '$e')
          .where((e) => e.trim().isNotEmpty),
    ];
    final taskOptions = dataRecords(reportData?['taskOptions']).toList();

    final enabledCategories = [
      for (final c in _categoryOrder)
        if (!_hiddenCategories.contains(c)) c,
    ];
    if (!enabledCategories.contains(category) && enabledCategories.isNotEmpty) {
      category = enabledCategories.first;
    }

    // 严格对齐 toolbar.tsx:93-102 每类控件显隐与锁定规则
    final supportsPeriod = const {
      'resources',
      'storage',
      'commission',
      'research',
      'loot',
    }.contains(category);
    final supportsDays =
        (category == 'resources' || category == 'storage') && period == 'day';
    final supportsMonthControl = const {
      'resources',
      'action',
      'opsi',
      'commission',
      'loot',
      'research',
      'storage',
    }.contains(category);
    final monthLocked = const {
      'commission',
      'research',
      'loot',
      'resources',
      'storage',
    }.contains(category) && period != 'month';

    final activeSeriesSelection =
        _savedSeriesByCategory[category] ??
        (selectedReportSeriesKey != null
            ? [selectedReportSeriesKey!]
            : const <String>[]);
    final rawView = seriesList.isNotEmpty
        ? buildSeriesView(
            seriesList,
            selectedKeys: activeSeriesSelection,
            mode: 'line',
            bucket: 60,
            from: _reportRangeFrom,
            to: _reportRangeTo,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        p.generateSection(
          title: l10n.reportFilters,
          items: [
            fl.ListItem<String>.options(
              title: Text(l10n.reportCategory),
              options: enabledCategories,
              value: category,
              textBuilder: (v) => _categoryLabel(l10n, v),
              onChanged: (next) {
                setState(() {
                  category = next;
                  selectedReportSeriesKey = null;
                });
                unawaited(load());
              },
            ),
            if (supportsPeriod)
              fl.ListItem<String>.options(
                title: Text(l10n.timeGranularity),
                options: _periods,
                value: period,
                textBuilder: (v) => _periodLabel(l10n, v, category, reportDays),
                onChanged: (next) {
                  setState(() => period = next);
                  unawaited(load());
                },
              ),
            if (supportsDays)
              fl.ListItem<int>.options(
                title: Text(l10n.statDays),
                options: const [1, 7, 30, 90, 365],
                value: reportDays,
                textBuilder: (d) => l10n.nearNDays(d),
                onChanged: (next) {
                  setState(() => reportDays = next);
                  unawaited(load());
                },
              ),
            if (supportsMonthControl)
              monthLocked
                  ? fl.ListItem(
                      title: Text(l10n.statMonth),
                      subtitle: Text(l10n.monthLockedHint(month)),
                      trailing: DashChip(
                        label: l10n.chipLocked,
                        tone: DashChipTone.idle,
                      ),
                    )
                  : fl.ListItem<String>.options(
                      title: Text(l10n.statMonth),
                      options: _recentMonths(),
                      value: _recentMonths().contains(month)
                          ? month
                          : _recentMonths().first,
                      textBuilder: (m) => m,
                      onChanged: (next) {
                        setState(() => month = next);
                        unawaited(load());
                      },
                    ),
            if (category == 'research')
              fl.ListItem<String>.options(
                title: Text(l10n.researchPhases),
                options: _researchSeriesOptions,
                value: researchSeries,
                textBuilder: (v) => _researchSeriesLabel(l10n, v),
                onChanged: (next) {
                  setState(() => researchSeries = next);
                  unawaited(load());
                },
              ),
            if (category == 'loot')
              fl.ListItem<String>.options(
                title: Text(l10n.opsiTasks),
                options: ['', for (final t in taskOptions) '${t['key'] ?? ''}'],
                value: lootTask,
                textBuilder: (k) {
                  if (k.isEmpty) return l10n.allTasks;
                  final match = taskOptions.firstWhere(
                    (t) => '${t['key'] ?? ''}' == k,
                    orElse: () => <String, dynamic>{},
                  );
                  final rawLbl = '${match['label'] ?? k}';
                  final lbl = _translateWithGlossary(rawLbl, glossary);
                  final count = match['count'];
                  return count is num && count > 0 ? '$lbl（$count）' : lbl;
                },
                onChanged: (next) {
                  setState(() => lootTask = next);
                  unawaited(load());
                },
              ),
            if (category == 'loot')
              fl.ListItem(
                title: Text(_refreshingLoot ? l10n.refreshingLoot : l10n.refreshLoot),
                trailing: const GlyphIcon(Glyphs.chevronForward),
                onTap: _refreshingLoot
                    ? null
                    : () async {
                        setState(() => _refreshingLoot = true);
                        try {
                          if (!demoMode) {
                            await host.api('statistics.refreshLoot', {
                              'instance': host.state['instance'],
                            });
                          }
                          await load();
                        } finally {
                          if (mounted) setState(() => _refreshingLoot = false);
                        }
                      },
              ),
            fl.ListItem(
              title: Text(l10n.customCategories),
              subtitle: Text(
                '${l10n.enabledOfTotal(enabledCategories.length, _categories.length)} · ${_showReportChart || _showReportRawTable ? l10n.withSeries : l10n.skipSeries}',
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onTap: _openCategoryManager,
            ),
            if (reportData != null)
              fl.ListItem(
                title: Text(l10n.exportReport),
                trailing: p.PopupAnchor(
                  targetBuilder: (open) => AppTextButton(
                    onPressed: open,
                    child: const Text('CSV / JSON'),
                  ),
                  popupBuilder: (_) => p.PopupMenu(
                    items: [
                      p.PopupMenuItem(
                        label: l10n.exportCsvSafe,
                        onPressed: _exportReportCsv,
                      ),
                      p.PopupMenuItem(
                        label: l10n.exportJson,
                        onPressed: () async {
                          await copyTextToClipboard(
                            const JsonEncoder.withIndent('  ')
                                .convert(reportData),
                          );
                          if (mounted) {
                            setState(() => copiedHint = l10n.copiedReportJson);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (notes.isNotEmpty) ...[
          p.Card(
            inert: true,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < notes.length; i++) ...[
                  Text(
                    notes[i],
                    style: p.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  if (i + 1 < notes.length) const SizedBox(height: 4),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (metrics.isNotEmpty) ...[
          _buildReportMetricsCard(l10n, context, cs, metrics, glossary),
          const SizedBox(height: 12),
        ],
        if (_showReportChart && seriesList.isNotEmpty) ...[
          TrendChartPanel(
            key: ValueKey('trend_panel_$category'),
            title: l10n.categoryTrendDetail(_categoryLabel(l10n, category)),
            category: category,
            series: seriesList,
            initialSelectedKeys: activeSeriesSelection,
            initialFrom: _reportRangeFrom,
            initialTo: _reportRangeTo,
            onSelectionChanged: (keys) {
              setState(() => _savedSeriesByCategory[category] = keys);
            },
            onRangeChanged: (from, to) {
              setState(() {
                _reportRangeFrom = from;
                _reportRangeTo = to;
              });
            },
          ),
          const SizedBox(height: 12),
        ],
        if (_showReportRawTable &&
            rawView != null &&
            rawView.mergedRows.isNotEmpty) ...[
          StructuredStatTable(
            title: rawView.isSingle
                ? l10n.rawRecordOf(rawView.selectedSeries.first.label)
                : l10n.rawSampleRecords,
            columns: rawView.isSingle
                ? [l10n.colTime, l10n.colValue, l10n.colSource]
                : [
                    l10n.colTime,
                    for (final s in rawView.selectedSeries) s.label,
                    l10n.colSource,
                  ],
            rows: rawView.mergedRows,
            icons: true,
          ),
          const SizedBox(height: 12),
        ],
        for (final table in tables) ...[
          _buildReportTableSection(l10n, table, cs, glossary),
          const SizedBox(height: 12),
        ],
        if (reportData != null &&
            metrics.isEmpty &&
            seriesList.isEmpty &&
            tables.isEmpty &&
            notes.isEmpty)
          p.generateSection(
            title: _categoryLabel(l10n, category),
            items: [
              fl.ListItem(
                title: Text(
                  l10n.noStatRecords,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildReportMetricsCard(
    AppLocalizations l10n,
    BuildContext context,
    p.ColorScheme cs,
    List<Map<String, dynamic>> metrics,
    Map<String, dynamic>? glossary,
  ) {
    final labels = [
      for (final m in metrics)
        _translateWithGlossary('${m['label'] ?? m['key'] ?? ''}', glossary),
    ];
    if (_metricsAsTable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppTextButton(
                onPressed: () => setState(() => _metricsAsTable = false),
                child: Text(l10n.backToMetricCards),
              ),
            ],
          ),
          StructuredStatTable(
            title: l10n.harvestMetrics(_categoryLabel(l10n, category)),
            columns: labels,
            rows: [
              [for (final m in metrics) m['value']],
            ],
            icons: true,
          ),
        ],
      );
    }

    return DashCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashHeader(
            icon: Icons.grid_view_rounded,
            title: l10n.coreHarvestMetrics,
            trailing: [
              AppTextButton(
                onPressed: () => setState(() => _metricsAsTable = true),
                child: Text(l10n.tableView),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 520 ? 3 : 2;
              const spacing = 8.0;
              final tileW = (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (var i = 0; i < metrics.length; i++)
                    SizedBox(
                      width: tileW,
                      child: DashBlock(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _metricIconWidget(
                                      context,
                                      cs,
                                      labels[i],
                                      dataString(metrics[i]['icon']),
                                    ) ??
                                    const SizedBox.shrink(),
                                if (_metricIconWidget(
                                      context,
                                      cs,
                                      labels[i],
                                      dataString(metrics[i]['icon']),
                                    ) !=
                                    null)
                                  const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    labels[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: p.AppTextStyle.caption1
                                        .of(context)
                                        .copyWith(color: cs.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${metrics[i]['value'] is num ? formatStatNumber(metrics[i]['value'] as num) : (metrics[i]['value'] ?? '—')}'
                              '${metrics[i]['unit'] != null && '${metrics[i]['unit']}'.isNotEmpty ? ' ${metrics[i]['unit']}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: p.AppTextStyle.headline.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget? _metricIconWidget(
    BuildContext context,
    p.ColorScheme cs,
    String label,
    String? customIcon,
  ) {
    if (customIcon != null && customIcon.isNotEmpty) {
      final w = buildStatValueIcon(context, customIcon, size: 18);
      if (w != null) return w;
    }
    final webp = buildStatValueIcon(context, label, size: 18);
    if (webp != null) return webp;

    IconData? icon;
    if (label.contains('战斗') || label.contains('出击轮')) {
      icon = Icons.sports_mma_outlined;
    } else if (label.contains('明石')) {
      icon = Icons.pets_outlined;
    } else if (label.contains('装置') || label.contains('科研')) {
      icon = Icons.memory_rounded;
    } else if (label.contains('时长') || label.contains('运行')) {
      icon = Icons.timer_outlined;
    } else if (label.contains('效率') || label.contains('率')) {
      icon = Icons.trending_up_rounded;
    } else if (label.contains('购买')) {
      icon = Icons.shopping_cart_outlined;
    } else if (label.contains('目标') || label.contains('经验')) {
      icon = Icons.auto_awesome_outlined;
    }
    if (icon == null) return null;
    return Icon(icon, size: 16, color: cs.primary);
  }

  Widget _buildReportTableSection(
    AppLocalizations l10n,
    Map<String, dynamic> table,
    p.ColorScheme cs,
    Map<String, dynamic>? glossary,
  ) {
    final title = _translateWithGlossary(
      '${table['title'] ?? l10n.tableDetailFallback}',
      glossary,
    );
    final columns = dataList(table['columns']).map((e) => '$e').toList();
    final rows = dataList(table['rows']).whereType<List>().toList();
    final note = table['note'] == null ? null : '${table['note']}';

    final isStorageTable = category == 'storage';

    if (isStorageTable) {
      final items = [
        for (final row in rows)
          if (row.length >= 4)
            StorageInventoryItem(
              icon: '${row[0] ?? ''}',
              name: _translateWithGlossary('${row[1] ?? ''}', glossary),
              group: _translateWithGlossary('${row[2] ?? ''}', glossary),
              amount: row[3] is num ? row[3] as num : num.tryParse('${row[3]}'),
              status: row.length > 4 ? '${row[4] ?? ''}' : '',
            ),
      ];
      return StorageInventoryPanel(
        items: items,
        note: note,
        onSelectItem: (item) {
          Navigator.of(context).push(
            p.CardPageRoute<void>(
              builder: (_) => _StorageItemDetailSubPage(
                host: host,
                item: item,
                demoMode: demoMode,
                initialDays: reportDays,
                initialMonth: month,
                initialPeriod: period,
                unpackSeries: _unpackReportSeries,
              ),
            ),
          );
        },
      );
    }

    return StructuredStatTable(
      title: title,
      columns: columns,
      rows: [
        for (final r in rows)
          [
            for (final c in r)
              c is String ? _translateWithGlossary(c, glossary) : c,
          ],
      ],
      note: note,
      icons: true,
    );
  }

  Widget _buildFlows(AppLocalizations l10n, p.ColorScheme cs) {
    final glossary = flowData?['glossary'] is Map
        ? Map<String, dynamic>.from(flowData!['glossary'] as Map)
        : null;
    final resources = dataRecords(flowData?['resources']).toList();
    final tasks = dataList(flowData?['tasks']).map((e) => '$e').toList();
    final entries = dataRecords(flowData?['entries']).toList();
    final aggregated = dataRecords(flowData?['flows']).toList();
    final total = dataNumber(flowData?['total'], entries.length).toInt();
    final oil = dataMap(flowData?['oilControl']);
    final oilEnable = oilEnableDraft ?? (oil['enable'] == true);
    final oilTarget = oilTargetDraft ?? dataNumber(oil['target'], 10000).toInt();

    final shownResources = resources.where((r) {
      final q = flowInventoryQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final key = '${r['key'] ?? ''}';
      final lbl = _resourceDisplayName(
        l10n,
        key,
        dataString(r['label']),
        glossary,
      );
      return key.toLowerCase().contains(q) ||
          lbl.toLowerCase().contains(q) ||
          '${r['label'] ?? ''}'.toLowerCase().contains(q);
    }).toList();

    final sankeyRows = <SankeyFlowRow>[
      for (final f in aggregated)
        if (flowResource.isEmpty || '${f['resource'] ?? ''}' == flowResource)
          SankeyFlowRow(
            resource: '${f['resource'] ?? ''}',
            resourceLabel: _resourceLabel(l10n, '${f['resource'] ?? ''}'),
            task: '${f['task'] ?? ''}',
            taskLabel: _taskLabel(l10n, '${f['task'] ?? ''}'),
            income: dataNumber(f['income']).toDouble(),
            expense: dataNumber(f['expense']).toDouble(),
          ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 筛选栏 + 导出（CSV 分页拉取 / JSON）
        p.generateSection(
          title: l10n.flowFilters,
          items: [
            fl.ListItem<String>.options(
              title: Text(l10n.timeRange),
              options: const ['1', '7', '30', 'custom'],
              value: flowCustomRange ? 'custom' : '$flowDays',
              textBuilder: (v) => switch (v) {
                '1' => l10n.last24h,
                '30' => l10n.last30d,
                'custom' =>
                  flowCustomRange && flowStart.isNotEmpty
                      ? '$flowStart ~ $flowEnd'
                      : l10n.customRange,
                _ => l10n.last7d,
              },
              onChanged: (next) {
                if (next == 'custom') {
                  unawaited(_openCustomFlowRangeDialog());
                } else {
                  setState(() {
                    flowCustomRange = false;
                    flowDays = int.parse(next);
                    flowOffset = 0;
                    flowThroughId = null;
                  });
                  unawaited(load());
                }
              },
            ),
            fl.ListItem<String>.options(
              title: Text(l10n.taskFilter),
              options: [
                '',
                ...tasks,
                if (flowTask.isNotEmpty && !tasks.contains(flowTask)) flowTask,
              ],
              value: flowTask,
              textBuilder: (k) => k.isEmpty ? l10n.allTasks : _taskLabel(l10n, k),
              onChanged: (next) {
                setState(() {
                  flowTask = next;
                  flowOffset = 0;
                  flowThroughId = null;
                });
                unawaited(load());
              },
            ),
            if (flowData != null)
              fl.ListItem(
                title: Text(exportingFlows ? l10n.exportingCsv : l10n.exportFlows),
                trailing: p.PopupAnchor(
                  targetBuilder: (open) => AppTextButton(
                    onPressed: exportingFlows ? null : open,
                    child: const Text('CSV / JSON'),
                  ),
                  popupBuilder: (_) => p.PopupMenu(
                    items: [
                      p.PopupMenuItem(
                        label: l10n.exportAllFlowsCsvLabel,
                        onPressed: _exportAllFlowsCsv,
                      ),
                      p.PopupMenuItem(
                        label: l10n.exportPageJson,
                        onPressed: () async {
                          await copyTextToClipboard(
                            const JsonEncoder.withIndent('  ').convert(flowData),
                          );
                          if (mounted) {
                            setState(() => copiedHint = l10n.copiedFlowsJson);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        // 资源筹码快速筛选栏（含活动任务清除芯片）
        if (resources.isNotEmpty || flowTask.isNotEmpty) ...[
          const SizedBox(height: 12),
          DashCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _CompactChip(
                  label: l10n.allResources,
                  selected: flowResource.isEmpty,
                  onPressed: () {
                    setState(() {
                      flowResource = '';
                      flowOffset = 0;
                      flowThroughId = null;
                    });
                    unawaited(load());
                  },
                ),
                for (final r in resources)
                  _CompactChip(
                    label: _resourceDisplayName(
                      l10n,
                      '${r['key'] ?? ''}',
                      dataString(r['label']),
                      glossary,
                    ),
                    selected: flowResource == '${r['key'] ?? ''}',
                    onPressed: () {
                      final key = '${r['key'] ?? ''}';
                      setState(() {
                        flowResource = flowResource == key ? '' : key;
                        flowOffset = 0;
                        flowThroughId = null;
                      });
                      unawaited(load());
                    },
                  ),
                if (flowTask.isNotEmpty)
                  _CompactChip(
                    label: l10n.taskChipLabel(_taskLabel(l10n, flowTask)),
                    onDeleted: () {
                      setState(() {
                        flowTask = '';
                        flowOffset = 0;
                        flowThroughId = null;
                      });
                      unawaited(load());
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        // 2. 油量控制（General.OilControl + dirty-draft 保护）
        if (oil.isNotEmpty)
          p.generateSection(
            title: l10n.oilControlTitle,
            items: [
              fl.ListItem.toggle(
                title: Text(l10n.enableOilControl),
                value: oilEnable,
                onChanged: savingOil
                    ? null
                    : (next) {
                        setState(() {
                          oilEnableDraft = next;
                          oilDirty = true;
                        });
                      },
              ),
              fl.ListItem.input(
                title: Text(l10n.oilTargetLabel),
                subtitle: Text(
                  '$oilTarget${oilDirty ? l10n.unsavedSuffix : ''}',
                ),
                value: '$oilTarget',
                dialogTitle: l10n.setOilTargetTitle,
                keyboardType: TextInputType.number,
                validator: (raw) {
                  final parsed = int.tryParse(raw?.trim() ?? '');
                  if (parsed == null || parsed < 1000 || parsed > 24999) {
                    return l10n.oilTargetValidator;
                  }
                  return null;
                },
                onChanged: (raw) {
                  final parsed = int.tryParse(raw?.trim() ?? '');
                  if (parsed != null) {
                    setState(() {
                      oilTargetDraft = parsed;
                      oilDirty = true;
                    });
                  }
                },
              ),
              fl.ListItem(
                title: Text(savingOil ? l10n.savingLabel : l10n.saveOilControl),
                trailing: oilDirty
                    ? DashChip(label: l10n.chipPendingSave, tone: DashChipTone.warn)
                    : const GlyphIcon(Glyphs.chevronForward),
                onTap: savingOil
                    ? null
                    : () => unawaited(_saveOilControl(oilEnable, oilTarget)),
              ),
            ],
          ),
        const SizedBox(height: 12),
        // 3. 多资源桑基流向图
        if (sankeyRows.isNotEmpty) ...[
          SankeyFlowChart(
            flows: sankeyRows,
            onPick: (pickedRes, pickedTask) {
              setState(() {
                flowResource = pickedRes;
                // 点击资源或平衡节点（无 task）时清空任务筛选，对齐 WebUI pick()。
                flowTask = pickedTask ?? '';
                flowOffset = 0;
                flowThroughId = null;
              });
              unawaited(load());
            },
          ),
          const SizedBox(height: 12),
        ],
        // 4. 资源库存与收支汇总表（对齐 WebUI ResourceManagement 6 列）
        if (resources.isNotEmpty) ...[
          DashCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.account_balance_wallet_outlined,
                  title: l10n.inventorySummaryTitle,
                ),
                const SizedBox(height: 8),
                p.SearchField(
                  hintText: l10n.searchResourceHint,
                  onChanged: (v) => setState(() => flowInventoryQuery = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          StructuredStatTable(
            title: l10n.resourceBalance,
            columns: [
              l10n.colResource,
              l10n.colStock,
              l10n.colIncome,
              l10n.colExpense,
              l10n.colNetChange,
              l10n.colCalibration,
            ],
            icons: true,
            onTapCell: (rowIdx, _, _) {
              if (rowIdx < 0 || rowIdx >= shownResources.length) return;
              final key = '${shownResources[rowIdx]['key'] ?? ''}';
              setState(() {
                flowResource = flowResource == key ? '' : key;
                flowTask = '';
                flowOffset = 0;
                flowThroughId = null;
              });
              unawaited(load());
            },
            rows: [
              for (final r in shownResources)
                () {
                  final key = '${r['key'] ?? ''}';
                  final label = _resourceDisplayName(
                    l10n,
                    key,
                    dataString(r['label']),
                    glossary,
                  );
                  final current = r['current'];
                  final observedAt = dataString(r['observedAt']);
                  final currentText = current is! num || !current.isFinite
                      ? '—'
                      : observedAt != null && observedAt.isNotEmpty
                      ? '${formatStatNumber(current)} ($observedAt)'
                      : formatStatNumber(current);
                  final income = dataNumber(r['income']).toInt();
                  final expense = dataNumber(r['expense']).toInt();
                  final net = income - expense;
                  final adj = dataNumber(r['adjustment']).toInt();
                  return [
                    label,
                    currentText,
                    income,
                    expense,
                    net >= 0 ? '+$net' : '$net',
                    adj,
                  ];
                }(),
            ],
          ),
          const SizedBox(height: 12),
        ],
        // 5. 流水明细账本 + 服务端分页
        StructuredStatTable(
          title: l10n.flowLedger(total),
          columns: [
            l10n.colTime,
            l10n.colResource,
            l10n.colTask,
            l10n.colOperation,
            l10n.colNetChange,
            l10n.colEvidence,
          ],
          icons: true,
          onTapCell: (rowIdx, colIdx, _) {
            if (colIdx == 2 && rowIdx >= 0 && rowIdx < entries.length) {
              final t = '${entries[rowIdx]['task'] ?? ''}';
              if (t.isNotEmpty) {
                setState(() {
                  flowTask = flowTask == t ? '' : t;
                  flowOffset = 0;
                  flowThroughId = null;
                });
                unawaited(load());
              }
            }
          },
          rows: [
            for (final item in entries)
              [
                () {
                  final ts = '${item['ts'] ?? ''}';
                  return ts.length > 19 ? ts.substring(0, 19) : ts;
                }(),
                _resourceLabel(l10n, '${item['resource'] ?? ''}'),
                _taskLabel(l10n, '${item['task'] ?? ''}'),
                _translateWithGlossary('${item['operation'] ?? ''}', glossary),
                () {
                  final amount = dataNumber(item['amount']).toInt();
                  return amount >= 0 ? '+$amount' : '$amount';
                }(),
                _evidenceLabel(l10n, '${item['evidence'] ?? ''}'),
              ],
          ],
        ),
        if (flowOffset > 0 || flowOffset + entries.length < total)
          p.generateSection(
            items: [
              if (flowOffset > 0)
                fl.ListItem(
                  title: Text(l10n.prevPage),
                  trailing: const GlyphIcon(Glyphs.chevronForward),
                  onTap: () {
                    setState(
                      () => flowOffset = math.max(0, flowOffset - _flowLimit),
                    );
                    unawaited(load());
                  },
                ),
              if (flowOffset + entries.length < total)
                fl.ListItem(
                  title: Text(
                    l10n.nextPageOf(flowOffset + entries.length, total),
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward),
                  onTap: () {
                    setState(() => flowOffset += _flowLimit);
                    unawaited(load());
                  },
                ),
            ],
          ),
        if (aggregated.isNotEmpty) ...[
          const SizedBox(height: 12),
          StructuredStatTable(
            title: l10n.byTaskAggregate,
            columns: [
              l10n.colResource,
              l10n.colTask,
              l10n.colOperation,
              l10n.colIncome,
              l10n.colExpense,
              l10n.colCount,
            ],
            icons: true,
            rows: [
              for (final item in aggregated)
                [
                  _resourceLabel(l10n, '${item['resource'] ?? ''}'),
                  _taskLabel(l10n, '${item['task'] ?? ''}'),
                  _translateWithGlossary(
                    '${item['operation'] ?? ''}',
                    glossary,
                  ),
                  '+${dataNumber(item['income']).toInt()}',
                  '-${dataNumber(item['expense']).toInt()}',
                  dataNumber(item['count']).toInt(),
                ],
            ],
          ),
        ],
      ],
    );
  }

  DashChipTone _tierTone(String tier) {
    if (tier.contains('完美') || tier.contains('毕业')) return DashChipTone.ok;
    if (tier.contains('过渡') || tier.contains('雷暴')) return DashChipTone.warn;
    return DashChipTone.idle;
  }

  Widget _buildMeow(AppLocalizations l10n, p.ColorScheme cs) {
    final rawCats = dataRecords(meowData?['cats']).toList();
    final q = _meowQuery.trim().toLowerCase();
    final cats = rawCats.where((cat) {
      if (q.isEmpty) return true;
      final name = '${cat['cat'] ?? cat['name'] ?? ''}'.toLowerCase();
      final tags = dataList(cat['tags']).map((e) => '$e'.toLowerCase()).join(' ');
      final note = '${cat['note'] ?? ''}'.toLowerCase();
      return name.contains(q) || tags.contains(q) || note.contains(q);
    }).toList();

    num? primaryScoreOf(Map<String, dynamic> cat) {
      final rubrics = dataRecords(cat['rubrics']).toList();
      if (rubrics.isEmpty) return null;
      final primary = rubrics.firstWhere(
        (r) => r['primary'] == true,
        orElse: () => rubrics.first,
      );
      return primary['score'] is num ? primary['score'] as num : null;
    }

    if (_meowSort == 'score') {
      cats.sort((a, b) => (primaryScoreOf(b) ?? -1).compareTo(primaryScoreOf(a) ?? -1));
    } else if (_meowSort == 'level') {
      cats.sort(
        (a, b) => dataNumber(b['level'], -1).compareTo(dataNumber(a['level'], -1)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 概览与操作栏（5s 自动轮询 + p.AlertDialog 清空确认；移动端合理省略 Web 端 HTTP 链接）
        DashCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashHeader(
                icon: Icons.pets_rounded,
                title: l10n.meowScoreTitle(rawCats.length),
                leading: [
                  if (meowData?['generatedAt'] != null)
                    DashChip(
                      label: '${meowData!['generatedAt']}',
                      tone: DashChipTone.idle,
                    ),
                ],
                trailing: [
                  AppIconButton(
                    tooltip: l10n.refreshReport,
                    onPressed: loading || _clearingMeow ? null : load,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                  if (rawCats.isNotEmpty)
                    AppIconButton(
                      tooltip: l10n.clearMeow,
                      onPressed: _clearingMeow ? null : _confirmClearMeowReport,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: cs.error,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l10n.meowDisclaimer,
                style: p.AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
              if (rawCats.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: p.SearchField(
                        hintText: l10n.searchMeowHint,
                        onChanged: (v) => setState(() => _meowQuery = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    p.PopupAnchor(
                      targetBuilder: (open) => p.Chip(
                        label: switch (_meowSort) {
                          'score' => l10n.sortScore,
                          'level' => l10n.sortLevel,
                          _ => l10n.defaultSort,
                        },
                        opensMenu: true,
                        onPressed: open,
                      ),
                      popupBuilder: (_) => p.PopupMenu(
                        items: [
                          p.PopupMenuItem(
                            label: l10n.defaultSort,
                            checked: _meowSort == 'default',
                            onPressed: () =>
                                setState(() => _meowSort = 'default'),
                          ),
                          p.PopupMenuItem(
                            label: l10n.sortScore,
                            checked: _meowSort == 'score',
                            onPressed: () =>
                                setState(() => _meowSort = 'score'),
                          ),
                          p.PopupMenuItem(
                            label: l10n.sortLevel,
                            checked: _meowSort == 'level',
                            onPressed: () =>
                                setState(() => _meowSort = 'level'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (rawCats.isEmpty)
          p.generateSection(
            items: [
              fl.ListItem(
                title: Text(l10n.noMeowReport),
                subtitle: Text(
                  l10n.noMeowReportHint,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          )
        else if (cats.isEmpty)
          p.generateSection(
            items: [
              fl.ListItem(
                title: Text(
                  l10n.noMeowMatch,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          )
        else
          p.generateSection(
            title: l10n.scoreListHint,
            items: [
              for (final cat in cats.take(100))
                _buildMeowCatRow(l10n, context, cs, cat),
            ],
          ),
      ],
    );
  }

  Widget _buildMeowCatRow(
    AppLocalizations l10n,
    BuildContext context,
    p.ColorScheme cs,
    Map<String, dynamic> cat,
  ) {
    final name = '${cat['cat'] ?? cat['name'] ?? l10n.meowFallbackName}';
    final rubrics = dataRecords(cat['rubrics']).toList();
    final primary = rubrics.firstWhere(
      (r) => r['primary'] == true,
      orElse: () => rubrics.isNotEmpty ? rubrics.first : <String, dynamic>{},
    );
    final talents = dataRecords(cat['talents']).toList();
    final hasInferred = talents.any((t) => t['inferred'] == true);
    final tags = dataList(cat['tags']).map((e) => '$e').toList();
    final tier = '${primary['tier'] ?? ''}';
    final score = primary['score'] is num ? primary['score'] as num : null;
    final x = primary['x'];
    final y = primary['y'];
    final advice = dataMap(cat['advice']);
    final headline = advice['headline'];

    return fl.ListItem.open(
      title: Row(
        children: [
          Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
          if (cat['level'] != null) ...[
            const SizedBox(width: 6),
            DashChip(label: 'Lv.${cat['level']}', tone: DashChipTone.idle),
          ],
          if (cat['maxed'] == true) ...[
            const SizedBox(width: 4),
            DashChip(label: l10n.chipMaxed, tone: DashChipTone.ok),
          ],
          if (cat['fixed'] == true) ...[
            const SizedBox(width: 4),
            DashChip(label: l10n.chipLockedShort, tone: DashChipTone.idle),
          ],
          if (hasInferred) ...[
            const SizedBox(width: 4),
            DashChip(label: l10n.chipInferred, tone: DashChipTone.warn),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final tag in tags)
                  DashChip(label: tag, tone: DashChipTone.idle),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Text(
            [
              if (tier.isNotEmpty) tier,
              if (x is num && y is num)
                'x + y = ${x.toInt()} + ${y.toStringAsFixed(1)}',
              if (headline != null && '$headline'.isNotEmpty) '$headline',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (score != null) ...[
            const SizedBox(height: 6),
            p.LinearProgressIndicator(
              value: (score.toDouble() / 100.0).clamp(0.0, 1.0),
              minHeight: 5,
            ),
          ],
        ],
      ),
      trailing: DashChip(
        label: score != null ? l10n.scorePointsNum(score) : '—',
        tone: tier.isNotEmpty ? _tierTone(tier) : DashChipTone.idle,
      ),
      builder: (_) => _MeowCatDetailSubPage(cat: cat),
    );
  }
}

class _StorageItemDetailSubPage extends StatefulWidget {
  const _StorageItemDetailSubPage({
    required this.host,
    required this.item,
    required this.demoMode,
    required this.initialDays,
    required this.initialMonth,
    required this.initialPeriod,
    required this.unpackSeries,
  });

  final Host host;
  final StorageInventoryItem item;
  final bool demoMode;
  final int initialDays;
  final String initialMonth;
  final String initialPeriod;
  final List<TrendSeries> Function(Map<String, dynamic>?) unpackSeries;

  @override
  State<_StorageItemDetailSubPage> createState() =>
      _StorageItemDetailSubPageState();
}

class _StorageItemDetailSubPageState extends State<_StorageItemDetailSubPage> {
  bool loading = false;
  String? error;
  late int _days;
  late String _period;
  late String _month;
  List<TrendSeries> series = const [];

  @override
  void initState() {
    super.initState();
    _days = widget.initialDays;
    _period = widget.initialPeriod;
    _month = widget.initialMonth;
    unawaited(_load());
  }

  Future<void> _load() async {
    if (widget.demoMode) {
      final base = (widget.item.amount ?? 400).toDouble();
      final now = DateTime.now().subtract(const Duration(hours: 36));
      setState(() {
        series = [
          TrendSeries(
            key: widget.item.icon,
            label: widget.item.name,
            icon: widget.item.icon,
            points: [
              for (var i = 0; i < 36; i++)
                () {
                  final dt = now.add(Duration(hours: i));
                  return TrendPoint(
                    value: math
                        .max(0, base - 40 + i * 1.4 + math.sin(i * 0.6) * 8)
                        .roundToDouble(),
                    time: dt,
                    label: _StatsPageState._formatDateTime(dt),
                    source: i % 5 == 0 ? '库存扫描' : '任务消耗',
                  );
                }(),
            ],
          ),
        ];
      });
      return;
    }
    final instance = widget.host.state['instance'];
    if (instance == null) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      // 严格按 protocol.py 传 item.icon（非显示名）并设 include_series: true
      final res = await widget.host.api('statistics.report', {
        'instance': instance,
        'category': 'storage',
        'days': _days.clamp(1, 365),
        'month': _month.isEmpty ? null : _month,
        'period': _period,
        'include_series': true,
        'storage_item': widget.item.icon,
      });
      if (!mounted) return;
      setState(() => series = widget.unpackSeries(requireDataMap(res)));
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final view = series.isNotEmpty
        ? buildSeriesView(
            series,
            selectedKeys: [for (final s in series) s.key],
            mode: 'line',
            bucket: 0,
          )
        : null;
    return fl.Scaffold(
      title: widget.item.name,
      isLoading: loading,
      body: Builder(
        builder: (context) => ListView(
          padding: fl.pageListPadding(context),
          children: [
            p.generateSection(
              title: l10n.storageItemOverview,
              items: [
                fl.ListItem(
                  leading: buildStatValueIcon(context, widget.item.icon, size: 22),
                  title: Text(l10n.colCategory),
                  trailing: Text(widget.item.group),
                ),
                fl.ListItem(
                  title: Text(l10n.colStock),
                  trailing: Text(
                    widget.item.amount != null
                        ? formatStatNumber(widget.item.amount!)
                        : '—',
                    style: p.AppTextStyle.headline.of(context, emphasized: true),
                  ),
                ),
                if (widget.item.status.isNotEmpty)
                  fl.ListItem(
                    title: Text(l10n.colStatus),
                    trailing: Text(widget.item.status),
                  ),
                fl.ListItem<String>.options(
                  title: Text(l10n.historyGranularity),
                  options: const ['day', 'week', 'month'],
                  value: _period,
                  textBuilder: (v) =>
                      _StatsPageState._periodLabel(l10n, v, 'storage', _days),
                  onChanged: (next) {
                    setState(() => _period = next);
                    unawaited(_load());
                  },
                ),
                if (_period == 'day')
                  fl.ListItem<int>.options(
                    title: Text(l10n.historyDays),
                    options: const [1, 7, 30, 90, 365],
                    value: _days,
                    textBuilder: (d) => l10n.nearNDays(d),
                    onChanged: (next) {
                      setState(() => _days = next);
                      unawaited(_load());
                    },
                  ),
                if (_period == 'month')
                  fl.ListItem<String>.options(
                    title: Text(l10n.statMonth),
                    options: _StatsPageState._recentMonths(),
                    value: _StatsPageState._recentMonths().contains(_month)
                        ? _month
                        : _StatsPageState._recentMonths().first,
                    textBuilder: (m) => m,
                    onChanged: (next) {
                      setState(() => _month = next);
                      unawaited(_load());
                    },
                  ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: p.Card(
                  inert: true,
                  isError: true,
                  padding: const EdgeInsets.all(12),
                  child: Text(error!),
                ),
              ),
            if (series.isNotEmpty) ...[
              TrendChartPanel(
                title: l10n.itemHistoryTitle(widget.item.name),
                multiSelect: false,
                showPicker: false,
                showSummary: false,
                series: series,
              ),
              const SizedBox(height: 12),
              if (view != null)
                StructuredStatTable(
                  title: l10n.historyRecords,
                  columns: [l10n.colTime, l10n.colAmount, l10n.colSource],
                  rows: view.mergedRows,
                ),
            ] else if (!loading && error == null)
              p.generateSection(
                items: [
                  fl.ListItem(
                    title: Text(
                      l10n.noItemHistory,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MeowCatDetailSubPage extends StatefulWidget {
  const _MeowCatDetailSubPage({required this.cat});

  final Map<String, dynamic> cat;

  @override
  State<_MeowCatDetailSubPage> createState() => _MeowCatDetailSubPageState();
}

class _MeowCatDetailSubPageState extends State<_MeowCatDetailSubPage> {
  bool _othersExpanded = false;

  static const _levelRoman = ['Ⅰ', 'Ⅱ', 'Ⅲ'];

  String _formatTalentLevel(dynamic lvl) {
    if (lvl is num) {
      final i = lvl.toInt();
      if (i >= 1 && i <= _levelRoman.length) return ' ${_levelRoman[i - 1]}';
      return ' Lv.$i';
    }
    return '';
  }

  Widget _buildAxisRow(
    BuildContext context,
    p.ColorScheme cs,
    String label,
    List<String> hits, {
    required bool special,
  }) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '$label：',
            style: p.AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          if (hits.isEmpty)
            DashChip(label: l10n.noHits, tone: DashChipTone.idle)
          else
            for (final hit in hits)
              DashChip(
                label: hit,
                tone: special ? DashChipTone.ok : DashChipTone.idle,
              ),
        ],
      ),
    );
  }

  Widget _buildRubricBlock(
    BuildContext context,
    p.ColorScheme cs,
    Map<String, dynamic> r,
  ) {
    final l10n = AppLocalizations.of(context);
    final x = r['x'];
    final y = r['y'];
    final weighted = x is! num || y is! num;
    final score = r['score'] is num ? (r['score'] as num).toDouble() : null;
    final xHits = dataList(r['xHits']).map((e) => '$e').toList();
    final yHits = dataList(r['yHits']).map((e) => '$e').toList();
    final notes = dataList(r['notes']).map((e) => '$e').toList();
    final source = dataString(r['source']);

    return DashBlock(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['label'] ?? r['key'] ?? l10n.rubricFallback}'
                  '${r['primary'] == true ? l10n.primaryRubricSuffix : ''}',
                  style: p.AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
              ),
              if (r['tier'] != null && '${r['tier']}'.isNotEmpty) ...[
                DashChip(label: '${r['tier']}', tone: DashChipTone.ok),
                const SizedBox(width: 6),
              ],
              if (!weighted)
                DashChip(
                  label: 'x+y = ${x.toInt()}+${y.toStringAsFixed(1)}',
                  tone: DashChipTone.idle,
                ),
            ],
          ),
          if (score != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: p.LinearProgressIndicator(
                    value: (score / 100.0).clamp(0.0, 1.0),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  l10n.scorePoints(score.round()),
                  style: p.AppTextStyle.headline.of(context, emphasized: true),
                ),
              ],
            ),
          ],
          _buildAxisRow(
            context,
            cs,
            '${r['xLabel'] ?? l10n.axisXFallback}',
            xHits,
            special: true,
          ),
          _buildAxisRow(
            context,
            cs,
            '${r['yLabel'] ?? l10n.axisYFallback}',
            yHits,
            special: false,
          ),
          for (final n in notes) ...[
            const SizedBox(height: 6),
            Text(
              '• $n',
              style: p.AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (source != null && source.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              l10n.rubricSource(source),
              style: p.AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final cat = widget.cat;
    final name = '${cat['cat'] ?? cat['name'] ?? l10n.meowFallbackName}';
    final tags = dataList(cat['tags']).map((e) => '$e').toList();
    final rubrics = dataRecords(cat['rubrics']).toList();
    final primary = rubrics.firstWhere(
      (r) => r['primary'] == true,
      orElse: () => rubrics.isNotEmpty ? rubrics.first : <String, dynamic>{},
    );
    final others = [
      for (final r in rubrics)
        if (!identical(r, primary)) r,
    ];
    final talents = dataRecords(cat['talents']).toList();
    final hasInferred = talents.any((t) => t['inferred'] == true);
    final advice = dataMap(cat['advice']);
    final targets = dataList(advice['targets']).map((e) => '$e').toList();

    return fl.Scaffold(
      title: name,
      body: Builder(
        builder: (context) => ListView(
          padding: fl.pageListPadding(context),
          children: [
            // 基础属性与状态标签
            DashCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (cat['level'] != null)
                        DashChip(
                          label: 'Lv.${cat['level']}',
                          tone: DashChipTone.idle,
                        ),
                      if (cat['maxed'] == true)
                        DashChip(label: l10n.chipMaxLevelFull, tone: DashChipTone.ok),
                      if (cat['fixed'] == true)
                        DashChip(label: l10n.chipLocked, tone: DashChipTone.idle),
                      for (final tag in tags)
                        DashChip(label: tag, tone: DashChipTone.idle),
                    ],
                  ),
                  if (cat['note'] != null && '${cat['note']}'.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${cat['note']}',
                      style: p.AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                  if (cat['source'] != null || cat['pointsSpent'] != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      [
                        if (cat['source'] != null)
                          l10n.sourceScreenshot('${cat['source']}'),
                        if (cat['pointsSpent'] != null)
                          l10n.pointsInvested('${cat['pointsSpent']}'),
                      ].join(' · '),
                      style: p.AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (hasInferred) ...[
              DashBlock(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: cs.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.inferredWarning,
                        style: p.AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: cs.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (advice.isNotEmpty) ...[
              DashCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashHeader(
                      icon: Icons.auto_awesome_outlined,
                      title: '${advice['headline'] ?? l10n.rerollAdviceFallback}',
                      trailing: [
                        if (advice['verdict'] != null)
                          DashChip(
                            label: '${advice['verdict']}',
                            tone: '${advice['verdict']}' == 'reroll'
                                ? DashChipTone.warn
                                : DashChipTone.ok,
                          ),
                      ],
                    ),
                    if (advice['reason'] != null &&
                        '${advice['reason']}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${advice['reason']}',
                        style: p.AppTextStyle.subheadline.of(context),
                      ),
                    ],
                    if (advice['costText'] != null &&
                        '${advice['costText']}'.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${advice['costText']}',
                        style: p.AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                    if (targets.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in targets)
                            DashChip(label: t, tone: DashChipTone.ok),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (primary.isNotEmpty) ...[
              _buildRubricBlock(context, cs, primary),
              const SizedBox(height: 12),
            ],
            if (others.isNotEmpty) ...[
              DashCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    fl.ListItem(
                      padding: EdgeInsets.zero,
                      title: Text(l10n.otherRubrics(others.length)),
                      trailing: Icon(
                        _othersExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                      ),
                      onTap: () =>
                          setState(() => _othersExpanded = !_othersExpanded),
                    ),
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 200),
                      crossFadeState: _othersExpanded
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < others.length; i++) ...[
                              _buildRubricBlock(context, cs, others[i]),
                              if (i + 1 < others.length)
                                const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (talents.isNotEmpty)
              p.generateSection(
                title: l10n.talentsTitle(talents.length),
                items: [
                  for (final t in talents)
                    fl.ListItem(
                      leading: t['kind'] == 'special'
                          ? Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                              color: cs.primary,
                            )
                          : null,
                      title: Text(
                        '${t['name'] ?? ''}${_formatTalentLevel(t['level'])}',
                        style: t['kind'] == 'special'
                            ? TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              )
                            : null,
                      ),
                      trailing: t['inferred'] == true
                          ? DashChip(
                              label: l10n.chipInferredShort,
                              tone: DashChipTone.warn,
                            )
                          : null,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
