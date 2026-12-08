"""stats.dart UI 文案迁移 part3：流水区 + 指挥喵区。"""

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


# ---- 流水区 ----
rep("          title: '流水筛选',", "          title: l10n.flowFilters,")
rep("              title: const Text('时间范围'),", "              title: Text(l10n.timeRange),")
rep("""              textBuilder: (v) => switch (v) {
                '1' => '近 24 小时',
                '30' => '近 30 天',
                'custom' =>
                  flowCustomRange && flowStart.isNotEmpty
                      ? '$flowStart ~ $flowEnd'
                      : '自定义区间',
                _ => '近 7 天',
              },""",
    """              textBuilder: (v) => switch (v) {
                '1' => l10n.last24h,
                '30' => l10n.last30d,
                'custom' =>
                  flowCustomRange && flowStart.isNotEmpty
                      ? '$flowStart ~ $flowEnd'
                      : l10n.customRange,
                _ => l10n.last7d,
              },""")
rep("              title: const Text('任务筛选'),", "              title: Text(l10n.taskFilter),")
rep("              textBuilder: (k) => k.isEmpty ? '全部任务' : _taskLabel(l10n, k),",
    "              textBuilder: (k) => k.isEmpty ? l10n.allTasks : _taskLabel(l10n, k),")
rep("                title: Text(exportingFlows ? '正在分页导出 CSV…' : '导出流水'),",
    "                title: Text(exportingFlows ? l10n.exportingCsv : l10n.exportFlows),")
rep("                        label: '导出全部流水 CSV',", "                        label: l10n.exportAllFlowsCsvLabel,")
rep("                        label: '导出当前页 JSON',", "                        label: l10n.exportPageJson,")
rep("                            setState(() => copiedHint = '已复制资源流水 JSON');",
    "                            setState(() => copiedHint = l10n.copiedFlowsJson);")
rep("                  label: '全部资源',", "                  label: l10n.allResources,")
rep("                    label: '任务: ${_taskLabel(l10n, flowTask)}',",
    "                    label: l10n.taskChipLabel(_taskLabel(l10n, flowTask)),")
rep("            title: '油量控制',", "            title: l10n.oilControlTitle,")
rep("                title: const Text('启用油量控制'),", "                title: Text(l10n.enableOilControl),")
rep("                title: const Text('目标油量'),", "                title: Text(l10n.oilTargetLabel),")
rep("                subtitle: Text('$oilTarget${oilDirty ? '（未保存）' : ''}'),",
    "                subtitle: Text(\n                  '$oilTarget${oilDirty ? l10n.unsavedSuffix : ''}',\n                ),")
rep("                dialogTitle: '设置目标油量 (1000 - 24999)',",
    "                dialogTitle: l10n.setOilTargetTitle,")
rep("                    return '请输入 1000 到 24999 之间的整数';",
    "                    return l10n.oilTargetValidator;")
rep("                title: Text(savingOil ? '正在保存…' : '保存油量控制'),",
    "                title: Text(savingOil ? l10n.savingLabel : l10n.saveOilControl),")
rep("                    ? const DashChip(label: '待保存', tone: DashChipTone.warn)",
    "                    ? DashChip(label: l10n.chipPendingSave, tone: DashChipTone.warn)")
rep("""                const DashHeader(
                  icon: Icons.account_balance_wallet_outlined,
                  title: '资源库存与收支汇总',
                ),""",
    """                DashHeader(
                  icon: Icons.account_balance_wallet_outlined,
                  title: l10n.inventorySummaryTitle,
                ),""")
rep("                  hintText: '搜索资源名称…',", "                  hintText: l10n.searchResourceHint,")
rep("            title: '资源收支',", "            title: l10n.resourceBalance,")
rep("            columns: const ['资源', '当前库存', '收入', '支出', '净变化', '校准'],",
    "            columns: [\n"
    "              l10n.colResource,\n"
    "              l10n.colStock,\n"
    "              l10n.colIncome,\n"
    "              l10n.colExpense,\n"
    "              l10n.colNetChange,\n"
    "              l10n.colCalibration,\n"
    "            ],")
