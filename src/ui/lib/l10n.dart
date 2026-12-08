import 'package:flutter/widgets.dart';

export 'l10n/generated/app_localizations.dart';

/// 宿主语言偏好与系统 locale 的解析工具。
///
/// 文案本体已迁移至官方 ARB 体系(lib/l10n/*.arb + gen-l10n 生成),
/// 页面内直接使用 `AppLocalizations.of(context)`;本类只保留
/// 「设置里的语言偏好 → Locale」与「上游 API 语言标签」两个映射。
class L10n {
  const L10n._();

  /// 把宿主语言偏好标签解析为受支持的 Locale;返回 null 表示跟随系统。
  static Locale? resolveLocale(String? tag) => switch (tag) {
    'en' => const Locale('en', 'US'),
    'ja' => const Locale('ja', 'JP'),
    'zh-TW' => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
      countryCode: 'TW',
    ),
    'zh-CN' => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hans',
      countryCode: 'CN',
    ),
    _ => null,
  };

  /// 上游 AzurPilot API 的 Accept-Language 标签。
  static String upstreamApiLanguage(String? tag) =>
      switch (_normalizeTag(tag ?? 'zh-CN')) {
        'en' => 'en-US',
        'ja' => 'ja-JP',
        'zh-TW' => 'zh-TW',
        _ => 'zh-CN',
      };

  static String _normalizeTag(String raw) {
    if (raw.startsWith('en')) return 'en';
    if (raw.startsWith('ja')) return 'ja';
    if (raw == 'zh-TW' || raw.contains('Hant')) return 'zh-TW';
    return 'zh-CN';
  }
}
