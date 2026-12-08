"""一次性迁移脚本：把 stats.dart 的 UI 文案替换为 AppLocalizations 调用。

保留项（刻意不迁移）：
- demo 样例数据（模拟服务端返回的游戏内物品名/任务名）
- 服务端 label 启发式匹配（label.contains('战斗') 等）
- 协议错误匹配（msg.contains('尚未生成')）
"""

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


# ============ 油量保存 / CSV 导出 ============
rep("setState(() => error = '目标油量需在 1000 - 24999 之间');",
    "setState(() => error = l10n.oilTargetInvalid);")
rep("copiedHint = '油量控制已保存';", "copiedHint = l10n.oilControlSaved;")
rep("""        ['时间', '资源', '任务', '操作', '净变化', '确认'],""",
    """        [
          l10n.colTime,
          l10n.colResource,
          l10n.colTask,
          l10n.colOperation,
          l10n.colNetChange,
          l10n.colEvidence,
        ],""", cnt=2)
rep("setState(() => copiedHint = '已复制示例流水 CSV (${entries.length} 条)');",
    "setState(() => copiedHint = l10n.copiedDemoFlows(entries.length));")
rep("setState(() => copiedHint = '已导出并复制全量流水 CSV (${rows.length} 条)');",
    "setState(() => copiedHint = l10n.copiedAllFlowsCsv(rows.length));")
rep("""      ['指标', '数值', '单位'],""",
    """      [l10n.colMetric, l10n.colValue, l10n.colUnit],""")
rep("""        [t['title'] ?? '明细表'],""",
    """        [t['title'] ?? l10n.tableDetailFallback],""")
rep("""        ['时间', '数值', '来源'],""",
    """        [l10n.colTime, l10n.colValue, l10n.colSource],""")
rep("""        ['备注'],""", """        [l10n.colNote],""")
rep("setState(() => copiedHint = '已复制报表 CSV 到剪贴板');",
    "setState(() => copiedHint = l10n.copiedReportCsv);")

# ============ 报表分类管理对话框 ============
rep("          title: '自定义报表分类与显示',", "          title: l10n.reportManagerTitle,")
rep("              child: const Text('恢复默认'),", "              child: Text(l10n.restoreDefaults),")
rep("              child: const Text('完成'),", "              child: Text(l10n.doneLabel),")
rep("                      title: const Text('显示趋势图表'),",
    "                      title: Text(l10n.showTrendChart),")
rep("                      title: const Text('显示原始记录表'),",
    "                      title: Text(l10n.showRawTable),")
rep("                                tooltip: '上移',", "                                tooltip: l10n.moveUp,")
rep("                                tooltip: '下移',", "                                tooltip: l10n.moveDown,")

# ============ 自定义流水区间 / 清空评分报告对话框 ============
rep("          title: '自定义流水时间区间',", "          title: l10n.customFlowRangeTitle,")
rep("              child: const Text('取消'),", "              child: Text(l10n.cancel),", all_=True)
rep("              child: const Text('应用'),", "              child: Text(l10n.applyLabel),")
rep("""                decoration: const p.InputDecoration(
                  hintText: '开始时间 (YYYY-MM-DD HH:MM)',
                ),""",
    """                decoration: p.InputDecoration(hintText: l10n.startTimeHint),""")
rep("""                decoration: const p.InputDecoration(
                  hintText: '结束时间 (YYYY-MM-DD HH:MM)',
                ),""",
    """                decoration: p.InputDecoration(hintText: l10n.endTimeHint),""")
rep("setState(() => error = '自定义区间需同时填写开始和结束时间');",
    "setState(() => error = l10n.customRangeBothRequired);")
rep("        title: '清空指挥喵评分报告',", "        title: l10n.clearMeowReportTitle,")
rep("            child: const Text('确认清空'),", "            child: Text(l10n.confirmClear),")
rep("        child: const Text('将删除当前实例已生成的评分报告文件，之后需重新运行「指挥喵评分」任务生成。'),",
    "        child: Text(l10n.clearMeowReportBody),")
rep("        copiedHint = '已清空示例评分报告';", "        copiedHint = l10n.demoReportCleared;")
rep("        copiedHint = '指挥喵评分报告已清空';", "        copiedHint = l10n.meowReportCleared;")

# ============ 页面骨架 / 示例预览 ============
rep("            tooltip: demoMode ? '退出示例预览' : '示例数据预览',",
    "            tooltip: demoMode ? l10n.exitDemoPreview : l10n.demoDataPreview,")
rep("            tooltip: '刷新',", "            tooltip: l10n.refresh,")
rep("                        title: const Text('预览示例数据'),",
    "                        title: Text(l10n.previewDemoData),")
rep("                        subtitle: const Text('填充模拟报表、流水与指挥喵评分以查看页面效果'),",
    "                        subtitle: Text(l10n.previewDemoDesc),")
rep("""                    segments: const [
                      ('charts', '趋势'),
                      ('report', '报表'),
                      ('flows', '流水'),
                      ('meow', '指挥喵'),
                    ],""",
    """                    segments: [
                      ('charts', l10n.tabCharts),
                      ('report', l10n.tabReport),
                      ('flows', l10n.tabFlows),
                      ('meow', l10n.tabMeow),
                    ],""")
rep("      copiedHint = demoMode ? '已开启示例数据预览（点击右上角烧瓶图标退出）' : null;",
    "      copiedHint = demoMode ? l10n.demoPreviewOn : null;")

# ============ 趋势图区 ============
rep("          title: '筛选条件',", "          title: l10n.filterConditions,")
rep("              title: const Text('资源类型'),", "              title: Text(l10n.resourceType),")
rep("              title: const Text('统计周期'),", "              title: Text(l10n.statPeriod),")
rep("              textBuilder: (d) => '$d 天',", "              textBuilder: (d) => l10n.daysUnit(d),")
rep("              title: const Text('图表样式'),", "              title: Text(l10n.chartStyle),")
rep("""              textBuilder: (m) => switch (m) {
                'candlestick' => 'K 线（开高低收）',
                'stackedRise' => '涨跌染色曲线',
                _ => '折线',
              },""",
    """              textBuilder: (m) => switch (m) {
                'candlestick' => l10n.chartCandlestick,
                'stackedRise' => l10n.chartStackedRise,
                _ => l10n.chartLine,
              },""")
rep("            title: '资源趋势 · ${_resourceLabel(l10n, resource)}',",
    "            title: l10n.categoryTrendDetail(_resourceLabel(l10n, resource)),", all_=True)
rep("                  '暂无趋势数据，运行任务后自动记录',", "                  l10n.noTrendData,")
rep("                              '当前最新',", "                              l10n.latestNow,")
rep("                              '区间峰值',", "                              l10n.rangePeak,")
rep("                label: '${values.length} 点',", "                label: l10n.pointsCount(values.length),")
p.write_text(s, encoding="utf-8")
print("fails:", len(fails))
for f in fails:
    print(" ", f)