rep("          title: '流水明细 ($total)',", "          title: l10n.flowLedger(total),")
rep("          columns: const ['时间', '资源', '任务', '操作', '净变化', '确认'],",
    "          columns: [\n"
    "            l10n.colTime,\n"
    "            l10n.colResource,\n"
    "            l10n.colTask,\n"
    "            l10n.colOperation,\n"
    "            l10n.colNetChange,\n"
    "            l10n.colEvidence,\n"
    "          ],")
rep("                  title: const Text('上一页'),", "                  title: Text(l10n.prevPage),")
rep("                  title: Text('下一页 (${flowOffset + entries.length}/$total)'),",
    "                  title: Text(\n"
    "                    l10n.nextPageOf(flowOffset + entries.length, total),\n"
    "                  ),")
rep("            title: '按任务聚合',", "            title: l10n.byTaskAggregate,")
rep("            columns: const ['资源', '任务', '操作', '收入', '支出', '次数'],",
    "            columns: [\n"
    "              l10n.colResource,\n"
    "              l10n.colTask,\n"
    "              l10n.colOperation,\n"
    "              l10n.colIncome,\n"
    "              l10n.colExpense,\n"
    "              l10n.colCount,\n"
    "            ],")

# ---- 指挥喵区 ----
rep("                title: '指挥喵评分 (${rawCats.length})',",
    "                title: l10n.meowScoreTitle(rawCats.length),")
rep("                    tooltip: '刷新报告',", "                    tooltip: l10n.refreshReport,")
rep("                '评分结果来自最近一次「指挥喵评分」任务，每 5 秒在前台自动同步；仅供参考，请结合实际配队需求取舍。',",
    "                l10n.meowDisclaimer,")
rep("                        hintText: '搜索猫名、标签或备注…',",
    "                        hintText: l10n.searchMeowHint,")
rep("""                        label: switch (_meowSort) {
                          'score' => '按评分',
                          'level' => '按等级',
                          _ => '默认顺序',
                        },""",
    """                        label: switch (_meowSort) {
                          'score' => l10n.sortScore,
                          'level' => l10n.sortLevel,
                          _ => l10n.defaultSort,
                        },""")
rep("                            label: '默认顺序',", "                            label: l10n.defaultSort,")
rep("                            label: '按最高评分',", "                            label: l10n.sortScore,")
rep("                            label: '按等级降序',", "                            label: l10n.sortLevel,")
rep("                title: const Text('暂无评分报告'),", "                title: Text(l10n.noMeowReport),")
rep("                  '在「配置 → 工具 → 指挥喵评分」运行一次任务后即可自动展示结果',",
    "                  l10n.noMeowReportHint,")
rep("                  '没有匹配的指挥喵',", "                  l10n.noMeowMatch,")
rep("            title: '评分列表（点击查看口径明细与洗点建议）',",
    "            title: l10n.scoreListHint,")
rep("    final name = '${cat['cat'] ?? cat['name'] ?? '指挥喵'}';",
    "    final name = '${cat['cat'] ?? cat['name'] ?? l10n.meowFallbackName}';", all_=True)
rep("            const DashChip(label: '满级', tone: DashChipTone.ok),",
    "            DashChip(label: l10n.chipMaxed, tone: DashChipTone.ok),")
rep("            const DashChip(label: '已锁', tone: DashChipTone.idle),",
    "            DashChip(label: l10n.chipLockedShort, tone: DashChipTone.idle),")
rep("            const DashChip(label: '含推断', tone: DashChipTone.warn),",
    "            DashChip(label: l10n.chipInferred, tone: DashChipTone.warn),")
rep("        label: score != null ? '$score 分' : '—',",
    "        label: score != null ? l10n.scorePointsNum(score) : '—',")

p.write_text(s, encoding="utf-8")
print("fails:", len(fails))
for f in fails:
    print(" ", f)
