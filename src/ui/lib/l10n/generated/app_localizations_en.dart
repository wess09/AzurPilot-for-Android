// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'AzurPilot';

  @override
  String get navOverview => 'Overview';

  @override
  String get navConfig => 'Config';

  @override
  String get navStats => 'Stats';

  @override
  String get navDevice => 'Device';

  @override
  String get navManage => 'Manage';

  @override
  String get localHost => 'Local';

  @override
  String get remotePrefix => 'Remote';

  @override
  String get initCore => 'Initializing Core…';

  @override
  String get devBuildNoticeTitle => 'Development Build';

  @override
  String get devBuildNoticeBody =>
      'This is a development test build. It may not work at all. Please roll back to a stable release.';

  @override
  String get devBuildNoticeAck => 'Got it';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get save => 'Save';

  @override
  String get refresh => 'Refresh';

  @override
  String get copy => 'Copy';

  @override
  String get infoCopied => 'Copied to clipboard';

  @override
  String get clear => 'Clear';

  @override
  String get share => 'Share';

  @override
  String get back => 'Back';

  @override
  String get next => 'Next';

  @override
  String get done => 'Get Started';

  @override
  String get skip => 'Skip';

  @override
  String get loading => 'Loading…';

  @override
  String get lockedTitle => 'AzurPilot Locked';

  @override
  String get lockedSubtitle =>
      'Verify biometrics or device lock credentials to continue';

  @override
  String get lockedButton => 'Unlock';

  @override
  String get oobeWelcomeTitle => 'Welcome to AzurPilot for Android';

  @override
  String get oobeWelcomeDesc =>
      'Run AzurPilot on-device inside an isolated Debian PRoot runtime and virtual display without a PC or root.';

  @override
  String get oobeLangTitle => 'Choose Language';

  @override
  String get oobeLegalTitle => 'Terms & Privacy Policy';

  @override
  String get oobeTerms => 'Terms of Service';

  @override
  String get oobePrivacy => 'Privacy Policy';

  @override
  String get oobeCommunityTitle => 'Community Notice';

  @override
  String get oobeCommunityDesc =>
      'Do NOT report Android-client issues to upstream (wess09/AzurPilot) or unrelated groups.';

  @override
  String get oobeCommunityAck => 'I have read and understood';

  @override
  String get oobeThemeTitle => 'Appearance & Privileges';

  @override
  String get oobeThemeDesc =>
      'Grant Embedded ADB, Shizuku, Root, or Accessibility later on the Device tab to enable screen capture and touch.';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get oobeContinue => 'Continue';

  @override
  String get oobeTermsTitle => 'Notices & Terms';

  @override
  String get oobePreferencesTitle => 'Preferences';

  @override
  String get oobePreferencesSubtitle =>
      'Theme, appearance, and mirrors can be changed later in Management';

  @override
  String get oobePrivilegeTitle => 'Runtime Access';

  @override
  String get oobePrivilegeSubtitle =>
      'Used to create the virtual display and inject touch input';

  @override
  String get oobeTutorialTitle => 'Quick Tour';

  @override
  String get oobeTutorialSubtitle => 'Four core modules to get you started';

  @override
  String get oobeReadyTitle => 'All Set';

  @override
  String get oobeReadySubtitle =>
      'Configuration is complete and you can start using AzurPilot';

  @override
  String get oobeFollowSystem => 'Follow system';

  @override
  String get oobeAgreementIntro =>
      'Read the terms and privacy notice before you begin. AzurPilot is free and open source; all scripts and image recognition run locally on your device.';

  @override
  String get oobeAgreementRisk =>
      'Automation may violate a game account policy. Evaluate the risk and proceed at your own discretion.';

  @override
  String get oobeAgreementAck =>
      'I have read and agree to the Terms of Service and Privacy Policy';

  @override
  String get oobeNoLegal => 'No legal text available.';

  @override
  String get oobeThemeMode => 'Theme';

  @override
  String get oobeMirrorSource => 'Download Mirror';

  @override
  String get oobeMirrorCnb => 'Cloud Native Build';

  @override
  String get oobeMirrorChyan => 'MirrorChyan';

  @override
  String get oobeMirrorCdk => 'MirrorChyan CDK';

  @override
  String get oobeMirrorCdkSet => 'Set, tap to change';

  @override
  String get oobeMirrorCdkUnset => 'No CDK, tap to get one';

  @override
  String get oobeMirrorCdkHint => 'Enter CDK, leave empty to clear';

  @override
  String get oobeMirrorCdkTip =>
      'No MirrorChyan CDK yet? Tap “Get CDK” to buy one';

  @override
  String get oobeMirrorCdkGet => 'Get CDK';

  @override
  String get oobeBackendTitle => 'Choose Access Method';

  @override
  String get oobeBackendShizuku => 'Shizuku';

  @override
  String get oobeBackendRoot => 'Root';

  @override
  String get oobePrivilegeReady => 'Access is ready';

  @override
  String get oobePrivilegeStatus => 'Access status';

  @override
  String get oobeGrantNow => 'Grant now';

  @override
  String get oobeGranting => 'Granting…';

  @override
  String get oobeGranted => 'Granted';

  @override
  String get oobePending => 'Pending';

  @override
  String get oobeTutorial1Title => 'Dedicated virtual display';

  @override
  String get oobeTutorial1Desc =>
      'The game runs on a separate background virtual display, so switching apps will not interrupt it.';

  @override
  String get oobeTutorial2Title => 'Task controls and monitoring';

  @override
  String get oobeTutorial2Desc =>
      'Check scheduler status, resource trends, and live logs from the Overview tab.';

  @override
  String get oobeTutorial3Title => 'Floating controls';

  @override
  String get oobeTutorial3Desc =>
      'Use the floating ball to pause scripts, switch views, or return home.';

  @override
  String get oobeTutorial4Title => 'Screen-off operation';

  @override
  String get oobeTutorial4Desc =>
      'Tap the screen-off shortcut in Overview to run with the display off, and tap the screen to wake it.';

  @override
  String get oobeSummaryTitle => 'Current Configuration';

  @override
  String get oobeSummaryLanguage => 'Display language';

  @override
  String get oobeSummaryTheme => 'Theme';

  @override
  String get oobeSummaryBackend => 'Access method';

  @override
  String get oobeFirstLaunch =>
      'The first launch extracts the Debian runtime and takes about 30–60 seconds. Keep the app in the foreground.';

  @override
  String get overviewTitle => 'Overview';

  @override
  String get overviewConnected => 'Connected';

  @override
  String get overviewDisconnected => 'Not connected';

  @override
  String get overviewRunning => 'Runner Active';

  @override
  String get overviewIdle => 'Ready';

  @override
  String get startRunner => 'Start Runner';

  @override
  String get stopRunner => 'Stop Runner';

  @override
  String get installRuntime => 'Install Runtime';

  @override
  String get runtimeInstallPageTitle => 'Install Runtime';

  @override
  String get runtimeInstallAbout => 'About the runtime';

  @override
  String get runtimeInstallPreparing => 'Preparing download…';

  @override
  String get runtimeInstallDownloading => 'Downloading the runtime';

  @override
  String get runtimeInstallUnpacking => 'Unpacking…';

  @override
  String get runtimeInstallUnpackingHint =>
      'Download finished; verifying and unpacking now.';

  @override
  String runtimeInstallEntries(int n) {
    return '$n entries extracted';
  }

  @override
  String get runtimeInstallDone => 'Installation finished';

  @override
  String get runtimeInstallDoneHint =>
      'The runtime is ready and the service is starting.';

  @override
  String get runtimeInstallFailed => 'Installation failed';

  @override
  String get runtimeInstallHint =>
      'The first install unpacks the runtime. Keep the app in the foreground; leaving this page does not stop it.';

  @override
  String get runtimeInstallBackground => 'Install in background';

  @override
  String get runtimeInstallRetry => 'Retry';

  @override
  String get runtimeInstallStart => 'Start installation';

  @override
  String get runtimeInstallReady => 'Runtime is ready';

  @override
  String get runtimeLabel => 'Runtime';

  @override
  String get runtimeReinstall => 'Reinstall';

  @override
  String get runtimeReinstallLatest => 'Download latest & reinstall';

  @override
  String get runtimeReinstalling => 'Reinstalling…';

  @override
  String get startRuntime => 'Start Runtime';

  @override
  String get stopRuntime => 'Stop Runtime';

  @override
  String get instances => 'Instances';

  @override
  String get tasksSchedule => 'Scheduler Tasks';

  @override
  String get runTaskNow => 'Run Now';

  @override
  String get resourcesSummary => 'Resources';

  @override
  String get liveLogs => 'Live Logs';

  @override
  String get hotUpdate => 'Incremental Update';

  @override
  String get hotUpdateCheck => 'Check for incremental updates';

  @override
  String get hotUpdateApply => 'Apply Incremental Update';

  @override
  String get hotUpdatePrompt =>
      'A new incremental update is available. Apply it now?';

  @override
  String get hotUpdateAuto => 'Apply incremental updates while idle';

  @override
  String get hotUpdateSummary => 'Check for source and web asset updates';

  @override
  String get hotUpdateRuntimeRequired => 'Start the local runtime first';

  @override
  String get hotUpdateFullRequired =>
      'Dependencies changed. Install the full runtime update.';

  @override
  String get hotUpdateAvailable => 'Incremental update available';

  @override
  String get hotUpdateAvailableLocal =>
      'Incremental update available. Web assets will build on this device.';

  @override
  String get hotUpdateUnsupported =>
      'Incremental updates are unavailable for this runtime';

  @override
  String get hotUpdateLatest => 'Source is up to date';

  @override
  String get hotUpdateLocalBuildUnavailable =>
      'This runtime cannot build web assets locally. Install the full runtime update.';

  @override
  String get hotUpdateWorking => 'Processing incremental update';

  @override
  String get hotUpdateFetching => 'Fetching source';

  @override
  String get hotUpdateBuilding => 'Preparing web assets';

  @override
  String get hotUpdateCompilingLocally => 'Building web assets on this device';

  @override
  String get hotUpdateRestarting => 'Restarting the runtime';

  @override
  String get announcement => 'Announcement';

  @override
  String get noAnnouncement => 'No announcement available';

  @override
  String get configTitle => 'Config & Instances';

  @override
  String get configSubtitle =>
      'Instance management, sanitized import, Cloudflare pairing';

  @override
  String get instanceConfig => 'Instance Config';

  @override
  String get deploySettings => 'AzurPilot Settings';

  @override
  String get newInstance => 'New Instance';

  @override
  String get deleteInstance => 'Delete Instance';

  @override
  String get importConfig => 'Import Config';

  @override
  String get importInvalidJson =>
      'Invalid config file: please select a valid AzurPilot JSON config file';

  @override
  String get importDisclaimerTitle => 'Disclaimer';

  @override
  String get importDisclaimerBody =>
      'Importing a config will automatically overwrite some settings and may cause issues due to version or device differences. Manual configuration is recommended. Continue anyway?';

  @override
  String get continueImport => 'Continue';

  @override
  String get resetConfig => 'Reset Config';

  @override
  String get resetConfigConfirm =>
      'Reset the current configuration back to defaults?';

  @override
  String resetConfigDone(int count) {
    return 'Reset $count settings';
  }

  @override
  String exportedConfigFile(String name) {
    return 'Exported config file: $name';
  }

  @override
  String get exportConfig => 'Export Config JSON';

  @override
  String get importHint =>
      'Choose a desktop/mobile JSON config file (file import only; manual entry is not supported). Datetimes, ranges, and unsupported mobile options will be automatically sanitized and removed.';

  @override
  String get importPickFile => 'Choose JSON File';

  @override
  String importSelectedFile(String name) {
    return 'Selected file: $name';
  }

  @override
  String get importPatchCurrent => 'Sanitize & Patch Current';

  @override
  String get importCreateNamed => 'Save to Import Library';

  @override
  String get startupRemember => 'Start Automatically with Runtime';

  @override
  String get statsTitle => 'Stats & Meowfficer';

  @override
  String get statsSubtitle =>
      'Trends, drop reports, resource flows & Meowfficer scores';

  @override
  String get statsCharts => 'Charts';

  @override
  String get statsReport => 'Reports';

  @override
  String get statsFlows => 'Flows';

  @override
  String get statsMeowfficer => 'Meowfficer';

  @override
  String get refreshLoot => 'Refresh Loot';

  @override
  String get clearMeow => 'Clear Score Report';

  @override
  String get noData => 'No data yet; connect a running instance first';

  @override
  String get deviceTitle => 'Device Control';

  @override
  String get deviceSubtitle =>
      'Virtual display, accessibility primary mode, touch & power tools';

  @override
  String get devicePrivilege => 'Access & Display Mode';

  @override
  String get deviceVdSettings => 'Virtual Display Config';

  @override
  String get deviceVdApply => 'Apply Resolution / FPS';

  @override
  String get devicePowerTools => 'Screen Power, Unlock PIN & Target App';

  @override
  String get deviceAdbPairing => 'Wireless ADB Pairing';

  @override
  String get deviceAdbNotify => 'Pair via Notification';

  @override
  String get devicePreview => 'Live Display (Tap & Drag Supported)';

  @override
  String get manageTitle => 'Management';

  @override
  String get manageSubtitle =>
      'Connections, mirrors, keep-alive, overlays & diagnostics';

  @override
  String get manageUpdates => 'Runtime & App Updates';

  @override
  String get manageMirrors => 'Mirrors & MirrorChyan';

  @override
  String get manageKeepalive => 'Background Keep-Alive';

  @override
  String get manageOverlays => 'Overlays, Edge Border, ScreenSaver & Widgets';

  @override
  String get manageSecurity => 'App Security';

  @override
  String get manageOcr => 'CoreML · MNN Engine';

  @override
  String get manageLogsStorage => 'Logs & Storage Diagnostics';

  @override
  String get manageLicensesAbout => 'Licenses & About';

  @override
  String get testSampleOcr => 'Test';

  @override
  String get ocrHardwareAcceleration => 'Try hardware acceleration';

  @override
  String get ocrHardwareAccelerationDesc =>
      'Sets a preference; the verified backend is authoritative';

  @override
  String get ocrActiveBackend => 'Active backend';

  @override
  String get ocrBackendCpu => 'MNN CPU';

  @override
  String get ocrBackendFallback => 'Unavailable; using MNN CPU';

  @override
  String get ocrDiagnostics => 'OCR verification';

  @override
  String get ocrDiagnosticsRunning => 'Verifying…';

  @override
  String get ocrDiagnosticsPassed => 'Verification passed';

  @override
  String get ocrDiagnosticsFailed => 'Verification failed';

  @override
  String get ocrDiagnosticsSkipped => 'Hardware path skipped';

  @override
  String get ocrRetryDiagnostics => 'Retry verification';

  @override
  String get ocrHtpUnsupported =>
      'Qualcomm HTP is unavailable in this build; skipped';

  @override
  String ocrDiagnosticsSummary(Object active, Object requested) {
    return 'Requested: $requested · Active: $active';
  }

  @override
  String ocrDiagnosticsDetail(Object model, Object ms) {
    return '$ms ms · model $model';
  }

  @override
  String get exportApLogs => 'Export 7d AzurPilot Logs';

  @override
  String get exportHostLogs => 'Export Diagnostics ZIP';

  @override
  String get cleanOldLogs => 'Clean Logs >7 Days';

  @override
  String get clearCaches => 'Clear Transient Caches';

  @override
  String get storageMeasure => 'Analyze Storage';

  @override
  String get pinWidgetControl => 'Pin Control Widget (4x2)';

  @override
  String get pinWidgetQuick => 'Pin Quick Switch (2x1)';

  @override
  String get screenSaverNow => 'Enter ScreenSaver Now';

  @override
  String get licensesSearch => 'Search package or SPDX license…';

  @override
  String get connectionsTitle => 'AzurPilot Connections';

  @override
  String get localDevice => 'Local device';

  @override
  String get connectionRelay => 'Relay';

  @override
  String get connectionsHint =>
      'After QR pairing, direct connection is tried first, then EasyTier and Cloudflare.';

  @override
  String get scanPairQr => 'Scan pairing QR code';

  @override
  String get backToLocal => 'Back to local';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get connectedNow => 'Connected';

  @override
  String get connectDevice => 'Connect device';

  @override
  String get removeLocalRecord => 'Remove local record';

  @override
  String get scanPairQrTitle => 'Scan the AzurPilot pairing QR code';

  @override
  String get pairingNow => 'Pairing…';

  @override
  String get openQrOnOtherDevice =>
      'Open the pairing QR code in AzurPilot on another device';

  @override
  String get rescan => 'Rescan';

  @override
  String get recoveryTitle => 'An error occurred in the UI';

  @override
  String get reloadUi => 'Reload UI';

  @override
  String get collapseStack => 'Collapse stack';

  @override
  String get viewStack => 'View stack';

  @override
  String get copyStack => 'Copy stack';

  @override
  String get copiedDetails => 'Error details copied';

  @override
  String get clipboardUnavailable => 'Clipboard unavailable';

  @override
  String get noStackAvailable => 'No stack available';

  @override
  String get failureViewText =>
      'This content cannot be displayed right now. Please try again.';

  @override
  String get reloadAction => 'Reload';

  @override
  String get viewError => 'View error';

  @override
  String get finish => 'Done';

  @override
  String get statusRunning => 'Running';

  @override
  String get statusStarting => 'Starting';

  @override
  String get statusInstalling => 'Installing';

  @override
  String get statusReady => 'Ready';

  @override
  String get statusNotRunning => 'Not running';

  @override
  String get privilegeRequiredChip => 'Auth required';

  @override
  String get privilegeRequiredHint =>
      'Privilege required — tap to configure Shizuku or permissions';

  @override
  String get statusUpdating => 'Updating';

  @override
  String get statusLabel => 'Status';

  @override
  String get tapToPause => 'Tap the button on the right to pause';

  @override
  String get tapToStart => 'Tap the button on the right to start scheduling';

  @override
  String readyWithTasks(int n) {
    return 'Ready · $n scheduled tasks';
  }

  @override
  String get connectingLocalService => 'Connecting to local service...';

  @override
  String get waitingService => 'Waiting for the service to start';

  @override
  String get customize => 'Customize';

  @override
  String get customResourceDisplay => 'Customize Resource Display';

  @override
  String get allHiddenHint =>
      'All hidden. Tap \"Customize\" at the top right to re-select.';

  @override
  String get waitingScheduler =>
      'Waiting for the service and scheduler to connect...';

  @override
  String get noLogs => 'No logs yet';

  @override
  String get targetChangedError =>
      'Connection target changed. Please try again.';

  @override
  String get clientsUnavailable => 'Client list unavailable. Please try again.';

  @override
  String get settingsSavedRestart =>
      'Saved. Takes effect after restarting this AzurPilot.';

  @override
  String get invalidPairInfo => 'AzurPilot returned invalid pairing data';

  @override
  String get invalidPairState => 'AzurPilot returned invalid pairing state';

  @override
  String get saveApPassword => 'Set Password';

  @override
  String get apPasswordHint => 'Enter new password';

  @override
  String get passwordSavedRestart =>
      'Password saved. Takes effect after restarting this AzurPilot.';

  @override
  String get cfTunnelReady => 'Cloudflare tunnel is ready';

  @override
  String get cfDeviceRegistered =>
      'Device registered; a Cloudflare tunnel is built on connect';

  @override
  String cfCurrentState(String state) {
    return 'Current state: $state';
  }

  @override
  String get lanAccess => 'LAN access';

  @override
  String get lanAccessHint =>
      'Allow devices on your network to open the WebUI with the access password. Restart the runtime to apply.';

  @override
  String get cfRemoteAccess => 'Cloudflare Remote Access';

  @override
  String get refreshStatus => 'Refresh status';

  @override
  String get disableRemote => 'Disable remote access';

  @override
  String get enableCloudflare => 'Enable Cloudflare';

  @override
  String get restartLocalRuntime => 'Restart local runtime';

  @override
  String get createPairQr => 'Create pairing QR code';

  @override
  String get recreatePairQr => 'Regenerate QR code';

  @override
  String get pairSuccess => 'Paired';

  @override
  String get qrExpired => 'QR code expired. Please regenerate.';

  @override
  String get pairWithOtherDevice =>
      'Scan with another device; the QR code is valid for 5 minutes.';

  @override
  String get pairQrSemantic => 'AzurPilot one-time pairing QR code';

  @override
  String get authorizedClients => 'Authorized clients';

  @override
  String get noAuthorizedClients => 'No authorized clients';

  @override
  String get revokeAuth => 'Revoke';

  @override
  String get allowNotificationOrSplit =>
      'Allow notifications, or pair manually in split screen.';

  @override
  String get pairingNotifyOn =>
      'Pairing notification enabled. Choose \"Use pairing code\" in system wireless debugging.';

  @override
  String get embeddedActivated => 'Embedded service activated';

  @override
  String get opFailedRetry => 'Operation failed. Please try again.';

  @override
  String get opFailedCheckAdb =>
      'Operation failed. Check wireless debugging settings.';

  @override
  String get embeddedShizukuTitle => 'Permissions';

  @override
  String get privilegeBackendTitle => 'Privilege Backend';

  @override
  String get startLabel => 'Start';

  @override
  String get openDeveloperOptions => 'Open Developer Options';

  @override
  String get oneTapPair => 'One-Tap Pair';

  @override
  String get pcAdbAuthTitle => 'PC ADB Authorization';

  @override
  String get copyAdbCommand => 'Copy';

  @override
  String get copiedAdbCommand => 'Copied PC authorization command';

  @override
  String get authorizeRoot => 'Authorize Root';

  @override
  String get rootGrantedLabel => 'Root Granted';

  @override
  String get connectingShort => 'Connecting';

  @override
  String get externalShizukuGranted => 'External Shizuku granted';

  @override
  String get notActivated => 'Not activated';

  @override
  String get noManagerNeeded => 'No separate manager app needed';

  @override
  String get activateBenefit =>
      'After activation you can use the virtual display, screen capture, and touch. Offline reconnection works until reboot; after reboot, activate again.';

  @override
  String get startOrReconnect => 'Start / offline reconnect';

  @override
  String get openDebugSettings => 'Open system developer settings';

  @override
  String get backToApp => 'Back to app';

  @override
  String get devicePairing => 'Device pairing';

  @override
  String get pairingGuide =>
      'Enable wireless debugging and choose \"Use pairing code\". Enter it in the notification, or fill in the pairing port and 6-digit code below in split screen.';

  @override
  String get legacyAdbGuide =>
      'On Android 9–10, enable ADB TCP mode from a computer first, then tap Start.';

  @override
  String get notifyQuickPair => 'Pair via notification';

  @override
  String get pairPort => 'Pairing port';

  @override
  String get pairCodeHint => '6-digit pairing code';

  @override
  String get pairAndStart => 'Pair and start';

  @override
  String get specifyConnectPort => 'Specify connect port';

  @override
  String get wirelessConnectPort => 'Wireless debugging connect port';

  @override
  String get connectPortExplain =>
      'This is the connect port on the wireless debugging main page — different from the pairing port.';

  @override
  String get connectAndStart => 'Connect and start';

  @override
  String get authOnPrimaryTip =>
      'Game login is happening on the primary display';

  @override
  String get captureUpdatedTip => 'Screenshot frame updated';

  @override
  String get selectGameVersion => 'Select game version';

  @override
  String get gameLaunchedTip => 'Game opened on the virtual display';

  @override
  String get launchRequestedTip =>
      'Launch requested. Check the virtual display.';

  @override
  String get gameClosedTip => 'Game closed';

  @override
  String get closeGameTitle => 'Close game?';

  @override
  String get closeGameBody =>
      'The game window will close and the virtual display will shut down after wrap-up. Wait for downloads or unpacking to finish before closing.';

  @override
  String get forceQuitEllipsis => 'Force quit…';

  @override
  String get exitNormally => 'Exit normally';

  @override
  String get forceQuitTitle => 'Force quit game?';

  @override
  String get forceQuitBody =>
      'Use only if the game is frozen. Wait for downloads or unpacking to finish.';

  @override
  String get forceQuit => 'Force quit';

  @override
  String get connectServiceFirstTip =>
      'Wait for the AzurPilot service to connect first';

  @override
  String taskTriggeredTip(String label) {
    return 'Triggered: $label';
  }

  @override
  String get remoteDevice => 'Remote device';

  @override
  String get remotePreviewOnlyHint =>
      'Remote connection supports preview only. Use touch control on the host device.';

  @override
  String get remotePreviewTitle => 'Remote preview';

  @override
  String currentInstance(String instance) {
    return 'Current instance: $instance';
  }

  @override
  String get noInstanceSelected => 'No instance selected';

  @override
  String updatedAt(String time) {
    return 'Updated $time';
  }

  @override
  String get autoCaptureHint =>
      'The latest screenshot is uploaded automatically while a task runs';

  @override
  String get waitingRemoteReconnect =>
      'Waiting for the remote connection to recover…';

  @override
  String get notConnectedShort => 'Disconnected';

  @override
  String get connectionFailed => 'Connection failed';

  @override
  String get connectionAuthRequired => 'Authentication required';

  @override
  String get previewing => 'Previewing';

  @override
  String get waitingFrame => 'Waiting for frame';

  @override
  String get autoRefreshPreview => 'Auto refresh preview';

  @override
  String get autoRefreshExplain =>
      'Fetches the latest frame via preview.capture every 3 seconds';

  @override
  String get refreshNow => 'Refresh now';

  @override
  String get decodeFailed => 'Frame decoding failed. Please refresh.';

  @override
  String get remoteNotConnected =>
      'Remote device not connected. Check the connection status first.';

  @override
  String get selectInstanceFirst =>
      'Select an instance in Overview or Config first';

  @override
  String get noPreviewYet =>
      'No preview yet. It appears here once the host runs a task.';

  @override
  String get launchGame => 'Launch game';

  @override
  String get backToVirtual => 'Back to virtual display';

  @override
  String get loginOnPrimary => 'Log in on primary display';

  @override
  String get closeGame => 'Close game';

  @override
  String get semiAuto => 'Semi-auto tap';

  @override
  String get eventStory => 'Event story';

  @override
  String get primaryAccessibilityHint =>
      'Primary-display accessibility mode: tasks run directly on the phone screen';

  @override
  String get vdReadyWaiting => 'Virtual display ready; waiting for the game';

  @override
  String get gameNotStartedHint =>
      'Game not started. Tap below to launch the game and virtual display.';

  @override
  String get refreshFrame => 'Refresh frame';

  @override
  String get frameUnavailable => 'Frame unavailable. Please refresh.';

  @override
  String get connectionsAndPairing => 'Connections & pairing';

  @override
  String get logViewer => 'Log viewer';

  @override
  String get storageSpace => 'Storage';

  @override
  String get settingsLabel => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get theme => 'Theme';

  @override
  String get virtualDisplaySection => 'Control Mode';

  @override
  String get keepAliveSection => 'Security & Runtime';

  @override
  String get extrasSection => 'Extras';

  @override
  String get primaryScreen720pHint =>
      'Primary display resolution must be set to 720P to use Primary Screen mode';

  @override
  String get updatesMirrorsSection => 'Software updates';

  @override
  String get ocrEngine => 'OCR engine';

  @override
  String get others => 'Other';

  @override
  String get licensesTitle => 'Open-source components & licenses';

  @override
  String get about => 'About';

  @override
  String get savedDevices => 'Saved devices';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get remove => 'Remove';

  @override
  String get customAccentColor => 'Custom accent color (HEX)';

  @override
  String get themeMode => 'Theme mode';

  @override
  String get pureBlackMode => 'Pure black mode';

  @override
  String get standardBlack => 'Standard';

  @override
  String get pureBlackLabel => 'Pure black';

  @override
  String get accentColor => 'Accent color';

  @override
  String get liquidGlass => 'Liquid glass';

  @override
  String get offLabel => 'None';

  @override
  String get qualityStandard => 'Standard';

  @override
  String get qualityUltra => 'Ultra';

  @override
  String get fontLabel => 'Font';

  @override
  String get appFontLabel => 'App font';

  @override
  String get textScale => 'Text scaling';

  @override
  String get customLabel => 'Custom';

  @override
  String get textScaleDesc => 'In-app text will render at this size';

  @override
  String get replayOobe => 'Replay welcome tour';

  @override
  String get displayMode => 'Display mode';

  @override
  String get modeLabel => 'Mode';

  @override
  String get vdMode => 'Virtual display';

  @override
  String get primaryA11yMode => 'Primary accessibility';

  @override
  String get refreshRate => 'Refresh rate';

  @override
  String get defaultLabel => 'Default';

  @override
  String get screensaverWidgetsSection => 'Screen-off & widgets';

  @override
  String get autoScreensaver => 'Enter screen-off mode when a task starts';

  @override
  String get screensaverBrightness => 'Screen-off brightness';

  @override
  String get pinControlRequested =>
      'Requested the system to pin the 4x2 control widget';

  @override
  String get pinQuickRequested =>
      'Requested the system to pin the 2x1 quick switch widget';

  @override
  String get pinUnsupported =>
      'Your launcher does not support auto-pinning; add it manually on the home screen';

  @override
  String get keepAlive => 'Background keep-alive';

  @override
  String get enableKeepAlive => 'Enable multi-layer keep-alive';

  @override
  String get batteryWhitelist => 'Battery optimization whitelist';

  @override
  String get overlayPermission => 'Overlay permission';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockDesc =>
      'Re-authentication required after backgrounding or screen-off';

  @override
  String get noLockCredentials => 'No lock-screen credentials on this device';

  @override
  String get versionCheck => 'Versions & checks';

  @override
  String get hostVersion => 'App version';

  @override
  String get currentVersion => 'Current';

  @override
  String get upToDate => 'Up to date';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get notChecked => 'Not checked';

  @override
  String get checkUpdates => 'Check for updates';

  @override
  String get checkingUpdates => 'Checking…';

  @override
  String get updateRuntime => 'Update Runtime';

  @override
  String get updateNetworkError =>
      'Network connection failed. Please check your network or switch download mirror and try again.';

  @override
  String get runtimeUpdatePrompt =>
      'A new runtime is available. Update it now?';

  @override
  String installAppUpdate(String version) {
    return 'Install app update ($version)';
  }

  @override
  String get updateDialogTitle => 'Update available';

  @override
  String updateDialogBody(String version) {
    return 'AzurPilot $version is available. Update now?';
  }

  @override
  String get updateDownloadingTitle => 'Downloading update';

  @override
  String get updateReadyTitle => 'Update available';

  @override
  String get updateReadySubtitle => 'Installation starts after download';

  @override
  String get updateAppReadyHint =>
      'Follow the system prompts to install the app.';

  @override
  String get updateRuntimeReadyHint =>
      'The runtime will unpack and restart the service automatically.';

  @override
  String get updateInstallButton => 'Download and install';

  @override
  String get stopDownloadTitle => 'Stop downloading?';

  @override
  String get stopDownloadHint => 'The partial download will be deleted.';

  @override
  String get keepDownloading => 'Keep downloading';

  @override
  String get stopDownload => 'Stop download';

  @override
  String get hideProgress => 'Hide progress';

  @override
  String get updateFailedTitle => 'Update failed';

  @override
  String get updateLater => 'Remind me later';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateNotify => 'Update notifications';

  @override
  String get updateNotifyDesc =>
      'Notify when a new release is found in the background';

  @override
  String get grantInstallPermission => 'Grant install permission';

  @override
  String get sourceRestartHint =>
      'Changing the download source or MirrorChyan CDK pauses running tasks and restarts the app automatically.';

  @override
  String get downloadChannel => 'Download channel';

  @override
  String get autoCheck => 'Auto check';

  @override
  String get dailyCheckUpdates => 'Auto check for updates';

  @override
  String get cdkInputNew =>
      'Enter a new CDK to overwrite; leave empty to clear';

  @override
  String get cdkInputPlaceholder => 'Enter MirrorChyan CDK';

  @override
  String get cdkSetShort => 'CDK set';

  @override
  String get cdkUpdateClear => 'Update / clear MirrorChyan CDK';

  @override
  String get cdkSet => 'Set MirrorChyan CDK';

  @override
  String get mnnStrategy => 'MNN inference strategy';

  @override
  String get inferenceThreads => 'Inference threads';

  @override
  String get autoThreads => 'Auto threads';

  @override
  String nThreads(int n) {
    return '$n threads';
  }

  @override
  String get inferencePrecision => 'Inference precision';

  @override
  String get fp16Label => 'FP16 low-precision';

  @override
  String get highPrecision => 'High precision';

  @override
  String get stdPrecision => 'Standard precision';

  @override
  String get viewLocalCrashLogs => 'Local / crash logs';

  @override
  String cleanedLogs(int n) {
    return 'Removed $n expired logs';
  }

  @override
  String get storageRuntimeRootfs => 'Debian runtime';

  @override
  String get storagePythonDeps => 'Python dependencies';

  @override
  String get storageRollback => 'Update rollback backup';

  @override
  String get storageStaging => 'Update staging files';

  @override
  String get storageDownloads => 'Runtime downloads';

  @override
  String get storageApCode => 'AzurPilot core code';

  @override
  String get storageCache => 'Cache data';

  @override
  String get storageApk => 'App & APKs';

  @override
  String get storageNativeLibs => 'Native libraries';

  @override
  String get storageLogs => 'Log data';

  @override
  String get storageConfig => 'Config data';

  @override
  String get storageScreenshots => 'Screenshot cache';

  @override
  String get storageOcrModels => 'OCR model cache';

  @override
  String get storageOther => 'Other data';

  @override
  String get storageRuntimeRootfsDesc =>
      'System environment and dependencies AzurPilot needs to run';

  @override
  String get storageRollbackDesc =>
      'Rollback image kept for upgrades; safe to delete to free space';

  @override
  String get storageApCodeDesc => 'Script and automation module files';

  @override
  String get storageCacheDesc => 'Transient runtime cache; safe to clear';

  @override
  String get storageApkDesc => 'Host app package resources';

  @override
  String get storageLogsDesc => 'Run logs and crash diagnostics';

  @override
  String get measuring => 'Measuring…';

  @override
  String get usedSpace => 'Space used';

  @override
  String cleanedCache(String size) {
    return 'Cleared $size of cache';
  }

  @override
  String get clearAction => 'Clear';

  @override
  String deletedRollback(String size) {
    return 'Deleted $size of rollback backup';
  }

  @override
  String get aboutDesc =>
      'Standalone Android client built on PRoot Debian 24.04, MNN OCR, and Cloudflare Quick Tunnel.';

  @override
  String get versionLabel => 'Version';

  @override
  String get licenseAgreement => 'License';

  @override
  String get localCrashLogs => 'Local & crash logs';

  @override
  String get loadOlderLogs => 'Load older logs';

  @override
  String get noContent => 'No content';

  @override
  String openComponents(int n) {
    return 'Open-source components ($n)';
  }

  @override
  String get filterAll => 'All';

  @override
  String get filterCore => 'Core';

  @override
  String get filterLibs => 'Libraries';

  @override
  String get dragToSort => 'Drag to reorder';

  @override
  String get notSet => 'Not set';

  @override
  String get emptyStorage => 'Empty storage';

  @override
  String get storageChip => 'Storage';

  @override
  String get readOnly => 'Read-only';

  @override
  String get noneSelected => 'None selected';

  @override
  String get filterSyntax => 'Filter syntax';

  @override
  String get deleteLabel => 'Delete';

  @override
  String confirmDeleteInstance(String inst) {
    return 'Delete instance $inst?';
  }

  @override
  String copiedInstanceJson(String inst) {
    return 'Copied config JSON of $inst to clipboard';
  }

  @override
  String sanitizedSavedTo(String name) {
    return 'Sanitized and saved to the import library: $name';
  }

  @override
  String sanitizedApplied(int changes, int batches) {
    return 'Sanitized and applied $changes changes ($batches batches)';
  }

  @override
  String sanitizedAppliedWithRemoved(int changes, int batches, int removed) {
    return 'Sanitized and applied $changes changes ($batches batches); removed $removed unsupported items';
  }

  @override
  String get importPresetNameHint =>
      'Import preset name (used when creating a library entry)';

  @override
  String get otherConfigSection => 'Other settings';

  @override
  String get serviceRemoteSection => 'Service & remote';

  @override
  String get deploySettingsDesc => 'Global server and remote pairing settings';

  @override
  String get reloadConfig => 'Reload configs';

  @override
  String get waitingConnectService => 'Waiting for the AzurPilot service…';

  @override
  String get readingConfigs => 'Reading config list…';

  @override
  String get viewFleetsHint => 'View 6 surface fleets and 2 submarine fleets';

  @override
  String get enabledLabel => 'Enabled';

  @override
  String get disabledLabel => 'Disabled';

  @override
  String get saveResultError =>
      'Unexpected save result; reload configs and try again';

  @override
  String runTool(String title) {
    return 'Run $title';
  }

  @override
  String get confirmRun => 'Confirm';

  @override
  String get confirmRunBody =>
      'This tool task starts now and overrides the idle schedule. Continue?';

  @override
  String get toolExecution => 'Tool execution';

  @override
  String get runToolOnceDesc => 'Run this tool task once immediately';

  @override
  String get quickTime => 'Quick time';

  @override
  String get runNow => 'Run now';

  @override
  String get setNow => 'Set to now';

  @override
  String get resetTime => 'Reset (2020-01-01)';

  @override
  String jsonError(String error) {
    return 'Invalid JSON: $error';
  }

  @override
  String get newInstanceDialog => 'New AzurPilot Instance';

  @override
  String get enterInteger => 'Enter an integer';

  @override
  String get enterNumber => 'Enter a valid number';

  @override
  String get notAssigned => 'Unassigned';

  @override
  String get unknownShip => 'Unknown ship';

  @override
  String moodValue(int n) {
    return 'Mood $n';
  }

  @override
  String get scanControl => 'Scan control';

  @override
  String get scanUpdateMood => 'Update mood during scan';

  @override
  String get stopFleetScan => 'Stop fleet scan';

  @override
  String get runFleetScan => 'Run fleet scan';

  @override
  String get scanningFleets => 'Scanning fleet formation…';

  @override
  String get fleetScanDesc => 'Scans 6 surface fleets and 2 submarine fleets';

  @override
  String get processing => 'Processing…';

  @override
  String get fleetScanFooter =>
      'Do not assign the same ship to multiple standby fleets.';

  @override
  String fleetN(int n) {
    return 'Fleet $n';
  }

  @override
  String get vanguard => 'Vanguard';

  @override
  String get mainFleet => 'Main';

  @override
  String subFleetN(int n) {
    return 'Sub fleet $n';
  }

  @override
  String get submarine => 'Submarine';

  @override
  String get meowReport => 'Meowfficer score report';

  @override
  String get loadingMeowReport => 'Loading score report…';

  @override
  String get noMeowResults => 'No score results yet';

  @override
  String meowCount(int n) {
    return '$n meowfficers in total';
  }

  @override
  String generatedAt(String time) {
    return 'Generated: $time';
  }

  @override
  String scorePoints(int n) {
    return '$n pts';
  }

  @override
  String get meowDefault => 'Meowfficer';

  @override
  String get opsiSimulator => 'OpSi simulator';

  @override
  String get simRunning => 'Simulation running';

  @override
  String simState(String state) {
    return 'Simulator state: $state';
  }

  @override
  String simProgress(int completed, int total) {
    return 'Progress: $completed / $total';
  }

  @override
  String get simOutputEstimate => 'Estimated simulation output';

  @override
  String simOutputResult(String cl1, String meow, String coin) {
    return 'Hazard1: $cl1 · Meowfficer: $meow · Coins: $coin';
  }

  @override
  String get listSort => 'Sort list';

  @override
  String get rawText => 'Raw text';

  @override
  String get restoreDefaults => 'Restore defaults';

  @override
  String get rawPriorityExpr => 'Raw priority expression';

  @override
  String get saving => 'Saving…';

  @override
  String get applyAndSave => 'Apply and save';

  @override
  String get pinToTop => 'Pin to top';

  @override
  String simOutputFull(String cl1, String meow, String ap, String coin) {
    return 'Hazard1: $cl1 · Meowfficer: $meow · AP: $ap · Coins: $coin';
  }

  @override
  String get setStartTime => 'Set start time';

  @override
  String get setEndTime => 'Set end time';

  @override
  String get metricSelect => 'Metric selection';

  @override
  String get onlyFirstItem => 'Only first item';

  @override
  String get fullscreenView => 'Fullscreen';

  @override
  String get noSampleData =>
      'No samples yet; they are recorded automatically once a task runs';

  @override
  String get startAfterEndError => 'Start time cannot be later than end time';

  @override
  String get chartHint =>
      'Tap or swipe the chart to inspect exact points; double-tap clears the crosshair, long-press a chip to isolate it.';

  @override
  String get chartType => 'Chart type';

  @override
  String get candlestickOHLC => 'Candlestick (OHLC)';

  @override
  String get candlestickPlusLine => 'Candlestick + line overlay';

  @override
  String get coloredRise => 'Up/down colored curve';

  @override
  String get lineChart => 'Line';

  @override
  String get yAxisMode => 'Y-axis mode';

  @override
  String get unifiedAxis => 'Unified Y-axis';

  @override
  String get dualAxis => 'Dual Y-axes';

  @override
  String get sampleGranularity => 'Sample granularity';

  @override
  String get perRecord => 'Every record';

  @override
  String get fiveMinutes => '5 minutes';

  @override
  String get oneHour => '1 hour';

  @override
  String get oneDay => '1 day';

  @override
  String get yAxisFromZero => 'Y-axis starts at 0';

  @override
  String get timeRangeFilter => 'Time range filter';

  @override
  String get allTime => 'All time';

  @override
  String get earliest => 'earliest';

  @override
  String get latest => 'latest';

  @override
  String get adjust => 'Adjust';

  @override
  String get mainCandleSuffix => ' · main candles';

  @override
  String get overlaySuffix => ' · overlay line';

  @override
  String get noDataSuffix => ' (no data)';

  @override
  String get setAsMainCandle => 'Set as main';

  @override
  String get latestValue => 'Latest';

  @override
  String get rangeChange => 'Range change';

  @override
  String get maxValue => 'Max';

  @override
  String get minValue => 'Min';

  @override
  String get avgValue => 'Average';

  @override
  String get rawRecords => 'Raw records';

  @override
  String multiCompare(int n) {
    return 'Metric comparison ($n)';
  }

  @override
  String get cardView => 'Cards';

  @override
  String get compactRows => 'Compact rows';

  @override
  String get mainCandleTag => ' (main)';

  @override
  String changeWithRange(String change, String min, String max) {
    return 'Change $change · $min~$max';
  }

  @override
  String get noDataShort => 'No data';

  @override
  String ohlcSummary(
    String label,
    String open,
    String high,
    String low,
    String close,
    String delta,
  ) {
    return '$label: O $open · H $high · L $low · C $close ($delta)';
  }

  @override
  String get noFlowData => 'No resource flow data for the selected range';

  @override
  String get flowSankey => 'Resource flow Sankey';

  @override
  String get clearHighlight => 'Clear highlight';

  @override
  String get standardTable => 'Standard table';

  @override
  String get compactRowsView => 'Compact rows view';

  @override
  String rowsPerPage(int n) {
    return '$n rows/page';
  }

  @override
  String rowsPerPageN(int n) {
    return '$n rows per page';
  }

  @override
  String get exportTable => 'Export table';

  @override
  String get copyCsv => 'Copy CSV';

  @override
  String get csvCopied => 'CSV copied to clipboard';

  @override
  String get copyJson => 'Copy JSON';

  @override
  String get tableCopied => 'Table data copied to clipboard';

  @override
  String get searchTable => 'Search table…';

  @override
  String get noMatchingRecords => 'No matching records';

  @override
  String get prevPage => 'Previous page';

  @override
  String get nextPage => 'Next page';

  @override
  String pageIndicator(int current, int total) {
    return 'Page $current / $total';
  }

  @override
  String get storageInventory => 'Storage inventory';

  @override
  String filterWithCount(int n) {
    return 'Filter ($n)';
  }

  @override
  String get filterLabel => 'Filter';

  @override
  String get inStockTotal => 'In stock / total';

  @override
  String get notFound => 'Not seen';

  @override
  String get itemCategories => 'Item categories';

  @override
  String get stockStatusMulti => 'Stock status (multi-select)';

  @override
  String get inStockPositive => 'In stock (>0)';

  @override
  String get zeroQuantity => 'Quantity is 0';

  @override
  String get categoriesMulti => 'Categories (multi-select)';

  @override
  String get allCategories => 'All categories';

  @override
  String get searchItems => 'Search item name or category…';

  @override
  String get sortByAmount => 'By amount';

  @override
  String get sortByName => 'By name';

  @override
  String get defaultSort => 'Default order';

  @override
  String get sortAmountDesc => 'Amount descending';

  @override
  String get sortByNameLabel => 'Name order';

  @override
  String matchedItems(int n) {
    return '$n items matched';
  }

  @override
  String get gridView => 'Grid';

  @override
  String get listView => 'List';

  @override
  String get noMatchingItems => 'No matching storage items';

  @override
  String get resetFilters => 'Reset filters';

  @override
  String get itemLabel => 'Item';

  @override
  String storageItems(int n) {
    return 'Storage items ($n)';
  }

  @override
  String get stockLabel => 'Stock refill';

  @override
  String get balanceLabel => 'Net balance';

  @override
  String get selectAll => 'Select all';

  @override
  String get resOil => 'Oil';

  @override
  String get resCoin => 'Supplies';

  @override
  String get resGem => 'Gems';

  @override
  String get resCube => 'Cubes';

  @override
  String get resActionPoint => 'Action Points';

  @override
  String get resCore => 'Cores';

  @override
  String get resMedal => 'Medals';

  @override
  String get resMerit => 'Merit';

  @override
  String get resGuildCoin => 'Guild Coins';

  @override
  String get resYellowCoin => 'Combat Supply Vouchers';

  @override
  String get resPurpleCoin => 'Special Exchange Vouchers';

  @override
  String get resChip => 'Mental Chips';

  @override
  String get resFood => 'Dorm Food';

  @override
  String get resFurnitureCoin => 'Furniture Coins';

  @override
  String get resGachaTicket => 'Construction Tickets';

  @override
  String get catResources => 'Resource Trends';

  @override
  String get catAction => 'Sortie Stats';

  @override
  String get catOpsi => 'Operation Siren';

  @override
  String get catCommission => 'Commission Stats';

  @override
  String get catShips => 'Ship Farming';

  @override
  String get catLoot => 'Open Sea Drops';

  @override
  String get catResearch => 'Research Analysis';

  @override
  String get catStorage => 'Inventory';

  @override
  String get periodDayLabel => 'Last N days / Today';

  @override
  String get periodWeek => 'This Week';

  @override
  String get periodMonth => 'Specific Month';

  @override
  String get todayLabel => 'Today';

  @override
  String nearNDays(Object d) {
    return 'Last $d days';
  }

  @override
  String daysUnit(Object d) {
    return '$d days';
  }

  @override
  String get researchPhase1 => 'Series 1 Research';

  @override
  String get researchPhase2 => 'Series 2 Research';

  @override
  String get researchPhase3 => 'Series 3 Research';

  @override
  String get researchPhase4 => 'Series 4 Research';

  @override
  String get researchPhase5 => 'Series 5 Research';

  @override
  String get researchPhase6 => 'Series 6 Research';

  @override
  String get researchPhase7 => 'Series 7 Research';

  @override
  String get researchPhase8 => 'Series 8 Research';

  @override
  String get researchPhase9 => 'Series 9 Research';

  @override
  String get researchConsumable => 'Consumables';

  @override
  String get evConfirmed => 'Confirmed';

  @override
  String get evRecognition => 'Recognized';

  @override
  String get evObserved => 'Observed';

  @override
  String get evAdjustment => 'Calibration';

  @override
  String get taskUnattributed => 'Unattributed';

  @override
  String get taskOilControl => 'Oil Control';

  @override
  String get oilTargetInvalid => 'Oil target must be between 1000 and 24999';

  @override
  String get oilControlSaved => 'Oil control saved';

  @override
  String get colTime => 'Time';

  @override
  String get colResource => 'Resource';

  @override
  String get colTask => 'Task';

  @override
  String get colOperation => 'Operation';

  @override
  String get colNetChange => 'Net Change';

  @override
  String get colEvidence => 'Evidence';

  @override
  String get colMetric => 'Metric';

  @override
  String get colUnit => 'Unit';

  @override
  String get colValue => 'Value';

  @override
  String get colSource => 'Source';

  @override
  String get colNote => 'Notes';

  @override
  String get colIncome => 'Income';

  @override
  String get colExpense => 'Expense';

  @override
  String get colCount => 'Count';

  @override
  String get colStock => 'Current Stock';

  @override
  String get colCategory => 'Category';

  @override
  String get colStatus => 'Status';

  @override
  String get colAmount => 'Amount';

  @override
  String copiedDemoFlows(Object n) {
    return 'Copied demo flow CSV ($n rows)';
  }

  @override
  String copiedAllFlowsCsv(Object n) {
    return 'Exported and copied full flow CSV ($n rows)';
  }

  @override
  String get tableDetailFallback => 'Detail Table';

  @override
  String get copiedReportCsv => 'Report CSV copied to clipboard';

  @override
  String get reportManagerTitle => 'Customize Report Categories';

  @override
  String get showTrendChart => 'Show Trend Chart';

  @override
  String get showRawTable => 'Show Raw Record Table';

  @override
  String get moveUp => 'Move Up';

  @override
  String get moveDown => 'Move Down';

  @override
  String get applyLabel => 'Apply';

  @override
  String get customFlowRangeTitle => 'Custom Flow Time Range';

  @override
  String get startTimeHint => 'Start time (YYYY-MM-DD HH:MM)';

  @override
  String get endTimeHint => 'End time (YYYY-MM-DD HH:MM)';

  @override
  String get customRangeBothRequired =>
      'Custom range requires both start and end time';

  @override
  String get clearMeowReportTitle => 'Clear Meowfficer Score Report';

  @override
  String get confirmClear => 'Confirm Clear';

  @override
  String get clearMeowReportBody =>
      'This deletes the score report files of the current instance; run the \"Meowfficer Score\" task again to regenerate.';

  @override
  String get demoReportCleared => 'Demo report cleared';

  @override
  String get meowReportCleared => 'Meowfficer report cleared';

  @override
  String get exitDemoPreview => 'Exit Demo Preview';

  @override
  String get demoDataPreview => 'Demo Data Preview';

  @override
  String get previewDemoData => 'Preview Demo Data';

  @override
  String get previewDemoDesc =>
      'Fills mock reports, flows and meowfficer scores to preview the page';

  @override
  String get tabCharts => 'Trends';

  @override
  String get tabReport => 'Reports';

  @override
  String get tabFlows => 'Flows';

  @override
  String get tabMeow => 'Meowfficer';

  @override
  String get demoPreviewOn =>
      'Demo preview enabled (tap the flask icon at top-right to exit)';

  @override
  String get filterConditions => 'Filters';

  @override
  String get resourceType => 'Resource Type';

  @override
  String get statPeriod => 'Period';

  @override
  String get chartStyle => 'Chart Style';

  @override
  String get chartCandlestick => 'Candlestick (OHLC)';

  @override
  String get chartStackedRise => 'Rise-Fall Colored Line';

  @override
  String get chartLine => 'Line';

  @override
  String get noTrendData =>
      'No trend data yet; recorded automatically after tasks run';

  @override
  String get latestNow => 'Latest';

  @override
  String get rangePeak => 'Range Peak';

  @override
  String get reportFilters => 'Report Filters';

  @override
  String get reportCategory => 'Category';

  @override
  String get timeGranularity => 'Granularity';

  @override
  String get statDays => 'Days';

  @override
  String get statMonth => 'Month';

  @override
  String monthLockedHint(Object month) {
    return '$month · switchable only in \"Specific Month\" granularity';
  }

  @override
  String get chipLocked => 'Locked';

  @override
  String get researchPhases => 'Research Series';

  @override
  String get opsiTasks => 'Open Sea Tasks';

  @override
  String get refreshingLoot => 'Refreshing drops…';

  @override
  String get customCategories => 'Customize Categories';

  @override
  String enabledOfTotal(Object enabled, Object total) {
    return '$enabled/$total enabled';
  }

  @override
  String get withSeries => 'with series';

  @override
  String get skipSeries => 'skip series lookup';

  @override
  String get exportReport => 'Export Report';

  @override
  String get exportCsvSafe => 'Export CSV (formula-injection safe)';

  @override
  String get exportJson => 'Export JSON';

  @override
  String get copiedReportJson => 'Report JSON copied';

  @override
  String categoryTrendDetail(Object label) {
    return '$label · Trends & Details';
  }

  @override
  String rawRecordOf(Object label) {
    return '$label · Raw Records';
  }

  @override
  String get rawSampleRecords => 'Raw Sampled Records';

  @override
  String get noStatRecords => 'No records in the current time range';

  @override
  String get backToMetricCards => 'Back to Metric Cards';

  @override
  String harvestMetrics(Object label) {
    return '$label · Harvest Metrics';
  }

  @override
  String get coreHarvestMetrics => 'Core Harvest Metrics';

  @override
  String get tableView => 'Table View';

  @override
  String get flowFilters => 'Flow Filters';

  @override
  String get timeRange => 'Time Range';

  @override
  String get last24h => 'Last 24 Hours';

  @override
  String get last7d => 'Last 7 Days';

  @override
  String get last30d => 'Last 30 Days';

  @override
  String get customRange => 'Custom Range';

  @override
  String get taskFilter => 'Task Filter';

  @override
  String get allTasks => 'All Tasks';

  @override
  String get exportFlows => 'Export Flows';

  @override
  String get exportingCsv => 'Exporting CSV (paged)…';

  @override
  String get exportAllFlowsCsvLabel => 'Export All Flows CSV';

  @override
  String get exportPageJson => 'Export Current Page JSON';

  @override
  String get copiedFlowsJson => 'Flow JSON copied';

  @override
  String get allResources => 'All Resources';

  @override
  String taskChipLabel(Object task) {
    return 'Task: $task';
  }

  @override
  String get oilControlTitle => 'Oil Control';

  @override
  String get enableOilControl => 'Enable Oil Control';

  @override
  String get oilTargetLabel => 'Target Oil';

  @override
  String get unsavedSuffix => '(unsaved)';

  @override
  String get setOilTargetTitle => 'Set Oil Target (1000 - 24999)';

  @override
  String get oilTargetValidator => 'Enter an integer between 1000 and 24999';

  @override
  String get savingLabel => 'Saving…';

  @override
  String get saveOilControl => 'Save Oil Control';

  @override
  String get chipPendingSave => 'Pending';

  @override
  String get inventorySummaryTitle => 'Resource Inventory & Balance';

  @override
  String get searchResourceHint => 'Search resources…';

  @override
  String get resourceBalance => 'Resource Balance';

  @override
  String get colCalibration => 'Calibration';

  @override
  String flowLedger(Object total) {
    return 'Flow Ledger ($total)';
  }

  @override
  String get byTaskAggregate => 'Aggregate by Task';

  @override
  String meowScoreTitle(Object count) {
    return 'Meowfficer Scores ($count)';
  }

  @override
  String get refreshReport => 'Refresh Report';

  @override
  String get meowDisclaimer =>
      'Scores come from the latest \"Meowfficer Score\" task and sync every 5 s in the foreground; for reference only — balance against your actual fleet needs.';

  @override
  String get searchMeowHint => 'Search cats, tags or notes…';

  @override
  String get sortScore => 'By Score';

  @override
  String get sortLevel => 'By Level';

  @override
  String get noMeowReport => 'No Report Yet';

  @override
  String get noMeowReportHint =>
      'Run the \"Meowfficer Score\" task once under Config → Tools to show results here';

  @override
  String get noMeowMatch => 'No Matching Meowfficer';

  @override
  String get scoreListHint =>
      'Score list (tap for rubric details and reroll advice)';

  @override
  String get meowFallbackName => 'Meowfficer';

  @override
  String get chipMaxed => 'Maxed';

  @override
  String get chipLockedShort => 'Locked';

  @override
  String get chipInferred => 'Inferred';

  @override
  String get storageItemOverview => 'Item Overview';

  @override
  String get historyGranularity => 'Granularity';

  @override
  String get historyDays => 'History Days';

  @override
  String itemHistoryTitle(Object name) {
    return '$name · Stock History';
  }

  @override
  String get historyRecords => 'History Records';

  @override
  String get noItemHistory => 'No stock history for this item';

  @override
  String get axisXFallback => 'X Axis';

  @override
  String get axisYFallback => 'Y Axis';

  @override
  String get rubricFallback => 'Rubric';

  @override
  String get primaryRubricSuffix => '(primary)';

  @override
  String rubricSource(Object source) {
    return 'Rubric source: $source';
  }

  @override
  String get chipMaxLevelFull => 'Max Level';

  @override
  String get inferredWarning =>
      'Some talents are inferred by image recognition; verify in game';

  @override
  String get rerollAdviceFallback => 'Reroll Advice';

  @override
  String otherRubrics(Object count) {
    return 'Other Rubrics ($count)';
  }

  @override
  String talentsTitle(Object count) {
    return 'Talents ($count)';
  }

  @override
  String get chipInferredShort => 'Inferred';

  @override
  String get noHits => 'No Hits';

  @override
  String sourceScreenshot(Object source) {
    return 'Source screenshot: $source';
  }

  @override
  String pointsInvested(Object points) {
    return 'Points invested: $points';
  }

  @override
  String get doneLabel => 'Done';

  @override
  String pointsCount(Object n) {
    return '$n points';
  }

  @override
  String nextPageOf(Object pos, Object total) {
    return 'Next ($pos/$total)';
  }

  @override
  String scorePointsNum(Object score) {
    return '$score pts';
  }

  @override
  String get rollbackRuntime => 'Switch to previous Runtime';

  @override
  String get rollbackRuntimePrompt =>
      'Tasks will pause while switching runtimes. Instance settings will be retained. Continue?';

  @override
  String get noPreviousRuntime => 'No previous Runtime is available';

  @override
  String get enterFraction => 'Enter a number between 0 and 1';

  @override
  String get floatingWindowSection => 'Floating Window';

  @override
  String get floatingBallTitle => 'Floating ball';

  @override
  String get floatingBallDesc =>
      'Show a draggable floating ball for quick controls and live logs';

  @override
  String get borderOverlayTitle => 'Running border indicator';

  @override
  String get borderOverlayDesc =>
      'Show an animated edge glow while automation is running';

  @override
  String get overlayPermissionRequired =>
      'Please grant overlay permission first';

  @override
  String get overlayStatusRunning => 'Scheduler running';

  @override
  String get overlayStatusReady => 'Scheduler ready';

  @override
  String get overlayStatusBusy => 'Working…';

  @override
  String get overlayStatusDisconnected => 'Disconnected';

  @override
  String overlayCurrentTask(Object task) {
    return 'Task · $task';
  }

  @override
  String get overlayStartRunner => 'Start automation';

  @override
  String get overlayStopRunner => 'Stop automation';

  @override
  String get overlayScreensaver => 'Screensaver';

  @override
  String get overlayLockPosition => 'Lock';

  @override
  String get overlayUnlockPosition => 'Unlock';

  @override
  String get overlayBackToApp => 'Open app';

  @override
  String get overlayLiveLogs => 'Live logs';

  @override
  String get overlayNoLogs => 'No live logs yet';
}
