"""stats.dart UI 文案迁移 part4：库存物品子页 + 指挥喵详情子页。"""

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


# ---- 库存物品子页 ----
rep("                      _StatsPageState._periodLabel(v, 'storage', _days),",
    "                      _StatsPageState._periodLabel(l10n, v, 'storage', _days),")
rep("              title: '物品概览',", "              title: l10n.storageItemOverview,")
rep("                  title: const Text('分类'),", "                  title: Text(l10n.colCategory),")
rep("                  title: const Text('当前库存'),", "                  title: Text(l10n.colStock),")
rep("                    title: const Text('状态'),", "                    title: Text(l10n.colStatus),")
rep("                  title: const Text('历史粒度'),", "                  title: Text(l10n.historyGranularity),")
rep("                    title: const Text('历史天数'),", "                    title: Text(l10n.historyDays),")
rep("                title: '${widget.item.name} · 历史库存',",
    "                title: l10n.itemHistoryTitle(widget.item.name),")
rep("                  title: '历史记录',", "                  title: l10n.historyRecords,")
rep("                  columns: const ['时间', '数量', '来源'],",
    "                  columns: [l10n.colTime, l10n.colAmount, l10n.colSource],")
rep("                      '暂无该物品的历史库存记录',", "                      l10n.noItemHistory,")

# ---- 指挥喵详情子页：轴行 / 口径块 ----
rep("            const DashChip(label: '无命中', tone: DashChipTone.idle)",
    "            DashChip(label: l10n.noHits, tone: DashChipTone.idle)")
rep("                  '${r['label'] ?? r['key'] ?? '口径'}${r['primary'] == true ? '（主口径）' : ''}',",
    "                  '${r['label'] ?? r['key'] ?? l10n.rubricFallback}'\n"
    "                  '${r['primary'] == true ? l10n.primaryRubricSuffix : ''}',")
rep("                  '${score.round()} 分',", "                  l10n.scorePoints(score.round()),")
rep("            '${r['xLabel'] ?? 'X 轴'}',", "            '${r['xLabel'] ?? l10n.axisXFallback}',")
rep("            '${r['yLabel'] ?? 'Y 轴'}',", "            '${r['yLabel'] ?? l10n.axisYFallback}',")
rep("              '口径出处：$source',", "              l10n.rubricSource(source),")

# ---- 指挥喵详情子页：基础卡片 / 建议 / 天赋 ----
rep("                        const DashChip(label: '已满级', tone: DashChipTone.ok),",
    "                        DashChip(label: l10n.chipMaxLevelFull, tone: DashChipTone.ok),")
rep("                        const DashChip(label: '已锁定', tone: DashChipTone.idle),",
    "                        DashChip(label: l10n.chipLocked, tone: DashChipTone.idle),")
rep("                        if (cat['source'] != null) '来源截图：${cat['source']}',",
    "                        if (cat['source'] != null)\n"
    "                          l10n.sourceScreenshot('${cat['source']}'),")
rep("                        if (cat['pointsSpent'] != null)\n"
    "                          '已投入点数：${cat['pointsSpent']}',",
    "                        if (cat['pointsSpent'] != null)\n"
    "                          l10n.pointsInvested(cat['pointsSpent']),")
rep("                        '部分天赋为图像识别推断，建议在游戏内二次核对',",
    "                        l10n.inferredWarning,")
rep("                      title: '${advice['headline'] ?? '洗点建议'}',",
    "                      title: '${advice['headline'] ?? l10n.rerollAdviceFallback}',")
rep("                      title: Text('其他参考口径 (${others.length})'),",
    "                      title: Text(l10n.otherRubrics(others.length)),")
rep("                title: '天赋 (${talents.length})',", "                title: l10n.talentsTitle(talents.length),")
rep("""                          ? const DashChip(
                              label: '推断',
                              tone: DashChipTone.warn,
                            )""",
    """                          ? DashChip(
                              label: l10n.chipInferredShort,
                              tone: DashChipTone.warn,
                            )""")

p.write_text(s, encoding="utf-8")
print("fails:", len(fails))
for f in fails:
    print(" ", f)
