// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appName => 'AzurPilot';

  @override
  String get navOverview => 'ッーム';

  @override
  String get navConfig => '設定';

  @override
  String get navStats => '統計';

  @override
  String get navDevice => 'デバイス';

  @override
  String get navManage => '管理';

  @override
  String get localHost => 'ローカル';

  @override
  String get remotePrefix => 'リモート';

  @override
  String get initCore => 'Core 初期化中…';

  @override
  String get devBuildNoticeTitle => '開発テスト版';

  @override
  String get devBuildNoticeBody =>
      'このバージョンは開発用テスト版です。まったく動作しない可能性があります。安定版に戻すことをお勧めします。';

  @override
  String get devBuildNoticeAck => '了解';

  @override
  String get close => '閉じる';

  @override
  String get cancel => 'キャンセル';

  @override
  String get confirm => '確定';

  @override
  String get save => '保存';

  @override
  String get refresh => '更新';

  @override
  String get copy => 'コピー';

  @override
  String get infoCopied => 'クリップボードにコピーしました';

  @override
  String get clear => '消去';

  @override
  String get share => '共有';

  @override
  String get back => '戻る';

  @override
  String get next => '次へ';

  @override
  String get done => '始める';

  @override
  String get skip => 'スキップ';

  @override
  String get loading => '読み込み中…';

  @override
  String get lockedTitle => 'AzurPilot はロック中';

  @override
  String get lockedSubtitle => '続行するには生体認証または端末のロック認証を行ってください';

  @override
  String get lockedButton => 'ロック解除';

  @override
  String get oobeWelcomeTitle => 'AzurPilot for Android へようこそ';

  @override
  String get oobeWelcomeDesc =>
      'PC も Root も不要。ローカルの PRoot Debian 実行環境と仮想ディスプレイ内でアズールレーンを自動化します。';

  @override
  String get oobeLangTitle => '言語を選択';

  @override
  String get oobeLegalTitle => '利用規約とプライバシー';

  @override
  String get oobeTerms => '利用規約';

  @override
  String get oobePrivacy => 'プライバシーポリシー';

  @override
  String get oobeCommunityTitle => 'コミュニティに関する重要なお願い';

  @override
  String get oobeCommunityDesc =>
      'AzurPilot 上流リポジトリ(wess09/AzurPilot)および本クライアント以外のグループで Android 版の問題を報告・質問することは固く禁じられています。違反した場合は該当コミュニティから BAN されます。';

  @override
  String get oobeCommunityAck => '上記の内容を読み、理解しました';

  @override
  String get oobeThemeTitle => '外観と権限';

  @override
  String get oobeThemeDesc =>
      '後ほど「管理 → デバイス」で内蔵無線 ADB・Shizuku・Root・アクセシビリティを許可すると、画面取得とタッチ操作が有効になります。';

  @override
  String get themeSystem => 'システム';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeDark => 'ダーク';

  @override
  String get oobeContinue => '続ける';

  @override
  String get oobeTermsTitle => '注意事項と利用規約';

  @override
  String get oobePreferencesTitle => '設定';

  @override
  String get oobePreferencesSubtitle => 'テーマ、外観、ダウンロード元は管理画面でいつでも変更できます';

  @override
  String get oobePrivilegeTitle => '実行権限';

  @override
  String get oobePrivilegeSubtitle => '仮想ディスプレイの作成とタッチ操作に使用します';

  @override
  String get oobeTutorialTitle => 'クイックツアー';

  @override
  String get oobeTutorialSubtitle => '4つの主要機能を紹介します';

  @override
  String get oobeReadyTitle => '準備完了';

  @override
  String get oobeReadySubtitle => '設定が完了しました。すぐに使い始められます';

  @override
  String get oobeFollowSystem => 'システムに従う';

  @override
  String get oobeAgreementIntro =>
      '始める前に利用規約とプライバシー説明をお読みください。本アプリは無料でオープンソースであり、すべてのスクリプトと画像認識は端末内で実行されます。';

  @override
  String get oobeAgreementRisk =>
      '自動化ツールの利用はアカウント規約に抵触する可能性があります。リスクを自己判断でご確認ください。';

  @override
  String get oobeAgreementAck => '利用規約とプライバシーポリシーを読み、同意しました';

  @override
  String get oobeNoLegal => '規約テキストがありません。';

  @override
  String get oobeThemeMode => 'テーマ';

  @override
  String get oobeMirrorSource => 'ダウンロード元';

  @override
  String get oobeMirrorCnb => 'Cloud Native Build';

  @override
  String get oobeMirrorChyan => 'Mirror酱';

  @override
  String get oobeMirrorCdk => 'Mirror醬 CDK';

  @override
  String get oobeMirrorCdkSet => '設定済み、タップで変更';

  @override
  String get oobeMirrorCdkUnset => 'CDK 未設定、タップで取得';

  @override
  String get oobeMirrorCdkHint => 'CDK を入力、空欄で削除';

  @override
  String get oobeMirrorCdkTip => 'Mirror醬 CDK をまだお持ちでない場合は「CDK を取得」から購入できます';

  @override
  String get oobeMirrorCdkGet => 'CDK を取得';

  @override
  String get oobeBackendTitle => '接続方法を選択';

  @override
  String get oobeBackendShizuku => 'Shizuku';

  @override
  String get oobeBackendRoot => 'Root';

  @override
  String get oobePrivilegeReady => '権限は準備済み';

  @override
  String get oobePrivilegeStatus => '権限の状態';

  @override
  String get oobeGrantNow => '今すぐ許可';

  @override
  String get oobeGranting => '許可を取得中…';

  @override
  String get oobeGranted => '許可済み';

  @override
  String get oobePending => '未許可';

  @override
  String get oobeTutorial1Title => '専用仮想ディスプレイ';

  @override
  String get oobeTutorial1Desc => 'ゲームは別の仮想ディスプレイで実行され、他のアプリを使っても中断されません。';

  @override
  String get oobeTutorial2Title => 'タスク操作と監視';

  @override
  String get oobeTutorial2Desc => '概要画面でスケジューラ、リソース推移、リアルタイムログを確認できます。';

  @override
  String get oobeTutorial3Title => 'フローティング操作バー';

  @override
  String get oobeTutorial3Desc => 'フローティングボールでスクリプトの一時停止や表示切替ができます。';

  @override
  String get oobeTutorial4Title => '消灯運用モード';

  @override
  String get oobeTutorial4Desc => '概要画面の消灯ショートカットで画面を消したまま運用し、画面に触れて復帰できます。';

  @override
  String get oobeSummaryTitle => '現在の設定';

  @override
  String get oobeSummaryLanguage => '表示言語';

  @override
  String get oobeSummaryTheme => 'テーマ';

  @override
  String get oobeSummaryBackend => '接続方法';

  @override
  String get oobeFirstLaunch =>
      '初回起動時に Debian 環境を展開します。30〜60秒かかるため、アプリを前景に保ってください。';

  @override
  String get overviewTitle => 'ッーム概要';

  @override
  String get overviewConnected => '接続済み';

  @override
  String get overviewDisconnected => 'AzurPilot に未接続';

  @override
  String get overviewRunning => 'タスク実行中';

  @override
  String get overviewIdle => '準備完了';

  @override
  String get startRunner => 'タスク開始';

  @override
  String get stopRunner => 'タスク停止';

  @override
  String get installRuntime => 'Runtime 導入';

  @override
  String get runtimeInstallPageTitle => 'Runtime をインストール';

  @override
  String get runtimeInstallAbout => 'Runtime について';

  @override
  String get runtimeInstallPreparing => 'ダウンロードを準備中…';

  @override
  String get runtimeInstallDownloading => 'Runtime をダウンロード中';

  @override
  String get runtimeInstallUnpacking => '展開しています…';

  @override
  String get runtimeInstallUnpackingHint => 'ダウンロード完了。検証と展開を行っています。';

  @override
  String runtimeInstallEntries(int n) {
    return '$n 項目を展開済み';
  }

  @override
  String get runtimeInstallDone => 'インストール完了';

  @override
  String get runtimeInstallDoneHint => 'Runtime の準備ができました。サービスを起動しています。';

  @override
  String get runtimeInstallFailed => 'インストール失敗';

  @override
  String get runtimeInstallHint =>
      '初回は Runtime の展開が必要です。アプリを前面に保ってください（このページを離れても中断しません）。';

  @override
  String get runtimeInstallBackground => 'バックグラウンドでインストール';

  @override
  String get runtimeInstallRetry => '再試行';

  @override
  String get runtimeInstallStart => 'インストールを開始';

  @override
  String get runtimeInstallReady => 'Runtime の準備ができました';

  @override
  String get runtimeLabel => 'Runtime';

  @override
  String get runtimeReinstall => '再インストール';

  @override
  String get runtimeReinstallLatest => '最新版をダウンロードして再インストール';

  @override
  String get runtimeReinstalling => '再インストール中…';

  @override
  String get startRuntime => 'Runtime 起動';

  @override
  String get stopRuntime => 'Runtime 停止';

  @override
  String get instances => 'インスタンス切替';

  @override
  String get tasksSchedule => 'タスクスケジュール';

  @override
  String get runTaskNow => '単発実行';

  @override
  String get resourcesSummary => 'リソース概要';

  @override
  String get liveLogs => 'リアルタイムログ';

  @override
  String get hotUpdate => '差分アップデート';

  @override
  String get hotUpdateCheck => '差分アップデートを確認';

  @override
  String get hotUpdateApply => '差分アップデートを適用';

  @override
  String get hotUpdatePrompt => '新しい差分アップデートがあります。今すぐ適用しますか？';

  @override
  String get hotUpdateAuto => 'アイドル時に自動適用';

  @override
  String get hotUpdateSummary => 'ソースと Web リソースの更新を確認します';

  @override
  String get hotUpdateRuntimeRequired => '先にローカル Runtime を起動してください';

  @override
  String get hotUpdateFullRequired => '依存関係が変更されました。Runtime を完全更新してください';

  @override
  String get hotUpdateAvailable => '差分アップデートがあります';

  @override
  String get hotUpdateAvailableLocal => '差分アップデートがあります。Web リソースは端末内でビルドされます';

  @override
  String get hotUpdateUnsupported => 'この Runtime は差分アップデートに対応していません';

  @override
  String get hotUpdateLatest => 'ソースは最新です';

  @override
  String get hotUpdateLocalBuildUnavailable =>
      'この Runtime は端末内ビルドに対応していません。Runtime を完全更新してください';

  @override
  String get hotUpdateWorking => '差分アップデートを処理中';

  @override
  String get hotUpdateFetching => 'ソースを取得中';

  @override
  String get hotUpdateBuilding => 'Web リソースを準備中';

  @override
  String get hotUpdateCompilingLocally => '端末内で Web をビルド中';

  @override
  String get hotUpdateRestarting => 'Runtime を再起動中';

  @override
  String get announcement => 'お知らせ';

  @override
  String get noAnnouncement => 'お知らせはまだありません';

  @override
  String get configTitle => '設定・インスタンス';

  @override
  String get configSubtitle => 'インスタンス管理・設定整理インポート・Cloudflare 公開';

  @override
  String get instanceConfig => 'インスタンス設定';

  @override
  String get deploySettings => 'AzurPilot 設定';

  @override
  String get newInstance => '新規インスタンス';

  @override
  String get deleteInstance => 'インスタンスを削除';

  @override
  String get importConfig => '設定をインポート';

  @override
  String get importInvalidJson =>
      '無効な設定ファイルです。有効な AzurPilot JSON 設定ファイルを選択してください';

  @override
  String get importDisclaimerTitle => '免責事項';

  @override
  String get importDisclaimerBody =>
      '設定をインポートすると一部の項目が自動上書きされ、バージョンや端末の違いにより不具合が生じる場合があります。アプリ内での手動設定を推奨します。続行しますか？';

  @override
  String get continueImport => 'インポートを続行';

  @override
  String get resetConfig => '設定をリセット';

  @override
  String get resetConfigConfirm => '現在の設定をデフォルトに戻しますか？';

  @override
  String resetConfigDone(int count) {
    return '$count 件の設定をリセットしました';
  }

  @override
  String exportedConfigFile(String name) {
    return '設定ファイルを書き出しました: $name';
  }

  @override
  String get exportConfig => '設定 JSON を書き出し';

  @override
  String get importHint =>
      'AzurPilot(デスクトップ版を含む)の JSON 設定ファイルを選択すると(ファイルのみ対応、手入力不可)、日時・数値レンジを自動整形し、モバイル非対応の設定を除外します。';

  @override
  String get importPickFile => '設定ファイルを選択';

  @override
  String importSelectedFile(String name) {
    return '選択したファイル: $name';
  }

  @override
  String get importPatchCurrent => '整形して現在のインスタンスに適用';

  @override
  String get importCreateNamed => '設定プリセットとして保存';

  @override
  String get startupRemember => 'Runtime と一緒に自動起動';

  @override
  String get statsTitle => '統計・オフニャ';

  @override
  String get statsSubtitle => 'リソース推移・ドロップ実績・リソース履歴・オフニャ評価';

  @override
  String get statsCharts => 'リソース推移';

  @override
  String get statsReport => '統計レポート';

  @override
  String get statsFlows => 'リソース履歴';

  @override
  String get statsMeowfficer => 'オフニャ評価';

  @override
  String get refreshLoot => 'ドロップを更新';

  @override
  String get clearMeow => 'スコアレポートをクリア';

  @override
  String get noData => 'データがありません。実行中のインスタンスに接続してください';

  @override
  String get deviceTitle => 'デバイス制御';

  @override
  String get deviceSubtitle => '仮想ディスプレイ・アクセシビリティ・タッチ操作・電源ツール';

  @override
  String get devicePrivilege => '権限とモード';

  @override
  String get deviceVdSettings => '仮想ディスプレイ設定';

  @override
  String get deviceVdApply => '解像度/FPS を適用';

  @override
  String get devicePowerTools => '画面点灯・ロック解除・ターゲット操作';

  @override
  String get deviceAdbPairing => '無線 ADB ペアリング';

  @override
  String get deviceAdbNotify => '通知からペアリング';

  @override
  String get devicePreview => '画面プレビュー(タップ・スワイプ対応)';

  @override
  String get manageTitle => '管理・診断';

  @override
  String get manageSubtitle => '接続・更新チャネル・バックグラウンド維持・フローティング・診断';

  @override
  String get manageUpdates => 'Runtime とアプリの更新';

  @override
  String get manageMirrors => 'ダウンロード元と Mirror醬';

  @override
  String get manageKeepalive => 'バックグラウンド維持';

  @override
  String get manageOverlays => 'フローティング・枠・消灯・ウィジェット';

  @override
  String get manageSecurity => 'セキュリティロック';

  @override
  String get manageOcr => 'CoreML · MNN 推論エンジン';

  @override
  String get manageLogsStorage => 'ログ管理とストレージ診断';

  @override
  String get manageLicensesAbout => 'ライセンスと情報';

  @override
  String get testSampleOcr => 'テスト';

  @override
  String get ocrHardwareAcceleration => 'ハードウェア加速度を試す';

  @override
  String get ocrHardwareAccelerationDesc => '設定値です。実際のバックエンドは検証結果を優先します';

  @override
  String get ocrActiveBackend => '現在のバックエンド';

  @override
  String get ocrBackendCpu => 'MNN CPU';

  @override
  String get ocrBackendFallback => '利用不可のため MNN CPU を使用';

  @override
  String get ocrDiagnostics => 'OCR 検証診断';

  @override
  String get ocrDiagnosticsRunning => '検証中…';

  @override
  String get ocrDiagnosticsPassed => '検証成功';

  @override
  String get ocrDiagnosticsFailed => '検証失敗';

  @override
  String get ocrDiagnosticsSkipped => 'ハードウェア経路をスキップ';

  @override
  String get ocrRetryDiagnostics => '再検証';

  @override
  String get ocrHtpUnsupported => 'このビルドは Qualcomm HTP に非対応のためスキップしました';

  @override
  String ocrDiagnosticsSummary(Object active, Object requested) {
    return '要求：$requested · 実際：$active';
  }

  @override
  String ocrDiagnosticsDetail(Object model, Object ms) {
    return '$ms ms · モデル $model';
  }

  @override
  String get exportApLogs => 'AzurPilot 7日間のログを書き出し';

  @override
  String get exportHostLogs => '完全な診断パッケージを書き出し';

  @override
  String get cleanOldLogs => '7日より前のログを削除';

  @override
  String get clearCaches => 'キャッシュを安全に削除';

  @override
  String get storageMeasure => 'ストレージ使用量を集計';

  @override
  String get pinWidgetControl => 'コントロールウィジェットを追加 (4x2)';

  @override
  String get pinWidgetQuick => 'クイックスイッチウィジェットを追加 (2x1)';

  @override
  String get screenSaverNow => '今すぐ消灯運用へ';

  @override
  String get licensesSearch => 'コンポーネント名や SPDX ライセンスを検索…';

  @override
  String get connectionsTitle => 'AzurPilot 接続';

  @override
  String get localDevice => 'ローカル端末';

  @override
  String get connectionRelay => '中継';

  @override
  String get connectionsHint =>
      'QR ペアリング後は直接接続を優先し、EasyTier と Cloudflare を順に試します。';

  @override
  String get scanPairQr => 'ペアリング QR をスキャン';

  @override
  String get backToLocal => 'ローカルへ戻る';

  @override
  String get reconnect => '再接続';

  @override
  String get connectedNow => '接続中';

  @override
  String get connectDevice => 'この端末に接続';

  @override
  String get removeLocalRecord => 'ローカル記録を削除';

  @override
  String get scanPairQrTitle => 'AzurPilot ペアリング QR をスキャン';

  @override
  String get pairingNow => 'ペアリング中…';

  @override
  String get openQrOnOtherDevice => '別の端末の AzurPilot でペアリング QR を表示してください';

  @override
  String get rescan => '再スキャン';

  @override
  String get recoveryTitle => 'UI でエラーが発生しました';

  @override
  String get reloadUi => 'UI を再読み込み';

  @override
  String get collapseStack => 'スタックを折りたたむ';

  @override
  String get viewStack => 'スタックを表示';

  @override
  String get copyStack => 'スタックをコピー';

  @override
  String get copiedDetails => 'エラー詳細をコピーしました';

  @override
  String get clipboardUnavailable => 'クリップボードにアクセスできません';

  @override
  String get noStackAvailable => 'スタック情報がありません';

  @override
  String get failureViewText => '現在この内容を表示できません。再試行してください。';

  @override
  String get reloadAction => '再読み込み';

  @override
  String get viewError => 'エラーを表示';

  @override
  String get finish => '完了';

  @override
  String get statusRunning => '実行中';

  @override
  String get statusStarting => '起動中';

  @override
  String get statusInstalling => 'インストール中';

  @override
  String get statusReady => '準備完了';

  @override
  String get statusNotRunning => '停止中';

  @override
  String get privilegeRequiredChip => '未認証';

  @override
  String get privilegeRequiredHint => 'Shizuku などの特権が未設定です。タップして設定';

  @override
  String get statusUpdating => '更新中';

  @override
  String get statusLabel => '状態';

  @override
  String get tapToPause => '右のボタンでタスクを一時停止';

  @override
  String get tapToStart => '右のボタンでスケジューラを開始';

  @override
  String readyWithTasks(int n) {
    return '準備完了 · $n 件の予定タスク';
  }

  @override
  String get connectingLocalService => 'ローカルサービスに接続中...';

  @override
  String get waitingService => 'サービスの起動を待っています';

  @override
  String get customize => 'カスタマイズ';

  @override
  String get customResourceDisplay => 'リソース表示をカスタマイズ';

  @override
  String get allHiddenHint => 'すべて非表示です。右上の「カスタマイズ」から再選択できます。';

  @override
  String get waitingScheduler => 'サービスとスケジューラの接続を待っています...';

  @override
  String get noLogs => 'ログはまだありません';

  @override
  String get targetChangedError => '接続先が変更されました。もう一度操作してください。';

  @override
  String get clientsUnavailable => 'クライアント一覧を取得できません。再試行してください。';

  @override
  String get settingsSavedRestart => '保存しました。この AzurPilot の再起動後に有効になります。';

  @override
  String get invalidPairInfo => 'AzurPilot が無効なペアリング情報を返しました';

  @override
  String get invalidPairState => 'AzurPilot が無効なペアリング状態を返しました';

  @override
  String get saveApPassword => 'パスワード設定';

  @override
  String get apPasswordHint => '新しいパスワードを入力';

  @override
  String get passwordSavedRestart => 'パスワードを保存しました。この AzurPilot の再起動後に有効になります。';

  @override
  String get cfTunnelReady => 'Cloudflare トンネルは準備完了';

  @override
  String get cfDeviceRegistered => '端末は登録済み。接続時に Cloudflare トンネルを確立します';

  @override
  String cfCurrentState(String state) {
    return '現在の状態:$state';
  }

  @override
  String get lanAccess => 'LAN アクセス';

  @override
  String get lanAccessHint =>
      '同じネットワークの端末からパスワードで WebUI にアクセスできます。実行環境の再起動後に反映されます。';

  @override
  String get cfRemoteAccess => 'Cloudflare リモートアクセス';

  @override
  String get refreshStatus => '状態を更新';

  @override
  String get disableRemote => 'リモートアクセスを無効化';

  @override
  String get enableCloudflare => 'Cloudflare を有効化';

  @override
  String get restartLocalRuntime => 'ローカル Runtime を再起動';

  @override
  String get createPairQr => 'ペアリング QR を生成';

  @override
  String get recreatePairQr => 'QR を再生成';

  @override
  String get pairSuccess => 'ペアリング成功';

  @override
  String get qrExpired => 'QR の有効期限が切れました。再生成してください。';

  @override
  String get pairWithOtherDevice => '別の端末でスキャンしてください。QR は 5 分間有効です。';

  @override
  String get pairQrSemantic => 'AzurPilot ワンタイムペアリング QR';

  @override
  String get authorizedClients => '認可済みクライアント';

  @override
  String get noAuthorizedClients => '認可済みクライアントはありません';

  @override
  String get revokeAuth => '認可を取り消す';

  @override
  String get allowNotificationOrSplit => '通知を許可するか、分割画面で手動ペアリングしてください。';

  @override
  String get pairingNotifyOn =>
      'ペアリング通知を有効にしました。システムの無線デバッグで「ペアリングコードを使用」を選択してください。';

  @override
  String get embeddedActivated => '内蔵サービスは有効化済み';

  @override
  String get opFailedRetry => '操作に失敗しました。再試行してください。';

  @override
  String get opFailedCheckAdb => '操作に失敗しました。無線デバッグ設定を確認してください。';

  @override
  String get embeddedShizukuTitle => '権限管理';

  @override
  String get privilegeBackendTitle => '特権バックエンド';

  @override
  String get startLabel => '起動';

  @override
  String get openDeveloperOptions => '開発者向けオプションを開く';

  @override
  String get oneTapPair => 'ワンタップペアリング';

  @override
  String get pcAdbAuthTitle => 'PC ADB 認証';

  @override
  String get copyAdbCommand => 'コピー';

  @override
  String get copiedAdbCommand => 'PC 認証コマンドをコピーしました';

  @override
  String get authorizeRoot => 'Root を認証';

  @override
  String get rootGrantedLabel => 'Root 認証済み';

  @override
  String get connectingShort => '接続中';

  @override
  String get externalShizukuGranted => '外部 Shizuku は許可済み';

  @override
  String get notActivated => '未有効化';

  @override
  String get noManagerNeeded => '別途マネージャーのインストールは不要';

  @override
  String get activateBenefit =>
      '有効化すると仮想ディスプレイ・スクリーンショット・タッチが使えます。再起動までオフライン再接続に対応し、端末再起動後は再度有効化が必要です。';

  @override
  String get startOrReconnect => '起動 / オフライン再接続';

  @override
  String get openDebugSettings => 'システムの開発者向け設定を開く';

  @override
  String get backToApp => 'アプリに戻る';

  @override
  String get devicePairing => '端末ペアリング';

  @override
  String get pairingGuide =>
      '無線デバッグを有効にし「ペアリングコードを使用」を選択します。通知から入力するか、分割画面で下のペアリングポートと 6 桁コードを入力してください。';

  @override
  String get legacyAdbGuide =>
      'Android 9–10 では PC で ADB TCP モードを有効にしてから起動してください。';

  @override
  String get notifyQuickPair => '通知からクイックペアリング';

  @override
  String get pairPort => 'ペアリングポート';

  @override
  String get pairCodeHint => '6 桁のペアリングコード';

  @override
  String get pairAndStart => 'ペアリングして起動';

  @override
  String get specifyConnectPort => '接続ポートを指定';

  @override
  String get wirelessConnectPort => '無線デバッグの接続ポート';

  @override
  String get connectPortExplain => '無線デバッグのメイン画面にある接続ポートです。ペアリング画面のポートとは異なります。';

  @override
  String get connectAndStart => '接続して起動';

  @override
  String get authOnPrimaryTip => 'ゲームの認証はメイン画面で行われています';

  @override
  String get captureUpdatedTip => 'フレームを更新しました';

  @override
  String get selectGameVersion => 'ゲームバージョンを選択';

  @override
  String get gameLaunchedTip => 'ゲームを仮想ディスプレイで開きました';

  @override
  String get launchRequestedTip => '起動を要求しました。仮想ディスプレイを確認してください。';

  @override
  String get gameClosedTip => 'ゲームを終了しました';

  @override
  String get closeGameTitle => 'ゲームを終了しますか？';

  @override
  String get closeGameBody =>
      'ゲームウィンドウを終了し、後処理の後に仮想ディスプレイを閉じます。ダウンロードや展開中は完了をお待ちください。';

  @override
  String get forceQuitEllipsis => '強制終了…';

  @override
  String get exitNormally => '通常終了';

  @override
  String get forceQuitTitle => 'ゲームを強制終了しますか？';

  @override
  String get forceQuitBody => 'ゲームがフリーズした時のみ使用してください。ダウンロードや展開中は完了をお待ちください。';

  @override
  String get forceQuit => '強制終了';

  @override
  String get connectServiceFirstTip => '先に AzurPilot サービスの接続をお待ちください';

  @override
  String taskTriggeredTip(String label) {
    return '実行しました:$label';
  }

  @override
  String get remoteDevice => 'リモート端末';

  @override
  String get remotePreviewOnlyHint => 'リモート接続はプレビューのみ対応。タッチ操作はッスト端末で行ってください。';

  @override
  String get remotePreviewTitle => 'リモート画面プレビュー';

  @override
  String currentInstance(String instance) {
    return '現在のインスタンス:$instance';
  }

  @override
  String get noInstanceSelected => 'インスタンス未選択';

  @override
  String updatedAt(String time) {
    return '更新日時:$time';
  }

  @override
  String get autoCaptureHint => 'タスク実行中に最新スクリーンショットを自動送信します';

  @override
  String get waitingRemoteReconnect => 'リモート接続の復帰を待っています…';

  @override
  String get notConnectedShort => '未接続';

  @override
  String get connectionFailed => '接続失敗';

  @override
  String get connectionAuthRequired => '認証が必要';

  @override
  String get previewing => 'プレビュー中';

  @override
  String get waitingFrame => 'フレーム待ち';

  @override
  String get autoRefreshPreview => 'プレビュー自動更新';

  @override
  String get autoRefreshExplain => '3 秒ごとに preview.capture で最新フレームを取得します';

  @override
  String get refreshNow => '今すぐ更新';

  @override
  String get decodeFailed => 'フレームのデコードに失敗しました。更新してください。';

  @override
  String get remoteNotConnected => 'リモート端末未接続。接続状態を確認してください。';

  @override
  String get selectInstanceFirst => '先にッームまたは設定でインスタンスを選択してください';

  @override
  String get noPreviewYet => 'プレビューはまだありません。ッストがタスクを開始すると表示されます。';

  @override
  String get launchGame => 'ゲームを起動';

  @override
  String get backToVirtual => '仮想ディスプレイへ戻る';

  @override
  String get loginOnPrimary => 'メイン画面でログイン';

  @override
  String get closeGame => 'ゲームを終了';

  @override
  String get semiAuto => 'セミオートタップ';

  @override
  String get eventStory => 'イベントストーリー';

  @override
  String get primaryAccessibilityHint =>
      'メイン画面のアクセシビリティモードです。タスクは本体画面で直接実行されます';

  @override
  String get vdReadyWaiting => '仮想ディスプレイは準備完了。ゲーム画面を待っています';

  @override
  String get gameNotStartedHint => 'ゲームが未起動です。下のボタンでゲームと仮想ディスプレイを起動してください。';

  @override
  String get refreshFrame => '画面を更新';

  @override
  String get frameUnavailable => 'フレームを利用できません。更新してください。';

  @override
  String get connectionsAndPairing => '接続とペアリング';

  @override
  String get logViewer => 'ログ表示';

  @override
  String get storageSpace => 'ストレージ';

  @override
  String get settingsLabel => '設定';

  @override
  String get language => '言語';

  @override
  String get theme => 'テーマ';

  @override
  String get virtualDisplaySection => '操作モード';

  @override
  String get keepAliveSection => 'セキュリティと動作';

  @override
  String get extrasSection => '追加機能';

  @override
  String get primaryScreen720pHint =>
      'メイン画面モードを使用するには、メイン画面の解像度を 720P に設定する必要があります';

  @override
  String get updatesMirrorsSection => 'ソフトウェア更新';

  @override
  String get ocrEngine => 'OCR エンジン';

  @override
  String get others => 'その他';

  @override
  String get licensesTitle => 'オープンソースとライセンス';

  @override
  String get about => '情報';

  @override
  String get savedDevices => '保存済み端末';

  @override
  String get tapToConnect => 'タップして接続';

  @override
  String get remove => '削除';

  @override
  String get customAccentColor => 'カスタムアクセントカラー (HEX)';

  @override
  String get themeMode => 'テーマモード';

  @override
  String get pureBlackMode => 'ピュアブラックモード';

  @override
  String get standardBlack => '標準';

  @override
  String get pureBlackLabel => 'ピュアブラック';

  @override
  String get accentColor => 'アクセントカラー';

  @override
  String get liquidGlass => 'リキッドグラス';

  @override
  String get offLabel => 'なし';

  @override
  String get qualityStandard => '標準';

  @override
  String get qualityUltra => 'ウルトラ';

  @override
  String get fontLabel => 'フォント';

  @override
  String get appFontLabel => 'アプリフォント';

  @override
  String get textScale => '文字スケール';

  @override
  String get customLabel => 'カスタム';

  @override
  String get textScaleDesc => 'アプリ内の文字がこのサイズで表示されます';

  @override
  String get replayOobe => 'ウェルカムツアーを再表示';

  @override
  String get displayMode => '表示モード';

  @override
  String get modeLabel => 'モード';

  @override
  String get vdMode => '仮想ディスプレイ';

  @override
  String get primaryA11yMode => 'メイン画面アクセシビリティ';

  @override
  String get refreshRate => 'リフレッシュレート';

  @override
  String get defaultLabel => 'デフォルト';

  @override
  String get screensaverWidgetsSection => '消灯とウィジェット';

  @override
  String get autoScreensaver => 'タスク開始時に自動で消灯運用へ';

  @override
  String get screensaverBrightness => '消灯時の輝度';

  @override
  String get pinControlRequested => '4x2 コントロールウィジェットのピン留めをシステムに要求しました';

  @override
  String get pinQuickRequested => '2x1 クイックスイッチウィジェットのピン留めをシステムに要求しました';

  @override
  String get pinUnsupported => 'ランチャーが自動ピン留めに対応していません。ッーム画面に手動で追加してください';

  @override
  String get keepAlive => 'バックグラウンド維持';

  @override
  String get enableKeepAlive => '多重バックグラウンド維持を有効化';

  @override
  String get batteryWhitelist => '電池最適化の除外';

  @override
  String get overlayPermission => 'オーバーレイ権限';

  @override
  String get appLock => 'アプリロック';

  @override
  String get appLockDesc => 'バックグラウンドや消灯後に再認証が必要です';

  @override
  String get noLockCredentials => '端末にロック認証が設定されていません';

  @override
  String get versionCheck => 'バージョンと確認';

  @override
  String get hostVersion => 'アプリバージョン';

  @override
  String get currentVersion => '現在';

  @override
  String get upToDate => '最新です';

  @override
  String get updateAvailable => '更新あり';

  @override
  String get notChecked => '未確認';

  @override
  String get checkUpdates => '更新を確認';

  @override
  String get checkingUpdates => '確認中…';

  @override
  String get updateRuntime => 'Runtime を更新';

  @override
  String get updateNetworkError =>
      'ネットワーク接続に失敗しました。通信環境を確認するか、ダウンロード元を切り替えて再試行してください。';

  @override
  String get runtimeUpdatePrompt => '新しい Runtime があります。今すぐ更新しますか？';

  @override
  String installAppUpdate(String version) {
    return 'アプリ更新をインストール ($version)';
  }

  @override
  String get updateDialogTitle => '新しいバージョンがあります';

  @override
  String updateDialogBody(String version) {
    return 'AzurPilot $version が公開されました。今すぐ更新しますか？';
  }

  @override
  String get updateDownloadingTitle => '更新をダウンロード中';

  @override
  String get updateReadyTitle => '新しいバージョンがあります';

  @override
  String get updateReadySubtitle => 'ダウンロード後にインストールを開始します';

  @override
  String get updateAppReadyHint => 'システムの案内に従ってインストールしてください。';

  @override
  String get updateRuntimeReadyHint => 'Runtime を展開してサービスを自動で再起動します。';

  @override
  String get updateInstallButton => 'ダウンロードしてインストール';

  @override
  String get stopDownloadTitle => 'ダウンロードを停止しますか？';

  @override
  String get stopDownloadHint => 'ダウンロード済みの部分は削除されます。';

  @override
  String get keepDownloading => 'ダウンロードを続ける';

  @override
  String get stopDownload => '停止する';

  @override
  String get hideProgress => '進捗を隠す';

  @override
  String get updateFailedTitle => '更新に失敗しました';

  @override
  String get updateLater => '後で通知';

  @override
  String get updateNow => '今すぐ更新';

  @override
  String get updateNotify => '新バージョンの通知';

  @override
  String get updateNotifyDesc => 'バックグラウンドで新バージョンを見つけたら通知します';

  @override
  String get grantInstallPermission => 'インストール権限を許可';

  @override
  String get sourceRestartHint =>
      'ダウンロード元または MirrorChyan CDK を変更すると、実行中のタスクが一時停止し、アプリが自動的に再起動します。';

  @override
  String get downloadChannel => 'ダウンロードチャネル';

  @override
  String get autoCheck => '自動確認';

  @override
  String get dailyCheckUpdates => '自動で更新を確認';

  @override
  String get cdkInputNew => '新しい CDK で上書き。空欄でクリア';

  @override
  String get cdkInputPlaceholder => 'Mirror醬 CDK を入力';

  @override
  String get cdkSetShort => 'CDK 設定済み';

  @override
  String get cdkUpdateClear => 'Mirror醬 CDK を更新 / クリア';

  @override
  String get cdkSet => 'Mirror醬 CDK を設定';

  @override
  String get mnnStrategy => 'MNN 推論ストラテジー';

  @override
  String get inferenceThreads => '推論スレッド';

  @override
  String get autoThreads => '自動スレッド';

  @override
  String nThreads(int n) {
    return '$n スレッド';
  }

  @override
  String get inferencePrecision => '推論精度';

  @override
  String get fp16Label => 'FP16 低精度';

  @override
  String get highPrecision => '高精度';

  @override
  String get stdPrecision => '標準精度';

  @override
  String get viewLocalCrashLogs => 'ローカル / クラッシュログ';

  @override
  String cleanedLogs(int n) {
    return '期限切れログを $n 件削除しました';
  }

  @override
  String get storageRuntimeRootfs => 'Debian 実行環境';

  @override
  String get storagePythonDeps => 'Python 依存環境';

  @override
  String get storageRollback => '更新ロールバック';

  @override
  String get storageStaging => '更新ステージング';

  @override
  String get storageDownloads => 'Runtime ダウンロード';

  @override
  String get storageApCode => 'AzurPilot コアコード';

  @override
  String get storageCache => 'キャッシュ';

  @override
  String get storageApk => 'アプリと APK';

  @override
  String get storageNativeLibs => 'ネイティブライブラリ';

  @override
  String get storageLogs => 'ログデータ';

  @override
  String get storageConfig => '設定データ';

  @override
  String get storageScreenshots => 'スクリーンショット';

  @override
  String get storageOcrModels => 'OCR モデルキャッシュ';

  @override
  String get storageOther => 'その他';

  @override
  String get storageRuntimeRootfsDesc => 'AzurPilot の実行に必要なシステム環境と依存';

  @override
  String get storageRollbackDesc => 'アップグレード用に保持されるロールバック。削除して空き容量を確保できます';

  @override
  String get storageApCodeDesc => 'スクリプトと自動化モジュール';

  @override
  String get storageCacheDesc => '実行時に生成される一時キャッシュ。削除しても影響ありません';

  @override
  String get storageApkDesc => 'ッストアプリのリソース';

  @override
  String get storageLogsDesc => '実行ログとクラッシュ診断';

  @override
  String get measuring => '集計中…';

  @override
  String get usedSpace => '使用済み容量';

  @override
  String cleanedCache(String size) {
    return 'キャッシュを $size クリアしました';
  }

  @override
  String get clearAction => 'クリア';

  @override
  String deletedRollback(String size) {
    return 'ロールバックを $size 削除しました';
  }

  @override
  String get aboutDesc =>
      'PRoot Debian 24.04・MNN OCR・Cloudflare Quick Tunnel ベースのスタンドアロン Android クライアント。';

  @override
  String get versionLabel => 'バージョン';

  @override
  String get licenseAgreement => 'ライセンス';

  @override
  String get localCrashLogs => 'ローカル / クラッシュログ';

  @override
  String get loadOlderLogs => '古いログを読み込む';

  @override
  String get noContent => '内容がありません';

  @override
  String openComponents(int n) {
    return 'オープンソース ($n)';
  }

  @override
  String get filterAll => 'すべて';

  @override
  String get filterCore => 'コア';

  @override
  String get filterLibs => 'ライブラリ';

  @override
  String get dragToSort => 'ドラッグで並べ替え';

  @override
  String get notSet => '未設定';

  @override
  String get emptyStorage => '空ストレージ';

  @override
  String get storageChip => 'ストレージ';

  @override
  String get readOnly => '読み取り専用';

  @override
  String get noneSelected => '未選択';

  @override
  String get filterSyntax => 'フィルター構文';

  @override
  String get deleteLabel => '削除';

  @override
  String confirmDeleteInstance(String inst) {
    return 'インスタンス $inst を削除しますか？';
  }

  @override
  String copiedInstanceJson(String inst) {
    return '$inst の設定 JSON をコピーしました';
  }

  @override
  String sanitizedSavedTo(String name) {
    return '整形してインポートライブラリに保存しました:$name';
  }

  @override
  String sanitizedApplied(int changes, int batches) {
    return '$changes 件の変更を適用しました($batches バッチ)';
  }

  @override
  String sanitizedAppliedWithRemoved(int changes, int batches, int removed) {
    return '$changes 件の変更を適用し($batches バッチ)、非対応の $removed 項目を除外しました';
  }

  @override
  String get importPresetNameHint => 'インポートプリセット名(ライブラリ登録時に使用)';

  @override
  String get otherConfigSection => 'その他の設定';

  @override
  String get serviceRemoteSection => 'サービスとリモート';

  @override
  String get deploySettingsDesc => 'グローバルサーバーとリモートペアリング設定';

  @override
  String get reloadConfig => '設定を再読み込み';

  @override
  String get waitingConnectService => 'AzurPilot サービスの接続を待っています…';

  @override
  String get readingConfigs => '設定一覧を読み込み中…';

  @override
  String get viewFleetsHint => '水上艦隊 6 隊と潜水艦隊 2 隊の編成を表示';

  @override
  String get enabledLabel => '有効';

  @override
  String get disabledLabel => '無効';

  @override
  String get saveResultError => '保存結果が不正です。設定を再読み込みしてください';

  @override
  String runTool(String title) {
    return '$title を実行';
  }

  @override
  String get confirmRun => '実行する';

  @override
  String get confirmRunBody => 'このツールタスクを即時実行し、現在のアイドル スケジュールを上書きします。続行しますか？';

  @override
  String get toolExecution => 'ツール実行';

  @override
  String get runToolOnceDesc => 'このツールタスクを 1 回だけ実行します';

  @override
  String get quickTime => 'クイック時刻';

  @override
  String get runNow => '今すぐ実行';

  @override
  String get setNow => '現在時刻に設定';

  @override
  String get resetTime => 'リセット (2020-01-01)';

  @override
  String jsonError(String error) {
    return 'JSON エラー:$error';
  }

  @override
  String get newInstanceDialog => '新規 AzurPilot インスタンス';

  @override
  String get enterInteger => '整数を入力してください';

  @override
  String get enterNumber => '有効な数値を入力してください';

  @override
  String get notAssigned => '未編成';

  @override
  String get unknownShip => '不明な艦船';

  @override
  String moodValue(int n) {
    return '気分 $n';
  }

  @override
  String get scanControl => 'スキャン制御';

  @override
  String get scanUpdateMood => 'スキャン時に気分を更新';

  @override
  String get stopFleetScan => '艦隊スキャンを停止';

  @override
  String get runFleetScan => '艦隊スキャンを実行';

  @override
  String get scanningFleets => '艦隊編成をスキャン中…';

  @override
  String get fleetScanDesc => '水上艦隊 6 隊と潜水艦隊 2 隊をスキャンします';

  @override
  String get processing => '処理中…';

  @override
  String get fleetScanFooter => '同じ艦船を複数の待機編成に重複して入れないでください。';

  @override
  String fleetN(int n) {
    return '第 $n 艦隊';
  }

  @override
  String get vanguard => '前衛';

  @override
  String get mainFleet => '主力';

  @override
  String subFleetN(int n) {
    return '潜水艦隊 $n';
  }

  @override
  String get submarine => '潜水艦';

  @override
  String get meowReport => 'オフニャ評価レポート';

  @override
  String get loadingMeowReport => '評価レポートを読み込み中…';

  @override
  String get noMeowResults => '評価結果はまだありません';

  @override
  String meowCount(int n) {
    return 'オフニャ $n 匹';
  }

  @override
  String generatedAt(String time) {
    return '生成日時:$time';
  }

  @override
  String scorePoints(int n) {
    return '$n 点';
  }

  @override
  String get meowDefault => 'オフニャ';

  @override
  String get opsiSimulator => '大世界シミュレーター';

  @override
  String get simRunning => 'シミュレーション実行中';

  @override
  String simState(String state) {
    return 'シミュレーター状態:$state';
  }

  @override
  String simProgress(int completed, int total) {
    return '進捗:$completed / $total';
  }

  @override
  String get simOutputEstimate => 'シミュレーション成果の推定';

  @override
  String simOutputResult(String cl1, String meow, String coin) {
    return '侵蝕1:$cl1 · オフニャ:$meow · 作戦貨幣:$coin';
  }

  @override
  String get listSort => 'リスト並び替え';

  @override
  String get rawText => '生テキスト';

  @override
  String get restoreDefaults => 'デフォルトに戻す';

  @override
  String get rawPriorityExpr => '優先度の生式';

  @override
  String get saving => '保存中…';

  @override
  String get applyAndSave => '適用して保存';

  @override
  String get pinToTop => '最前面に固定';

  @override
  String simOutputFull(String cl1, String meow, String ap, String coin) {
    return '侵蝕1:$cl1 · オフニャ:$meow · AP:$ap · 作戦貨幣:$coin';
  }

  @override
  String get setStartTime => '開始時刻を設定';

  @override
  String get setEndTime => '終了時刻を設定';

  @override
  String get metricSelect => '指標選択';

  @override
  String get onlyFirstItem => '先頭のみ表示';

  @override
  String get fullscreenView => '全画面表示';

  @override
  String get noSampleData => 'サンプルデータがありません。タスク実行後に自動記録されます';

  @override
  String get startAfterEndError => '開始時刻は終了時刻より後にはできません';

  @override
  String get chartHint => 'チャートをタップ・スワイプすると正確な値を確認できます。ダブルタップでカーソル解除、長押しで単独表示。';

  @override
  String get chartType => 'チャート種別';

  @override
  String get candlestickOHLC => 'ローソク足(始値高値安値終値)';

  @override
  String get candlestickPlusLine => 'ローソク足 + 折れ線';

  @override
  String get coloredRise => '上昇/下落色分け曲線';

  @override
  String get lineChart => '折れ線';

  @override
  String get yAxisMode => '縦軸モード';

  @override
  String get unifiedAxis => '統一縦軸';

  @override
  String get dualAxis => '2 軸分割';

  @override
  String get sampleGranularity => 'サンプル粒度';

  @override
  String get perRecord => '全レコード';

  @override
  String get fiveMinutes => '5 分';

  @override
  String get oneHour => '1 時間';

  @override
  String get oneDay => '1 日';

  @override
  String get yAxisFromZero => '縦軸を 0 から開始';

  @override
  String get timeRangeFilter => '時間範囲フィルター';

  @override
  String get allTime => '全期間';

  @override
  String get earliest => '最古';

  @override
  String get latest => '最新';

  @override
  String get adjust => '調整';

  @override
  String get mainCandleSuffix => ' · 主ローソク';

  @override
  String get overlaySuffix => ' · 疊加線';

  @override
  String get noDataSuffix => ' (データなし)';

  @override
  String get setAsMainCandle => '主ローソクに設定';

  @override
  String get latestValue => '最新値';

  @override
  String get rangeChange => '区間変化';

  @override
  String get maxValue => '最大値';

  @override
  String get minValue => '最小値';

  @override
  String get avgValue => '平均値';

  @override
  String get rawRecords => '生レコード';

  @override
  String multiCompare(int n) {
    return '複数指標比較 ($n)';
  }

  @override
  String get cardView => 'カード表示';

  @override
  String get compactRows => 'コンパクト行';

  @override
  String get mainCandleTag => ' (主ローソク)';

  @override
  String changeWithRange(String change, String min, String max) {
    return '変化 $change · $min~$max';
  }

  @override
  String get noDataShort => 'データなし';

  @override
  String ohlcSummary(
    String label,
    String open,
    String high,
    String low,
    String close,
    String delta,
  ) {
    return '$label: 始 $open · 高 $high · 安 $low · 終 $close ($delta)';
  }

  @override
  String get noFlowData => '選択範囲にリソースフローデータがありません';

  @override
  String get flowSankey => 'リソース流向サンキー';

  @override
  String get clearHighlight => 'ハイライト解除';

  @override
  String get standardTable => '標準テーブル';

  @override
  String get compactRowsView => 'コンパクト行表示';

  @override
  String rowsPerPage(int n) {
    return '$n 行/ページ';
  }

  @override
  String rowsPerPageN(int n) {
    return '1 ページ $n 行';
  }

  @override
  String get exportTable => 'テーブルを書き出し';

  @override
  String get copyCsv => 'CSV をコピー';

  @override
  String get csvCopied => 'CSV をコピーしました';

  @override
  String get copyJson => 'JSON をコピー';

  @override
  String get tableCopied => 'テーブルデータをコピーしました';

  @override
  String get searchTable => 'テーブルを検索…';

  @override
  String get noMatchingRecords => '一致するレコードがありません';

  @override
  String get prevPage => '前のページ';

  @override
  String get nextPage => '次のページ';

  @override
  String pageIndicator(int current, int total) {
    return '$current / $total ページ';
  }

  @override
  String get storageInventory => '倉庫在庫棚卸';

  @override
  String filterWithCount(int n) {
    return 'フィルター ($n)';
  }

  @override
  String get filterLabel => 'フィルター';

  @override
  String get inStockTotal => '在庫 / 合計';

  @override
  String get notFound => '未発見';

  @override
  String get itemCategories => 'アイテム分類';

  @override
  String get stockStatusMulti => '在庫状態(複数選択)';

  @override
  String get inStockPositive => '在庫あり (>0)';

  @override
  String get zeroQuantity => '数量 0';

  @override
  String get categoriesMulti => 'アイテム分類(複数選択)';

  @override
  String get allCategories => '全分類';

  @override
  String get searchItems => 'アイテム名や分類を検索…';

  @override
  String get sortByAmount => '数量順';

  @override
  String get sortByName => '名前順';

  @override
  String get defaultSort => 'デフォルト順';

  @override
  String get sortAmountDesc => '数量降順';

  @override
  String get sortByNameLabel => '名前順';

  @override
  String matchedItems(int n) {
    return '$n 件のアイテムが一致';
  }

  @override
  String get gridView => 'グリッド';

  @override
  String get listView => 'リスト';

  @override
  String get noMatchingItems => '一致する在庫アイテムがありません';

  @override
  String get resetFilters => 'フィルターをリセット';

  @override
  String get itemLabel => 'アイテム';

  @override
  String storageItems(int n) {
    return '在庫アイテム ($n)';
  }

  @override
  String get stockLabel => '在庫補充';

  @override
  String get balanceLabel => '純収支';

  @override
  String get selectAll => 'すべて選択';

  @override
  String get resOil => '石油';

  @override
  String get resCoin => '物資';

  @override
  String get resGem => 'ダイヤ';

  @override
  String get resCube => 'キューブ';

  @override
  String get resActionPoint => '行動力';

  @override
  String get resCore => 'コア';

  @override
  String get resMedal => '勲章';

  @override
  String get resMerit => '戦果';

  @override
  String get resGuildCoin => '艦隊コイン';

  @override
  String get resYellowCoin => '作戦補給勲章';

  @override
  String get resPurpleCoin => '特別交換券';

  @override
  String get resChip => '心智チップ';

  @override
  String get resFood => '寮園フード';

  @override
  String get resFurnitureCoin => '家具コイン';

  @override
  String get resGachaTicket => '建造チケット';

  @override
  String get catResources => '資源推移';

  @override
  String get catAction => '出撃統計';

  @override
  String get catOpsi => '大型作戦';

  @override
  String get catCommission => '委託統計';

  @override
  String get catShips => '艦船ドロップ';

  @override
  String get catLoot => '大世界ドロップ';

  @override
  String get catResearch => '開発分析';

  @override
  String get catStorage => '在庫棚卸';

  @override
  String get periodDayLabel => '直近 N 日 / 今日';

  @override
  String get periodWeek => '今週';

  @override
  String get periodMonth => '指定月';

  @override
  String get todayLabel => '今日';

  @override
  String nearNDays(Object d) {
    return '直近 $d 日';
  }

  @override
  String daysUnit(Object d) {
    return '$d 日';
  }

  @override
  String get researchPhase1 => '一期開発';

  @override
  String get researchPhase2 => '二期開発';

  @override
  String get researchPhase3 => '三期開発';

  @override
  String get researchPhase4 => '四期開発';

  @override
  String get researchPhase5 => '五期開発';

  @override
  String get researchPhase6 => '六期開発';

  @override
  String get researchPhase7 => '七期開発';

  @override
  String get researchPhase8 => '八期開発';

  @override
  String get researchPhase9 => '九期開発';

  @override
  String get researchConsumable => '消費アイテム';

  @override
  String get evConfirmed => '確認済み';

  @override
  String get evRecognition => '認識';

  @override
  String get evObserved => '観測';

  @override
  String get evAdjustment => '調整';

  @override
  String get taskUnattributed => '未帰属の変更';

  @override
  String get taskOilControl => '燃料管理';

  @override
  String get oilTargetInvalid => '目標燃料量は 1000〜24999 の間で入力してください';

  @override
  String get oilControlSaved => '燃料管理を保存しました';

  @override
  String get colTime => '時刻';

  @override
  String get colResource => 'リソース';

  @override
  String get colTask => '任務';

  @override
  String get colOperation => '操作';

  @override
  String get colNetChange => '純変動';

  @override
  String get colEvidence => '根拠';

  @override
  String get colMetric => '指標';

  @override
  String get colUnit => '単位';

  @override
  String get colValue => '値';

  @override
  String get colSource => 'ソース';

  @override
  String get colNote => '備考';

  @override
  String get colIncome => '収入';

  @override
  String get colExpense => '支出';

  @override
  String get colCount => '回数';

  @override
  String get colStock => '現在庫存';

  @override
  String get colCategory => 'カテゴリ';

  @override
  String get colStatus => 'ステータス';

  @override
  String get colAmount => '数量';

  @override
  String copiedDemoFlows(Object n) {
    return 'サンプルフロー CSV（$n 件）をコピーしました';
  }

  @override
  String copiedAllFlowsCsv(Object n) {
    return '全フロー CSV（$n 件）を出力してコピーしました';
  }

  @override
  String get tableDetailFallback => '明細表';

  @override
  String get copiedReportCsv => 'レポート CSV をクリップボードにコピーしました';

  @override
  String get reportManagerTitle => 'レポート項目のカスタマイズ';

  @override
  String get showTrendChart => 'トレンドチャートを表示';

  @override
  String get showRawTable => '生データ表を表示';

  @override
  String get moveUp => '上へ移動';

  @override
  String get moveDown => '下へ移動';

  @override
  String get applyLabel => '適用';

  @override
  String get customFlowRangeTitle => 'フローの期間を指定';

  @override
  String get startTimeHint => '開始時刻 (YYYY-MM-DD HH:MM)';

  @override
  String get endTimeHint => '終了時刻 (YYYY-MM-DD HH:MM)';

  @override
  String get customRangeBothRequired => 'カスタム期間は開始と終了の両方が必要です';

  @override
  String get clearMeowReportTitle => 'ネコ司令評価レポートをクリア';

  @override
  String get confirmClear => 'クリアする';

  @override
  String get clearMeowReportBody =>
      '現在のインスタンスの評価レポートファイルを削除します。再度「ネコ司令評価」タスクを実行すると再生成されます。';

  @override
  String get demoReportCleared => 'サンプル評価レポートをクリアしました';

  @override
  String get meowReportCleared => '評価レポートをクリアしました';

  @override
  String get exitDemoPreview => 'サンプルプレビューを終了';

  @override
  String get demoDataPreview => 'サンプルデータプレビュー';

  @override
  String get previewDemoData => 'サンプルデータを表示';

  @override
  String get previewDemoDesc => 'モックのレポート・フロー・ネコ司令評価を流し込んでページを確認できます';

  @override
  String get tabCharts => '推移';

  @override
  String get tabReport => 'レポート';

  @override
  String get tabFlows => 'フロー';

  @override
  String get tabMeow => 'ネコ司令';

  @override
  String get demoPreviewOn => 'サンプルプレビュー中（右上のフラスコアイコンで終了）';

  @override
  String get filterConditions => '絞り込み条件';

  @override
  String get resourceType => 'リソース種別';

  @override
  String get statPeriod => '集計期間';

  @override
  String get chartStyle => 'チャート形式';

  @override
  String get chartCandlestick => 'ローソク足（OHLC）';

  @override
  String get chartStackedRise => '騰落カラーライン';

  @override
  String get chartLine => '折れ線';

  @override
  String get noTrendData => 'トレンドデータはまだありません。タスク実行後に自動記録されます';

  @override
  String get latestNow => '最新値';

  @override
  String get rangePeak => '期間ピーク';

  @override
  String get reportFilters => 'レポートフィルタ';

  @override
  String get reportCategory => 'カテゴリ';

  @override
  String get timeGranularity => '時間粒度';

  @override
  String get statDays => '集計日数';

  @override
  String get statMonth => '集計月';

  @override
  String monthLockedHint(Object month) {
    return '$month ・「指定月」粒度時のみ切替可能';
  }

  @override
  String get chipLocked => 'ロック中';

  @override
  String get researchPhases => '開発シリーズ';

  @override
  String get opsiTasks => '大世界任務';

  @override
  String get refreshingLoot => 'ドロップ更新中…';

  @override
  String get customCategories => '項目のカスタマイズ';

  @override
  String enabledOfTotal(Object enabled, Object total) {
    return '$enabled/$total 件有効';
  }

  @override
  String get withSeries => 'シリーズあり';

  @override
  String get skipSeries => 'シリーズ照会をスキップ';

  @override
  String get exportReport => 'レポートを出力';

  @override
  String get exportCsvSafe => 'CSV 出力（数式注入対策）';

  @override
  String get exportJson => 'JSON 出力';

  @override
  String get copiedReportJson => 'レポート JSON をコピーしました';

  @override
  String categoryTrendDetail(Object label) {
    return '$label ・推移と詳細';
  }

  @override
  String rawRecordOf(Object label) {
    return '$label ・生データ';
  }

  @override
  String get rawSampleRecords => '生サンプル記録';

  @override
  String get noStatRecords => '現在の期間に統計記録はありません';

  @override
  String get backToMetricCards => '指標カードへ戻す';

  @override
  String harvestMetrics(Object label) {
    return '$label ・収穫指標';
  }

  @override
  String get coreHarvestMetrics => '主要収穫指標';

  @override
  String get tableView => 'テーブル表示';

  @override
  String get flowFilters => 'フローフィルタ';

  @override
  String get timeRange => '期間';

  @override
  String get last24h => '直近 24 時間';

  @override
  String get last7d => '直近 7 日';

  @override
  String get last30d => '直近 30 日';

  @override
  String get customRange => 'カスタム期間';

  @override
  String get taskFilter => '任務フィルタ';

  @override
  String get allTasks => 'すべての任務';

  @override
  String get exportFlows => 'フローを出力';

  @override
  String get exportingCsv => 'CSV をページング出力中…';

  @override
  String get exportAllFlowsCsvLabel => '全フローを CSV 出力';

  @override
  String get exportPageJson => '現在ページを JSON 出力';

  @override
  String get copiedFlowsJson => 'フロー JSON をコピーしました';

  @override
  String get allResources => 'すべてのリソース';

  @override
  String taskChipLabel(Object task) {
    return '任務: $task';
  }

  @override
  String get oilControlTitle => '燃料管理';

  @override
  String get enableOilControl => '燃料管理を有効化';

  @override
  String get oilTargetLabel => '目標燃料量';

  @override
  String get unsavedSuffix => '（未保存）';

  @override
  String get setOilTargetTitle => '目標燃料量を設定 (1000〜24999)';

  @override
  String get oilTargetValidator => '1000〜24999 の整数を入力してください';

  @override
  String get savingLabel => '保存中…';

  @override
  String get saveOilControl => '燃料管理を保存';

  @override
  String get chipPendingSave => '未保存';

  @override
  String get inventorySummaryTitle => 'リソース在庫と収支サマリー';

  @override
  String get searchResourceHint => 'リソース名を検索…';

  @override
  String get resourceBalance => 'リソース収支';

  @override
  String get colCalibration => '調整';

  @override
  String flowLedger(Object total) {
    return 'フロー明細 ($total)';
  }

  @override
  String get byTaskAggregate => '任務別集計';

  @override
  String meowScoreTitle(Object count) {
    return 'ネコ司令評価 ($count)';
  }

  @override
  String get refreshReport => 'レポートを更新';

  @override
  String get meowDisclaimer =>
      '評価は最新の「ネコ司令評価」タスクの結果で、フォアグラウンドでは 5 秒ごとに同期されます。参考情報として、実際の編成要件と併せてご判断ください。';

  @override
  String get searchMeowHint => 'ネコ名・タグ・メモを検索…';

  @override
  String get sortScore => 'スコア順';

  @override
  String get sortLevel => 'レベル順';

  @override
  String get noMeowReport => '評価レポートはまだありません';

  @override
  String get noMeowReportHint => '「設定 → ツール → ネコ司令評価」を一度実行すると自動表示されます';

  @override
  String get noMeowMatch => '一致するネコはいません';

  @override
  String get scoreListHint => '評価リスト（タップで基準詳細とリセール提案）';

  @override
  String get meowFallbackName => 'ネコ司令';

  @override
  String get chipMaxed => '最大レベル';

  @override
  String get chipLockedShort => 'ロック';

  @override
  String get chipInferred => '推定あり';

  @override
  String get storageItemOverview => 'アイテム概要';

  @override
  String get historyGranularity => '履歴粒度';

  @override
  String get historyDays => '履歴日数';

  @override
  String itemHistoryTitle(Object name) {
    return '$name ・在庫履歴';
  }

  @override
  String get historyRecords => '履歴';

  @override
  String get noItemHistory => 'このアイテムの在庫履歴はありません';

  @override
  String get axisXFallback => 'X軸';

  @override
  String get axisYFallback => 'Y軸';

  @override
  String get rubricFallback => '基準';

  @override
  String get primaryRubricSuffix => '（メイン）';

  @override
  String rubricSource(Object source) {
    return '基準の出典：$source';
  }

  @override
  String get chipMaxLevelFull => '最大レベル';

  @override
  String get inferredWarning => '一部の才能は画像認識による推定です。ゲーム内で再確認してください';

  @override
  String get rerollAdviceFallback => 'リセール提案';

  @override
  String otherRubrics(Object count) {
    return 'その他の基準 ($count)';
  }

  @override
  String talentsTitle(Object count) {
    return '才能 ($count)';
  }

  @override
  String get chipInferredShort => '推定';

  @override
  String get noHits => '該当なし';

  @override
  String sourceScreenshot(Object source) {
    return '出典スクリーンショット：$source';
  }

  @override
  String pointsInvested(Object points) {
    return '投入ポイント：$points';
  }

  @override
  String get doneLabel => '完了';

  @override
  String pointsCount(Object n) {
    return '$n 点';
  }

  @override
  String nextPageOf(Object pos, Object total) {
    return '次へ ($pos/$total)';
  }

  @override
  String scorePointsNum(Object score) {
    return '$score 点';
  }

  @override
  String get rollbackRuntime => '前の Runtime に切り替え';

  @override
  String get rollbackRuntimePrompt =>
      'タスクを一時停止して実行環境を切り替えます。インスタンス設定は保持されます。続行しますか？';

  @override
  String get noPreviousRuntime => '前の Runtime はありません';

  @override
  String get enterFraction => '0 から 1 までの数値を入力してください';

  @override
  String get floatingWindowSection => 'フローティングウィンドウ';

  @override
  String get floatingBallTitle => 'フローティングボール';

  @override
  String get floatingBallDesc => 'ドラッグ可能なボールを表示し、タップで操作パネルとログを開きます';

  @override
  String get borderOverlayTitle => '稼働フレーム表示';

  @override
  String get borderOverlayDesc => '自動化稼働中に画面端へアニメーション枠を表示します';

  @override
  String get overlayPermissionRequired => '先に他のアプリの上に重ねて表示する権限を許可してください';

  @override
  String get overlayStatusRunning => 'スケジューラ稼働中';

  @override
  String get overlayStatusReady => 'スケジューラ待機中';

  @override
  String get overlayStatusBusy => '処理中…';

  @override
  String get overlayStatusDisconnected => '未接続';

  @override
  String overlayCurrentTask(Object task) {
    return '実行中 · $task';
  }

  @override
  String get overlayStartRunner => '自動化を開始';

  @override
  String get overlayStopRunner => '自動化を停止';

  @override
  String get overlayScreensaver => '省電力画面';

  @override
  String get overlayLockPosition => '位置を固定';

  @override
  String get overlayUnlockPosition => '固定を解除';

  @override
  String get overlayBackToApp => 'アプリへ戻る';

  @override
  String get overlayLiveLogs => 'ライブログ';

  @override
  String get overlayNoLogs => 'ライブログはまだありません';
}
