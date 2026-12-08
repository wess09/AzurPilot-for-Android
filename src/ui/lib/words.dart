import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as p;

/// 组件库文案与业务参数翻译分开，AP 参数使用服务端翻译。
/// Component copy is separate from AP parameter translations supplied by the server.
class Words extends p.UiLocalizations {
  Words([this.lang = 'zh-CN']);
  final String lang;
  @override
  String get back => switch (lang) {
    'en' => 'Back',
    'ja' => '戻る',
    _ => '返回',
  };
  @override
  String get cancel => switch (lang) {
    'en' => 'Cancel',
    'ja' => 'キャンセル',
    _ => '取消',
  };
  @override
  String get clearSearch => switch (lang) {
    'en' => 'Clear search',
    'ja' => '検索をクリア',
    _ => '清除搜索',
  };
  @override
  String get close => switch (lang) {
    'en' => 'Close',
    'ja' => '閉じる',
    'zh-TW' => '關閉',
    _ => '关闭',
  };
  @override
  String get copy => switch (lang) {
    'en' => 'Copy',
    'ja' => 'コピー',
    'zh-TW' => '複製',
    _ => '复制',
  };
  @override
  String get cut => switch (lang) {
    'en' => 'Cut',
    'ja' => '切り取り',
    _ => '剪切',
  };
  @override
  String get dialog => switch (lang) {
    'en' => 'Dialog',
    'ja' => 'ダイアログ',
    _ => '对话框',
  };
  @override
  String get hidePassword => switch (lang) {
    'en' => 'Hide password',
    _ => '隐藏密码',
  };
  @override
  String get more => switch (lang) {
    'en' => 'More',
    'ja' => 'その他',
    _ => '更多',
  };
  @override
  String get noSearchResults => switch (lang) {
    'en' => 'No results',
    'ja' => '該当なし',
    _ => '没有结果',
  };
  @override
  String get paste => switch (lang) {
    'en' => 'Paste',
    'ja' => '貼り付け',
    _ => '粘贴',
  };
  @override
  String get reset => switch (lang) {
    'en' => 'Reset',
    'ja' => 'リセット',
    _ => '重置',
  };
  @override
  String get select => switch (lang) {
    'en' => 'Select',
    'ja' => '選択',
    'zh-TW' => '選擇',
    _ => '选择',
  };
  @override
  String get search => switch (lang) {
    'en' => 'Search',
    'ja' => '検索',
    _ => '搜索',
  };
  @override
  String get selectAll => switch (lang) {
    'en' => 'Select all',
    'ja' => 'すべて選択',
    'zh-TW' => '全選',
    _ => '全选',
  };
  @override
  String get showLess => switch (lang) {
    'en' => 'Show less',
    _ => '收起',
  };
  @override
  String get showMore => switch (lang) {
    'en' => 'Show more',
    'ja' => 'もっと見る',
    'zh-TW' => '展開',
    _ => '展开',
  };
  @override
  String get showPassword => switch (lang) {
    'en' => 'Show password',
    _ => '显示密码',
  };
  @override
  String get sort => switch (lang) {
    'en' => 'Sort',
    'ja' => '並び替え',
    _ => '排序',
  };
  @override
  String get submit => switch (lang) {
    'en' => 'Save',
    'ja' => '保存',
    'zh-TW' => '儲存',
    _ => '保存',
  };
}

class WordsDelegate extends LocalizationsDelegate<p.UiLocalizations> {
  const WordsDelegate();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<p.UiLocalizations> load(Locale locale) => SynchronousFuture(
    Words(switch (locale.languageCode) {
      'en' => 'en',
      'ja' => 'ja',
      'zh'
          when locale.countryCode == 'TW' || locale.scriptCode == 'Hant' =>
        'zh-TW',
      _ => 'zh-CN',
    }),
  );
  @override
  bool shouldReload(WordsDelegate old) => false;
}
