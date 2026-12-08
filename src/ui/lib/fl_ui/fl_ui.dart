import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

export 'list_item.dart';
export 'nested_sheet.dart';
export 'scaffold/scaffold.dart';

/// 返回对齐 FlClash 页面的标准列表内边距（含顶部 AppBar 留空与底部 NavigationDock 留空）。
EdgeInsets pageListPadding(BuildContext context, {double bottomExtra = 24}) {
  return context.listInsets.page().copyWith(
    top: context.sectionsTopPadding,
    bottom: bottomExtra + context.bottomInset,
  );
}
