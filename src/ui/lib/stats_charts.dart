import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:prism_ui/shapes/shapes.dart' show MaterialShapes;

import 'app_font.dart';
import 'l10n.dart';
import 'dashboard_kit.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'widgets.dart' show copyTextToClipboard;
import 'press_buttons.dart';

/// 单条趋势曲线的点位（对齐 WebUI `StatPoint`）。
/// Single trend data point aligned with WebUI `StatPoint`.
class TrendPoint {
  const TrendPoint({
    required this.value,
    this.time,
    this.label = '',
    this.source = '',
  });

  final double value;
  final DateTime? time;
  final String label;
  final String source;
}

/// 单条趋势曲线模型（对齐 WebUI `StatSeries`）。
/// Trend series model aligned with WebUI `StatSeries`.
class TrendSeries {
  const TrendSeries({
    required this.key,
    required this.label,
    required this.points,
    this.icon,
  });

  final String key;
  final String label;
  final List<TrendPoint> points;
  final String? icon;
}

/// 聚合后的开高低收（OHLC）采样桶。
/// Aggregated OHLC bucket for line and candlestick rendering.
class OhlcBucket {
  const OhlcBucket({
    required this.timeLabel,
    required this.timeMs,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.source,
  });

  final String timeLabel;
  final int timeMs;
  final double open;
  final double high;
  final double low;
  final double close;
  final String source;
}

/// 单个系列在当前窗口与采样粒度下的计算视图。
/// Computed series view for the active time window and sampling bucket.
class SeriesComputedData {
  const SeriesComputedData({
    required this.series,
    required this.color,
    required this.points,
    required this.buckets,
    required this.latest,
    required this.change,
    required this.minimum,
    required this.maximum,
    required this.average,
  });

  final TrendSeries series;
  final Color color;
  final List<TrendPoint> points;
  final List<OhlcBucket> buckets;
  final double? latest;
  final double change;
  final double minimum;
  final double maximum;
  final double average;
}

/// 图表与原始记录表共用的视图结果（对齐 WebUI `buildSeriesView`）。
/// Shared chart and raw-table view aligned with WebUI `buildSeriesView`.
class SeriesViewResult {
  const SeriesViewResult({
    required this.selectedSeries,
    required this.seriesData,
    required this.isSingle,
    required this.effectiveBucket,
    required this.mergedRows,
  });

  final List<TrendSeries> selectedSeries;
  final List<SeriesComputedData> seriesData;
  final bool isSingle;
  final int effectiveBucket;
  final List<List<dynamic>> mergedRows;
}

const Map<String, Color> _resourcePalette = {
  'oil': Color(0xFF10B981),
  'Oil': Color(0xFF10B981),
  'coin': Color(0xFFF59E0B),
  'Coin': Color(0xFFF59E0B),
  'cube': Color(0xFF0EA5E9),
  'Cube': Color(0xFF0EA5E9),
  'gem': Color(0xFFF43F5E),
  'Gem': Color(0xFFF43F5E),
  'pt': Color(0xFF8B5CF6),
  'Pt': Color(0xFF8B5CF6),
  'core': Color(0xFF06B6D4),
  'Core': Color(0xFF06B6D4),
  'medal': Color(0xFFE11D48),
  'Medal': Color(0xFFE11D48),
  'merit': Color(0xFFD97706),
  'Merit': Color(0xFFD97706),
  'guild_coin': Color(0xFF64748B),
  'GuildCoin': Color(0xFF64748B),
  'ap': Color(0xFF3B82F6),
  'ActionPoint': Color(0xFF3B82F6),
  'asset': Color(0xFF84CC16),
  'distance': Color(0xFF2563EB),
  'yellow_coins': Color(0xFFEAB308),
  'YellowCoin': Color(0xFFEAB308),
  'purple_coins': Color(0xFFA855F7),
  'PurpleCoin': Color(0xFFA855F7),
};

const List<Color> _defaultPalette = [
  Color(0xFF159B88),
  Color(0xFFF59E0B),
  Color(0xFF0EA5E9),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFF10B981),
  Color(0xFFF97316),
  Color(0xFF6366F1),
  Color(0xFF14B8A6),
];

/// 根据资源键或下标解析系列颜色（对齐 WebUI `getSeriesColor`）。
/// Resolves a series color by resource key or palette index.
Color seriesColorFor(String key, int index) {
  return _resourcePalette[key] ??
      _resourcePalette[key.toLowerCase()] ??
      _defaultPalette[index % _defaultPalette.length];
}

const Map<String, String> _resourceAssetMap = {
  'Oil': 'assets/resources/oil.webp',
  'oil': 'assets/resources/oil.webp',
  '石油': 'assets/resources/oil.webp',
  'Coin': 'assets/resources/gold.webp',
  'coin': 'assets/resources/gold.webp',
  '物资': 'assets/resources/gold.webp',
  'Gem': 'assets/resources/diamond.webp',
  'gem': 'assets/resources/diamond.webp',
  '钻石': 'assets/resources/diamond.webp',
  'Cube': 'assets/resources/cube.webp',
  'cube': 'assets/resources/cube.webp',
  '魔方': 'assets/resources/cube.webp',
  '心智魔方': 'assets/resources/cube.webp',
  'Pt': 'assets/resources/pt.webp',
  'pt': 'assets/resources/pt.webp',
  'PT': 'assets/resources/pt.webp',
  '活动 PT': 'assets/resources/pt.webp',
  'ActionPoint': 'assets/resources/action_asset.webp',
  'ap': 'assets/resources/guild_coin.webp',
  'asset': 'assets/resources/action_asset.webp',
  '行动力': 'assets/resources/guild_coin.webp',
  '行动力资产': 'assets/resources/action_asset.webp',
  'YellowCoin': 'assets/resources/supply_token.webp',
  'yellow_coins': 'assets/resources/supply_token.webp',
  '作战补给凭证': 'assets/resources/supply_token.webp',
  'PurpleCoin': 'assets/resources/special_token.webp',
  'purple_coins': 'assets/resources/special_token.webp',
  '特别兑换凭证': 'assets/resources/special_token.webp',
  'Core': 'assets/resources/core_data.webp',
  'core': 'assets/resources/core_data.webp',
  '核心': 'assets/resources/core_data.webp',
  '核心数据': 'assets/resources/core_data.webp',
  'Medal': 'assets/resources/honor_medal.webp',
  'medal': 'assets/resources/honor_medal.webp',
  '勋章': 'assets/resources/honor_medal.webp',
  '荣誉勋章': 'assets/resources/honor_medal.webp',
  '完成委托': 'assets/resources/honor_medal.webp',
  'Merit': 'assets/resources/merit.webp',
  'merit': 'assets/resources/merit.webp',
  '功勋': 'assets/resources/merit.webp',
  'GuildCoin': 'assets/resources/guild_coin.webp',
  'guild_coin': 'assets/resources/guild_coin.webp',
  '舰团币': 'assets/resources/stamina.webp',
  '舰队币': 'assets/resources/stamina.webp',
  'Chip': 'assets/resources/cognitive_chips.webp',
  'CognitiveChips': 'assets/resources/cognitive_chips.webp',
  '心智单元': 'assets/resources/cognitive_chips.webp',
  'Stamina': 'assets/resources/stamina.webp',
};

/// 按资源键或中文标签解析本地资源 `.webp` 资产路径。
/// Resolves local resource `.webp` asset paths by resource key or label.
String? resourceWebpIcon(String keyOrLabel) {
  final trimmed = keyOrLabel.trim();
  if (trimmed.isEmpty) return null;
  if (_resourceAssetMap.containsKey(trimmed)) return _resourceAssetMap[trimmed];
  for (final entry in _resourceAssetMap.entries) {
    if (trimmed.contains(entry.key) || entry.key.contains(trimmed)) {
      return entry.value;
    }
  }
  return null;
}

/// 将表格单元格或前缀图标渲染为统一尺寸的紧凑图标微件（兼容资源 `.webp` 与模板前缀）。
/// Renders a compact icon widget for resource assets or template-prefixed values.
Widget? buildStatValueIcon(
  BuildContext context,
  String rawValue, {
  double size = 20,
}) {
  final cs = p.Theme.of(context).colorScheme;
  if (rawValue.startsWith('research:')) {
    return ShapeBadge(
      shape: MaterialShapes.cookie6Sided,
      color: cs.primaryContainer,
      size: size,
      child: Icon(Icons.science_outlined, size: size * 0.6, color: cs.primary),
    );
  }
  if (rawValue.startsWith('opsi:')) {
    return ShapeBadge(
      shape: MaterialShapes.clover4Leaf,
      color: cs.secondaryContainer,
      size: size,
      child: Icon(Icons.explore_outlined, size: size * 0.6, color: cs.secondary),
    );
  }
  if (rawValue.startsWith('storage:')) {
    return ShapeBadge(
      shape: MaterialShapes.circle,
      color: cs.tertiaryContainer,
      size: size,
      child: Icon(Icons.inventory_2_outlined, size: size * 0.58, color: cs.tertiary),
    );
  }
  if (rawValue.startsWith('equipment:')) {
    return ShapeBadge(
      shape: MaterialShapes.cookie12Sided,
      color: cs.primaryContainer,
      size: size,
      child: Icon(Icons.build_outlined, size: size * 0.58, color: cs.primary),
    );
  }
  final asset = resourceWebpIcon(rawValue);
  if (asset == null) return null;
  return Image.asset(
    asset,
    width: size,
    height: size,
    errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
  );
}

/// 格式化统计数值（千分位 + 至多 2 位小数）。
/// Formats a statistic number with grouping separators and up to 2 decimals.
String formatStatNumber(num value) {
  if (!value.isFinite) return '—';
  final negative = value < 0;
  final abs = value.abs();
  final raw = abs is int || (abs - abs.roundToDouble()).abs() < 1e-6
      ? abs.round().toString()
      : abs.toStringAsFixed(2);
  final parts = raw.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  final out = parts.length > 1 ? '$buf.${parts[1]}' : '$buf';
  return negative ? '-$out' : out;
}

/// 格式化带正负号的数值。
/// Formats a signed statistic delta value.
String formatStatSigned(num value) {
  if (!value.isFinite) return '—';
  if (value > 0) return '+${formatStatNumber(value)}';
  return formatStatNumber(value);
}

/// 转义单个 CSV 单元格并防御表格公式注入（对齐 WebUI `downloadCsv`）。
/// Escapes a CSV cell and neutralizes spreadsheet formula injection.
String csvEscapeCell(dynamic value) {
  if (value == null) return '""';
  var text = '$value';
  if (value is String && RegExp(r'^[=+\-@\t\r]').hasMatch(text)) {
    text = "'$text";
  }
  return '"${text.replaceAll('"', '""')}"';
}

/// 生成带 UTF-8 BOM 与 CRLF 行尾的安全 CSV 文本。
/// Builds formula-safe CSV text with UTF-8 BOM and CRLF line endings.
String buildCsvText(List<List<dynamic>> rows) {
  final lines = [
    for (final row in rows) row.map(csvEscapeCell).join(','),
  ];
  return '\uFEFF${lines.join('\r\n')}';
}

