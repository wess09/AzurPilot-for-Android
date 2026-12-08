"""stats.dart UI 文案迁移 part2：报表区 + 流水区。"""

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


# ---- 报表区 ----
rep("          title: '报表筛选',", "          title: l10n.reportFilters,")
rep("              title: const Text('报表分类'),", "              title: Text(l10n.reportCategory),")
rep("                title: const Text('时间粒度'),", "                title: Text(l10n.timeGranularity),")
rep("                title: const Text('统计天数'),", "                title: Text(l10n.statDays),")
rep("                textBuilder: (d) => '近 $d 天',",
    "                textBuilder: (d) => l10n.nearNDays(d),", all_=True)
rep("                      title: const Text('统计月份'),",
    "                      title: Text(l10n.statMonth),", all_=True)
rep("                      subtitle: Text('$month · 仅「指定月份」粒度可切换'),",
    "                      subtitle: Text(l10n.monthLockedHint(month)),")
rep("""                      trailing: const DashChip(
                        label: '已锁定',
                        tone: DashChipTone.idle,
                      ),""",
    """                      trailing: DashChip(
                        label: l10n.chipLocked,
                        tone: DashChipTone.idle,
                      ),""")
rep("                title: const Text('科研期数'),", "                title: Text(l10n.researchPhases),")
rep("                title: const Text('大世界任务'),", "                title: Text(l10n.opsiTasks),")
rep("                  if (k.isEmpty) return '全部任务';", "                  if (k.isEmpty) return l10n.allTasks;")
rep("                title: Text(_refreshingLoot ? '正在刷新掉落…' : l10n.refreshLoot),",
    "                title: Text(_refreshingLoot ? l10n.refreshingLoot : l10n.refreshLoot),")
rep("              title: const Text('自定义分类与显示'),", "              title: Text(l10n.customCategories),")
rep(
    "                '已启用 ${enabledCategories.length}/${_categories.length} · "
    "${_showReportChart || _showReportRawTable ? '含序列' : '跳过序列查询'}',",
    "                '${l10n.enabledOfTotal(enabledCategories.length, _categories.length)} · "
    "${_showReportChart || _showReportRawTable ? l10n.withSeries : l10n.skipSeries}',",
)
rep("                title: const Text('导出报表'),", "                title: Text(l10n.exportReport),")
rep("                        label: '导出 CSV（防公式注入）',", "                        label: l10n.exportCsvSafe,")
rep("                        label: '导出 JSON',", "                        label: l10n.exportJson,")
rep("                            setState(() => copiedHint = '已复制报表 JSON');",
    "                            setState(() => copiedHint = l10n.copiedReportJson);")
rep("            title: '${_categoryLabel(l10n, category)} · 趋势与细节',",
    "            title: l10n.categoryTrendDetail(_categoryLabel(l10n, category)),")
rep("""            title: rawView.isSingle
                ? '${rawView.selectedSeries.first.label} · 原始记录'
                : '原始采样记录',""",
    """            title: rawView.isSingle
                ? l10n.rawRecordOf(rawView.selectedSeries.first.label)
                : l10n.rawSampleRecords,""")
rep("""            columns: rawView.isSingle
                ? const ['时间', '数值', '来源']
                : [
                    '时间',
                    for (final s in rawView.selectedSeries) s.label,
                    '来源',
                  ],""",
    """            columns: rawView.isSingle
                ? [l10n.colTime, l10n.colValue, l10n.colSource]
                : [
                    l10n.colTime,
                    for (final s in rawView.selectedSeries) s.label,
                    l10n.colSource,
                  ],""")
rep("                  '当前时间范围暂无统计记录',", "                  l10n.noStatRecords,")
rep("                child: const Text('切回指标卡片'),", "                child: Text(l10n.backToMetricCards),")
rep("            title: '${_categoryLabel(l10n, category)} · 收获指标',",
    "            title: l10n.harvestMetrics(_categoryLabel(l10n, category)),")
rep("            title: '核心收获指标',", "            title: l10n.coreHarvestMetrics,")
rep("                child: const Text('表格模式'),", "                child: Text(l10n.tableView),")
rep("""    final title = _translateWithGlossary('${table['title'] ?? '明细表'}', glossary);""",
    """    final title = _translateWithGlossary(
      '${table['title'] ?? l10n.tableDetailFallback}',
      glossary,
    );""")

p.write_text(s, encoding="utf-8")
print("fails:", len(fails))
for f in fails:
    print(" ", f)
