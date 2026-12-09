#ARB generation script - one-time migration tool.
#Extracts the four dictionaries from the old l10n.dart into standard ARB files (template = zh-CN),
#and merges in the missing translations for ja / zh-TW. After this script runs once, it is no longer needed.
import json
import re
from pathlib import Path

UI = Path(__file__).resolve().parents[2] / "src" / "ui"
L10N_DIR = UI / "lib" / "l10n"
src = (UI / "lib" / "l10n.dart").read_text(encoding="utf-8")


def grab(marker: str) -> dict[str, str]:
    i = src.index(marker)
    j = src.index("};", i)
    body = src[i + len(marker): j]
    out = {}
    for m in re.finditer(r"'([a-z0-9_]+)'\s*:\s*'((?:[^'\\]|\\.)*)'", body):
        key, val = m.group(1), m.group(2)
        # Dart string escapes -> raw text (ARB is JSON)
        val = val.replace("\\'", "'").replace("\\n", "\n").replace("\\$", "$")
        out[key] = val
    return out


zh_cn = grab("_zhCn = {")
en = grab("_en = {")
ja = grab("_ja = {")
zh_tw = grab("_zhTw = {")

# ---- Missing translations for ja (91 items) ----
JA_ADD = {
    "announcement": "お知らせ",
    "app_name": "AzurPilot",
    "clean_old_logs": "7日より前のログを削除",
    "clear_caches": "キャッシュを安全に削除",
    "clear_meow": "スコアレポートをクリア",
    "config_subtitle": "インスタンス管理・設定整理インポート・Cloudflare 公開",
    "delete_instance": "インスタンスを削除",
    "deploy_settings": "AzurPilot 設定",
    "device_adb_notify": "通知からペアリング",
    "device_adb_pairing": "無線 ADB ペアリング",
    "device_power_tools": "画面点灯・ロック解除・ターゲット操作",
    "device_preview": "画面プレビュー(タップ・スワイプ対応)",
    "device_privilege": "権限とモード",
    "device_subtitle": "仮想ディスプレイ・アクセシビリティ・タッチ操作・電源ツール",
    "device_vd_apply": "解像度/FPS を適用",
    "device_vd_settings": "仮想ディスプレイ設定",
    "export_ap_logs": "AzurPilot 7日間のログを書き出し",
    "export_config": "設定 JSON を書き出し",
    "export_host_logs": "完全な診断パッケージを書き出し",
    "hot_update": "ホットアップデート",
    "hot_update_apply": "ホットアップデートを適用",
    "hot_update_auto": "アイドル時に自動適用",
    "hot_update_available": "ホットアップデートがあります",
    "hot_update_available_local": "ホットアップデートがあります。Web リソースは端末内でビルドされます",
    "hot_update_building": "Web リソースを準備中",
    "hot_update_check": "ホットアップデートを確認",
    "hot_update_compiling_locally": "端末内で Web をビルド中",
    "hot_update_fetching": "ソースを取得中",
    "hot_update_full_required": "依存関係が変更されました。Runtime を完全更新してください",
    "hot_update_latest": "ソースは最新です",
    "hot_update_local_build_unavailable": "この Runtime は端末内ビルドに対応していません。Runtime を完全更新してください",
    "hot_update_restarting": "Runtime を再起動中",
    "hot_update_runtime_required": "先にローカル Runtime を起動してください",
    "hot_update_summary": "ソースと Web リソースの更新を確認します",
    "hot_update_unsupported": "この Runtime はホットアップデートに対応していません",
    "hot_update_working": "ホットアップデートを処理中",
    "import_config": "設定をインポート/整理",
    "import_create_named": "設定プリセットとして保存",
    "import_hint": "AzurPilot(デスクトップ版を含む)の JSON 設定を貼り付けると、日時・数値レンジ・Android コントローラー設定を自動的に整形します。",
    "import_patch_current": "整形して現在のインスタンスに適用",
    "instance_config": "インスタンス設定",
    "instances": "インスタンス切替",
    "licenses_search": "コンポーネント名や SPDX ライセンスを検索…",
    "live_logs": "リアルタイムログ",
    "loading": "読み込み中…",
    "locked_button": "ロック解除",
    "locked_subtitle": "続行するには生体認証または端末のロック認証を行ってください",
    "locked_title": "AzurPilot はロック中",
    "manage_keepalive": "バックグラウンド維持",
    "manage_licenses_about": "ライセンスと情報",
    "manage_logs_storage": "ログ管理とストレージ診断",
    "manage_mirrors": "ダウンロード元と Mirror醬",
    "manage_ocr": "CoreML · MNN 推論エンジン",
    "manage_overlays": "フローティング・枠・消灯・ウィジェット",
    "manage_security": "セキュリティロック",
    "manage_subtitle": "接続・更新チャネル・バックグラウンド維持・フローティング・診断",
    "manage_updates": "Runtime とアプリの更新",
    "new_instance": "新規インスタンス",
    "no_announcement": "お知らせはまだありません",
    "no_data": "データがありません。実行中のインスタンスに接続してください",
    "oobe_community_ack": "上記の内容を読み、理解しました",
    "oobe_community_desc": "AzurPilot 上流リポジトリ(wess09/AzurPilot)および本クライアント以外のグループで Android 版の問題を報告・質問することは固く禁じられています。違反した場合は該当コミュニティから BAN されます。",
    "oobe_community_title": "コミュニティに関する重要なお願い",
    "oobe_lang_title": "言語を選択",
    "oobe_legal_title": "利用規約とプライバシー",
    "oobe_privacy": "プライバシーポリシー",
    "oobe_terms": "利用規約",
    "oobe_theme_desc": "後ほど「管理 → デバイス」で内蔵無線 ADB・Shizuku・Root・アクセシビリティを許可すると、画面取得とタッチ操作が有効になります。",
    "oobe_theme_title": "外観と権限",
    "oobe_welcome_desc": "PC も Root も不要。ローカルの PRoot Debian 実行環境と仮想ディスプレイ内でアズールレーンを自動化します。",
    "oobe_welcome_title": "AzurPilot for Android へようこそ",
    "overview_connected": "接続済み",
    "overview_disconnected": "AzurPilot に未接続",
    "overview_idle": "準備完了",
    "overview_running": "タスク実行中",
    "pin_widget_control": "コントロールウィジェットを追加 (4x2)",
    "pin_widget_quick": "クイックスイッチウィジェットを追加 (2x1)",
    "refresh_loot": "ドロップを更新",
    "resources_summary": "リソース概要",
    "run_task_now": "単発実行",
    "screen_saver_now": "今すぐ消灯運用へ",
    "skip": "スキップ",
    "startup_remember": "Runtime と一緒に自動起動",
    "stats_charts": "リソース推移",
    "stats_flows": "リソース履歴",
    "stats_meowfficer": "オフニャ評価",
    "stats_report": "統計レポート",
    "stats_subtitle": "リソース推移・ドロップ実績・リソース履歴・オフニャ評価",
    "storage_measure": "ストレージ使用量を集計",
    "tasks_schedule": "タスクスケジュール",
    "test_sample_ocr": "サンプル画像でテスト (sample.png)",
}