DateTime? _parseStatTime(TrendPoint point) {
  if (point.time != null) return point.time;
  final raw = point.label.trim();
  if (raw.isEmpty) return null;
  final iso = raw.replaceFirst(' ', 'T');
  return DateTime.tryParse(iso);
}

String _formatBucketClock(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm:00';
}

String _normalizeRangeBound(String raw, {required bool isEnd}) {
  final t = raw.trim().replaceFirst(' ', 'T');
  if (t.isEmpty) return '';
  if (!isEnd) return t;
  // 仅日期延展到当日最后一毫秒；精确到分钟延展到 :59.999，保证闭区间语义。
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) {
    return '${t}T23:59:59.999';
  }
  if (RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$').hasMatch(t)) {
    return '$t:59.999';
  }
  if (RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$').hasMatch(t)) {
    return '$t.999';
  }
  return t;
}

bool _matchesRange(TrendPoint point, String from, String to) {
  if (from.isEmpty && to.isEmpty) return true;
  var normalized = point.label.trim().replaceFirst(' ', 'T');
  if (normalized.isEmpty && point.time != null) {
    normalized = _formatBucketClock(point.time!).replaceFirst(' ', 'T');
  }
  if (normalized.isEmpty) return true;
  final startBound = _normalizeRangeBound(from, isEnd: false);
  final endBound = _normalizeRangeBound(to, isEnd: true);
  if (startBound.isNotEmpty && normalized.compareTo(startBound) < 0) {
    return false;
  }
  if (endBound.isNotEmpty && normalized.compareTo(endBound) > 0) {
    return false;
  }
  return true;
}

/// 按分钟粒度将点位聚合成开高低收桶（对齐 WebUI `aggregatePoints`）。
/// Aggregates points into OHLC buckets by minute granularity.
List<OhlcBucket> aggregateStatPoints(List<TrendPoint> points, int minutes) {
  if (points.isEmpty) return const [];
  final buckets = <String, _MutableBucket>{};
  for (var i = 0; i < points.length; i++) {
    final pt = points[i];
    if (!pt.value.isFinite) continue;
    final parsed = _parseStatTime(pt);
    String key;
    String label;
    int timeMs;
    if (minutes == 0 || parsed == null) {
      key = '$i';
      label = pt.label.isNotEmpty ? pt.label : '#${i + 1}';
      timeMs = parsed?.millisecondsSinceEpoch ?? i;
    } else {
      final bucketDt = minutes == 1440
          ? DateTime(parsed.year, parsed.month, parsed.day)
          : DateTime(
              parsed.year,
              parsed.month,
              parsed.day,
              parsed.hour,
              (parsed.minute ~/ minutes) * minutes,
            );
      timeMs = bucketDt.millisecondsSinceEpoch;
      key = '$timeMs';
      label = _formatBucketClock(bucketDt);
    }
    final existing = buckets[key];
    if (existing != null) {
      existing.close = pt.value;
      existing.low = math.min(existing.low, pt.value);
      existing.high = math.max(existing.high, pt.value);
      if (existing.source.isEmpty && pt.source.isNotEmpty) {
        existing.source = pt.source;
      }
    } else {
      buckets[key] = _MutableBucket(
        timeLabel: label,
        timeMs: timeMs,
        open: pt.value,
        high: pt.value,
        low: pt.value,
        close: pt.value,
        source: pt.source,
      );
    }
  }
  return [
    for (final b in buckets.values)
      OhlcBucket(
        timeLabel: b.timeLabel,
        timeMs: b.timeMs,
        open: b.open,
        high: b.high,
        low: b.low,
        close: b.close,
        source: b.source,
      ),
  ];
}

class _MutableBucket {
  _MutableBucket({
    required this.timeLabel,
    required this.timeMs,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.source,
  });

  final String timeLabel;
  final int timeMs;
  final double open;
  double high;
  double low;
  double close;
  String source;
}

/// 算出图表与原始记录表共用的视图（对齐 WebUI `buildSeriesView`）。
/// Builds the unified view consumed by both charts and raw-record tables.
SeriesViewResult buildSeriesView(
  List<TrendSeries> series, {
  required List<String> selectedKeys,
  required String mode,
  required int bucket,
  String from = '',
  String to = '',
}) {
  final valid = [
    for (final k in selectedKeys)
      if (series.any((s) => s.key == k)) k,
  ];
  final keys = valid.isNotEmpty
      ? valid
      : [
          if (series.any((s) => s.points.isNotEmpty))
            series.firstWhere((s) => s.points.isNotEmpty).key
          else if (series.isNotEmpty)
            series.first.key,
        ];

  final selectedSeries = [
    for (final k in keys) series.firstWhere((s) => s.key == k),
  ];
  final isSingle = selectedSeries.length == 1;
  // K 线模式不允许粒度 0（单点无振幅），自动提升为 60 分钟。
  final effectiveBucket = mode == 'candlestick' && bucket == 0 ? 60 : bucket;

  final seriesData = <SeriesComputedData>[];
  for (final s in selectedSeries) {
    final idx = series.indexOf(s);
    final pts = [
      for (final pt in s.points)
        if (_matchesRange(pt, from, to)) pt,
    ];
    final buckets = aggregateStatPoints(pts, effectiveBucket);
    final vals = [for (final pt in pts) pt.value];
    final latest = vals.isNotEmpty ? vals.last : null;
    final change = vals.length >= 2 ? vals.last - vals.first : 0.0;
    final minVal = vals.isNotEmpty ? vals.reduce(math.min) : 0.0;
    final maxVal = vals.isNotEmpty ? vals.reduce(math.max) : 0.0;
    final avgVal =
        vals.isNotEmpty ? vals.reduce((a, b) => a + b) / vals.length : 0.0;
    seriesData.add(
      SeriesComputedData(
        series: s,
        color: seriesColorFor(s.key, idx < 0 ? 0 : idx),
        points: pts,
        buckets: buckets,
        latest: latest,
        change: change,
        minimum: minVal,
        maximum: maxVal,
        average: avgVal,
      ),
    );
  }

  final List<List<dynamic>> mergedRows;
  if (isSingle && seriesData.isNotEmpty) {
    mergedRows = [
      for (final pt in seriesData.first.points.reversed)
        [
          pt.label.isNotEmpty ? pt.label : '—',
          pt.value,
          pt.source.isNotEmpty ? pt.source : '—',
        ],
    ];
  } else {
    final timeMap = <String, ({Map<String, double> values, String source})>{};
    for (final d in seriesData) {
      for (final pt in d.points) {
        final t = pt.label.isNotEmpty ? pt.label : '—';
        final existing = timeMap[t];
        if (existing != null) {
          existing.values[d.series.key] = pt.value;
          if (existing.source.isEmpty && pt.source.isNotEmpty) {
            timeMap[t] = (values: existing.values, source: pt.source);
          }
        } else {
          timeMap[t] = (values: {d.series.key: pt.value}, source: pt.source);
        }
      }
    }
    final sortedTimes = timeMap.keys.toList()..sort((a, b) => b.compareTo(a));
    mergedRows = [
      for (final t in sortedTimes)
        [
          t,
          for (final d in seriesData)
            timeMap[t]!.values[d.series.key] ?? '—',
          timeMap[t]!.source.isNotEmpty ? timeMap[t]!.source : '—',
        ],
    ];
  }

  return SeriesViewResult(
    selectedSeries: selectedSeries,
    seriesData: seriesData,
    isSingle: isSingle,
    effectiveBucket: effectiveBucket,
    mergedRows: mergedRows,
  );
}

/// 对齐 WebUI `StatisticsChart`：支持多系列芯片选取、折线 / K 线(OHLC) / 涨跌曲线(`stackedRise`)、
/// 双 Y 轴切换、零基线、采样粒度、时间区间筛选、触摸十字准线与全屏放大。
/// Unified chart panel matching WebUI `StatisticsChart` built with `DashCard`/`fl_ui`/`prism_ui`.
class TrendChartPanel extends StatefulWidget {
  const TrendChartPanel({
    super.key,
    required this.title,
    required this.series,
    this.initialSelectedKeys = const [],
    this.multiSelect = true,
    this.category = 'resources',
    this.showPicker = true,
    this.showSummary = true,
    this.initialMode = 'line',
    this.initialBucket = 60,
    this.initialZeroBase = false,
    this.initialAxisMode = 'separate',
    this.initialFrom = '',
    this.initialTo = '',
    this.expanded = false,
    this.onSelectionChanged,
    this.onRangeChanged,
  });

  final String title;
  final List<TrendSeries> series;
  final List<String> initialSelectedKeys;
  final bool multiSelect;
  final String category;
  final bool showPicker;
  final bool showSummary;
  final String initialMode; // line | candlestick | stackedRise
  final int initialBucket; // 0 | 5 | 60 | 1440
  final bool initialZeroBase;
  final String initialAxisMode; // separate | unified
  final String initialFrom;
  final String initialTo;
  final bool expanded;
  final ValueChanged<List<String>>? onSelectionChanged;
  final void Function(String from, String to)? onRangeChanged;

  @override
  State<TrendChartPanel> createState() => _TrendChartPanelState();
}

class _TrendChartPanelState extends State<TrendChartPanel> {
  late List<String> _selected;
  final Set<String> _hiddenCurves = {};
  late String _chartMode; // line | candlestick | stackedRise
  late int _bucketMinutes; // 0 | 5 | 60 | 1440
  late String _axisMode; // separate | unified
  late bool _zeroBase;
  bool _compactMetrics = false;
  late String _from;
  late String _to;
  int? _scrubTimeMs;

  @override
  void initState() {
    super.initState();
    _chartMode = widget.initialMode;
    _bucketMinutes = _chartMode == 'candlestick' && widget.initialBucket == 0
        ? 60
        : widget.initialBucket;
    _axisMode = widget.initialAxisMode;
    _zeroBase = widget.initialZeroBase;
    _from = widget.initialFrom;
    _to = widget.initialTo;
    _selected = _resolveInitialSelection();
  }

