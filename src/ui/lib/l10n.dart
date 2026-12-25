import 'package:flutter/widgets.dart';

import 'l10n/generated/app_localizations.dart';
export 'l10n/generated/app_localizations.dart';

extension TransportLabel on AppLocalizations {
  String? transportLabel(String? value) => value == 'Relay' ? connectionRelay : value;
}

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
  ///
  /// 固定返回 zh-CN：上游运行时的非中文资源注册表不完整（例如英文下
  /// 资源流水只返回 4/21 项），切换数据语言会导致列表/报表缺项。
  /// 界面文案的本地化由客户端负责（ARB 词条 + 后端 glossary），
  /// 不应通过切换运行时数据语言来实现。
  static String upstreamApiLanguage(String? tag) => 'zh-CN';
}
