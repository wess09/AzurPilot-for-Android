"""stats.dart 迁移收尾：补 l10n 捕获、_buildCharts 签名、残留元组访问。"""

from pathlib import Path

p = Path("src/ui/lib/stats.dart")
s = p.read_text(encoding="utf-8")
fails: list[str] = []


def rep(old: str, new: str, cnt: int = 1, all_: bool = False) -> None:
    global s
    n = s.count(old)
    if n == 0:
        fails.append(f"MISS: {old[:70]!r}")
        return
    if all_:
        s = s.replace(old, new)
    elif n == cnt:
        s = s.replace(old, new)
    else:
        fails.append(f"COUNT({n}!={cnt}): {old[:70]!r}")


# ---- 残留元组访问 ----
rep("                  _categoryOrder = [for (final c in _categories) c.$1];",
    "                  _categoryOrder = [for (final c in _categories) c];")
rep("              options: [for (final r in _trendResources) r.\$1],",
    "              options: _trendResources,")

# ---- _buildCharts 增加 l10n 参数 ----
rep("  Widget _buildCharts(p.ColorScheme cs) {",
    "  Widget _buildCharts(AppLocalizations l10n, p.ColorScheme cs) {")
rep("                      _ => _buildCharts(cs),", "                      _ => _buildCharts(l10n, cs),")

# ---- 库存物品子页 build 捕获 ----
rep("""  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final view = series.isNotEmpty""",
    """  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final view = series.isNotEmpty""")

# ---- 轴行 helper 捕获 ----
rep("""    required bool special,
  }) {
    return Padding(""",
    """    required bool special,
  }) {
    final l10n = AppLocalizations.of(context);
    return Padding(""")

# ---- 口径块 helper 捕获 ----
rep("""    Map<String, dynamic> r,
  ) {
    final x = r['x'];""",
    """    Map<String, dynamic> r,
  ) {
    final l10n = AppLocalizations.of(context);
    final x = r['x'];""")

# ---- 指挥喵详情 build 捕获 ----
rep("""  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final cat = widget.cat;""",
    """  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final cat = widget.cat;""")

# ---- 清理未使用的 _flowResources（资源枚举集合由 _trendResources 承载） ----
rep("""  static const _flowResources = [
    ..._trendResources,
    'Chip', 'Food', 'URPt', 'FurnitureCoin', 'GachaTicket',
  ];

""", "")

p.write_text(s, encoding="utf-8")
print("fails:", len(fails))
for f in fails:
    print(" ", f)