  @override
  void didUpdateWidget(covariant TrendChartPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMode != oldWidget.initialMode) {
      _chartMode = widget.initialMode;
      if (_chartMode == 'candlestick' && _bucketMinutes == 0) {
        _bucketMinutes = 60;
      }
      _scrubTimeMs = null;
    }
    if (widget.initialFrom != oldWidget.initialFrom ||
        widget.initialTo != oldWidget.initialTo) {
      _from = widget.initialFrom;
      _to = widget.initialTo;
      _scrubTimeMs = null;
    }
    final validKeys = {for (final s in widget.series) s.key};
    _selected = _selected.where(validKeys.contains).toList();
    if (_selected.isEmpty && widget.series.isNotEmpty) {
      _selected = _resolveInitialSelection();
    }
    _hiddenCurves.removeWhere((k) => !validKeys.contains(k));
  }

  List<String> _resolveInitialSelection() {
    if (widget.series.isEmpty) return const [];
    if (widget.initialSelectedKeys.isNotEmpty) {
      final valid = [
        for (final k in widget.initialSelectedKeys)
          if (widget.series.any((s) => s.key == k)) k,
      ];
      if (valid.isNotEmpty) return valid;
    }
    final active = widget.series.firstWhere(
      (s) => s.points.isNotEmpty,
      orElse: () => widget.series.first,
    );
    return [active.key];
  }

  void _toggleSeries(String key) {
    setState(() {
      _scrubTimeMs = null;
      if (!widget.multiSelect) {
        _selected = [key];
      } else if (_selected.contains(key)) {
        if (_selected.length > 1) _selected.remove(key);
      } else {
        _selected.add(key);
      }
      _hiddenCurves.remove(key);
    });
    widget.onSelectionChanged?.call(_selected);
  }

  void _selectOnly(String key) {
    setState(() {
      _scrubTimeMs = null;
      _selected = [key];
      _hiddenCurves.clear();
    });
    widget.onSelectionChanged?.call(_selected);
  }

  void _setAsPrimary(String key) {
    setState(() {
      _scrubTimeMs = null;
      _selected = [key, for (final k in _selected) if (k != key) k];
    });
    widget.onSelectionChanged?.call(_selected);
  }

  Future<void> _editRangeBound({required bool isStart}) async {
    final current = isStart ? _from : _to;
    final value = await p.showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: p.InputDialog(
        title: isStart ? AppLocalizations.of(context).setStartTime : AppLocalizations.of(context).setEndTime,
        value: current,
        hintText: 'YYYY-MM-DD HH:MM',
        resetValue: '',
      ),
    );
    if (value == null || !mounted) return;
    setState(() {
      _scrubTimeMs = null;
      if (isStart) {
        _from = value.trim();
      } else {
        _to = value.trim();
      }
    });
    widget.onRangeChanged?.call(_from, _to);
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      p.CardPageRoute<void>(
        builder: (_) => fl.Scaffold(
          title: widget.title,
          body: Builder(
            builder: (ctx) => ListView(
              padding: fl.pageListPadding(ctx),
              children: [
                TrendChartPanel(
                  title: widget.title,
                  series: widget.series,
                  initialSelectedKeys: _selected,
                  multiSelect: widget.multiSelect,
                  category: widget.category,
                  showPicker: widget.showPicker,
                  showSummary: widget.showSummary,
                  initialMode: _chartMode,
                  initialBucket: _bucketMinutes,
                  initialZeroBase: _zeroBase,
                  initialAxisMode: _axisMode,
                  initialFrom: _from,
                  initialTo: _to,
                  expanded: true,
                  onSelectionChanged: widget.onSelectionChanged,
                  onRangeChanged: widget.onRangeChanged,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<({int timeMs, String timeLabel})> _buildTimeline(
    List<SeriesComputedData> shownData,
  ) {
    final byTime = <int, String>{};
    for (final d in shownData) {
      for (final b in d.buckets) {
        byTime.putIfAbsent(b.timeMs, () => b.timeLabel);
      }
    }
    final keys = byTime.keys.toList()..sort();
    return [for (final k in keys) (timeMs: k, timeLabel: byTime[k]!)];
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final view = buildSeriesView(
      widget.series,
      selectedKeys: _selected,
      mode: _chartMode,
      bucket: _bucketMinutes,
      from: _from,
      to: _to,
    );
    final shownData = [
      for (final d in view.seriesData)
        if (!_hiddenCurves.contains(d.series.key)) d,
    ];
    final timeline = _buildTimeline(shownData);
    final hasPoints = timeline.isNotEmpty;
    final isCandlestick = _chartMode == 'candlestick';
    final hasInvalidRange =
        _from.isNotEmpty &&
        _to.isNotEmpty &&
        _normalizeRangeBound(_from, isEnd: false)
                .compareTo(_normalizeRangeBound(_to, isEnd: true)) >
            0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showPicker && widget.series.length > 1)
          DashCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashHeader(
                  icon: Icons.tune_rounded,
                  title: AppLocalizations.of(context).metricSelect,
                  trailing: [
                    if (widget.multiSelect && _selected.length > 1)
                      AppTextButton(
                        onPressed: () => _selectOnly(_selected.first),
                        child: Text(AppLocalizations.of(context).onlyFirstItem),
                      ),
                    if (widget.multiSelect &&
                        _selected.length <
                            widget.series
                                .where((s) => s.points.isNotEmpty)
                                .length)
                      AppTextButton(
                        onPressed: () {
                          setState(() {
                            _scrubTimeMs = null;
                            _selected = [
                              for (final s in widget.series)
                                if (s.points.isNotEmpty) s.key,
                            ];
                            _hiddenCurves.clear();
                          });
                          widget.onSelectionChanged?.call(_selected);
                        },
                        child: Text(AppLocalizations.of(context).selectAll),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < widget.series.length; i++)
                      _buildSeriesChip(context, widget.series[i], i, view, isCandlestick),
                  ],
                ),
              ],
            ),
          ),
        if (widget.showPicker && widget.series.length > 1)
          const SizedBox(height: 12),
        if (widget.showSummary && view.seriesData.isNotEmpty) ...[
          if (view.isSingle)
            _buildSingleKpiCard(context, cs, view.seriesData.first)
          else
            _buildMultiKpiCard(context, cs, view.seriesData, shownData, isCandlestick),
          const SizedBox(height: 12),
        ],
        // 图表画布卡片（使用统一 DashCard + DashHeader + 交互十字准线）
        DashCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashHeader(
                icon: Icons.show_chart_rounded,
                title: widget.title,
                trailing: [
                  if (!widget.expanded)
                    AppIconButton(
                      tooltip: AppLocalizations.of(context).fullscreenView,
                      onPressed: _openFullscreen,
                      icon: const Icon(Icons.open_in_full_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (shownData.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      for (final d in shownData)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 10,
                              height: 3,
                              decoration: ShapeDecoration(
                                color: d.color,
                                shape: p.AppShape.full,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              d.series.label,
                              style: p.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              if (_scrubTimeMs != null && hasPoints)
                _buildCrosshairReadout(
                  context,
                  cs,
                  shownData,
                  timeline,
                  isCandlestick,
                ),
              if (!hasPoints)
                SizedBox(
                  height: widget.expanded ? 280 : 180,
                  child: Center(
                    child: Text(
                      AppLocalizations.of(context).noSampleData,
                      style: p.AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final chartHeight = widget.expanded ? 340.0 : 220.0;
                    void updateScrub(Offset localPos) {
                      if (timeline.isEmpty) return;
                      const leftPad = 48.0;
                      final rightPad =
                          (!view.isSingle &&
                              _axisMode == 'separate' &&
                              shownData.length >= 2)
                          ? 46.0
                          : 12.0;
                      final plotW = math.max(
                        10.0,
                        constraints.maxWidth - leftPad - rightPad,
                      );
                      final ratio = ((localPos.dx - leftPad) / plotW).clamp(
                        0.0,
                        1.0,
                      );
                      int nextTimeMs;
                      if (isCandlestick || timeline.length == 1) {
                        final idx =
                            (ratio * math.max(0, timeline.length - 1)).round();
                        nextTimeMs = timeline[idx].timeMs;
                      } else {
                        final minT = timeline.first.timeMs;
                        final maxT = timeline.last.timeMs;
                        final targetT = minT + ratio * (maxT - minT);
                        var best = timeline.first.timeMs;
                        var bestDist = (best - targetT).abs();
                        for (final entry in timeline) {
                          final dist = (entry.timeMs - targetT).abs();
                          if (dist < bestDist) {
                            bestDist = dist;
                            best = entry.timeMs;
                          }
                        }
                        nextTimeMs = best;
                      }
                      if (_scrubTimeMs != nextTimeMs) {
                        setState(() => _scrubTimeMs = nextTimeMs);
                      }
                    }

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => updateScrub(d.localPosition),
                      onDoubleTap: () => setState(() => _scrubTimeMs = null),
                      onHorizontalDragStart: (d) =>
                          updateScrub(d.localPosition),
                      onHorizontalDragUpdate: (d) =>
                          updateScrub(d.localPosition),
                      child: SizedBox(
                        height: chartHeight,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _WebUiChartPainter(
                            seriesData: shownData,
                            timeline: timeline,
                            chartMode: _chartMode,
                            axisMode: _axisMode,
                            zeroBase: _zeroBase,
                            isSingle: view.isSingle,
                            scrubTimeMs: _scrubTimeMs,
                            textColor: cs.onSurfaceVariant,
                            gridColor: cs.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                            crosshairColor: cs.primary,
                            riseColor: const Color(0xFFE05252),
                            fallColor: const Color(0xFF2EA043),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              if (hasInvalidRange)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: DashBlock(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      AppLocalizations.of(context).startAfterEndError,
                      style: p.AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .copyWith(color: cs.error),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                AppLocalizations.of(context).chartHint,
                style: p.AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // 图表控制项（对齐 WebUI chart-controls.tsx：仅 line / candlestick / stackedRise）
        p.generateSection(
          items: [
            fl.ListItem<String>.options(
              title: Text(AppLocalizations.of(context).chartType),
              options: const ['line', 'candlestick', 'stackedRise'],
              value: _chartMode,
              textBuilder: (v) => switch (v) {
                'candlestick' => view.isSingle ? AppLocalizations.of(context).candlestickOHLC : AppLocalizations.of(context).candlestickPlusLine,
                'stackedRise' => AppLocalizations.of(context).coloredRise,
                _ => AppLocalizations.of(context).lineChart,
              },
              onChanged: (next) => setState(() {
                _scrubTimeMs = null;
                _chartMode = next;
                if (next == 'candlestick' && _bucketMinutes == 0) {
                  _bucketMinutes = 60;
                }
              }),
            ),
            if (!view.isSingle)
              fl.ListItem<String>.options(
                title: Text(AppLocalizations.of(context).yAxisMode),
                options: const ['separate', 'unified'],
                value: _axisMode,
                textBuilder: (v) => v == 'unified' ? AppLocalizations.of(context).unifiedAxis : AppLocalizations.of(context).dualAxis,
                onChanged: (next) => setState(() => _axisMode = next),
              ),
            fl.ListItem<int>.options(
              title: Text(AppLocalizations.of(context).sampleGranularity),
              options: isCandlestick
                  ? const [5, 60, 1440]
                  : const [0, 5, 60, 1440],
              value: view.effectiveBucket,
              textBuilder: (v) => switch (v) {
                0 => AppLocalizations.of(context).perRecord,
                5 => AppLocalizations.of(context).fiveMinutes,
                1440 => AppLocalizations.of(context).oneDay,
                _ => AppLocalizations.of(context).oneHour,
              },
              onChanged: (next) => setState(() {
                _scrubTimeMs = null;
                _bucketMinutes = next;
              }),
            ),
            fl.ListItem.toggle(
              title: Text(AppLocalizations.of(context).yAxisFromZero),
              value: _zeroBase,
              onChanged: (next) => setState(() => _zeroBase = next),
            ),
            fl.ListItem(
              title: Text(AppLocalizations.of(context).timeRangeFilter),
              subtitle: Text(
                (_from.isEmpty && _to.isEmpty)
                    ? AppLocalizations.of(context).allTime
                    : '${_from.isEmpty ? AppLocalizations.of(context).earliest : _from} ~ ${_to.isEmpty ? AppLocalizations.of(context).latest : _to}',
              ),
              trailing: p.PopupAnchor(
                targetBuilder: (open) => AppTextButton(
                  onPressed: open,
                  child: Text(AppLocalizations.of(context).adjust),
                ),
                popupBuilder: (_) => p.PopupMenu(
                  items: [
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).setStartTime,
                      onPressed: () => _editRangeBound(isStart: true),
                    ),
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).setEndTime,
                      onPressed: () => _editRangeBound(isStart: false),
                    ),
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).allTime,
                      onPressed: () {
                        setState(() {
                          _scrubTimeMs = null;
                          _from = '';
                          _to = '';
                        });
                        widget.onRangeChanged?.call('', '');
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSeriesChip(
    BuildContext context,
    TrendSeries item,
    int index,
    SeriesViewResult view,
    bool isCandlestick,
  ) {
    final active = _selected.contains(item.key);
    final empty = item.points.isEmpty;
    final selectedIdx = _selected.indexOf(item.key);
    final isCandlePrimary =
        active && isCandlestick && !view.isSingle && selectedIdx == 0;
    final isOverlayLine =
        active && isCandlestick && !view.isSingle && selectedIdx > 0;
    final suffix = isCandlePrimary
        ? AppLocalizations.of(context).mainCandleSuffix
        : isOverlayLine
        ? AppLocalizations.of(context).overlaySuffix
        : empty
        ? AppLocalizations.of(context).noDataSuffix
        : '';

    return GestureDetector(
      onLongPress: empty ? null : () => _selectOnly(item.key),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          p.Chip(
            label: '${item.label}$suffix',
            selected: active,
            onPressed: empty ? null : () => _toggleSeries(item.key),
          ),
          if (isOverlayLine) ...[
            const SizedBox(width: 4),
            AppTextButton(
              onPressed: () => _setAsPrimary(item.key),
              child: Text(AppLocalizations.of(context).setAsMainCandle),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSingleKpiCard(
    BuildContext context,
    p.ColorScheme cs,
    SeriesComputedData d,
  ) {
    final hasData = d.points.isNotEmpty;
    final items = [
      (AppLocalizations.of(context).latestValue, d.latest != null ? formatStatNumber(d.latest!) : '—', null),
      (
        AppLocalizations.of(context).rangeChange,
        hasData ? formatStatSigned(d.change) : '—',
        !hasData
            ? null
            : d.change > 0
            ? const Color(0xFF1A7F37)
            : d.change < 0
            ? const Color(0xFFC94A38)
            : null,
      ),
      (AppLocalizations.of(context).maxValue, hasData ? formatStatNumber(d.maximum) : '—', null),
      (AppLocalizations.of(context).minValue, hasData ? formatStatNumber(d.minimum) : '—', null),
      (AppLocalizations.of(context).avgValue, hasData ? formatStatNumber(d.average) : '—', null),
      (AppLocalizations.of(context).rawRecords, '${d.points.length}', null),
    ];

    return DashCard(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 520 ? 3 : 2;
          const spacing = 8.0;
          final tileW = (constraints.maxWidth - spacing * (cols - 1)) / cols;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final item in items)
                SizedBox(
                  width: tileW,
                  child: DashBlock(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.$1,
                          style: p.AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: p.AppTextStyle.headline
                              .of(context, emphasized: true)
                              .copyWith(color: item.$3),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMultiKpiCard(
    BuildContext context,
    p.ColorScheme cs,
    List<SeriesComputedData> seriesData,
    List<SeriesComputedData> shownData,
    bool isCandlestick,
  ) {
    return DashCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashHeader(
            icon: Icons.analytics_outlined,
            title: AppLocalizations.of(context).multiCompare(seriesData.length),
            trailing: [
              AppTextButton(
                onPressed: () =>
                    setState(() => _compactMetrics = !_compactMetrics),
                child: Text(_compactMetrics ? AppLocalizations.of(context).cardView : AppLocalizations.of(context).compactRows),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_compactMetrics)
            for (var i = 0; i < seriesData.length; i++) ...[
              _buildCompactMetricRow(
                context,
                cs,
                seriesData[i],
                isCandlestick && i == 0,
                seriesData.length > 1 &&
                    (_hiddenCurves.contains(seriesData[i].series.key) ||
                        shownData.length > 1),
              ),
              if (i + 1 < seriesData.length) const SizedBox(height: 6),
            ]
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 520 ? 3 : 2;
                const spacing = 8.0;
                final cardW =
                    (constraints.maxWidth - spacing * (cols - 1)) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (var i = 0; i < seriesData.length; i++)
                      SizedBox(
                        width: cardW,
                        child: _buildExpandedMetricBlock(
                          context,
                          cs,
                          seriesData[i],
                          isCandlestick && i == 0,
                          seriesData.length > 1 &&
                              (_hiddenCurves.contains(
                                    seriesData[i].series.key,
                                  ) ||
                                  shownData.length > 1),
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

  Widget _buildCompactMetricRow(
    BuildContext context,
    p.ColorScheme cs,
    SeriesComputedData d,
    bool isCandlePrimary,
    bool canToggle,
  ) {
    final muted = _hiddenCurves.contains(d.series.key);
    final iconWidget = buildStatValueIcon(context, d.series.icon ?? d.series.label, size: 18);
    return Opacity(
      opacity: muted ? 0.45 : 1.0,
      child: DashBlock(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        onTap: !canToggle
            ? null
            : () => setState(() {
                if (!_hiddenCurves.remove(d.series.key)) {
                  _hiddenCurves.add(d.series.key);
                }
              }),
        child: Row(
          children: [
            if (iconWidget != null)
              iconWidget
            else
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: d.color, shape: BoxShape.circle),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${d.series.label}${isCandlePrimary ? ' [K]' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: p.AppTextStyle.caption1.of(context, emphasized: true),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              d.latest != null ? formatStatNumber(d.latest!) : '—',
              style: p.AppTextStyle.subheadline.of(context, emphasized: true),
            ),
            const SizedBox(width: 10),
            Text(
              formatStatSigned(d.change),
              style: p.AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(
                    color: d.change > 0
                        ? const Color(0xFF1A7F37)
                        : d.change < 0
                        ? const Color(0xFFC94A38)
                        : cs.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandedMetricBlock(
    BuildContext context,
    p.ColorScheme cs,
    SeriesComputedData d,
    bool isCandlePrimary,
    bool canToggle,
  ) {
    final muted = _hiddenCurves.contains(d.series.key);
    final iconWidget = buildStatValueIcon(context, d.series.icon ?? d.series.label, size: 18);
    return Opacity(
      opacity: muted ? 0.45 : 1.0,
      child: DashBlock(
        padding: const EdgeInsets.all(12),
        onTap: !canToggle
            ? null
            : () => setState(() {
                if (!_hiddenCurves.remove(d.series.key)) {
                  _hiddenCurves.add(d.series.key);
                }
              }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (iconWidget != null)
                  iconWidget
                else
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: d.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${d.series.label}${isCandlePrimary ? AppLocalizations.of(context).mainCandleTag : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: p.AppTextStyle.caption1.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              d.latest != null ? formatStatNumber(d.latest!) : '—',
              style: p.AppTextStyle.headline.of(context, emphasized: true),
            ),
            const SizedBox(height: 2),
            Text(
              d.points.isNotEmpty
                  ? AppLocalizations.of(context).changeWithRange(formatStatSigned(d.change), formatStatNumber(d.minimum), formatStatNumber(d.maximum))
                  : AppLocalizations.of(context).noDataShort,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p.AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  OhlcBucket? _bucketAtTime(List<OhlcBucket> buckets, int timeMs) {
    for (final b in buckets) {
      if (b.timeMs == timeMs) return b;
    }
    return null;
  }

  Widget _buildCrosshairReadout(
    BuildContext context,
    p.ColorScheme cs,
    List<SeriesComputedData> shownData,
    List<({int timeMs, String timeLabel})> timeline,
    bool isCandlestick,
  ) {
    if (timeline.isEmpty || _scrubTimeMs == null) {
      return const SizedBox.shrink();
    }
    var target = timeline.first;
    var bestDist = (target.timeMs - _scrubTimeMs!).abs();
    for (final item in timeline) {
      final dist = (item.timeMs - _scrubTimeMs!).abs();
      if (dist < bestDist) {
        bestDist = dist;
        target = item;
      }
    }
    final primaryBucket = _bucketAtTime(shownData.first.buckets, target.timeMs);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DashBlock(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              target.timeLabel,
              style: p.AppTextStyle.caption1.of(context, emphasized: true),
            ),
            const SizedBox(height: 4),
            if (isCandlestick && primaryBucket != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  AppLocalizations.of(context).ohlcSummary(shownData.first.series.label, formatStatNumber(primaryBucket.open), formatStatNumber(primaryBucket.high), formatStatNumber(primaryBucket.low), formatStatNumber(primaryBucket.close), formatStatSigned(primaryBucket.close - primaryBucket.open)),
                  style: p.AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            if (!isCandlestick || shownData.length > 1)
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (var i = isCandlestick ? 1 : 0; i < shownData.length; i++)
                    if (_bucketAtTime(shownData[i].buckets, target.timeMs)
                        case final matched?)
                      Text(
                        '${shownData[i].series.label}: ${formatStatNumber(matched.close)}',
                        style: p.AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: shownData[i].color),
                      ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _WebUiChartPainter extends CustomPainter {
  _WebUiChartPainter({
    required this.seriesData,
    required this.timeline,
    required this.chartMode,
    required this.axisMode,
    required this.zeroBase,
    required this.isSingle,
    required this.scrubTimeMs,
    required this.textColor,
    required this.gridColor,
    required this.crosshairColor,
    required this.riseColor,
    required this.fallColor,
  });

  final List<SeriesComputedData> seriesData;
  final List<({int timeMs, String timeLabel})> timeline;
  final String chartMode;
  final String axisMode;
  final bool zeroBase;
  final bool isSingle;
  final int? scrubTimeMs;
  final Color textColor;
  final Color gridColor;
  final Color crosshairColor;
  final Color riseColor;
  final Color fallColor;

  static const _bigAxisKeys = {'asset', 'yellow_coins', 'YellowCoin', 'distance'};
  static const _smallAxisKeys = {'ap', 'ActionPoint', 'purple_coins', 'PurpleCoin'};

  int _axisFor(SeriesComputedData d, double sessionPeak) {
    if (isSingle || axisMode == 'unified' || seriesData.length < 2) return 0;
    if (_smallAxisKeys.contains(d.series.key)) return 0;
    if (_bigAxisKeys.contains(d.series.key)) return 1;
    final peak = math.max(d.maximum.abs(), d.minimum.abs());
    return sessionPeak > 0 && peak >= sessionPeak * 0.05 ? 1 : 0;
  }

  (double, double) _scaleRange(double rawMin, double rawMax) {
    if (!rawMin.isFinite || !rawMax.isFinite) return (0.0, 10.0);
    var minY = zeroBase ? math.min(0.0, rawMin) : rawMin;
    var maxY = zeroBase ? math.max(0.0, rawMax) : rawMax;
    if ((maxY - minY).abs() < 1e-6) {
      if (zeroBase) {
        if (rawMax > 0) {
          minY = 0.0;
          maxY = rawMax * 1.1 + 1.0;
        } else if (rawMin < 0) {
          minY = rawMin * 1.1 - 1.0;
          maxY = 0.0;
        } else {
          minY = 0.0;
          maxY = 10.0;
        }
      } else {
        final delta = math.max(10.0, minY.abs() * 0.1);
        minY = minY - delta;
        maxY = maxY + delta;
      }
    } else {
      final pad = (maxY - minY) * 0.08;
      // 负区间或非零基线时保留上下留白，避免负数被夹成 0。
      if (!zeroBase || rawMin < 0) minY -= pad;
      if (!zeroBase || rawMax > 0) maxY += pad;
    }
    if ((maxY - minY).abs() < 1e-9 || !minY.isFinite || !maxY.isFinite) {
      return (0.0, 10.0);
    }
    return (minY, maxY);
  }

  String _formatTick(double value, double span) {
    if (span.abs() < 10.0) return formatStatNumber(value);
    return formatStatNumber(value.round());
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (seriesData.isEmpty || timeline.isEmpty) return;
    final dualAxis = !isSingle && axisMode == 'separate' && seriesData.length >= 2;
    const leftPad = 48.0;
    final rightPad = dualAxis ? 46.0 : 12.0;
    const topPad = 10.0;
    const bottomPad = 24.0;

    final plotWidth = math.max(10.0, size.width - leftPad - rightPad);
    final plotHeight = math.max(10.0, size.height - topPad - bottomPad);
    final plotRect = Rect.fromLTWH(leftPad, topPad, plotWidth, plotHeight);

    final sessionPeak = seriesData.fold<double>(
      0.0,
      (m, d) => math.max(m, math.max(d.maximum.abs(), d.minimum.abs())),
    );
    final axisOf = [
      for (final d in seriesData) _axisFor(d, sessionPeak),
    ];
    final hasRight = dualAxis && axisOf.contains(1) && axisOf.contains(0);

    (double, double) rangeForAxis(int targetAxis) {
      var minY = double.infinity;
      var maxY = double.negativeInfinity;
      for (var i = 0; i < seriesData.length; i++) {
        if (hasRight && axisOf[i] != targetAxis) continue;
        for (final b in seriesData[i].buckets) {
          if (b.low < minY) minY = b.low;
          if (b.high > maxY) maxY = b.high;
        }
      }
      if (!minY.isFinite || !maxY.isFinite) {
        return (0.0, 10.0);
      }
      return _scaleRange(minY, maxY);
    }

    final (leftMin, leftMax) = rangeForAxis(0);
    final (rightMin, rightMax) = hasRight ? rangeForAxis(1) : (leftMin, leftMax);

    double yFor(double v, int axis) {
      final (minY, maxY) = axis == 1 && hasRight
          ? (rightMin, rightMax)
          : (leftMin, leftMax);
      final span = maxY - minY;
      if (span.abs() < 1e-9 || !span.isFinite) return plotRect.bottom;
      return plotRect.bottom - ((v - minY) / span) * plotRect.height;
    }

    final minTimeMs = timeline.first.timeMs;
    final maxTimeMs = timeline.last.timeMs;
    final timeSpan = maxTimeMs - minTimeMs;
    double xForTimeMs(int timeMs) {
      if (timeSpan <= 0) return plotRect.left + plotRect.width / 2;
      return plotRect.left + ((timeMs - minTimeMs) / timeSpan) * plotRect.width;
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final labelStyle = appFont.copyWith(color: textColor, fontSize: 10);

    const gridSteps = 4;
    final leftSpan = leftMax - leftMin;
    final rightSpan = rightMax - rightMin;
    for (var i = 0; i <= gridSteps; i++) {
      final ratio = i / gridSteps;
      final valL = leftMin + leftSpan * ratio;
      final y = plotRect.bottom - ratio * plotRect.height;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
      final tpL = TextPainter(
        text: TextSpan(text: _formatTick(valL, leftSpan), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tpL.paint(canvas, Offset(leftPad - tpL.width - 4, y - tpL.height / 2));

      if (hasRight) {
        final valR = rightMin + rightSpan * ratio;
        final tpR = TextPainter(
          text: TextSpan(
            text: _formatTick(valR, rightSpan),
            style: labelStyle,
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: rightPad - 4);
        tpR.paint(canvas, Offset(plotRect.right + 4, y - tpR.height / 2));
      }
    }

    // K 线（按共享时间轴 categoryTimes 对齐，主系列用 axisOf[0] 绘制蜡烛，其余叠加折线）
    if (chartMode == 'candlestick') {
      final slotW = plotRect.width / math.max(1, timeline.length);
      final bodyW = math.max(3.0, math.min(12.0, slotW * 0.56));
      final primaryAxis = axisOf[0];
      final candleMap = <int, OhlcBucket>{
        for (final b in seriesData.first.buckets) b.timeMs: b,
      };
      for (var i = 0; i < timeline.length; i++) {
        final c = candleMap[timeline[i].timeMs];
        if (c == null) continue;
        final cx = plotRect.left + (i + 0.5) * slotW;
        final isUp = c.close >= c.open;
        final color = isUp ? riseColor : fallColor;
        canvas.drawLine(
          Offset(cx, yFor(c.high, primaryAxis)),
          Offset(cx, yFor(c.low, primaryAxis)),
          Paint()
            ..color = color.withValues(alpha: 0.78)
            ..strokeWidth = 1.2,
        );
        final yOpen = yFor(c.open, primaryAxis);
        final yClose = yFor(c.close, primaryAxis);
        final top = math.min(yOpen, yClose);
        final h = math.max(2.0, (yOpen - yClose).abs());
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - bodyW / 2, top, bodyW, h),
            const Radius.circular(1.5),
          ),
          Paint()..color = color,
        );
      }
      for (var sIdx = 1; sIdx < seriesData.length; sIdx++) {
        final d = seriesData[sIdx];
        final axis = axisOf[sIdx];
        final map = <int, OhlcBucket>{for (final b in d.buckets) b.timeMs: b};
        final path = Path();
        var started = false;
        for (var i = 0; i < timeline.length; i++) {
          final b = map[timeline[i].timeMs];
          if (b == null) continue;
          final cx = plotRect.left + (i + 0.5) * slotW;
          final cy = yFor(b.close, axis);
          if (!started) {
            path.moveTo(cx, cy);
            started = true;
          } else {
            path.lineTo(cx, cy);
          }
        }
        if (started) {
          canvas.drawPath(
            path,
            Paint()
              ..color = d.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0
              ..strokeJoin = StrokeJoin.round,
          );
        }
      }
    } else if (chartMode == 'stackedRise') {
      // 涨跌染色曲线（按共享时间轴 xForTimeMs 对齐）
      for (var sIdx = 0; sIdx < seriesData.length; sIdx++) {
        final d = seriesData[sIdx];
        final pts = d.buckets;
        if (pts.isEmpty) continue;
        final axis = axisOf[sIdx];
        for (var i = 1; i < pts.length; i++) {
          final x0 = xForTimeMs(pts[i - 1].timeMs);
          final x1 = xForTimeMs(pts[i].timeMs);
          final y0 = yFor(pts[i - 1].close, axis);
          final y1 = yFor(pts[i].close, axis);
          final isUp = pts[i].close >= pts[i - 1].close;
          canvas.drawLine(
            Offset(x0, y0),
            Offset(x1, y1),
            Paint()
              ..color = isUp ? riseColor : fallColor
              ..strokeWidth = 2.0
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    } else {
      for (var sIdx = 0; sIdx < seriesData.length; sIdx++) {
        _paintLine(canvas, seriesData[sIdx], axisOf[sIdx], xForTimeMs, yFor);
      }
    }

    // 十字准线（按共享时间戳对齐 X 与各系列匹配点位）
    if (scrubTimeMs != null && timeline.isNotEmpty) {
      var scrubSlot = 0;
      var bestDist = (timeline[0].timeMs - scrubTimeMs!).abs();
      for (var i = 1; i < timeline.length; i++) {
        final dist = (timeline[i].timeMs - scrubTimeMs!).abs();
        if (dist < bestDist) {
          bestDist = dist;
          scrubSlot = i;
        }
      }
      final targetMs = timeline[scrubSlot].timeMs;
      final x = chartMode == 'candlestick'
          ? plotRect.left +
                (scrubSlot + 0.5) * (plotRect.width / timeline.length)
          : xForTimeMs(targetMs);
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        Paint()
          ..color = crosshairColor.withValues(alpha: 0.6)
          ..strokeWidth = 1.2,
      );
      for (var sIdx = 0; sIdx < seriesData.length; sIdx++) {
        final d = seriesData[sIdx];
        OhlcBucket? matched;
        for (final b in d.buckets) {
          if (b.timeMs == targetMs) {
            matched = b;
            break;
          }
        }
        if (matched != null) {
          final y = yFor(matched.close, axisOf[sIdx]);
          canvas.drawCircle(Offset(x, y), 4.0, Paint()..color = d.color);
        }
      }
    }

    // X 轴首尾时间标签（使用全局共享时间轴首尾）
    final firstLabel = timeline.first.timeLabel;
    final lastLabel = timeline.last.timeLabel;
    if (firstLabel.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(text: firstLabel, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: plotRect.width * 0.48);
      tp.paint(canvas, Offset(plotRect.left, plotRect.bottom + 6));
    }
    if (lastLabel.isNotEmpty && lastLabel != firstLabel) {
      final tp = TextPainter(
        text: TextSpan(text: lastLabel, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: plotRect.width * 0.48);
      tp.paint(
        canvas,
        Offset(plotRect.right - tp.width, plotRect.bottom + 6),
      );
    }
  }

  void _paintLine(
    Canvas canvas,
    SeriesComputedData d,
    int axis,
    double Function(int timeMs) xForTimeMs,
    double Function(double v, int axis) yFor,
  ) {
    final pts = d.buckets;
    if (pts.isEmpty) return;
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final x = xForTimeMs(pts[i].timeMs);
      final y = yFor(pts[i].close, axis);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = d.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _WebUiChartPainter oldDelegate) =>
      oldDelegate.seriesData != seriesData ||
      oldDelegate.timeline != timeline ||
      oldDelegate.chartMode != chartMode ||
      oldDelegate.axisMode != axisMode ||
      oldDelegate.zeroBase != zeroBase ||
      oldDelegate.textColor != textColor ||
      oldDelegate.scrubTimeMs != scrubTimeMs;
}

/// 资源流向聚合行（对齐 WebUI `ResourceFlowReport.flows`）。
/// Aggregated resource flow row matching WebUI `ResourceFlowReport.flows`.
class SankeyFlowRow {
  const SankeyFlowRow({
    required this.resource,
    required this.resourceLabel,
    required this.task,
    required this.taskLabel,
    required this.income,
    required this.expense,
  });

  final String resource;
  final String resourceLabel;
  final String task;
  final String taskLabel;
  final double income;
  final double expense;
}

class _SankeyNode {
  const _SankeyNode({
    required this.id,
    required this.label,
    required this.depth,
    required this.resource,
    required this.color,
    this.amount,
    this.task,
  });

  final String id;
  final String label;
  final int depth; // 0: left(income/stock), 1: center(resource), 2: right(expense/balance)
  final String resource;
  final Color color;
  final double? amount;
  final String? task;
}

class _SankeyLink {
  const _SankeyLink({
    required this.sourceId,
    required this.targetId,
    required this.resource,
    required this.label,
    required this.amount,
    required this.color,
  });

  final String sourceId;
  final String targetId;
  final String resource;
  final String label;
  final double amount;
  final Color color;
}

class _HitNode {
  const _HitNode({required this.rect, required this.node});

  final Rect rect;
  final _SankeyNode node;
}

/// 对齐 WebUI `Sankey.tsx` + `graph.ts`：支持全资源多通道与单资源流向，含守恒补足节点(`stock`/`balance`)、
/// 未归因配色(`#9299a1`)与节点/连线点击筛选交互。
/// Unified Sankey flow diagram matching WebUI `Sankey.tsx` and `graph.ts`.
class SankeyFlowChart extends StatefulWidget {
  const SankeyFlowChart({
    super.key,
    required this.flows,
    required this.onPick,
    this.stockLabel,
    this.balanceLabel,
  });

  final List<SankeyFlowRow> flows;
  final void Function(String resource, String? task) onPick;
  /// 缺省时按界面语言回退。/ Falls back to localized labels when null.
  final String? stockLabel;
  final String? balanceLabel;

  @override
  State<SankeyFlowChart> createState() => _SankeyFlowChartState();
}

class _SankeyFlowChartState extends State<SankeyFlowChart> {
  static const _sankeyColors = [
    Color(0xFF549AD0),
    Color(0xFFD6A653),
    Color(0xFF77AB80),
    Color(0xFFAD85C5),
    Color(0xFFD48078),
    Color(0xFF69ADB3),
  ];
  static const _unattributedColor = Color(0xFF9299A1);

  _SankeyNode? _selectedNode;
  final List<_HitNode> _hitNodes = [];

  ({List<_SankeyNode> nodes, List<_SankeyLink> links}) _buildGraph() {
    final nodes = <_SankeyNode>[];
    final links = <_SankeyLink>[];
    final resourceKeys = <String>[];
    for (final row in widget.flows) {
      if (!resourceKeys.contains(row.resource)) resourceKeys.add(row.resource);
    }

    for (var idx = 0; idx < resourceKeys.length; idx++) {
      final resKey = resourceKeys[idx];
      final rows = [
        for (final row in widget.flows)
          if (row.resource == resKey) row,
      ];
      final resLabel = rows.isNotEmpty ? rows.first.resourceLabel : resKey;
      final totalIn = rows.fold<double>(0, (s, r) => s + r.income);
      final totalOut = rows.fold<double>(0, (s, r) => s + r.expense);
      final total = math.max(totalIn, totalOut);
      if (total <= 0) continue;

      final color = _sankeyColors[idx % _sankeyColors.length];
      final centerId = 'resource:$resKey';
      nodes.add(
        _SankeyNode(
          id: centerId,
          label: resLabel,
          depth: 1,
          resource: resKey,
          amount: total,
          color: color,
        ),
      );

      void addFlow(
        String id,
        String label,
        double amount,
        bool incoming, {
        String? task,
      }) {
        final nodeColor = task == 'Unattributed' ? _unattributedColor : color;
        nodes.add(
          _SankeyNode(
            id: id,
            label: label,
            depth: incoming ? 0 : 2,
            resource: resKey,
            amount: amount,
            task: task,
            color: nodeColor,
          ),
        );
        links.add(
          _SankeyLink(
            sourceId: incoming ? id : centerId,
            targetId: incoming ? centerId : id,
            resource: resKey,
            label: label,
            amount: amount,
            color: nodeColor,
          ),
        );
      }

      final grouped = <String, ({String label, double income, double expense})>{};
      for (final row in rows) {
        final prev = grouped[row.task];
        grouped[row.task] = (
          label: row.taskLabel,
          income: (prev?.income ?? 0) + row.income,
          expense: (prev?.expense ?? 0) + row.expense,
        );
      }
      for (final entry in grouped.entries) {
        if (entry.value.income > 0) {
          addFlow(
            'income:$resKey:${entry.key}',
            entry.value.label,
            entry.value.income,
            true,
            task: entry.key,
          );
        }
        if (entry.value.expense > 0) {
          addFlow(
            'expense:$resKey:${entry.key}',
            entry.value.label,
            entry.value.expense,
            false,
            task: entry.key,
          );
        }
      }
      if (totalOut > totalIn) {
        addFlow(
          'stock:$resKey',
          widget.stockLabel ?? AppLocalizations.of(context).stockLabel,
          totalOut - totalIn,
          true,
        );
      }
      if (totalIn > totalOut) {
        addFlow(
          'balance:$resKey',
          widget.balanceLabel ?? AppLocalizations.of(context).balanceLabel,
          totalIn - totalOut,
          false,
        );
      }
    }
    return (nodes: nodes, links: links);
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final graph = _buildGraph();
    if (graph.nodes.isEmpty) {
      return DashCard(
        padding: const EdgeInsets.all(16),
        child: Text(
          AppLocalizations.of(context).noFlowData,
          style: p.AppTextStyle.subheadline
              .of(context)
              .copyWith(color: cs.onSurfaceVariant),
        ),
      );
    }

    final d0 = graph.nodes.where((n) => n.depth == 0).length;
    final d1 = graph.nodes.where((n) => n.depth == 1).length;
    final d2 = graph.nodes.where((n) => n.depth == 2).length;
    final maxCol = math.max(d0, math.max(d1, d2));
    final height = math.max(240.0, maxCol * 42.0);

    return DashCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashHeader(
            icon: Icons.account_tree_outlined,
            title: AppLocalizations.of(context).flowSankey,
          ),
          const SizedBox(height: 12),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              for (final hit in _hitNodes) {
                if (hit.rect.contains(details.localPosition)) {
                  setState(() => _selectedNode = hit.node);
                  widget.onPick(hit.node.resource, hit.node.task);
                  return;
                }
              }
            },
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(
                painter: _SankeyPainter(
                  nodes: graph.nodes,
                  links: graph.links,
                  selectedId: _selectedNode?.id,
                  textColor: cs.onSurface,
                  onLayoutHitNodes: (items) {
                    _hitNodes
                      ..clear()
                      ..addAll(items);
                  },
                ),
              ),
            ),
          ),
          if (_selectedNode != null) ...[
            const SizedBox(height: 10),
            DashBlock(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selectedNode!.label}${_selectedNode!.amount != null ? ' · ${formatStatNumber(_selectedNode!.amount!.round())}' : ''}',
                      style: p.AppTextStyle.caption1.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                  ),
                  AppTextButton(
                    onPressed: () => setState(() => _selectedNode = null),
                    child: Text(AppLocalizations.of(context).clearHighlight),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SankeyPainter extends CustomPainter {
  _SankeyPainter({
    required this.nodes,
    required this.links,
    required this.selectedId,
    required this.textColor,
    required this.onLayoutHitNodes,
  });

  final List<_SankeyNode> nodes;
  final List<_SankeyLink> links;
  final String? selectedId;
  final Color textColor;
  final ValueChanged<List<_HitNode>> onLayoutHitNodes;

  @override
  void paint(Canvas canvas, Size size) {
    const barW = 12.0;
    const gap = 8.0;
    final leftX = 6.0;
    final midX = size.width * 0.48 - barW / 2;
    final rightX = size.width - barW - 6.0;

    final col0 = [for (final n in nodes) if (n.depth == 0) n];
    final col1 = [for (final n in nodes) if (n.depth == 1) n];
    final col2 = [for (final n in nodes) if (n.depth == 2) n];

    final nodeRects = <String, Rect>{};
    final hitList = <_HitNode>[];

    void layoutColumn(List<_SankeyNode> col, double x) {
      if (col.isEmpty) return;
      final totalAmt = col.fold<double>(
        0,
        (s, n) => s + math.max(1.0, n.amount ?? 1.0),
      );
      final availH = math.max(
        24.0,
        size.height - 16.0 - math.max(0, col.length - 1) * gap,
      );
      var curY = 8.0;
      for (final n in col) {
        final h = math.max(
          14.0,
          (math.max(1.0, n.amount ?? 1.0) / math.max(1.0, totalAmt)) * availH,
        );
        final rect = Rect.fromLTWH(x, curY, barW, h);
        nodeRects[n.id] = rect;
        hitList.add(
          _HitNode(
            rect: rect.inflate(14),
            node: n,
          ),
        );
        curY += h + gap;
      }
    }

    layoutColumn(col0, leftX);
    layoutColumn(col1, midX);
    layoutColumn(col2, rightX);
    onLayoutHitNodes(hitList);

    // 按节点出入流比例累加偏移，避免连线重叠。
    final outOffset = <String, double>{};
    final inOffset = <String, double>{};
    final outTotal = <String, double>{};
    final inTotal = <String, double>{};
    for (final link in links) {
      outTotal[link.sourceId] = (outTotal[link.sourceId] ?? 0) + link.amount;
      inTotal[link.targetId] = (inTotal[link.targetId] ?? 0) + link.amount;
    }

    for (final link in links) {
      final srcRect = nodeRects[link.sourceId];
      final dstRect = nodeRects[link.targetId];
      if (srcRect == null || dstRect == null) continue;

      final sTot = math.max(1.0, outTotal[link.sourceId] ?? 1.0);
      final tTot = math.max(1.0, inTotal[link.targetId] ?? 1.0);
      final h0 = (link.amount / sTot) * srcRect.height;
      final h1 = (link.amount / tTot) * dstRect.height;
      final y0 = srcRect.top + (outOffset[link.sourceId] ?? 0);
      final y1 = dstRect.top + (inOffset[link.targetId] ?? 0);
      outOffset[link.sourceId] = (outOffset[link.sourceId] ?? 0) + h0;
      inOffset[link.targetId] = (inOffset[link.targetId] ?? 0) + h1;

      final active =
          selectedId == null ||
          selectedId == link.sourceId ||
          selectedId == link.targetId;
      _drawRibbon(
        canvas,
        srcRect.right,
        y0,
        h0,
        dstRect.left,
        y1,
        h1,
        link.color.withValues(alpha: active ? 0.34 : 0.12),
      );
    }

    for (final n in nodes) {
      final rect = nodeRects[n.id];
      if (rect == null) continue;
      final active = selectedId == null || selectedId == n.id;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()..color = n.color.withValues(alpha: active ? 0.95 : 0.4),
      );

      final text = n.amount == null
          ? n.label
          : '${n.label} ${formatStatNumber(n.amount!.round())}';
      final maxW = n.depth == 1
          ? math.max(40.0, rightX - midX - 24)
          : math.max(40.0, midX - leftX - barW - 14);
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: appFont.copyWith(
            color: textColor.withValues(alpha: active ? 1.0 : 0.5),
            fontSize: n.depth == 1 ? 11 : 10.5,
            fontWeight: n.depth == 1 ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxW);

      final double tx;
      if (n.depth == 2) {
        tx = rect.left - tp.width - 5;
      } else {
        tx = rect.right + 5;
      }
      tp.paint(canvas, Offset(tx, rect.top + rect.height / 2 - tp.height / 2));
    }
  }

  void _drawRibbon(
    Canvas canvas,
    double x0,
    double y0,
    double h0,
    double x1,
    double y1,
    double h1,
    Color color,
  ) {
    final mx = (x0 + x1) / 2;
    final path = Path()
      ..moveTo(x0, y0)
      ..cubicTo(mx, y0, mx, y1, x1, y1)
      ..lineTo(x1, y1 + h1)
      ..cubicTo(mx, y1 + h1, mx, y0 + h0, x0, y0 + h0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SankeyPainter oldDelegate) =>
      oldDelegate.nodes != nodes ||
      oldDelegate.links != links ||
      oldDelegate.textColor != textColor ||
      oldDelegate.selectedId != selectedId;
}

/// 对齐 WebUI `StatisticsTable`：支持搜索、排序、可调分页（10/20/50/100）、CSV/JSON 导出、
/// 简洁模式以及资源/模板图标展示。
/// Unified statistics table matching WebUI `StatisticsTable` built on `DashCard`.
class StructuredStatTable extends StatefulWidget {
  const StructuredStatTable({
    super.key,
    required this.title,
    required this.columns,
    required this.rows,
    this.note,
    this.icons = false,
    this.defaultSortCol,
    this.defaultDescending = true,
    this.onTapCell,
  });

  final String title;
  final List<String> columns;
  final List<List<dynamic>> rows;
  final String? note;
  final bool icons;
  final int? defaultSortCol;
  final bool defaultDescending;
  final void Function(int rowIndex, int colIndex, List<dynamic> row)? onTapCell;

  @override
  State<StructuredStatTable> createState() => _StructuredStatTableState();
}

class _StructuredStatTableState extends State<StructuredStatTable> {
  String _query = '';
  int? _sortCol;
  bool _descending = true;
  int _pageSize = 20;
  int _page = 0;
  bool _plainMode = false;
  String? _exportFeedback;

  @override
  void initState() {
    super.initState();
    _sortCol = widget.defaultSortCol;
    _descending = widget.defaultDescending;
  }

  double? _parseNumericCell(dynamic raw) {
    if (raw is num && raw.isFinite) return raw.toDouble();
    if (raw is! String) return null;
    final cleaned = raw.trim().replaceAll(',', '').replaceFirst(RegExp(r'^\+'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  bool _hasAnyIcons() {
    for (final col in widget.columns) {
      if (resourceWebpIcon(col) != null) return true;
    }
    for (final row in widget.rows) {
      for (final cell in row) {
        if (cell is String &&
            (cell.startsWith('research:') ||
                cell.startsWith('opsi:') ||
                cell.startsWith('storage:') ||
                cell.startsWith('equipment:'))) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = [
      for (var i = 0; i < widget.rows.length; i++)
        if (q.isEmpty ||
            widget.rows[i].any((cell) => '$cell'.toLowerCase().contains(q)))
          (sourceIndex: i, cells: widget.rows[i]),
    ];

    if (_sortCol != null && _sortCol! < widget.columns.length) {
      final col = _sortCol!;
      filtered.sort((a, b) {
        final av = col < a.cells.length ? a.cells[col] : null;
        final bv = col < b.cells.length ? b.cells[col] : null;
        final an = _parseNumericCell(av);
        final bn = _parseNumericCell(bv);
        final cmp = (an != null && bn != null)
            ? an.compareTo(bn)
            : '${av ?? ''}'.compareTo('${bv ?? ''}');
        return _descending ? -cmp : cmp;
      });
    }

    final totalPages = math.max(1, (filtered.length / _pageSize).ceil());
    final currentPage = _page.clamp(0, totalPages - 1);
    final startIdx = currentPage * _pageSize;
    final visibleRows = filtered
        .skip(startIdx)
        .take(_pageSize)
        .toList();

    final colCount = math.max(1, widget.columns.length);
    final colWidth = colCount <= 3 ? 124.0 : 108.0;
    final hasIcons = widget.icons || _hasAnyIcons();

    return DashCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashHeader(
            icon: Icons.table_chart_outlined,
            title: '${widget.title} (${filtered.length})',
            trailing: [
              if (hasIcons)
                AppIconButton(
                  tooltip: _plainMode ? AppLocalizations.of(context).standardTable : AppLocalizations.of(context).compactRowsView,
                  onPressed: () => setState(() => _plainMode = !_plainMode),
                  icon: Icon(
                    _plainMode
                        ? Icons.table_rows_outlined
                        : Icons.view_headline_rounded,
                    size: 18,
                  ),
                ),
              p.PopupAnchor(
                targetBuilder: (open) => AppTextButton(
                  onPressed: open,
                  child: Text(AppLocalizations.of(context).rowsPerPage(_pageSize)),
                ),
                popupBuilder: (_) => p.PopupMenu(
                  items: [
                    for (final size in const [10, 20, 50, 100])
                      p.PopupMenuItem(
                        label: AppLocalizations.of(context).rowsPerPageN(size),
                        checked: _pageSize == size,
                        onPressed: () => setState(() {
                          _pageSize = size;
                          _page = 0;
                        }),
                      ),
                  ],
                ),
              ),
              p.PopupAnchor(
                targetBuilder: (open) => AppIconButton(
                  tooltip: AppLocalizations.of(context).exportTable,
                  onPressed: filtered.isEmpty ? null : open,
                  icon: const Icon(Icons.download_rounded, size: 18),
                ),
                popupBuilder: (_) => p.PopupMenu(
                  items: [
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).copyCsv,
                      onPressed: () async {
                        await copyTextToClipboard(
                          buildCsvText([
                            widget.columns,
                            for (final entry in filtered) entry.cells,
                          ]),
                        );
                        if (mounted) {
                          setState(() => _exportFeedback = AppLocalizations.of(context).csvCopied);
                        }
                      },
                    ),
                    p.PopupMenuItem(
                      label: AppLocalizations.of(context).copyJson,
                      onPressed: () async {
                        final list = [
                          for (final entry in filtered)
                            {
                              for (var c = 0; c < widget.columns.length; c++)
                                widget.columns[c]: c < entry.cells.length
                                    ? entry.cells[c]
                                    : null,
                            },
                        ];
                        await copyTextToClipboard(
                          const JsonEncoder.withIndent('  ').convert(list),
                        );
                        if (mounted) {
                          setState(() => _exportFeedback = AppLocalizations.of(context).tableCopied);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.rows.length > 4) ...[
            const SizedBox(height: 10),
            p.SearchField(
              hintText: AppLocalizations.of(context).searchTable,
              onChanged: (v) => setState(() {
                _query = v;
                _page = 0;
              }),
            ),
          ],
          if (_exportFeedback != null) ...[
            const SizedBox(height: 6),
            Text(
              _exportFeedback!,
              style: p.AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.primary),
            ),
          ],
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            DashBlock(
              child: Text(
                AppLocalizations.of(context).noMatchingRecords,
                style: p.AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else if (_plainMode)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var r = 0; r < visibleRows.length; r++) ...[
                  DashBlock(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (visibleRows[r].cells.isNotEmpty)
                          Text(
                            '${visibleRows[r].cells[0] ?? '—'}：',
                            style: p.AppTextStyle.caption1.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                        for (var c = 1; c < widget.columns.length; c++)
                          if (c < visibleRows[r].cells.length &&
                              visibleRows[r].cells[c] != null &&
                              '${visibleRows[r].cells[c]}' != '—')
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (buildStatValueIcon(
                                      context,
                                      '${visibleRows[r].cells[c]}',
                                      size: 16,
                                    ) ??
                                    buildStatValueIcon(
                                      context,
                                      widget.columns[c],
                                      size: 16,
                                    )
                                    case final icon?) ...[
                                  icon,
                                  const SizedBox(width: 4),
                                ] else
                                  Text(
                                    '${widget.columns[c]} ',
                                    style: p.AppTextStyle.caption2
                                        .of(context)
                                        .copyWith(color: cs.onSurfaceVariant),
                                  ),
                                Text(
                                  visibleRows[r].cells[c] is num
                                      ? formatStatNumber(
                                          visibleRows[r].cells[c] as num,
                                        )
                                      : '${visibleRows[r].cells[c]}',
                                  style: p.AppTextStyle.caption1.of(
                                    context,
                                    emphasized: true,
                                  ),
                                ),
                              ],
                            ),
                      ],
                    ),
                  ),
                  if (r + 1 < visibleRows.length) const SizedBox(height: 6),
                ],
              ],
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: colors.tone,
                      shape: p.AppShape.all(12),
                    ),
                    child: Row(
                      children: [
                        for (var c = 0; c < widget.columns.length; c++)
                          p.PressRegion(
                            onTap: () => setState(() {
                              _page = 0;
                              if (_sortCol == c) {
                                _descending = !_descending;
                              } else {
                                _sortCol = c;
                                _descending = true;
                              }
                            }),
                            child: SizedBox(
                              width: colWidth,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    if (resourceWebpIcon(widget.columns[c])
                                        case final headerIcon?) ...[
                                      Image.asset(
                                        headerIcon,
                                        width: 16,
                                        height: 16,
                                        errorBuilder: (_, _, _) =>
                                            const SizedBox.shrink(),
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Expanded(
                                      child: Text(
                                        widget.columns[c],
                                        overflow: TextOverflow.ellipsis,
                                        style: p.AppTextStyle.caption1
                                            .of(context, emphasized: true)
                                            .copyWith(
                                              color: cs.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    if (_sortCol == c)
                                      Icon(
                                        _descending
                                            ? Icons.arrow_downward_rounded
                                            : Icons.arrow_upward_rounded,
                                        size: 13,
                                        color: cs.primary,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (var r = 0; r < visibleRows.length; r++)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: 0.25),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          for (var c = 0; c < widget.columns.length; c++)
                            _buildTableCell(
                              context,
                              cs,
                              colWidth,
                              visibleRows[r].sourceIndex,
                              c,
                              visibleRows[r].cells,
                              hasIcons,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (totalPages > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppTextButton(
                  onPressed: currentPage > 0
                      ? () => setState(() => _page = currentPage - 1)
                      : null,
                  child: Text(AppLocalizations.of(context).prevPage),
                ),
                Text(
                  AppLocalizations.of(context).pageIndicator(currentPage + 1, totalPages),
                  style: p.AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
                AppTextButton(
                  onPressed: currentPage + 1 < totalPages
                      ? () => setState(() => _page = currentPage + 1)
                      : null,
                  child: Text(AppLocalizations.of(context).nextPage),
                ),
              ],
            ),
          ],
          if (widget.note != null && widget.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              widget.note!,
              style: p.AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTableCell(
    BuildContext context,
    p.ColorScheme cs,
    double colWidth,
    int rowIdx,
    int colIdx,
    List<dynamic> row,
    bool hasIcons,
  ) {
    final raw = colIdx < row.length ? row[colIdx] : null;
    final rawText = raw == null
        ? '—'
        : raw is num
        ? formatStatNumber(raw)
        : '$raw';
    final templateRow = row.any(
      (v) =>
          v is String &&
          (v.startsWith('research:') ||
              v.startsWith('opsi:') ||
              v.startsWith('storage:') ||
              v.startsWith('equipment:')),
    );
    final cellIcon = raw is String
        ? buildStatValueIcon(context, raw, size: 18)
        : null;
    final columnIcon =
        cellIcon == null &&
            hasIcons &&
            !templateRow &&
            _parseNumericCell(raw) != null
        ? buildStatValueIcon(context, widget.columns[colIdx], size: 16)
        : null;
    final displayIcon = cellIcon ?? columnIcon;
    final displayText =
        raw is String &&
            (raw.startsWith('research:') ||
                raw.startsWith('opsi:') ||
                raw.startsWith('storage:') ||
                raw.startsWith('equipment:'))
        ? raw.split(':').last
        : rawText;

    final cellContent = SizedBox(
      width: colWidth,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            if (displayIcon != null) ...[
              displayIcon,
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                displayText,
                overflow: TextOverflow.ellipsis,
                style: p.AppTextStyle.footnote.of(context).copyWith(
                  color: widget.onTapCell != null ? cs.primary : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.onTapCell == null) return cellContent;
    return p.PressRegion(
      onTap: () => widget.onTapCell!(rowIdx, colIdx, row),
      child: cellContent,
    );
  }
}

/// 仓库物品记录（来自 `statistics.report(category: 'storage')`）。
/// Storage inventory item parsed from `statistics.report(category: 'storage')`.
class StorageInventoryItem {
  const StorageInventoryItem({
    required this.icon,
    required this.name,
    required this.group,
    required this.amount,
    required this.status,
  });

  final String icon;
  final String name;
  final String group;
  final num? amount;
  final String status;
}

/// 对齐 WebUI `StorageInventory.tsx`：库存概览 KPI、多选 `scope` + `category` 筛选、
/// 搜索、排序、卡片网格/列表切换与单品历史走势入口。
/// Unified storage inventory panel matching WebUI `StorageInventory.tsx`.
class StorageInventoryPanel extends StatefulWidget {
  const StorageInventoryPanel({
    super.key,
    required this.items,
    required this.onSelectItem,
    this.note,
  });

  final List<StorageInventoryItem> items;
  final ValueChanged<StorageInventoryItem> onSelectItem;
  final String? note;

  @override
  State<StorageInventoryPanel> createState() => _StorageInventoryPanelState();
}

class _StorageInventoryPanelState extends State<StorageInventoryPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  final Set<String> _selectedCategories = {};
  late Set<String> _selectedScopes;
  bool _scopeEdited = false;
  bool _filtersOpen = false;
  String _sortMode = 'default'; // default | amount | name
  String _viewMode = 'cards'; // cards | list

  @override
  void initState() {
    super.initState();
    final hasOwned = widget.items.any((i) => (i.amount ?? 0) > 0);
    _selectedScopes = hasOwned ? {'owned'} : {};
  }

  @override
  void didUpdateWidget(covariant StorageInventoryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_scopeEdited &&
        _selectedScopes.isEmpty &&
        widget.items.any((i) => (i.amount ?? 0) > 0)) {
      _selectedScopes = {'owned'};
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _scopeOf(StorageInventoryItem item) {
    if (item.amount == null) return 'unseen';
    return item.amount! > 0 ? 'owned' : 'zero';
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final groups = <String>{
      for (final i in widget.items)
        if (i.group.isNotEmpty) i.group,
    }.toList();
    final ownedCount = widget.items.where((i) => (i.amount ?? 0) > 0).length;
    final unseenCount = widget.items.where((i) => i.amount == null).length;

    final q = _query.trim().toLowerCase();
    final shown = widget.items.where((item) {
      if (_selectedCategories.isNotEmpty &&
          !_selectedCategories.contains(item.group)) {
        return false;
      }
      if (_selectedScopes.isNotEmpty &&
          !_selectedScopes.contains(_scopeOf(item))) {
        return false;
      }
      if (q.isNotEmpty &&
          !item.name.toLowerCase().contains(q) &&
          !item.group.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    if (_sortMode == 'amount') {
      shown.sort((a, b) => (b.amount ?? -1).compareTo(a.amount ?? -1));
    } else if (_sortMode == 'name') {
      shown.sort((a, b) => a.name.compareTo(b.name));
    }

    final activeFilterCount =
        _selectedCategories.length + _selectedScopes.length;

    void clearFilters() {
      _searchController.clear();
      setState(() {
        _query = '';
        _selectedCategories.clear();
        _selectedScopes.clear();
        _scopeEdited = true;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 概览 KPI：Owned / Total, Unseen, Groups
        DashCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashHeader(
                icon: Icons.inventory_2_outlined,
                title: AppLocalizations.of(context).storageInventory,
                trailing: [
                  AppTextButton(
                    onPressed: () =>
                        setState(() => _filtersOpen = !_filtersOpen),
                    child: Text(
                      activeFilterCount > 0
                          ? AppLocalizations.of(context).filterWithCount(activeFilterCount)
                          : AppLocalizations.of(context).filterLabel,
                    ),
                  ),
                  if (activeFilterCount > 0 || _query.isNotEmpty)
                    AppTextButton(
                      onPressed: clearFilters,
                      child: Text(AppLocalizations.of(context).clearAction),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileW = (constraints.maxWidth - 16) / 3;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: tileW,
                        child: DashBlock(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocalizations.of(context).inStockTotal,
                                style: p.AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '$ownedCount / ${widget.items.length}',
                                style: p.AppTextStyle.headline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: DashBlock(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocalizations.of(context).notFound,
                                style: p.AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '$unseenCount',
                                style: p.AppTextStyle.headline.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: DashBlock(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocalizations.of(context).itemCategories,
                                style: p.AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${groups.length}',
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
              if (_filtersOpen) ...[
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).stockStatusMulti,
                  style: p.AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    p.Chip(
                      label: AppLocalizations.of(context).filterAll,
                      selected: _selectedScopes.isEmpty,
                      onPressed: () => setState(() {
                        _selectedScopes.clear();
                        _scopeEdited = true;
                      }),
                    ),
                    for (final scope in [
                      ('owned', AppLocalizations.of(context).inStockPositive),
                      ('unseen', AppLocalizations.of(context).notFound),
                      ('zero', AppLocalizations.of(context).zeroQuantity),
                    ])
                      p.Chip(
                        label: scope.$2,
                        selected: _selectedScopes.contains(scope.$1),
                        onPressed: () => setState(() {
                          _scopeEdited = true;
                          if (!_selectedScopes.remove(scope.$1)) {
                            _selectedScopes.add(scope.$1);
                          }
                        }),
                      ),
                  ],
                ),
                if (groups.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    AppLocalizations.of(context).categoriesMulti,
                    style: p.AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      p.Chip(
                        label: AppLocalizations.of(context).allCategories,
                        selected: _selectedCategories.isEmpty,
                        onPressed: () =>
                            setState(() => _selectedCategories.clear()),
                      ),
                      for (final g in groups)
                        p.Chip(
                          label: g,
                          selected: _selectedCategories.contains(g),
                          onPressed: () => setState(() {
                            if (!_selectedCategories.remove(g)) {
                              _selectedCategories.add(g);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: p.SearchField(
                      controller: _searchController,
                      hintText: AppLocalizations.of(context).searchItems,
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  p.PopupAnchor(
                    targetBuilder: (open) => p.Chip(
                      label: switch (_sortMode) {
                        'amount' => AppLocalizations.of(context).sortByAmount,
                        'name' => AppLocalizations.of(context).sortByName,
                        _ => AppLocalizations.of(context).defaultSort,
                      },
                      opensMenu: true,
                      onPressed: open,
                    ),
                    popupBuilder: (_) => p.PopupMenu(
                      items: [
                        p.PopupMenuItem(
                          label: AppLocalizations.of(context).defaultSort,
                          checked: _sortMode == 'default',
                          onPressed: () =>
                              setState(() => _sortMode = 'default'),
                        ),
                        p.PopupMenuItem(
                          label: AppLocalizations.of(context).sortAmountDesc,
                          checked: _sortMode == 'amount',
                          onPressed: () =>
                              setState(() => _sortMode = 'amount'),
                        ),
                        p.PopupMenuItem(
                          label: AppLocalizations.of(context).sortByNameLabel,
                          checked: _sortMode == 'name',
                          onPressed: () => setState(() => _sortMode = 'name'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppLocalizations.of(context).matchedItems(shown.length),
                    style: p.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  p.SegmentedControl<String>(
                    size: p.TonalButtonSize.compact,
                    segments: [
                      ('cards', AppLocalizations.of(context).gridView),
                      ('list', AppLocalizations.of(context).listView),
                    ],
                    value: _viewMode,
                    onChanged: (next) => setState(() => _viewMode = next),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          p.generateSection(
            items: [
              fl.ListItem(
                title: Text(
                  AppLocalizations.of(context).noMatchingItems,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                trailing: AppTextButton(
                  onPressed: clearFilters,
                  child: Text(AppLocalizations.of(context).resetFilters),
                ),
              ),
            ],
          )
        else if (_viewMode == 'cards')
          DashCard(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 600
                    ? 4
                    : constraints.maxWidth >= 340
                    ? 3
                    : 2;
                const spacing = 8.0;
                final itemW =
                    (constraints.maxWidth - spacing * (cols - 1)) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final item in shown)
                      SizedBox(
                        width: itemW,
                        child: DashBlock(
                          padding: const EdgeInsets.all(10),
                          onTap: () => widget.onSelectItem(item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  buildStatValueIcon(
                                        context,
                                        item.icon,
                                        size: 20,
                                      ) ??
                                      const SizedBox.shrink(),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: DashChip(
                                      label: item.group.isEmpty
                                          ? AppLocalizations.of(context).itemLabel
                                          : item.group,
                                      tone: DashChipTone.idle,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                item.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: p.AppTextStyle.footnote.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.amount != null
                                    ? formatStatNumber(item.amount!)
                                    : (item.status.isNotEmpty
                                          ? item.status
                                          : '—'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: p.AppTextStyle.headline
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      color: item.amount == null
                                          ? cs.onSurfaceVariant
                                          : null,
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
          )
        else
          p.generateSection(
            title: AppLocalizations.of(context).storageItems(shown.length),
            items: [
              for (final item in shown)
                fl.ListItem(
                  leading: buildStatValueIcon(context, item.icon, size: 22),
                  title: Text(item.name),
                  subtitle: Text(
                    [
                      if (item.group.isNotEmpty) item.group,
                      if (item.status.isNotEmpty) item.status,
                    ].join(' · '),
                  ),
                  trailing: Text(
                    item.amount != null ? formatStatNumber(item.amount!) : '—',
                    style: p.AppTextStyle.headline.of(context, emphasized: true),
                  ),
                  onTap: () => widget.onSelectItem(item),
                ),
            ],
          ),
        if (widget.note != null && widget.note!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          p.Card(
            inert: true,
            padding: const EdgeInsets.all(14),
            child: Text(
              widget.note!,
              style: p.AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ],
    );
  }
}
