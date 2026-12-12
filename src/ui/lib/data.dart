/// 在动态接口边界读取容器，避免缺失或旧版本字段中断页面构建。
/// Reads containers at dynamic API boundaries without breaking page builds.
Map<String, dynamic> dataMap(dynamic value) => value is Map
    ? {
        for (final entry in value.entries)
          if (entry.key is String) entry.key as String: entry.value,
      }
    : {};

/// Copy only the edited path. Untouched branches remain shared and read-only.
Map<String, dynamic> withConfigField(
  Map<String, dynamic> source,
  String taskKey,
  String groupKey,
  String fieldKey,
  dynamic value,
) {
  final values = dataMap(source['values']);
  final task = dataMap(values[taskKey]);
  final group = dataMap(task[groupKey]);
  group[fieldKey] = value;
  task[groupKey] = group;
  values[taskKey] = task;
  return {...source, 'values': values};
}

List<dynamic> dataList(dynamic value) => value is List ? value : const [];

Iterable<Map<String, dynamic>> dataRecords(dynamic value) =>
    dataList(value).whereType<Map>().map(dataMap);

num dataNumber(dynamic value, [num fallback = 0]) =>
    dataNumberOrNull(value) ?? fallback;

num? dataNumberOrNull(Object? value) =>
    value is num && value.isFinite ? value : null;

String? dataString(Object? value) => value is String ? value : null;

Map<String, dynamic> requireDataMap(dynamic value) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw const FormatException('返回数据格式异常，请重试');
  }
  return Map<String, dynamic>.from(value);
}