# ---- Missing translations for zh-TW (89 items) ----
ZH_TW_ADD = {
    "announcement": "系統公告",
    "app_name": "AzurPilot",
    "clean_old_logs": "清理 7 天前日誌",
    "clear_caches": "安全清理快取",
    "clear_meow": "清空評分報告",
    "config_subtitle": "實例管理、設定規整匯入、Cloudflare 發布",
    "delete_instance": "刪除實例",
    "deploy_settings": "AzurPilot 設定",
    "device_adb_notify": "通知列快速配對",
    "device_adb_pairing": "無線偵錯配對",
    "device_power_tools": "亮螢幕、解鎖與目標控制",
    "device_preview": "螢幕畫面(支援點擊與拖曳滑動)",
    "device_privilege": "授權與模式",
    "device_subtitle": "虛擬螢幕、主屏輔助、觸控接管與電源工具",
    "device_vd_apply": "套用解析度/FPS",
    "device_vd_settings": "虛擬螢幕參數",
    "export_ap_logs": "匯出 AzurPilot 7日日誌",
    "export_config": "匯出設定 JSON",
    "export_host_logs": "匯出完整診斷包",
    "hot_update": "熱更新",
    "hot_update_apply": "套用熱更新",
    "hot_update_auto": "閒置時自動熱更新",
    "hot_update_available": "有可用的熱更新",
    "hot_update_available_local": "有可用的熱更新,網頁將在本機編譯",
    "hot_update_building": "正在準備網頁資源",
    "hot_update_check": "檢查熱更新",
    "hot_update_compiling_locally": "正在本機編譯網頁",
    "hot_update_fetching": "正在拉取原始碼",
    "hot_update_full_required": "相依有變更,請更新完整執行環境",
    "hot_update_latest": "原始碼已是最新版本",
    "hot_update_local_build_unavailable": "目前執行環境無法本機編譯網頁,請更新完整執行環境",
    "hot_update_restarting": "正在重新啟動執行環境",
    "hot_update_runtime_required": "請先啟動本機執行環境",
    "hot_update_summary": "檢查原始碼與網頁資源更新",
    "hot_update_unsupported": "目前執行環境暫不支援熱更新",
    "hot_update_working": "正在處理熱更新",
    "import_config": "匯入/規整設定",
    "import_create_named": "匯入為設定方案",
    "import_hint": "貼上 AzurPilot(含桌面版)匯出的 JSON 設定,將自動規整日期、數值區間與 Android 控制器參數。",
    "import_patch_current": "規整並套用到目前實例",
    "instance_config": "實例設定",
    "instances": "實例切換",
    "licenses_search": "搜尋元件名或 SPDX 授權…",
    "live_logs": "即時日誌",
    "loading": "載入中…",
    "locked_button": "立即解鎖",
    "locked_subtitle": "請驗證生物辨識或裝置鎖屏憑證以繼續",
    "locked_title": "AzurPilot 已鎖定",
    "manage_keepalive": "背景保活",
    "manage_licenses_about": "開源授權與關於",
    "manage_logs_storage": "日誌管理與儲存診斷",
    "manage_mirrors": "下載鏡像與 Mirror醬",
    "manage_ocr": "CoreML · MNN 推理引擎",
    "manage_overlays": "懸浮控制、邊框、熄屏與小工具",
    "manage_security": "安全鎖定",
    "manage_subtitle": "連線、更新渠道、保活、懸浮與診斷工具",
    "manage_updates": "Runtime 與應用更新",
    "new_instance": "新增實例",
    "no_announcement": "暫無最新公告",
    "no_data": "暫無資料,請先連線已執行實例",
    "oobe_community_ack": "我已閱讀並理解上述說明",
    "oobe_community_desc": "嚴禁在 AzurPilot 上游倉庫(wess09/AzurPilot)及非本用戶端交流群內回報或詢問任何安卓端問題,違者將被相應社群封禁。",
    "oobe_community_title": "重要社群約定",
    "oobe_lang_title": "選擇語言",
    "oobe_legal_title": "服務條款與隱私聲明",
    "oobe_privacy": "隱私權政策",
    "oobe_terms": "服務條款",
    "oobe_theme_desc": "稍後在「管理 → 裝置」授予內建無線 ADB、Shizuku、Root 或主屏輔助權限即可啟動畫面擷取與觸控。",
    "oobe_theme_title": "外觀與權限",
    "oobe_welcome_desc": "無需電腦與 Root,在本機 PRoot Debian 執行環境與虛擬螢幕中自動化碧藍航線。",
    "oobe_welcome_title": "歡迎使用 AzurPilot for Android",
    "overview_connected": "已連線",
    "overview_idle": "準備就緒",
    "pin_widget_control": "新增控制面板小工具 (4x2)",
    "pin_widget_quick": "新增快捷開關小工具 (2x1)",
    "refresh_loot": "重新整理掉落",
    "resources_summary": "資源概覽",
    "run_task_now": "單次執行",
    "screen_saver_now": "立即進入熄屏執行",
    "share": "分享",
    "skip": "略過",
    "startup_remember": "隨 Runtime 自動啟動",
    "stats_charts": "資源趨勢",
    "stats_flows": "資源流水",
    "stats_meowfficer": "指揮喵評分",
    "stats_report": "統計報表",
    "stats_subtitle": "資源曲線、掉落實況、資源流向與指揮喵評分",
    "storage_measure": "統計儲存佔用",
    "tasks_schedule": "任務排程",
    "test_sample_ocr": "實測樣本截圖 (sample.png)",
}

for k, v in JA_ADD.items():
    ja.setdefault(k, v)
for k, v in ZH_TW_ADD.items():
    zh_tw.setdefault(k, v)

# Integrity check: all four dictionaries must have identical key sets
base = set(zh_cn)
for name, m in (("en", en), ("ja", ja), ("zh-TW", zh_tw)):
    missing = base - set(m)
    extra = set(m) - base
    if missing or extra:
        raise SystemExit(f"{name} key mismatch: missing={sorted(missing)} extra={sorted(extra)}")


def dump_arb(locale: str, data: dict[str, str], template: bool) -> None:
    arb: dict = {"@@locale": locale}
    for k, v in data.items():
        arb[k] = v
        if template and k == "runtime_install_entries":
            arb["@runtime_install_entries"] = {
                "placeholders": {"n": {"type": "int"}}
            }
    (L10N_DIR / f"app_{locale}.arb").write_text(
        json.dumps(arb, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"app_{locale}.arb: {len(data)} entries")


dump_arb("zh", zh_cn, template=True)
dump_arb("en", en, template=False)
dump_arb("ja", ja, template=False)
dump_arb("zh_Hant", zh_tw, template=False)
print("ARB generation complete")
