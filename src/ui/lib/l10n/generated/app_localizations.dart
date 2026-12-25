import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot'**
  String get appName;

  /// No description provided for @navOverview.
  ///
  /// In zh, this message translates to:
  /// **'概览'**
  String get navOverview;

  /// No description provided for @navConfig.
  ///
  /// In zh, this message translates to:
  /// **'配置'**
  String get navConfig;

  /// No description provided for @navStats.
  ///
  /// In zh, this message translates to:
  /// **'统计'**
  String get navStats;

  /// No description provided for @navDevice.
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get navDevice;

  /// No description provided for @navManage.
  ///
  /// In zh, this message translates to:
  /// **'管理'**
  String get navManage;

  /// No description provided for @localHost.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get localHost;

  /// No description provided for @remotePrefix.
  ///
  /// In zh, this message translates to:
  /// **'远程'**
  String get remotePrefix;

  /// No description provided for @initCore.
  ///
  /// In zh, this message translates to:
  /// **'正在初始化 Core…'**
  String get initCore;

  /// No description provided for @devBuildNoticeTitle.
  ///
  /// In zh, this message translates to:
  /// **'开发测试版'**
  String get devBuildNoticeTitle;

  /// No description provided for @devBuildNoticeBody.
  ///
  /// In zh, this message translates to:
  /// **'此版本为开发测试版，可能完全无法使用，建议回退到稳定版本。'**
  String get devBuildNoticeBody;

  /// No description provided for @devBuildNoticeAck.
  ///
  /// In zh, this message translates to:
  /// **'我知道了'**
  String get devBuildNoticeAck;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get confirm;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @refresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get refresh;

  /// No description provided for @copy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get copy;

  /// No description provided for @infoCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get infoCopied;

  /// No description provided for @clear.
  ///
  /// In zh, this message translates to:
  /// **'清理'**
  String get clear;

  /// No description provided for @share.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get share;

  /// No description provided for @back.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  /// No description provided for @next.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get next;

  /// No description provided for @done.
  ///
  /// In zh, this message translates to:
  /// **'开始使用'**
  String get done;

  /// No description provided for @skip.
  ///
  /// In zh, this message translates to:
  /// **'跳过'**
  String get skip;

  /// No description provided for @loading.
  ///
  /// In zh, this message translates to:
  /// **'加载中…'**
  String get loading;

  /// No description provided for @lockedTitle.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot 已锁定'**
  String get lockedTitle;

  /// No description provided for @lockedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'请验证生物识别或设备锁屏凭据以继续'**
  String get lockedSubtitle;

  /// No description provided for @lockedButton.
  ///
  /// In zh, this message translates to:
  /// **'立即解锁'**
  String get lockedButton;

  /// No description provided for @oobeWelcomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用 AzurPilot for Android'**
  String get oobeWelcomeTitle;

  /// No description provided for @oobeWelcomeDesc.
  ///
  /// In zh, this message translates to:
  /// **'无需电脑与 Root，在本地 PRoot Debian 运行环境与虚拟屏中自动化碧蓝航线。'**
  String get oobeWelcomeDesc;

  /// No description provided for @oobeLangTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择语言'**
  String get oobeLangTitle;

  /// No description provided for @oobeLegalTitle.
  ///
  /// In zh, this message translates to:
  /// **'服务条款与隐私声明'**
  String get oobeLegalTitle;

  /// No description provided for @oobeTerms.
  ///
  /// In zh, this message translates to:
  /// **'服务条款'**
  String get oobeTerms;

  /// No description provided for @oobePrivacy.
  ///
  /// In zh, this message translates to:
  /// **'隐私政策'**
  String get oobePrivacy;

  /// No description provided for @oobeCommunityTitle.
  ///
  /// In zh, this message translates to:
  /// **'重要社区约定'**
  String get oobeCommunityTitle;

  /// No description provided for @oobeCommunityDesc.
  ///
  /// In zh, this message translates to:
  /// **'严禁在 AzurPilot 上游仓库（wess09/AzurPilot）及非本客户端交流群内反馈或咨询任何安卓端问题，违者将被相应社区封禁。'**
  String get oobeCommunityDesc;

  /// No description provided for @oobeCommunityAck.
  ///
  /// In zh, this message translates to:
  /// **'我已阅读并理解上述说明'**
  String get oobeCommunityAck;

  /// No description provided for @oobeThemeTitle.
  ///
  /// In zh, this message translates to:
  /// **'外观与权限'**
  String get oobeThemeTitle;

  /// No description provided for @oobeThemeDesc.
  ///
  /// In zh, this message translates to:
  /// **'稍后在「管理 → 设备」中授与内置无线 ADB、Shizuku、Root 或主屏无障碍权限即可启动画面采集与触控。'**
  String get oobeThemeDesc;

  /// No description provided for @themeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// No description provided for @oobeContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get oobeContinue;

  /// No description provided for @oobeTermsTitle.
  ///
  /// In zh, this message translates to:
  /// **'使用须知与条款'**
  String get oobeTermsTitle;

  /// No description provided for @oobePreferencesTitle.
  ///
  /// In zh, this message translates to:
  /// **'偏好设置'**
  String get oobePreferencesTitle;

  /// No description provided for @oobePreferencesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'随时可在管理页修改主题、外观与下载镜像'**
  String get oobePreferencesSubtitle;

  /// No description provided for @oobePrivilegeTitle.
  ///
  /// In zh, this message translates to:
  /// **'运行权限'**
  String get oobePrivilegeTitle;

  /// No description provided for @oobePrivilegeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'用于创建虚拟屏及注入触控操作'**
  String get oobePrivilegeSubtitle;

  /// No description provided for @oobeTutorialTitle.
  ///
  /// In zh, this message translates to:
  /// **'快速上手'**
  String get oobeTutorialTitle;

  /// No description provided for @oobeTutorialSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'四个核心模块助你高效运行'**
  String get oobeTutorialSubtitle;

  /// No description provided for @oobeReadyTitle.
  ///
  /// In zh, this message translates to:
  /// **'准备就绪'**
  String get oobeReadyTitle;

  /// No description provided for @oobeReadySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'一切配置已完成，随时可以开始使用'**
  String get oobeReadySubtitle;

  /// No description provided for @oobeFollowSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get oobeFollowSystem;

  /// No description provided for @oobeAgreementIntro.
  ///
  /// In zh, this message translates to:
  /// **'在开始使用前，请阅读以下使用条款与隐私说明。本应用完全免费开源，所有脚本与图像识别均在本地设备运行。'**
  String get oobeAgreementIntro;

  /// No description provided for @oobeAgreementRisk.
  ///
  /// In zh, this message translates to:
  /// **'使用自动化工具可能存在账号合规风险，请自行评估并承担使用后果。'**
  String get oobeAgreementRisk;

  /// No description provided for @oobeAgreementAck.
  ///
  /// In zh, this message translates to:
  /// **'我已阅读并同意《用户协议》与《隐私政策》'**
  String get oobeAgreementAck;

  /// No description provided for @oobeNoLegal.
  ///
  /// In zh, this message translates to:
  /// **'暂无协议文本。'**
  String get oobeNoLegal;

  /// No description provided for @oobeThemeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get oobeThemeMode;

  /// No description provided for @oobeMirrorSource.
  ///
  /// In zh, this message translates to:
  /// **'下载镜像源'**
  String get oobeMirrorSource;

  /// No description provided for @oobeMirrorCnb.
  ///
  /// In zh, this message translates to:
  /// **'Cloud Native Build'**
  String get oobeMirrorCnb;

  /// No description provided for @oobeMirrorChyan.
  ///
  /// In zh, this message translates to:
  /// **'Mirror酱'**
  String get oobeMirrorChyan;

  /// No description provided for @oobeMirrorCdk.
  ///
  /// In zh, this message translates to:
  /// **'Mirror酱 CDK'**
  String get oobeMirrorCdk;

  /// No description provided for @oobeMirrorCdkSet.
  ///
  /// In zh, this message translates to:
  /// **'已设置，点击修改'**
  String get oobeMirrorCdkSet;

  /// No description provided for @oobeMirrorCdkUnset.
  ///
  /// In zh, this message translates to:
  /// **'未设置 CDK，点击获取'**
  String get oobeMirrorCdkUnset;

  /// No description provided for @oobeMirrorCdkHint.
  ///
  /// In zh, this message translates to:
  /// **'输入 CDK，留空清除'**
  String get oobeMirrorCdkHint;

  /// No description provided for @oobeMirrorCdkTip.
  ///
  /// In zh, this message translates to:
  /// **'还没有 Mirror酱 CDK？点击「去获取 CDK」购买'**
  String get oobeMirrorCdkTip;

  /// No description provided for @oobeMirrorCdkGet.
  ///
  /// In zh, this message translates to:
  /// **'去获取 CDK'**
  String get oobeMirrorCdkGet;

  /// No description provided for @oobeBackendTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择授权方式'**
  String get oobeBackendTitle;

  /// No description provided for @oobeBackendShizuku.
  ///
  /// In zh, this message translates to:
  /// **'Shizuku'**
  String get oobeBackendShizuku;

  /// No description provided for @oobeBackendRoot.
  ///
  /// In zh, this message translates to:
  /// **'Root'**
  String get oobeBackendRoot;

  /// No description provided for @oobePrivilegeReady.
  ///
  /// In zh, this message translates to:
  /// **'权限已就绪'**
  String get oobePrivilegeReady;

  /// No description provided for @oobePrivilegeStatus.
  ///
  /// In zh, this message translates to:
  /// **'权限状态'**
  String get oobePrivilegeStatus;

  /// No description provided for @oobeGrantNow.
  ///
  /// In zh, this message translates to:
  /// **'立即授权'**
  String get oobeGrantNow;

  /// No description provided for @oobeGranting.
  ///
  /// In zh, this message translates to:
  /// **'授权中…'**
  String get oobeGranting;

  /// No description provided for @oobeGranted.
  ///
  /// In zh, this message translates to:
  /// **'已授权'**
  String get oobeGranted;

  /// No description provided for @oobePending.
  ///
  /// In zh, this message translates to:
  /// **'待授权'**
  String get oobePending;

  /// No description provided for @oobeTutorial1Title.
  ///
  /// In zh, this message translates to:
  /// **'独立虚拟屏运行'**
  String get oobeTutorial1Title;

  /// No description provided for @oobeTutorial1Desc.
  ///
  /// In zh, this message translates to:
  /// **'游戏在后台独立虚拟屏中运行，日常切换或使用其他应用互不打扰。'**
  String get oobeTutorial1Desc;

  /// No description provided for @oobeTutorial2Title.
  ///
  /// In zh, this message translates to:
  /// **'任务启停与监控'**
  String get oobeTutorial2Title;

  /// No description provided for @oobeTutorial2Desc.
  ///
  /// In zh, this message translates to:
  /// **'在概览页随时查看调度器状态、资源曲线与实时运行日志。'**
  String get oobeTutorial2Desc;

  /// No description provided for @oobeTutorial3Title.
  ///
  /// In zh, this message translates to:
  /// **'悬浮控制条'**
  String get oobeTutorial3Title;

  /// No description provided for @oobeTutorial3Desc.
  ///
  /// In zh, this message translates to:
  /// **'需要时可通过悬浮球快速暂停脚本、切换视图或返回主界面。'**
  String get oobeTutorial3Desc;

  /// No description provided for @oobeTutorial4Title.
  ///
  /// In zh, this message translates to:
  /// **'息屏挂机模式'**
  String get oobeTutorial4Title;

  /// No description provided for @oobeTutorial4Desc.
  ///
  /// In zh, this message translates to:
  /// **'点击概览页右上角息屏入口可黑屏低功耗挂机，轻触屏幕即可唤醒。'**
  String get oobeTutorial4Desc;

  /// No description provided for @oobeSummaryTitle.
  ///
  /// In zh, this message translates to:
  /// **'当前配置摘要'**
  String get oobeSummaryTitle;

  /// No description provided for @oobeSummaryLanguage.
  ///
  /// In zh, this message translates to:
  /// **'显示语言'**
  String get oobeSummaryLanguage;

  /// No description provided for @oobeSummaryTheme.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get oobeSummaryTheme;

  /// No description provided for @oobeSummaryBackend.
  ///
  /// In zh, this message translates to:
  /// **'授权方式'**
  String get oobeSummaryBackend;

  /// No description provided for @oobeFirstLaunch.
  ///
  /// In zh, this message translates to:
  /// **'首次启动将自动解压 Debian 运行环境，耗时约 30 秒至 1 分钟，请保持应用在前台。'**
  String get oobeFirstLaunch;

  /// No description provided for @overviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'运行概览'**
  String get overviewTitle;

  /// No description provided for @overviewConnected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get overviewConnected;

  /// No description provided for @overviewDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'尚未连接 AzurPilot'**
  String get overviewDisconnected;

  /// No description provided for @overviewRunning.
  ///
  /// In zh, this message translates to:
  /// **'任务正在运行'**
  String get overviewRunning;

  /// No description provided for @overviewIdle.
  ///
  /// In zh, this message translates to:
  /// **'准备就绪'**
  String get overviewIdle;

  /// No description provided for @startRunner.
  ///
  /// In zh, this message translates to:
  /// **'开始任务'**
  String get startRunner;

  /// No description provided for @stopRunner.
  ///
  /// In zh, this message translates to:
  /// **'停止任务'**
  String get stopRunner;

  /// No description provided for @installRuntime.
  ///
  /// In zh, this message translates to:
  /// **'安装运行环境'**
  String get installRuntime;

  /// No description provided for @runtimeInstallPageTitle.
  ///
  /// In zh, this message translates to:
  /// **'安装运行环境'**
  String get runtimeInstallPageTitle;

  /// No description provided for @runtimeInstallAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于运行环境'**
  String get runtimeInstallAbout;

  /// No description provided for @runtimeInstallPreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在准备下载…'**
  String get runtimeInstallPreparing;

  /// No description provided for @runtimeInstallDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载运行环境'**
  String get runtimeInstallDownloading;

  /// No description provided for @runtimeInstallUnpacking.
  ///
  /// In zh, this message translates to:
  /// **'正在解压安装…'**
  String get runtimeInstallUnpacking;

  /// No description provided for @runtimeInstallUnpackingHint.
  ///
  /// In zh, this message translates to:
  /// **'下载完成，正在校验并解压，请稍候。'**
  String get runtimeInstallUnpackingHint;

  /// No description provided for @runtimeInstallEntries.
  ///
  /// In zh, this message translates to:
  /// **'已解包 {n} 项'**
  String runtimeInstallEntries(int n);

  /// No description provided for @runtimeInstallDone.
  ///
  /// In zh, this message translates to:
  /// **'安装完成'**
  String get runtimeInstallDone;

  /// No description provided for @runtimeInstallDoneHint.
  ///
  /// In zh, this message translates to:
  /// **'运行环境已就绪，正在启动服务。'**
  String get runtimeInstallDoneHint;

  /// No description provided for @runtimeInstallFailed.
  ///
  /// In zh, this message translates to:
  /// **'安装失败'**
  String get runtimeInstallFailed;

  /// No description provided for @runtimeInstallHint.
  ///
  /// In zh, this message translates to:
  /// **'首次安装需要解包运行环境，请保持应用在前台；离开此页不会中断安装。'**
  String get runtimeInstallHint;

  /// No description provided for @runtimeInstallBackground.
  ///
  /// In zh, this message translates to:
  /// **'后台安装'**
  String get runtimeInstallBackground;

  /// No description provided for @runtimeInstallRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get runtimeInstallRetry;

  /// No description provided for @runtimeInstallStart.
  ///
  /// In zh, this message translates to:
  /// **'开始安装'**
  String get runtimeInstallStart;

  /// No description provided for @runtimeInstallReady.
  ///
  /// In zh, this message translates to:
  /// **'运行环境已就绪'**
  String get runtimeInstallReady;

  /// No description provided for @runtimeLabel.
  ///
  /// In zh, this message translates to:
  /// **'运行环境'**
  String get runtimeLabel;

  /// No description provided for @runtimeReinstall.
  ///
  /// In zh, this message translates to:
  /// **'重新安装'**
  String get runtimeReinstall;

  /// No description provided for @runtimeReinstallLatest.
  ///
  /// In zh, this message translates to:
  /// **'下载最新版重装'**
  String get runtimeReinstallLatest;

  /// No description provided for @runtimeReinstalling.
  ///
  /// In zh, this message translates to:
  /// **'正在重新安装…'**
  String get runtimeReinstalling;

  /// No description provided for @startRuntime.
  ///
  /// In zh, this message translates to:
  /// **'启动运行环境'**
  String get startRuntime;

  /// No description provided for @stopRuntime.
  ///
  /// In zh, this message translates to:
  /// **'停止运行环境'**
  String get stopRuntime;

  /// No description provided for @instances.
  ///
  /// In zh, this message translates to:
  /// **'实例切换'**
  String get instances;

  /// No description provided for @tasksSchedule.
  ///
  /// In zh, this message translates to:
  /// **'任务计划'**
  String get tasksSchedule;

  /// No description provided for @runTaskNow.
  ///
  /// In zh, this message translates to:
  /// **'单次运行'**
  String get runTaskNow;

  /// No description provided for @resourcesSummary.
  ///
  /// In zh, this message translates to:
  /// **'资源概览'**
  String get resourcesSummary;

  /// No description provided for @liveLogs.
  ///
  /// In zh, this message translates to:
  /// **'实时日志'**
  String get liveLogs;

  /// No description provided for @hotUpdate.
  ///
  /// In zh, this message translates to:
  /// **'增量更新'**
  String get hotUpdate;

  /// No description provided for @hotUpdateCheck.
  ///
  /// In zh, this message translates to:
  /// **'检查增量更新'**
  String get hotUpdateCheck;

  /// No description provided for @hotUpdateApply.
  ///
  /// In zh, this message translates to:
  /// **'应用增量更新'**
  String get hotUpdateApply;

  /// No description provided for @hotUpdatePrompt.
  ///
  /// In zh, this message translates to:
  /// **'发现新的增量更新，是否立即应用？'**
  String get hotUpdatePrompt;

  /// No description provided for @hotUpdateAuto.
  ///
  /// In zh, this message translates to:
  /// **'空闲时自动增量更新'**
  String get hotUpdateAuto;

  /// No description provided for @hotUpdateSummary.
  ///
  /// In zh, this message translates to:
  /// **'检查源码与网页资源更新'**
  String get hotUpdateSummary;

  /// No description provided for @hotUpdateRuntimeRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先启动本机运行环境'**
  String get hotUpdateRuntimeRequired;

  /// No description provided for @hotUpdateFullRequired.
  ///
  /// In zh, this message translates to:
  /// **'依赖有变更，请更新完整运行环境'**
  String get hotUpdateFullRequired;

  /// No description provided for @hotUpdateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'有可用的增量更新'**
  String get hotUpdateAvailable;

  /// No description provided for @hotUpdateAvailableLocal.
  ///
  /// In zh, this message translates to:
  /// **'有可用的增量更新，网页将在本机编译'**
  String get hotUpdateAvailableLocal;

  /// No description provided for @hotUpdateUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前运行环境暂不支持增量更新'**
  String get hotUpdateUnsupported;

  /// No description provided for @hotUpdateLatest.
  ///
  /// In zh, this message translates to:
  /// **'源码已是最新版本'**
  String get hotUpdateLatest;

  /// No description provided for @hotUpdateLocalBuildUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前运行环境无法本地编译网页，请更新完整运行环境'**
  String get hotUpdateLocalBuildUnavailable;

  /// No description provided for @hotUpdateWorking.
  ///
  /// In zh, this message translates to:
  /// **'正在处理增量更新'**
  String get hotUpdateWorking;

  /// No description provided for @hotUpdateFetching.
  ///
  /// In zh, this message translates to:
  /// **'正在拉取源码'**
  String get hotUpdateFetching;

  /// No description provided for @hotUpdateBuilding.
  ///
  /// In zh, this message translates to:
  /// **'正在准备网页资源'**
  String get hotUpdateBuilding;

  /// No description provided for @hotUpdateCompilingLocally.
  ///
  /// In zh, this message translates to:
  /// **'正在本机编译网页'**
  String get hotUpdateCompilingLocally;

  /// No description provided for @hotUpdateRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在重启运行环境'**
  String get hotUpdateRestarting;

  /// No description provided for @announcement.
  ///
  /// In zh, this message translates to:
  /// **'系统公告'**
  String get announcement;

  /// No description provided for @noAnnouncement.
  ///
  /// In zh, this message translates to:
  /// **'暂无最新公告'**
  String get noAnnouncement;

  /// No description provided for @configTitle.
  ///
  /// In zh, this message translates to:
  /// **'配置与实例'**
  String get configTitle;

  /// No description provided for @configSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'实例管理、配置规整导入、Cloudflare 发布'**
  String get configSubtitle;

  /// No description provided for @instanceConfig.
  ///
  /// In zh, this message translates to:
  /// **'实例配置'**
  String get instanceConfig;

  /// No description provided for @deploySettings.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot 设置'**
  String get deploySettings;

  /// No description provided for @newInstance.
  ///
  /// In zh, this message translates to:
  /// **'新建实例'**
  String get newInstance;

  /// No description provided for @deleteInstance.
  ///
  /// In zh, this message translates to:
  /// **'删除实例'**
  String get deleteInstance;

  /// No description provided for @importConfig.
  ///
  /// In zh, this message translates to:
  /// **'导入配置'**
  String get importConfig;

  /// No description provided for @importInvalidJson.
  ///
  /// In zh, this message translates to:
  /// **'配置文件无效：请选择有效的 AzurPilot JSON 配置文件'**
  String get importInvalidJson;

  /// No description provided for @importDisclaimerTitle.
  ///
  /// In zh, this message translates to:
  /// **'免责声明'**
  String get importDisclaimerTitle;

  /// No description provided for @importDisclaimerBody.
  ///
  /// In zh, this message translates to:
  /// **'导入配置将自动覆盖当前部分设置，并可能因版本或设备差异导致异常。建议优先在应用内手动配置，确认继续导入吗？'**
  String get importDisclaimerBody;

  /// No description provided for @continueImport.
  ///
  /// In zh, this message translates to:
  /// **'继续导入'**
  String get continueImport;

  /// No description provided for @resetConfig.
  ///
  /// In zh, this message translates to:
  /// **'重置配置'**
  String get resetConfig;

  /// No description provided for @resetConfigConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定将当前配置恢复为默认设置吗？'**
  String get resetConfigConfirm;

  /// No description provided for @resetConfigDone.
  ///
  /// In zh, this message translates to:
  /// **'已重置 {count} 项配置'**
  String resetConfigDone(int count);

  /// No description provided for @exportedConfigFile.
  ///
  /// In zh, this message translates to:
  /// **'已导出配置文件：{name}'**
  String exportedConfigFile(String name);

  /// No description provided for @exportConfig.
  ///
  /// In zh, this message translates to:
  /// **'导出配置 JSON'**
  String get exportConfig;

  /// No description provided for @importHint.
  ///
  /// In zh, this message translates to:
  /// **'选择 AzurPilot（含桌面版）导出的 JSON 配置文件（仅支持文件导入，不可手动填写），将自动规整日期、数值区间，并移除手机端不支持的配置。'**
  String get importHint;

  /// No description provided for @importPickFile.
  ///
  /// In zh, this message translates to:
  /// **'选择配置文件'**
  String get importPickFile;

  /// No description provided for @importSelectedFile.
  ///
  /// In zh, this message translates to:
  /// **'已选择文件：{name}'**
  String importSelectedFile(String name);

  /// No description provided for @importPatchCurrent.
  ///
  /// In zh, this message translates to:
  /// **'规整并应用到当前实例'**
  String get importPatchCurrent;

  /// No description provided for @importCreateNamed.
  ///
  /// In zh, this message translates to:
  /// **'导入为配置方案'**
  String get importCreateNamed;

  /// No description provided for @startupRemember.
  ///
  /// In zh, this message translates to:
  /// **'随运行环境自启动'**
  String get startupRemember;

  /// No description provided for @statsTitle.
  ///
  /// In zh, this message translates to:
  /// **'统计与指挥喵'**
  String get statsTitle;

  /// No description provided for @statsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'资源曲线、掉落实况、资源流向与指挥喵评分'**
  String get statsSubtitle;

  /// No description provided for @statsCharts.
  ///
  /// In zh, this message translates to:
  /// **'资源趋势'**
  String get statsCharts;

  /// No description provided for @statsReport.
  ///
  /// In zh, this message translates to:
  /// **'统计报表'**
  String get statsReport;

  /// No description provided for @statsFlows.
  ///
  /// In zh, this message translates to:
  /// **'资源流水'**
  String get statsFlows;

  /// No description provided for @statsMeowfficer.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵评分'**
  String get statsMeowfficer;

  /// No description provided for @refreshLoot.
  ///
  /// In zh, this message translates to:
  /// **'刷新掉落'**
  String get refreshLoot;

  /// No description provided for @clearMeow.
  ///
  /// In zh, this message translates to:
  /// **'清空评分报告'**
  String get clearMeow;

  /// No description provided for @noData.
  ///
  /// In zh, this message translates to:
  /// **'暂无数据，请先连接已运行实例'**
  String get noData;

  /// No description provided for @deviceTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备控制'**
  String get deviceTitle;

  /// No description provided for @deviceSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'虚拟屏、主屏无障碍、触控接管与电源工具'**
  String get deviceSubtitle;

  /// No description provided for @devicePrivilege.
  ///
  /// In zh, this message translates to:
  /// **'授权与模式'**
  String get devicePrivilege;

  /// No description provided for @deviceVdSettings.
  ///
  /// In zh, this message translates to:
  /// **'虚拟屏参数'**
  String get deviceVdSettings;

  /// No description provided for @deviceVdApply.
  ///
  /// In zh, this message translates to:
  /// **'应用分辨率/FPS'**
  String get deviceVdApply;

  /// No description provided for @devicePowerTools.
  ///
  /// In zh, this message translates to:
  /// **'亮屏、解锁与目标控制'**
  String get devicePowerTools;

  /// No description provided for @deviceAdbPairing.
  ///
  /// In zh, this message translates to:
  /// **'无线调试配对'**
  String get deviceAdbPairing;

  /// No description provided for @deviceAdbNotify.
  ///
  /// In zh, this message translates to:
  /// **'通知栏快捷配对'**
  String get deviceAdbNotify;

  /// No description provided for @devicePreview.
  ///
  /// In zh, this message translates to:
  /// **'屏幕画面（支持点击与拖拽滑动）'**
  String get devicePreview;

  /// No description provided for @manageTitle.
  ///
  /// In zh, this message translates to:
  /// **'管理与诊断'**
  String get manageTitle;

  /// No description provided for @manageSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'连接、更新渠道、保活、悬浮与诊断工具'**
  String get manageSubtitle;

  /// No description provided for @manageUpdates.
  ///
  /// In zh, this message translates to:
  /// **'运行环境与应用更新'**
  String get manageUpdates;

  /// No description provided for @manageMirrors.
  ///
  /// In zh, this message translates to:
  /// **'下载镜像与 Mirror酱'**
  String get manageMirrors;

  /// No description provided for @manageKeepalive.
  ///
  /// In zh, this message translates to:
  /// **'后台保活'**
  String get manageKeepalive;

  /// No description provided for @manageOverlays.
  ///
  /// In zh, this message translates to:
  /// **'悬浮控制、边框、息屏与小组件'**
  String get manageOverlays;

  /// No description provided for @manageSecurity.
  ///
  /// In zh, this message translates to:
  /// **'安全锁定'**
  String get manageSecurity;

  /// No description provided for @manageOcr.
  ///
  /// In zh, this message translates to:
  /// **'CoreML · MNN 推理引擎'**
  String get manageOcr;

  /// No description provided for @manageLogsStorage.
  ///
  /// In zh, this message translates to:
  /// **'日志管理与存储诊断'**
  String get manageLogsStorage;

  /// No description provided for @manageLicensesAbout.
  ///
  /// In zh, this message translates to:
  /// **'开源许可与关于'**
  String get manageLicensesAbout;

  /// No description provided for @testSampleOcr.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get testSampleOcr;

  /// No description provided for @ocrHardwareAcceleration.
  ///
  /// In zh, this message translates to:
  /// **'尝试硬件加速'**
  String get ocrHardwareAcceleration;

  /// No description provided for @ocrHardwareAccelerationDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅设置偏好，实际后端以验证结果为准'**
  String get ocrHardwareAccelerationDesc;

  /// No description provided for @ocrActiveBackend.
  ///
  /// In zh, this message translates to:
  /// **'当前后端'**
  String get ocrActiveBackend;

  /// No description provided for @ocrBackendCpu.
  ///
  /// In zh, this message translates to:
  /// **'MNN CPU'**
  String get ocrBackendCpu;

  /// No description provided for @ocrBackendFallback.
  ///
  /// In zh, this message translates to:
  /// **'不可用，已使用 MNN CPU'**
  String get ocrBackendFallback;

  /// No description provided for @ocrDiagnostics.
  ///
  /// In zh, this message translates to:
  /// **'OCR 验证诊断'**
  String get ocrDiagnostics;

  /// No description provided for @ocrDiagnosticsRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在验证…'**
  String get ocrDiagnosticsRunning;

  /// No description provided for @ocrDiagnosticsPassed.
  ///
  /// In zh, this message translates to:
  /// **'验证通过'**
  String get ocrDiagnosticsPassed;

  /// No description provided for @ocrDiagnosticsFailed.
  ///
  /// In zh, this message translates to:
  /// **'验证失败'**
  String get ocrDiagnosticsFailed;

  /// No description provided for @ocrDiagnosticsSkipped.
  ///
  /// In zh, this message translates to:
  /// **'已跳过硬件路径'**
  String get ocrDiagnosticsSkipped;

  /// No description provided for @ocrRetryDiagnostics.
  ///
  /// In zh, this message translates to:
  /// **'重新验证'**
  String get ocrRetryDiagnostics;

  /// No description provided for @ocrHtpUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前构建不支持 Qualcomm HTP，已跳过'**
  String get ocrHtpUnsupported;

  /// No description provided for @ocrDiagnosticsSummary.
  ///
  /// In zh, this message translates to:
  /// **'请求：{requested} · 实际：{active}'**
  String ocrDiagnosticsSummary(Object active, Object requested);

  /// No description provided for @ocrDiagnosticsDetail.
  ///
  /// In zh, this message translates to:
  /// **'耗时 {ms} ms · 模型 {model}'**
  String ocrDiagnosticsDetail(Object model, Object ms);

  /// No description provided for @exportApLogs.
  ///
  /// In zh, this message translates to:
  /// **'导出 AzurPilot 7日日志'**
  String get exportApLogs;

  /// No description provided for @exportHostLogs.
  ///
  /// In zh, this message translates to:
  /// **'导出完整诊断包'**
  String get exportHostLogs;

  /// No description provided for @cleanOldLogs.
  ///
  /// In zh, this message translates to:
  /// **'清理 7 天前日志'**
  String get cleanOldLogs;

  /// No description provided for @clearCaches.
  ///
  /// In zh, this message translates to:
  /// **'安全清理缓存'**
  String get clearCaches;

  /// No description provided for @storageMeasure.
  ///
  /// In zh, this message translates to:
  /// **'统计存储占用'**
  String get storageMeasure;

  /// No description provided for @pinWidgetControl.
  ///
  /// In zh, this message translates to:
  /// **'添加控制面板小组件 (4x2)'**
  String get pinWidgetControl;

  /// No description provided for @pinWidgetQuick.
  ///
  /// In zh, this message translates to:
  /// **'添加快捷开关小组件 (2x1)'**
  String get pinWidgetQuick;

  /// No description provided for @screenSaverNow.
  ///
  /// In zh, this message translates to:
  /// **'立即进入息屏运行'**
  String get screenSaverNow;

  /// No description provided for @licensesSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索组件名或 SPDX 协议…'**
  String get licensesSearch;

  /// No description provided for @connectionsTitle.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot 连接'**
  String get connectionsTitle;

  /// No description provided for @localDevice.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get localDevice;

  /// No description provided for @connectionRelay.
  ///
  /// In zh, this message translates to:
  /// **'中转'**
  String get connectionRelay;

  /// No description provided for @connectionsHint.
  ///
  /// In zh, this message translates to:
  /// **'扫码配对后，优先尝试直连，再尝试 EasyTier 和 Cloudflare'**
  String get connectionsHint;

  /// No description provided for @scanPairQr.
  ///
  /// In zh, this message translates to:
  /// **'扫描配对二维码'**
  String get scanPairQr;

  /// No description provided for @backToLocal.
  ///
  /// In zh, this message translates to:
  /// **'切回本机'**
  String get backToLocal;

  /// No description provided for @reconnect.
  ///
  /// In zh, this message translates to:
  /// **'重新连接'**
  String get reconnect;

  /// No description provided for @connectedNow.
  ///
  /// In zh, this message translates to:
  /// **'当前连接'**
  String get connectedNow;

  /// No description provided for @connectDevice.
  ///
  /// In zh, this message translates to:
  /// **'连接此设备'**
  String get connectDevice;

  /// No description provided for @removeLocalRecord.
  ///
  /// In zh, this message translates to:
  /// **'移除本地记录'**
  String get removeLocalRecord;

  /// No description provided for @scanPairQrTitle.
  ///
  /// In zh, this message translates to:
  /// **'扫描 AzurPilot 配对二维码'**
  String get scanPairQrTitle;

  /// No description provided for @pairingNow.
  ///
  /// In zh, this message translates to:
  /// **'正在配对…'**
  String get pairingNow;

  /// No description provided for @openQrOnOtherDevice.
  ///
  /// In zh, this message translates to:
  /// **'在另一台设备的 AzurPilot 中打开配对二维码'**
  String get openQrOnOtherDevice;

  /// No description provided for @rescan.
  ///
  /// In zh, this message translates to:
  /// **'重新扫描'**
  String get rescan;

  /// No description provided for @recoveryTitle.
  ///
  /// In zh, this message translates to:
  /// **'界面发生错误'**
  String get recoveryTitle;

  /// No description provided for @reloadUi.
  ///
  /// In zh, this message translates to:
  /// **'重新加载界面'**
  String get reloadUi;

  /// No description provided for @collapseStack.
  ///
  /// In zh, this message translates to:
  /// **'收起堆栈'**
  String get collapseStack;

  /// No description provided for @viewStack.
  ///
  /// In zh, this message translates to:
  /// **'查看堆栈'**
  String get viewStack;

  /// No description provided for @copyStack.
  ///
  /// In zh, this message translates to:
  /// **'复制堆栈'**
  String get copyStack;

  /// No description provided for @copiedDetails.
  ///
  /// In zh, this message translates to:
  /// **'已复制错误详情'**
  String get copiedDetails;

  /// No description provided for @clipboardUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法访问剪贴板'**
  String get clipboardUnavailable;

  /// No description provided for @noStackAvailable.
  ///
  /// In zh, this message translates to:
  /// **'无可用堆栈'**
  String get noStackAvailable;

  /// No description provided for @failureViewText.
  ///
  /// In zh, this message translates to:
  /// **'此处暂时无法显示，请重试。'**
  String get failureViewText;

  /// No description provided for @reloadAction.
  ///
  /// In zh, this message translates to:
  /// **'重新加载'**
  String get reloadAction;

  /// No description provided for @viewError.
  ///
  /// In zh, this message translates to:
  /// **'查看错误'**
  String get viewError;

  /// No description provided for @finish.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get finish;

  /// No description provided for @statusRunning.
  ///
  /// In zh, this message translates to:
  /// **'运行中'**
  String get statusRunning;

  /// No description provided for @statusStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在启动'**
  String get statusStarting;

  /// No description provided for @statusInstalling.
  ///
  /// In zh, this message translates to:
  /// **'正在安装'**
  String get statusInstalling;

  /// No description provided for @statusReady.
  ///
  /// In zh, this message translates to:
  /// **'已就绪'**
  String get statusReady;

  /// No description provided for @statusNotRunning.
  ///
  /// In zh, this message translates to:
  /// **'未运行'**
  String get statusNotRunning;

  /// No description provided for @privilegeRequiredChip.
  ///
  /// In zh, this message translates to:
  /// **'未授权'**
  String get privilegeRequiredChip;

  /// No description provided for @privilegeRequiredHint.
  ///
  /// In zh, this message translates to:
  /// **'未配置 Shizuku 等特权权限，点击前往授权'**
  String get privilegeRequiredHint;

  /// No description provided for @statusUpdating.
  ///
  /// In zh, this message translates to:
  /// **'更新中'**
  String get statusUpdating;

  /// No description provided for @statusLabel.
  ///
  /// In zh, this message translates to:
  /// **'状态'**
  String get statusLabel;

  /// No description provided for @tapToPause.
  ///
  /// In zh, this message translates to:
  /// **'点击右侧按钮暂停任务'**
  String get tapToPause;

  /// No description provided for @tapToStart.
  ///
  /// In zh, this message translates to:
  /// **'点击右侧按钮启动调度'**
  String get tapToStart;

  /// No description provided for @readyWithTasks.
  ///
  /// In zh, this message translates to:
  /// **'已就绪 · {n} 个计划任务'**
  String readyWithTasks(int n);

  /// No description provided for @connectingLocalService.
  ///
  /// In zh, this message translates to:
  /// **'正在连接本机服务...'**
  String get connectingLocalService;

  /// No description provided for @waitingService.
  ///
  /// In zh, this message translates to:
  /// **'等待服务启动'**
  String get waitingService;

  /// No description provided for @customize.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get customize;

  /// No description provided for @customResourceDisplay.
  ///
  /// In zh, this message translates to:
  /// **'自定义资源显示'**
  String get customResourceDisplay;

  /// No description provided for @allHiddenHint.
  ///
  /// In zh, this message translates to:
  /// **'已全部隐藏，点击右上角「自定义」重新勾选'**
  String get allHiddenHint;

  /// No description provided for @waitingScheduler.
  ///
  /// In zh, this message translates to:
  /// **'正在等待服务与调度器连接...'**
  String get waitingScheduler;

  /// No description provided for @noLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无日志'**
  String get noLogs;

  /// No description provided for @targetChangedError.
  ///
  /// In zh, this message translates to:
  /// **'连接目标已改变，请重新操作'**
  String get targetChangedError;

  /// No description provided for @clientsUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'客户端列表暂不可用，请重试'**
  String get clientsUnavailable;

  /// No description provided for @settingsSavedRestart.
  ///
  /// In zh, this message translates to:
  /// **'设置已保存，重启此 AzurPilot 后生效。'**
  String get settingsSavedRestart;

  /// No description provided for @invalidPairInfo.
  ///
  /// In zh, this message translates to:
  /// **'AP 返回了无效配对信息'**
  String get invalidPairInfo;

  /// No description provided for @invalidPairState.
  ///
  /// In zh, this message translates to:
  /// **'AP 返回了无效配对状态'**
  String get invalidPairState;

  /// No description provided for @saveApPassword.
  ///
  /// In zh, this message translates to:
  /// **'设置密码'**
  String get saveApPassword;

  /// No description provided for @apPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入新密码'**
  String get apPasswordHint;

  /// No description provided for @passwordSavedRestart.
  ///
  /// In zh, this message translates to:
  /// **'密码已保存，重启此 AzurPilot 后生效。'**
  String get passwordSavedRestart;

  /// No description provided for @cfTunnelReady.
  ///
  /// In zh, this message translates to:
  /// **'Cloudflare 隧道已就绪'**
  String get cfTunnelReady;

  /// No description provided for @cfDeviceRegistered.
  ///
  /// In zh, this message translates to:
  /// **'设备已注册，连接时建立 Cloudflare 隧道'**
  String get cfDeviceRegistered;

  /// No description provided for @cfCurrentState.
  ///
  /// In zh, this message translates to:
  /// **'当前状态：{state}'**
  String cfCurrentState(String state);

  /// No description provided for @lanAccess.
  ///
  /// In zh, this message translates to:
  /// **'局域网访问'**
  String get lanAccess;

  /// No description provided for @lanAccessHint.
  ///
  /// In zh, this message translates to:
  /// **'允许同一网络的设备使用访问密码打开 WebUI，重启运行环境后生效。'**
  String get lanAccessHint;

  /// No description provided for @cfRemoteAccess.
  ///
  /// In zh, this message translates to:
  /// **'Cloudflare 远程访问'**
  String get cfRemoteAccess;

  /// No description provided for @refreshStatus.
  ///
  /// In zh, this message translates to:
  /// **'刷新状态'**
  String get refreshStatus;

  /// No description provided for @disableRemote.
  ///
  /// In zh, this message translates to:
  /// **'关闭远程访问'**
  String get disableRemote;

  /// No description provided for @enableCloudflare.
  ///
  /// In zh, this message translates to:
  /// **'启用 Cloudflare'**
  String get enableCloudflare;

  /// No description provided for @restartLocalRuntime.
  ///
  /// In zh, this message translates to:
  /// **'重启本机运行环境'**
  String get restartLocalRuntime;

  /// No description provided for @createPairQr.
  ///
  /// In zh, this message translates to:
  /// **'生成配对二维码'**
  String get createPairQr;

  /// No description provided for @recreatePairQr.
  ///
  /// In zh, this message translates to:
  /// **'重新生成二维码'**
  String get recreatePairQr;

  /// No description provided for @pairSuccess.
  ///
  /// In zh, this message translates to:
  /// **'配对成功'**
  String get pairSuccess;

  /// No description provided for @qrExpired.
  ///
  /// In zh, this message translates to:
  /// **'二维码已过期，请重新生成。'**
  String get qrExpired;

  /// No description provided for @pairWithOtherDevice.
  ///
  /// In zh, this message translates to:
  /// **'用另一台设备扫码配对，二维码五分钟内有效。'**
  String get pairWithOtherDevice;

  /// No description provided for @pairQrSemantic.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot 一次性配对二维码'**
  String get pairQrSemantic;

  /// No description provided for @authorizedClients.
  ///
  /// In zh, this message translates to:
  /// **'已授权客户端'**
  String get authorizedClients;

  /// No description provided for @noAuthorizedClients.
  ///
  /// In zh, this message translates to:
  /// **'暂无已授权客户端'**
  String get noAuthorizedClients;

  /// No description provided for @revokeAuth.
  ///
  /// In zh, this message translates to:
  /// **'撤销授权'**
  String get revokeAuth;

  /// No description provided for @allowNotificationOrSplit.
  ///
  /// In zh, this message translates to:
  /// **'请允许通知，或使用分屏手动配对。'**
  String get allowNotificationOrSplit;

  /// No description provided for @pairingNotifyOn.
  ///
  /// In zh, this message translates to:
  /// **'配对通知已开启，请在系统无线调试中选择使用配对码配对。'**
  String get pairingNotifyOn;

  /// No description provided for @embeddedActivated.
  ///
  /// In zh, this message translates to:
  /// **'内置服务已激活'**
  String get embeddedActivated;

  /// No description provided for @opFailedRetry.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请重试'**
  String get opFailedRetry;

  /// No description provided for @opFailedCheckAdb.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请检查无线调试设置'**
  String get opFailedCheckAdb;

  /// No description provided for @embeddedShizukuTitle.
  ///
  /// In zh, this message translates to:
  /// **'权限管理'**
  String get embeddedShizukuTitle;

  /// No description provided for @privilegeBackendTitle.
  ///
  /// In zh, this message translates to:
  /// **'特权后端'**
  String get privilegeBackendTitle;

  /// No description provided for @startLabel.
  ///
  /// In zh, this message translates to:
  /// **'启动'**
  String get startLabel;

  /// No description provided for @openDeveloperOptions.
  ///
  /// In zh, this message translates to:
  /// **'打开开发者选项'**
  String get openDeveloperOptions;

  /// No description provided for @oneTapPair.
  ///
  /// In zh, this message translates to:
  /// **'一键配对'**
  String get oneTapPair;

  /// No description provided for @pcAdbAuthTitle.
  ///
  /// In zh, this message translates to:
  /// **'电脑 ADB 授权'**
  String get pcAdbAuthTitle;

  /// No description provided for @copyAdbCommand.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get copyAdbCommand;

  /// No description provided for @copiedAdbCommand.
  ///
  /// In zh, this message translates to:
  /// **'已复制电脑授权指令'**
  String get copiedAdbCommand;

  /// No description provided for @authorizeRoot.
  ///
  /// In zh, this message translates to:
  /// **'授权 Root'**
  String get authorizeRoot;

  /// No description provided for @rootGrantedLabel.
  ///
  /// In zh, this message translates to:
  /// **'Root 已授权'**
  String get rootGrantedLabel;

  /// No description provided for @connectingShort.
  ///
  /// In zh, this message translates to:
  /// **'正在连接'**
  String get connectingShort;

  /// No description provided for @externalShizukuGranted.
  ///
  /// In zh, this message translates to:
  /// **'外部 Shizuku 已授权'**
  String get externalShizukuGranted;

  /// No description provided for @notActivated.
  ///
  /// In zh, this message translates to:
  /// **'尚未激活'**
  String get notActivated;

  /// No description provided for @noManagerNeeded.
  ///
  /// In zh, this message translates to:
  /// **'无需另外安装管理器'**
  String get noManagerNeeded;

  /// No description provided for @activateBenefit.
  ///
  /// In zh, this message translates to:
  /// **'激活后可使用虚拟屏、截图和触控。本次开机内支持离线重连，重启设备后需要重新激活。'**
  String get activateBenefit;

  /// No description provided for @startOrReconnect.
  ///
  /// In zh, this message translates to:
  /// **'启动 / 离线重连'**
  String get startOrReconnect;

  /// No description provided for @openDebugSettings.
  ///
  /// In zh, this message translates to:
  /// **'打开系统调试设置'**
  String get openDebugSettings;

  /// No description provided for @backToApp.
  ///
  /// In zh, this message translates to:
  /// **'返回应用'**
  String get backToApp;

  /// No description provided for @devicePairing.
  ///
  /// In zh, this message translates to:
  /// **'设备配对'**
  String get devicePairing;

  /// No description provided for @pairingGuide.
  ///
  /// In zh, this message translates to:
  /// **'开启无线调试，选择使用配对码配对。可在通知中输入，或分屏填写下面的配对端口和六位配对码。'**
  String get pairingGuide;

  /// No description provided for @legacyAdbGuide.
  ///
  /// In zh, this message translates to:
  /// **'Android 9–10 请先通过电脑开启 ADB TCP 模式，再点击启动。'**
  String get legacyAdbGuide;

  /// No description provided for @notifyQuickPair.
  ///
  /// In zh, this message translates to:
  /// **'通知栏快捷配对'**
  String get notifyQuickPair;

  /// No description provided for @pairPort.
  ///
  /// In zh, this message translates to:
  /// **'配对端口'**
  String get pairPort;

  /// No description provided for @pairCodeHint.
  ///
  /// In zh, this message translates to:
  /// **'六位配对码'**
  String get pairCodeHint;

  /// No description provided for @pairAndStart.
  ///
  /// In zh, this message translates to:
  /// **'配对并启动'**
  String get pairAndStart;

  /// No description provided for @specifyConnectPort.
  ///
  /// In zh, this message translates to:
  /// **'指定连接端口'**
  String get specifyConnectPort;

  /// No description provided for @wirelessConnectPort.
  ///
  /// In zh, this message translates to:
  /// **'无线调试连接端口'**
  String get wirelessConnectPort;

  /// No description provided for @connectPortExplain.
  ///
  /// In zh, this message translates to:
  /// **'这里填写无线调试主页上的连接端口，与配对窗口中的配对端口不同。'**
  String get connectPortExplain;

  /// No description provided for @connectAndStart.
  ///
  /// In zh, this message translates to:
  /// **'连接并启动'**
  String get connectAndStart;

  /// No description provided for @authOnPrimaryTip.
  ///
  /// In zh, this message translates to:
  /// **'游戏授权正在主屏进行'**
  String get authOnPrimaryTip;

  /// No description provided for @captureUpdatedTip.
  ///
  /// In zh, this message translates to:
  /// **'已更新截图帧'**
  String get captureUpdatedTip;

  /// No description provided for @selectGameVersion.
  ///
  /// In zh, this message translates to:
  /// **'选择游戏版本'**
  String get selectGameVersion;

  /// No description provided for @gameLaunchedTip.
  ///
  /// In zh, this message translates to:
  /// **'游戏已在虚拟屏打开'**
  String get gameLaunchedTip;

  /// No description provided for @launchRequestedTip.
  ///
  /// In zh, this message translates to:
  /// **'已发起启动，请查看虚拟屏画面'**
  String get launchRequestedTip;

  /// No description provided for @gameClosedTip.
  ///
  /// In zh, this message translates to:
  /// **'已关闭游戏'**
  String get gameClosedTip;

  /// No description provided for @closeGameTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭游戏？'**
  String get closeGameTitle;

  /// No description provided for @closeGameBody.
  ///
  /// In zh, this message translates to:
  /// **'将关闭游戏窗口，等待收尾后关闭虚拟屏。正在下载或解包时，请等待完成后再关闭。'**
  String get closeGameBody;

  /// No description provided for @forceQuitEllipsis.
  ///
  /// In zh, this message translates to:
  /// **'强制结束…'**
  String get forceQuitEllipsis;

  /// No description provided for @exitNormally.
  ///
  /// In zh, this message translates to:
  /// **'正常退出'**
  String get exitNormally;

  /// No description provided for @forceQuitTitle.
  ///
  /// In zh, this message translates to:
  /// **'强制结束游戏？'**
  String get forceQuitTitle;

  /// No description provided for @forceQuitBody.
  ///
  /// In zh, this message translates to:
  /// **'仅在游戏卡死时使用。正在下载或解包资源时，请等待完成。'**
  String get forceQuitBody;

  /// No description provided for @forceQuit.
  ///
  /// In zh, this message translates to:
  /// **'强制结束'**
  String get forceQuit;

  /// No description provided for @connectServiceFirstTip.
  ///
  /// In zh, this message translates to:
  /// **'请先等待 AzurPilot 服务连接'**
  String get connectServiceFirstTip;

  /// No description provided for @taskTriggeredTip.
  ///
  /// In zh, this message translates to:
  /// **'已触发：{label}'**
  String taskTriggeredTip(String label);

  /// No description provided for @remoteDevice.
  ///
  /// In zh, this message translates to:
  /// **'远程设备'**
  String get remoteDevice;

  /// No description provided for @remotePreviewOnlyHint.
  ///
  /// In zh, this message translates to:
  /// **'远程连接仅支持画面预览，触控控制请在宿主设备使用'**
  String get remotePreviewOnlyHint;

  /// No description provided for @remotePreviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'远程画面预览'**
  String get remotePreviewTitle;

  /// No description provided for @currentInstance.
  ///
  /// In zh, this message translates to:
  /// **'当前实例：{instance}'**
  String currentInstance(String instance);

  /// No description provided for @noInstanceSelected.
  ///
  /// In zh, this message translates to:
  /// **'未选择实例'**
  String get noInstanceSelected;

  /// No description provided for @updatedAt.
  ///
  /// In zh, this message translates to:
  /// **'更新于 {time}'**
  String updatedAt(String time);

  /// No description provided for @autoCaptureHint.
  ///
  /// In zh, this message translates to:
  /// **'运行任务时自动回传最近截图'**
  String get autoCaptureHint;

  /// No description provided for @waitingRemoteReconnect.
  ///
  /// In zh, this message translates to:
  /// **'等待远程连接恢复…'**
  String get waitingRemoteReconnect;

  /// No description provided for @notConnectedShort.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get notConnectedShort;

  /// No description provided for @connectionFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get connectionFailed;

  /// No description provided for @connectionAuthRequired.
  ///
  /// In zh, this message translates to:
  /// **'需要认证'**
  String get connectionAuthRequired;

  /// No description provided for @previewing.
  ///
  /// In zh, this message translates to:
  /// **'预览中'**
  String get previewing;

  /// No description provided for @waitingFrame.
  ///
  /// In zh, this message translates to:
  /// **'等待画面'**
  String get waitingFrame;

  /// No description provided for @autoRefreshPreview.
  ///
  /// In zh, this message translates to:
  /// **'自动刷新预览'**
  String get autoRefreshPreview;

  /// No description provided for @autoRefreshExplain.
  ///
  /// In zh, this message translates to:
  /// **'每 3 秒通过 preview.capture 拉取最新帧'**
  String get autoRefreshExplain;

  /// No description provided for @refreshNow.
  ///
  /// In zh, this message translates to:
  /// **'立即刷新画面'**
  String get refreshNow;

  /// No description provided for @decodeFailed.
  ///
  /// In zh, this message translates to:
  /// **'画面解码失败，请刷新'**
  String get decodeFailed;

  /// No description provided for @remoteNotConnected.
  ///
  /// In zh, this message translates to:
  /// **'远程设备未连接，请先检查连接状态'**
  String get remoteNotConnected;

  /// No description provided for @selectInstanceFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先在概览或配置中选择实例'**
  String get selectInstanceFirst;

  /// No description provided for @noPreviewYet.
  ///
  /// In zh, this message translates to:
  /// **'暂无预览画面，宿主运行任务后将在此显示'**
  String get noPreviewYet;

  /// No description provided for @launchGame.
  ///
  /// In zh, this message translates to:
  /// **'启动游戏'**
  String get launchGame;

  /// No description provided for @backToVirtual.
  ///
  /// In zh, this message translates to:
  /// **'返回虚拟屏'**
  String get backToVirtual;

  /// No description provided for @loginOnPrimary.
  ///
  /// In zh, this message translates to:
  /// **'在主屏登录'**
  String get loginOnPrimary;

  /// No description provided for @closeGame.
  ///
  /// In zh, this message translates to:
  /// **'关闭游戏'**
  String get closeGame;

  /// No description provided for @semiAuto.
  ///
  /// In zh, this message translates to:
  /// **'半自动点击'**
  String get semiAuto;

  /// No description provided for @eventStory.
  ///
  /// In zh, this message translates to:
  /// **'活动剧情'**
  String get eventStory;

  /// No description provided for @primaryAccessibilityHint.
  ///
  /// In zh, this message translates to:
  /// **'当前为主屏无障碍模式，任务直接在手机主屏运行'**
  String get primaryAccessibilityHint;

  /// No description provided for @vdReadyWaiting.
  ///
  /// In zh, this message translates to:
  /// **'虚拟屏已就绪，等待游戏画面'**
  String get vdReadyWaiting;

  /// No description provided for @gameNotStartedHint.
  ///
  /// In zh, this message translates to:
  /// **'游戏未启动，点击下方启动游戏与虚拟屏'**
  String get gameNotStartedHint;

  /// No description provided for @refreshFrame.
  ///
  /// In zh, this message translates to:
  /// **'刷新画面'**
  String get refreshFrame;

  /// No description provided for @frameUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'画面暂不可用，请刷新'**
  String get frameUnavailable;

  /// No description provided for @connectionsAndPairing.
  ///
  /// In zh, this message translates to:
  /// **'连接与配对'**
  String get connectionsAndPairing;

  /// No description provided for @logViewer.
  ///
  /// In zh, this message translates to:
  /// **'日志查看'**
  String get logViewer;

  /// No description provided for @storageSpace.
  ///
  /// In zh, this message translates to:
  /// **'存储空间'**
  String get storageSpace;

  /// No description provided for @settingsLabel.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsLabel;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get theme;

  /// No description provided for @virtualDisplaySection.
  ///
  /// In zh, this message translates to:
  /// **'控制方式'**
  String get virtualDisplaySection;

  /// No description provided for @keepAliveSection.
  ///
  /// In zh, this message translates to:
  /// **'安全与运行'**
  String get keepAliveSection;

  /// No description provided for @extrasSection.
  ///
  /// In zh, this message translates to:
  /// **'附加内容'**
  String get extrasSection;

  /// No description provided for @primaryScreen720pHint.
  ///
  /// In zh, this message translates to:
  /// **'必须将主屏幕分辨率设置为 720P 才可使用主屏模式'**
  String get primaryScreen720pHint;

  /// No description provided for @updatesMirrorsSection.
  ///
  /// In zh, this message translates to:
  /// **'软件更新'**
  String get updatesMirrorsSection;

  /// No description provided for @ocrEngine.
  ///
  /// In zh, this message translates to:
  /// **'OCR 引擎'**
  String get ocrEngine;

  /// No description provided for @others.
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get others;

  /// No description provided for @licensesTitle.
  ///
  /// In zh, this message translates to:
  /// **'开源组件与许可'**
  String get licensesTitle;

  /// No description provided for @about.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get about;

  /// No description provided for @savedDevices.
  ///
  /// In zh, this message translates to:
  /// **'已保存设备'**
  String get savedDevices;

  /// No description provided for @tapToConnect.
  ///
  /// In zh, this message translates to:
  /// **'点击连接此设备'**
  String get tapToConnect;

  /// No description provided for @remove.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get remove;

  /// No description provided for @customAccentColor.
  ///
  /// In zh, this message translates to:
  /// **'自定义主题色 (HEX)'**
  String get customAccentColor;

  /// No description provided for @themeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get themeMode;

  /// No description provided for @pureBlackMode.
  ///
  /// In zh, this message translates to:
  /// **'纯黑模式'**
  String get pureBlackMode;

  /// No description provided for @standardBlack.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get standardBlack;

  /// No description provided for @pureBlackLabel.
  ///
  /// In zh, this message translates to:
  /// **'纯黑'**
  String get pureBlackLabel;

  /// No description provided for @accentColor.
  ///
  /// In zh, this message translates to:
  /// **'主题色彩'**
  String get accentColor;

  /// No description provided for @liquidGlass.
  ///
  /// In zh, this message translates to:
  /// **'液态玻璃'**
  String get liquidGlass;

  /// No description provided for @offLabel.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get offLabel;

  /// No description provided for @qualityStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get qualityStandard;

  /// No description provided for @qualityUltra.
  ///
  /// In zh, this message translates to:
  /// **'极致'**
  String get qualityUltra;

  /// No description provided for @fontLabel.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get fontLabel;

  /// No description provided for @appFontLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用字体'**
  String get appFontLabel;

  /// No description provided for @textScale.
  ///
  /// In zh, this message translates to:
  /// **'文本缩放'**
  String get textScale;

  /// No description provided for @customLabel.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get customLabel;

  /// No description provided for @textScaleDesc.
  ///
  /// In zh, this message translates to:
  /// **'应用内的文字将以这个大小显示'**
  String get textScaleDesc;

  /// No description provided for @replayOobe.
  ///
  /// In zh, this message translates to:
  /// **'重新体验欢迎向导'**
  String get replayOobe;

  /// No description provided for @displayMode.
  ///
  /// In zh, this message translates to:
  /// **'显示模式'**
  String get displayMode;

  /// No description provided for @modeLabel.
  ///
  /// In zh, this message translates to:
  /// **'模式'**
  String get modeLabel;

  /// No description provided for @vdMode.
  ///
  /// In zh, this message translates to:
  /// **'虚拟屏'**
  String get vdMode;

  /// No description provided for @primaryA11yMode.
  ///
  /// In zh, this message translates to:
  /// **'主屏无障碍'**
  String get primaryA11yMode;

  /// No description provided for @refreshRate.
  ///
  /// In zh, this message translates to:
  /// **'刷新率'**
  String get refreshRate;

  /// No description provided for @defaultLabel.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get defaultLabel;

  /// No description provided for @screensaverWidgetsSection.
  ///
  /// In zh, this message translates to:
  /// **'息屏与小组件'**
  String get screensaverWidgetsSection;

  /// No description provided for @autoScreensaver.
  ///
  /// In zh, this message translates to:
  /// **'任务启动时自动进入息屏运行'**
  String get autoScreensaver;

  /// No description provided for @screensaverBrightness.
  ///
  /// In zh, this message translates to:
  /// **'息屏亮度'**
  String get screensaverBrightness;

  /// No description provided for @pinControlRequested.
  ///
  /// In zh, this message translates to:
  /// **'已请求系统固定 4x2 控制面板小组件'**
  String get pinControlRequested;

  /// No description provided for @pinQuickRequested.
  ///
  /// In zh, this message translates to:
  /// **'已请求系统固定 2x1 快捷开关小组件'**
  String get pinQuickRequested;

  /// No description provided for @pinUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前桌面启动器不支持自动固定，请在桌面手动添加'**
  String get pinUnsupported;

  /// No description provided for @keepAlive.
  ///
  /// In zh, this message translates to:
  /// **'后台保活'**
  String get keepAlive;

  /// No description provided for @enableKeepAlive.
  ///
  /// In zh, this message translates to:
  /// **'启用后台多重保活'**
  String get enableKeepAlive;

  /// No description provided for @batteryWhitelist.
  ///
  /// In zh, this message translates to:
  /// **'电池优化白名单'**
  String get batteryWhitelist;

  /// No description provided for @overlayPermission.
  ///
  /// In zh, this message translates to:
  /// **'悬浮窗权限'**
  String get overlayPermission;

  /// No description provided for @appLock.
  ///
  /// In zh, this message translates to:
  /// **'应用锁'**
  String get appLock;

  /// No description provided for @appLockDesc.
  ///
  /// In zh, this message translates to:
  /// **'退后台或熄屏后需要重新验证'**
  String get appLockDesc;

  /// No description provided for @noLockCredentials.
  ///
  /// In zh, this message translates to:
  /// **'设备未启用锁屏凭据'**
  String get noLockCredentials;

  /// No description provided for @versionCheck.
  ///
  /// In zh, this message translates to:
  /// **'版本与检查'**
  String get versionCheck;

  /// No description provided for @hostVersion.
  ///
  /// In zh, this message translates to:
  /// **'App版本'**
  String get hostVersion;

  /// No description provided for @currentVersion.
  ///
  /// In zh, this message translates to:
  /// **'当前'**
  String get currentVersion;

  /// No description provided for @upToDate.
  ///
  /// In zh, this message translates to:
  /// **'已是最新'**
  String get upToDate;

  /// No description provided for @updateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'可更新'**
  String get updateAvailable;

  /// No description provided for @notChecked.
  ///
  /// In zh, this message translates to:
  /// **'未检查'**
  String get notChecked;

  /// No description provided for @checkUpdates.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get checkUpdates;

  /// No description provided for @checkingUpdates.
  ///
  /// In zh, this message translates to:
  /// **'检查中…'**
  String get checkingUpdates;

  /// No description provided for @updateRuntime.
  ///
  /// In zh, this message translates to:
  /// **'更新运行环境'**
  String get updateRuntime;

  /// No description provided for @updateNetworkError.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，请检查网络或切换下载源后重试'**
  String get updateNetworkError;

  /// No description provided for @runtimeUpdatePrompt.
  ///
  /// In zh, this message translates to:
  /// **'发现新的运行环境，是否立即更新？'**
  String get runtimeUpdatePrompt;

  /// No description provided for @installAppUpdate.
  ///
  /// In zh, this message translates to:
  /// **'安装应用更新 ({version})'**
  String installAppUpdate(String version);

  /// No description provided for @updateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本'**
  String get updateDialogTitle;

  /// No description provided for @updateDialogBody.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot {version} 已发布，是否立即更新？'**
  String updateDialogBody(String version);

  /// No description provided for @updateDownloadingTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在下载更新'**
  String get updateDownloadingTitle;

  /// No description provided for @updateReadyTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本'**
  String get updateReadyTitle;

  /// No description provided for @updateReadySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'下载完成后将开始安装'**
  String get updateReadySubtitle;

  /// No description provided for @updateAppReadyHint.
  ///
  /// In zh, this message translates to:
  /// **'安装时请按系统提示操作'**
  String get updateAppReadyHint;

  /// No description provided for @updateRuntimeReadyHint.
  ///
  /// In zh, this message translates to:
  /// **'运行环境将解压并自动重启服务'**
  String get updateRuntimeReadyHint;

  /// No description provided for @updateInstallButton.
  ///
  /// In zh, this message translates to:
  /// **'下载并安装'**
  String get updateInstallButton;

  /// No description provided for @stopDownloadTitle.
  ///
  /// In zh, this message translates to:
  /// **'停止下载？'**
  String get stopDownloadTitle;

  /// No description provided for @stopDownloadHint.
  ///
  /// In zh, this message translates to:
  /// **'已下载的部分将被清除'**
  String get stopDownloadHint;

  /// No description provided for @keepDownloading.
  ///
  /// In zh, this message translates to:
  /// **'继续下载'**
  String get keepDownloading;

  /// No description provided for @stopDownload.
  ///
  /// In zh, this message translates to:
  /// **'停止下载'**
  String get stopDownload;

  /// No description provided for @hideProgress.
  ///
  /// In zh, this message translates to:
  /// **'隐藏进度'**
  String get hideProgress;

  /// No description provided for @updateFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'更新失败'**
  String get updateFailedTitle;

  /// No description provided for @updateLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后提醒'**
  String get updateLater;

  /// No description provided for @updateNow.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get updateNow;

  /// No description provided for @updateNotify.
  ///
  /// In zh, this message translates to:
  /// **'新版本通知'**
  String get updateNotify;

  /// No description provided for @updateNotifyDesc.
  ///
  /// In zh, this message translates to:
  /// **'在后台发现新版本时发送通知'**
  String get updateNotifyDesc;

  /// No description provided for @grantInstallPermission.
  ///
  /// In zh, this message translates to:
  /// **'授予安装权限'**
  String get grantInstallPermission;

  /// No description provided for @sourceRestartHint.
  ///
  /// In zh, this message translates to:
  /// **'切换下载源或更换 Mirror 酱 CDK 后，应用将自动重启，运行中的任务会暂停。'**
  String get sourceRestartHint;

  /// No description provided for @downloadChannel.
  ///
  /// In zh, this message translates to:
  /// **'下载渠道'**
  String get downloadChannel;

  /// No description provided for @autoCheck.
  ///
  /// In zh, this message translates to:
  /// **'自动检查'**
  String get autoCheck;

  /// No description provided for @dailyCheckUpdates.
  ///
  /// In zh, this message translates to:
  /// **'自动检查更新'**
  String get dailyCheckUpdates;

  /// No description provided for @cdkInputNew.
  ///
  /// In zh, this message translates to:
  /// **'输入新 CDK 可覆盖，留空清除'**
  String get cdkInputNew;

  /// No description provided for @cdkInputPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入 Mirror酱 CDK'**
  String get cdkInputPlaceholder;

  /// No description provided for @cdkSetShort.
  ///
  /// In zh, this message translates to:
  /// **'已设置 CDK'**
  String get cdkSetShort;

  /// No description provided for @cdkUpdateClear.
  ///
  /// In zh, this message translates to:
  /// **'更新 / 清除 Mirror酱 CDK'**
  String get cdkUpdateClear;

  /// No description provided for @cdkSet.
  ///
  /// In zh, this message translates to:
  /// **'设置 Mirror酱 CDK'**
  String get cdkSet;

  /// No description provided for @mnnStrategy.
  ///
  /// In zh, this message translates to:
  /// **'MNN 推理策略'**
  String get mnnStrategy;

  /// No description provided for @inferenceThreads.
  ///
  /// In zh, this message translates to:
  /// **'推理线程'**
  String get inferenceThreads;

  /// No description provided for @autoThreads.
  ///
  /// In zh, this message translates to:
  /// **'自动线程'**
  String get autoThreads;

  /// No description provided for @nThreads.
  ///
  /// In zh, this message translates to:
  /// **'{n} 线程'**
  String nThreads(int n);

  /// No description provided for @inferencePrecision.
  ///
  /// In zh, this message translates to:
  /// **'推理精度'**
  String get inferencePrecision;

  /// No description provided for @fp16Label.
  ///
  /// In zh, this message translates to:
  /// **'FP16 低精加速'**
  String get fp16Label;

  /// No description provided for @highPrecision.
  ///
  /// In zh, this message translates to:
  /// **'高精度'**
  String get highPrecision;

  /// No description provided for @stdPrecision.
  ///
  /// In zh, this message translates to:
  /// **'标准精度'**
  String get stdPrecision;

  /// No description provided for @viewLocalCrashLogs.
  ///
  /// In zh, this message translates to:
  /// **'查看本地 / 崩溃日志'**
  String get viewLocalCrashLogs;

  /// No description provided for @cleanedLogs.
  ///
  /// In zh, this message translates to:
  /// **'已清理 {n} 份过期日志'**
  String cleanedLogs(int n);

  /// No description provided for @storageRuntimeRootfs.
  ///
  /// In zh, this message translates to:
  /// **'Debian 运行环境'**
  String get storageRuntimeRootfs;

  /// No description provided for @storagePythonDeps.
  ///
  /// In zh, this message translates to:
  /// **'Python 依赖环境'**
  String get storagePythonDeps;

  /// No description provided for @storageRollback.
  ///
  /// In zh, this message translates to:
  /// **'更新回滚备份'**
  String get storageRollback;

  /// No description provided for @storageStaging.
  ///
  /// In zh, this message translates to:
  /// **'更新暂存文件'**
  String get storageStaging;

  /// No description provided for @storageDownloads.
  ///
  /// In zh, this message translates to:
  /// **'运行环境下载包'**
  String get storageDownloads;

  /// No description provided for @storageApCode.
  ///
  /// In zh, this message translates to:
  /// **'AzurPilot 核心代码'**
  String get storageApCode;

  /// No description provided for @storageCache.
  ///
  /// In zh, this message translates to:
  /// **'缓存数据'**
  String get storageCache;

  /// No description provided for @storageApk.
  ///
  /// In zh, this message translates to:
  /// **'应用与安装包'**
  String get storageApk;

  /// No description provided for @storageNativeLibs.
  ///
  /// In zh, this message translates to:
  /// **'原生运行库'**
  String get storageNativeLibs;

  /// No description provided for @storageLogs.
  ///
  /// In zh, this message translates to:
  /// **'日志数据'**
  String get storageLogs;

  /// No description provided for @storageConfig.
  ///
  /// In zh, this message translates to:
  /// **'配置数据'**
  String get storageConfig;

  /// No description provided for @storageScreenshots.
  ///
  /// In zh, this message translates to:
  /// **'截图缓存'**
  String get storageScreenshots;

  /// No description provided for @storageOcrModels.
  ///
  /// In zh, this message translates to:
  /// **'OCR 模型缓存'**
  String get storageOcrModels;

  /// No description provided for @storageOther.
  ///
  /// In zh, this message translates to:
  /// **'其他数据'**
  String get storageOther;

  /// No description provided for @storageRuntimeRootfsDesc.
  ///
  /// In zh, this message translates to:
  /// **'运行 AzurPilot 所需的系统环境与依赖'**
  String get storageRuntimeRootfsDesc;

  /// No description provided for @storageRollbackDesc.
  ///
  /// In zh, this message translates to:
  /// **'版本升级保留的回退镜像，可安全删除释放空间'**
  String get storageRollbackDesc;

  /// No description provided for @storageApCodeDesc.
  ///
  /// In zh, this message translates to:
  /// **'脚本与自动化模块文件'**
  String get storageApCodeDesc;

  /// No description provided for @storageCacheDesc.
  ///
  /// In zh, this message translates to:
  /// **'运行时生成的临时缓存，清理不影响正常使用'**
  String get storageCacheDesc;

  /// No description provided for @storageApkDesc.
  ///
  /// In zh, this message translates to:
  /// **'宿主应用程序本体资源'**
  String get storageApkDesc;

  /// No description provided for @storageLogsDesc.
  ///
  /// In zh, this message translates to:
  /// **'运行记录与错误诊断文件'**
  String get storageLogsDesc;

  /// No description provided for @measuring.
  ///
  /// In zh, this message translates to:
  /// **'统计中'**
  String get measuring;

  /// No description provided for @usedSpace.
  ///
  /// In zh, this message translates to:
  /// **'已占用空间'**
  String get usedSpace;

  /// No description provided for @cleanedCache.
  ///
  /// In zh, this message translates to:
  /// **'已清理缓存 {size}'**
  String cleanedCache(String size);

  /// No description provided for @clearAction.
  ///
  /// In zh, this message translates to:
  /// **'清理'**
  String get clearAction;

  /// No description provided for @deletedRollback.
  ///
  /// In zh, this message translates to:
  /// **'已删除回滚备份 {size}'**
  String deletedRollback(String size);

  /// No description provided for @aboutDesc.
  ///
  /// In zh, this message translates to:
  /// **'基于 PRoot Debian 24.04、MNN OCR 与 Cloudflare Quick Tunnel 的独立安卓客户端。'**
  String get aboutDesc;

  /// No description provided for @versionLabel.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get versionLabel;

  /// No description provided for @licenseAgreement.
  ///
  /// In zh, this message translates to:
  /// **'许可协议'**
  String get licenseAgreement;

  /// No description provided for @localCrashLogs.
  ///
  /// In zh, this message translates to:
  /// **'本地与崩溃日志'**
  String get localCrashLogs;

  /// No description provided for @loadOlderLogs.
  ///
  /// In zh, this message translates to:
  /// **'加载更早日志'**
  String get loadOlderLogs;

  /// No description provided for @noContent.
  ///
  /// In zh, this message translates to:
  /// **'暂无内容'**
  String get noContent;

  /// No description provided for @openComponents.
  ///
  /// In zh, this message translates to:
  /// **'开源组件 ({n})'**
  String openComponents(int n);

  /// No description provided for @filterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get filterAll;

  /// No description provided for @filterCore.
  ///
  /// In zh, this message translates to:
  /// **'核心'**
  String get filterCore;

  /// No description provided for @filterLibs.
  ///
  /// In zh, this message translates to:
  /// **'依赖库'**
  String get filterLibs;

  /// No description provided for @dragToSort.
  ///
  /// In zh, this message translates to:
  /// **'拖拽排序'**
  String get dragToSort;

  /// No description provided for @notSet.
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get notSet;

  /// No description provided for @emptyStorage.
  ///
  /// In zh, this message translates to:
  /// **'空存储'**
  String get emptyStorage;

  /// No description provided for @storageChip.
  ///
  /// In zh, this message translates to:
  /// **'存储'**
  String get storageChip;

  /// No description provided for @readOnly.
  ///
  /// In zh, this message translates to:
  /// **'只读'**
  String get readOnly;

  /// No description provided for @noneSelected.
  ///
  /// In zh, this message translates to:
  /// **'未选择'**
  String get noneSelected;

  /// No description provided for @filterSyntax.
  ///
  /// In zh, this message translates to:
  /// **'过滤语法'**
  String get filterSyntax;

  /// No description provided for @deleteLabel.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get deleteLabel;

  /// No description provided for @confirmDeleteInstance.
  ///
  /// In zh, this message translates to:
  /// **'确认删除实例 {inst}？'**
  String confirmDeleteInstance(String inst);

  /// No description provided for @copiedInstanceJson.
  ///
  /// In zh, this message translates to:
  /// **'已复制实例 {inst} 的配置 JSON 到剪贴板'**
  String copiedInstanceJson(String inst);

  /// No description provided for @sanitizedSavedTo.
  ///
  /// In zh, this message translates to:
  /// **'已规整并保存到导入目录：{name}'**
  String sanitizedSavedTo(String name);

  /// No description provided for @sanitizedApplied.
  ///
  /// In zh, this message translates to:
  /// **'已规整并应用 {changes} 项改动（{batches} 批）'**
  String sanitizedApplied(int changes, int batches);

  /// No description provided for @sanitizedAppliedWithRemoved.
  ///
  /// In zh, this message translates to:
  /// **'已规整并应用 {changes} 项改动（{batches} 批），已移除 {removed} 项不支持的配置'**
  String sanitizedAppliedWithRemoved(int changes, int batches, int removed);

  /// No description provided for @importPresetNameHint.
  ///
  /// In zh, this message translates to:
  /// **'导入方案名称（新建库条目时使用）'**
  String get importPresetNameHint;

  /// No description provided for @otherConfigSection.
  ///
  /// In zh, this message translates to:
  /// **'其他配置'**
  String get otherConfigSection;

  /// No description provided for @serviceRemoteSection.
  ///
  /// In zh, this message translates to:
  /// **'服务与远程'**
  String get serviceRemoteSection;

  /// No description provided for @deploySettingsDesc.
  ///
  /// In zh, this message translates to:
  /// **'全局服务端与远程配对设置'**
  String get deploySettingsDesc;

  /// No description provided for @reloadConfig.
  ///
  /// In zh, this message translates to:
  /// **'重新读取配置'**
  String get reloadConfig;

  /// No description provided for @waitingConnectService.
  ///
  /// In zh, this message translates to:
  /// **'等待连接 AzurPilot 服务…'**
  String get waitingConnectService;

  /// No description provided for @readingConfigs.
  ///
  /// In zh, this message translates to:
  /// **'正在读取配置列表…'**
  String get readingConfigs;

  /// No description provided for @viewFleetsHint.
  ///
  /// In zh, this message translates to:
  /// **'查看 6 支水面舰队与 2 支潜艇编成'**
  String get viewFleetsHint;

  /// No description provided for @enabledLabel.
  ///
  /// In zh, this message translates to:
  /// **'已启用'**
  String get enabledLabel;

  /// No description provided for @disabledLabel.
  ///
  /// In zh, this message translates to:
  /// **'未启用'**
  String get disabledLabel;

  /// No description provided for @saveResultError.
  ///
  /// In zh, this message translates to:
  /// **'保存结果异常，请重新读取配置'**
  String get saveResultError;

  /// No description provided for @runTool.
  ///
  /// In zh, this message translates to:
  /// **'运行 {title}'**
  String runTool(String title);

  /// No description provided for @confirmRun.
  ///
  /// In zh, this message translates to:
  /// **'确认运行'**
  String get confirmRun;

  /// No description provided for @confirmRunBody.
  ///
  /// In zh, this message translates to:
  /// **'将立即启动此工具任务并覆盖当前空闲调度，确认继续？'**
  String get confirmRunBody;

  /// No description provided for @toolExecution.
  ///
  /// In zh, this message translates to:
  /// **'工具执行'**
  String get toolExecution;

  /// No description provided for @runToolOnceDesc.
  ///
  /// In zh, this message translates to:
  /// **'立即单次执行此工具任务'**
  String get runToolOnceDesc;

  /// No description provided for @quickTime.
  ///
  /// In zh, this message translates to:
  /// **'快捷时间'**
  String get quickTime;

  /// No description provided for @runNow.
  ///
  /// In zh, this message translates to:
  /// **'立即运行'**
  String get runNow;

  /// No description provided for @setNow.
  ///
  /// In zh, this message translates to:
  /// **'设为当前时间'**
  String get setNow;

  /// No description provided for @resetTime.
  ///
  /// In zh, this message translates to:
  /// **'重置时间 (2020-01-01)'**
  String get resetTime;

  /// No description provided for @jsonError.
  ///
  /// In zh, this message translates to:
  /// **'JSON 格式错误: {error}'**
  String jsonError(String error);

  /// No description provided for @newInstanceDialog.
  ///
  /// In zh, this message translates to:
  /// **'新建 AzurPilot 实例'**
  String get newInstanceDialog;

  /// No description provided for @enterInteger.
  ///
  /// In zh, this message translates to:
  /// **'请输入整数'**
  String get enterInteger;

  /// No description provided for @enterNumber.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效数值'**
  String get enterNumber;

  /// No description provided for @notAssigned.
  ///
  /// In zh, this message translates to:
  /// **'未编成'**
  String get notAssigned;

  /// No description provided for @unknownShip.
  ///
  /// In zh, this message translates to:
  /// **'未知舰船'**
  String get unknownShip;

  /// No description provided for @moodValue.
  ///
  /// In zh, this message translates to:
  /// **'心情 {n}'**
  String moodValue(int n);

  /// No description provided for @scanControl.
  ///
  /// In zh, this message translates to:
  /// **'扫描控制'**
  String get scanControl;

  /// No description provided for @scanUpdateMood.
  ///
  /// In zh, this message translates to:
  /// **'扫描时更新心情'**
  String get scanUpdateMood;

  /// No description provided for @stopFleetScan.
  ///
  /// In zh, this message translates to:
  /// **'停止舰队扫描'**
  String get stopFleetScan;

  /// No description provided for @runFleetScan.
  ///
  /// In zh, this message translates to:
  /// **'运行舰队扫描'**
  String get runFleetScan;

  /// No description provided for @scanningFleets.
  ///
  /// In zh, this message translates to:
  /// **'正在扫描舰队编成…'**
  String get scanningFleets;

  /// No description provided for @fleetScanDesc.
  ///
  /// In zh, this message translates to:
  /// **'扫描 6 支水面舰队与 2 支潜艇编队'**
  String get fleetScanDesc;

  /// No description provided for @processing.
  ///
  /// In zh, this message translates to:
  /// **'处理中…'**
  String get processing;

  /// No description provided for @fleetScanFooter.
  ///
  /// In zh, this message translates to:
  /// **'同一舰船不要在多个待命编队中重复编入。'**
  String get fleetScanFooter;

  /// No description provided for @fleetN.
  ///
  /// In zh, this message translates to:
  /// **'第 {n} 舰队'**
  String fleetN(int n);

  /// No description provided for @vanguard.
  ///
  /// In zh, this message translates to:
  /// **'先锋'**
  String get vanguard;

  /// No description provided for @mainFleet.
  ///
  /// In zh, this message translates to:
  /// **'主力'**
  String get mainFleet;

  /// No description provided for @subFleetN.
  ///
  /// In zh, this message translates to:
  /// **'潜艇 {n} 队'**
  String subFleetN(int n);

  /// No description provided for @submarine.
  ///
  /// In zh, this message translates to:
  /// **'潜艇'**
  String get submarine;

  /// No description provided for @meowReport.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵评分报告'**
  String get meowReport;

  /// No description provided for @loadingMeowReport.
  ///
  /// In zh, this message translates to:
  /// **'正在加载评分报告…'**
  String get loadingMeowReport;

  /// No description provided for @noMeowResults.
  ///
  /// In zh, this message translates to:
  /// **'暂无评分结果'**
  String get noMeowResults;

  /// No description provided for @meowCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {n} 只指挥喵'**
  String meowCount(int n);

  /// No description provided for @generatedAt.
  ///
  /// In zh, this message translates to:
  /// **'生成时间：{time}'**
  String generatedAt(String time);

  /// No description provided for @scorePoints.
  ///
  /// In zh, this message translates to:
  /// **'{n} 分'**
  String scorePoints(int n);

  /// No description provided for @meowDefault.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵'**
  String get meowDefault;

  /// No description provided for @opsiSimulator.
  ///
  /// In zh, this message translates to:
  /// **'大世界模拟器'**
  String get opsiSimulator;

  /// No description provided for @simRunning.
  ///
  /// In zh, this message translates to:
  /// **'模拟运行中'**
  String get simRunning;

  /// No description provided for @simState.
  ///
  /// In zh, this message translates to:
  /// **'模拟器状态：{state}'**
  String simState(String state);

  /// No description provided for @simProgress.
  ///
  /// In zh, this message translates to:
  /// **'进度：{completed} / {total}'**
  String simProgress(int completed, int total);

  /// No description provided for @simOutputEstimate.
  ///
  /// In zh, this message translates to:
  /// **'模拟产出估算'**
  String get simOutputEstimate;

  /// No description provided for @simOutputResult.
  ///
  /// In zh, this message translates to:
  /// **'侵蚀1: {cl1} · 指挥喵: {meow} · 作战币: {coin}'**
  String simOutputResult(String cl1, String meow, String coin);

  /// No description provided for @listSort.
  ///
  /// In zh, this message translates to:
  /// **'列表排序'**
  String get listSort;

  /// No description provided for @rawText.
  ///
  /// In zh, this message translates to:
  /// **'原始文本'**
  String get rawText;

  /// No description provided for @restoreDefaults.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get restoreDefaults;

  /// No description provided for @rawPriorityExpr.
  ///
  /// In zh, this message translates to:
  /// **'原始优先级表达式'**
  String get rawPriorityExpr;

  /// No description provided for @saving.
  ///
  /// In zh, this message translates to:
  /// **'保存中…'**
  String get saving;

  /// No description provided for @applyAndSave.
  ///
  /// In zh, this message translates to:
  /// **'应用并保存'**
  String get applyAndSave;

  /// No description provided for @pinToTop.
  ///
  /// In zh, this message translates to:
  /// **'置顶'**
  String get pinToTop;

  /// No description provided for @simOutputFull.
  ///
  /// In zh, this message translates to:
  /// **'侵蚀1: {cl1} · 指挥喵: {meow} · AP: {ap} · 作战币: {coin}'**
  String simOutputFull(String cl1, String meow, String ap, String coin);

  /// No description provided for @setStartTime.
  ///
  /// In zh, this message translates to:
  /// **'设置起始时间'**
  String get setStartTime;

  /// No description provided for @setEndTime.
  ///
  /// In zh, this message translates to:
  /// **'设置结束时间'**
  String get setEndTime;

  /// No description provided for @metricSelect.
  ///
  /// In zh, this message translates to:
  /// **'指标选择'**
  String get metricSelect;

  /// No description provided for @onlyFirstItem.
  ///
  /// In zh, this message translates to:
  /// **'仅看首项'**
  String get onlyFirstItem;

  /// No description provided for @fullscreenView.
  ///
  /// In zh, this message translates to:
  /// **'全屏查看'**
  String get fullscreenView;

  /// No description provided for @noSampleData.
  ///
  /// In zh, this message translates to:
  /// **'暂无采样数据，运行任务后自动记录'**
  String get noSampleData;

  /// No description provided for @startAfterEndError.
  ///
  /// In zh, this message translates to:
  /// **'起始时间不能晚于结束时间'**
  String get startAfterEndError;

  /// No description provided for @chartHint.
  ///
  /// In zh, this message translates to:
  /// **'点按或左右滑动图表可查看精确点位；双击清除准线，长按芯片可单独查看。'**
  String get chartHint;

  /// No description provided for @chartType.
  ///
  /// In zh, this message translates to:
  /// **'图类型'**
  String get chartType;

  /// No description provided for @candlestickOHLC.
  ///
  /// In zh, this message translates to:
  /// **'K 线（开高低收）'**
  String get candlestickOHLC;

  /// No description provided for @candlestickPlusLine.
  ///
  /// In zh, this message translates to:
  /// **'K 线 + 折线叠加'**
  String get candlestickPlusLine;

  /// No description provided for @coloredRise.
  ///
  /// In zh, this message translates to:
  /// **'涨跌染色曲线'**
  String get coloredRise;

  /// No description provided for @lineChart.
  ///
  /// In zh, this message translates to:
  /// **'折线'**
  String get lineChart;

  /// No description provided for @yAxisMode.
  ///
  /// In zh, this message translates to:
  /// **'纵轴模式'**
  String get yAxisMode;

  /// No description provided for @unifiedAxis.
  ///
  /// In zh, this message translates to:
  /// **'统一纵轴'**
  String get unifiedAxis;

  /// No description provided for @dualAxis.
  ///
  /// In zh, this message translates to:
  /// **'双 Y 轴分列'**
  String get dualAxis;

  /// No description provided for @sampleGranularity.
  ///
  /// In zh, this message translates to:
  /// **'采样粒度'**
  String get sampleGranularity;

  /// No description provided for @perRecord.
  ///
  /// In zh, this message translates to:
  /// **'每次记录'**
  String get perRecord;

  /// No description provided for @fiveMinutes.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟'**
  String get fiveMinutes;

  /// No description provided for @oneHour.
  ///
  /// In zh, this message translates to:
  /// **'1 小时'**
  String get oneHour;

  /// No description provided for @oneDay.
  ///
  /// In zh, this message translates to:
  /// **'1 天'**
  String get oneDay;

  /// No description provided for @yAxisFromZero.
  ///
  /// In zh, this message translates to:
  /// **'纵轴从 0 开始'**
  String get yAxisFromZero;

  /// No description provided for @timeRangeFilter.
  ///
  /// In zh, this message translates to:
  /// **'时间范围筛选'**
  String get timeRangeFilter;

  /// No description provided for @allTime.
  ///
  /// In zh, this message translates to:
  /// **'全部时间'**
  String get allTime;

  /// No description provided for @earliest.
  ///
  /// In zh, this message translates to:
  /// **'最早'**
  String get earliest;

  /// No description provided for @latest.
  ///
  /// In zh, this message translates to:
  /// **'最新'**
  String get latest;

  /// No description provided for @adjust.
  ///
  /// In zh, this message translates to:
  /// **'调整'**
  String get adjust;

  /// No description provided for @mainCandleSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 主K线'**
  String get mainCandleSuffix;

  /// No description provided for @overlaySuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 叠加线'**
  String get overlaySuffix;

  /// No description provided for @noDataSuffix.
  ///
  /// In zh, this message translates to:
  /// **' (无数据)'**
  String get noDataSuffix;

  /// No description provided for @setAsMainCandle.
  ///
  /// In zh, this message translates to:
  /// **'设为主K'**
  String get setAsMainCandle;

  /// No description provided for @latestValue.
  ///
  /// In zh, this message translates to:
  /// **'最新值'**
  String get latestValue;

  /// No description provided for @rangeChange.
  ///
  /// In zh, this message translates to:
  /// **'区间变化'**
  String get rangeChange;

  /// No description provided for @maxValue.
  ///
  /// In zh, this message translates to:
  /// **'最高值'**
  String get maxValue;

  /// No description provided for @minValue.
  ///
  /// In zh, this message translates to:
  /// **'最低值'**
  String get minValue;

  /// No description provided for @avgValue.
  ///
  /// In zh, this message translates to:
  /// **'平均值'**
  String get avgValue;

  /// No description provided for @rawRecords.
  ///
  /// In zh, this message translates to:
  /// **'原始记录'**
  String get rawRecords;

  /// No description provided for @multiCompare.
  ///
  /// In zh, this message translates to:
  /// **'多指标对比 ({n})'**
  String multiCompare(int n);

  /// No description provided for @cardView.
  ///
  /// In zh, this message translates to:
  /// **'卡片视图'**
  String get cardView;

  /// No description provided for @compactRows.
  ///
  /// In zh, this message translates to:
  /// **'紧凑行'**
  String get compactRows;

  /// No description provided for @mainCandleTag.
  ///
  /// In zh, this message translates to:
  /// **' (主K线)'**
  String get mainCandleTag;

  /// No description provided for @changeWithRange.
  ///
  /// In zh, this message translates to:
  /// **'变化 {change} · {min}~{max}'**
  String changeWithRange(String change, String min, String max);

  /// No description provided for @noDataShort.
  ///
  /// In zh, this message translates to:
  /// **'无数据'**
  String get noDataShort;

  /// No description provided for @ohlcSummary.
  ///
  /// In zh, this message translates to:
  /// **'{label}: 开 {open} · 高 {high} · 低 {low} · 收 {close} ({delta})'**
  String ohlcSummary(
    String label,
    String open,
    String high,
    String low,
    String close,
    String delta,
  );

  /// No description provided for @noFlowData.
  ///
  /// In zh, this message translates to:
  /// **'当前筛选区间暂无资源流向数据'**
  String get noFlowData;

  /// No description provided for @flowSankey.
  ///
  /// In zh, this message translates to:
  /// **'资源流向桑基图'**
  String get flowSankey;

  /// No description provided for @clearHighlight.
  ///
  /// In zh, this message translates to:
  /// **'清除高亮'**
  String get clearHighlight;

  /// No description provided for @standardTable.
  ///
  /// In zh, this message translates to:
  /// **'标准表格'**
  String get standardTable;

  /// No description provided for @compactRowsView.
  ///
  /// In zh, this message translates to:
  /// **'紧凑行视图'**
  String get compactRowsView;

  /// No description provided for @rowsPerPage.
  ///
  /// In zh, this message translates to:
  /// **'{n} 行/页'**
  String rowsPerPage(int n);

  /// No description provided for @rowsPerPageN.
  ///
  /// In zh, this message translates to:
  /// **'每页 {n} 行'**
  String rowsPerPageN(int n);

  /// No description provided for @exportTable.
  ///
  /// In zh, this message translates to:
  /// **'导出表格'**
  String get exportTable;

  /// No description provided for @copyCsv.
  ///
  /// In zh, this message translates to:
  /// **'复制 CSV'**
  String get copyCsv;

  /// No description provided for @csvCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制 CSV 到剪贴板'**
  String get csvCopied;

  /// No description provided for @copyJson.
  ///
  /// In zh, this message translates to:
  /// **'复制 JSON'**
  String get copyJson;

  /// No description provided for @tableCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制表格数据到剪贴板'**
  String get tableCopied;

  /// No description provided for @searchTable.
  ///
  /// In zh, this message translates to:
  /// **'搜索表格内容…'**
  String get searchTable;

  /// No description provided for @noMatchingRecords.
  ///
  /// In zh, this message translates to:
  /// **'暂无匹配记录'**
  String get noMatchingRecords;

  /// No description provided for @prevPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get prevPage;

  /// No description provided for @nextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get nextPage;

  /// No description provided for @pageIndicator.
  ///
  /// In zh, this message translates to:
  /// **'第 {current} / {total} 页'**
  String pageIndicator(int current, int total);

  /// No description provided for @storageInventory.
  ///
  /// In zh, this message translates to:
  /// **'仓库库存盘点'**
  String get storageInventory;

  /// No description provided for @filterWithCount.
  ///
  /// In zh, this message translates to:
  /// **'筛选 ({n})'**
  String filterWithCount(int n);

  /// No description provided for @filterLabel.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get filterLabel;

  /// No description provided for @inStockTotal.
  ///
  /// In zh, this message translates to:
  /// **'在库存 / 总计'**
  String get inStockTotal;

  /// No description provided for @notFound.
  ///
  /// In zh, this message translates to:
  /// **'未发现'**
  String get notFound;

  /// No description provided for @itemCategories.
  ///
  /// In zh, this message translates to:
  /// **'物品分类'**
  String get itemCategories;

  /// No description provided for @stockStatusMulti.
  ///
  /// In zh, this message translates to:
  /// **'库存状态（多选）'**
  String get stockStatusMulti;

  /// No description provided for @inStockPositive.
  ///
  /// In zh, this message translates to:
  /// **'在库 (>0)'**
  String get inStockPositive;

  /// No description provided for @zeroQuantity.
  ///
  /// In zh, this message translates to:
  /// **'数量为 0'**
  String get zeroQuantity;

  /// No description provided for @categoriesMulti.
  ///
  /// In zh, this message translates to:
  /// **'物品分类（多选）'**
  String get categoriesMulti;

  /// No description provided for @allCategories.
  ///
  /// In zh, this message translates to:
  /// **'全部分类'**
  String get allCategories;

  /// No description provided for @searchItems.
  ///
  /// In zh, this message translates to:
  /// **'搜索物品名称或分类…'**
  String get searchItems;

  /// No description provided for @sortByAmount.
  ///
  /// In zh, this message translates to:
  /// **'按数量'**
  String get sortByAmount;

  /// No description provided for @sortByName.
  ///
  /// In zh, this message translates to:
  /// **'按名称'**
  String get sortByName;

  /// No description provided for @defaultSort.
  ///
  /// In zh, this message translates to:
  /// **'默认排序'**
  String get defaultSort;

  /// No description provided for @sortAmountDesc.
  ///
  /// In zh, this message translates to:
  /// **'按数量降序'**
  String get sortAmountDesc;

  /// No description provided for @sortByNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'按名称排序'**
  String get sortByNameLabel;

  /// No description provided for @matchedItems.
  ///
  /// In zh, this message translates to:
  /// **'匹配物品 {n} 项'**
  String matchedItems(int n);

  /// No description provided for @gridView.
  ///
  /// In zh, this message translates to:
  /// **'网格'**
  String get gridView;

  /// No description provided for @listView.
  ///
  /// In zh, this message translates to:
  /// **'列表'**
  String get listView;

  /// No description provided for @noMatchingItems.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的库存物品'**
  String get noMatchingItems;

  /// No description provided for @resetFilters.
  ///
  /// In zh, this message translates to:
  /// **'重置筛选'**
  String get resetFilters;

  /// No description provided for @itemLabel.
  ///
  /// In zh, this message translates to:
  /// **'物品'**
  String get itemLabel;

  /// No description provided for @storageItems.
  ///
  /// In zh, this message translates to:
  /// **'库存物品 ({n})'**
  String storageItems(int n);

  /// No description provided for @stockLabel.
  ///
  /// In zh, this message translates to:
  /// **'库存补足'**
  String get stockLabel;

  /// No description provided for @balanceLabel.
  ///
  /// In zh, this message translates to:
  /// **'净结余'**
  String get balanceLabel;

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @resOil.
  ///
  /// In zh, this message translates to:
  /// **'石油'**
  String get resOil;

  /// No description provided for @resCoin.
  ///
  /// In zh, this message translates to:
  /// **'物资'**
  String get resCoin;

  /// No description provided for @resGem.
  ///
  /// In zh, this message translates to:
  /// **'钻石'**
  String get resGem;

  /// No description provided for @resCube.
  ///
  /// In zh, this message translates to:
  /// **'魔方'**
  String get resCube;

  /// No description provided for @resActionPoint.
  ///
  /// In zh, this message translates to:
  /// **'行动力'**
  String get resActionPoint;

  /// No description provided for @resCore.
  ///
  /// In zh, this message translates to:
  /// **'核心'**
  String get resCore;

  /// No description provided for @resMedal.
  ///
  /// In zh, this message translates to:
  /// **'勋章'**
  String get resMedal;

  /// No description provided for @resMerit.
  ///
  /// In zh, this message translates to:
  /// **'功勋'**
  String get resMerit;

  /// No description provided for @resGuildCoin.
  ///
  /// In zh, this message translates to:
  /// **'舰团币'**
  String get resGuildCoin;

  /// No description provided for @resYellowCoin.
  ///
  /// In zh, this message translates to:
  /// **'作战补给凭证'**
  String get resYellowCoin;

  /// No description provided for @resPurpleCoin.
  ///
  /// In zh, this message translates to:
  /// **'特别兑换凭证'**
  String get resPurpleCoin;

  /// No description provided for @resChip.
  ///
  /// In zh, this message translates to:
  /// **'心智单元'**
  String get resChip;

  /// No description provided for @resFood.
  ///
  /// In zh, this message translates to:
  /// **'后宅粮食'**
  String get resFood;

  /// No description provided for @resFurnitureCoin.
  ///
  /// In zh, this message translates to:
  /// **'家具币'**
  String get resFurnitureCoin;

  /// No description provided for @resGachaTicket.
  ///
  /// In zh, this message translates to:
  /// **'建造券'**
  String get resGachaTicket;

  /// No description provided for @catResources.
  ///
  /// In zh, this message translates to:
  /// **'资源趋势'**
  String get catResources;

  /// No description provided for @catAction.
  ///
  /// In zh, this message translates to:
  /// **'行动统计'**
  String get catAction;

  /// No description provided for @catOpsi.
  ///
  /// In zh, this message translates to:
  /// **'大型作战'**
  String get catOpsi;

  /// No description provided for @catCommission.
  ///
  /// In zh, this message translates to:
  /// **'委托统计'**
  String get catCommission;

  /// No description provided for @catShips.
  ///
  /// In zh, this message translates to:
  /// **'舰船打捞'**
  String get catShips;

  /// No description provided for @catLoot.
  ///
  /// In zh, this message translates to:
  /// **'大世界掉落'**
  String get catLoot;

  /// No description provided for @catResearch.
  ///
  /// In zh, this message translates to:
  /// **'科研分析'**
  String get catResearch;

  /// No description provided for @catStorage.
  ///
  /// In zh, this message translates to:
  /// **'库存盘点'**
  String get catStorage;

  /// No description provided for @periodDayLabel.
  ///
  /// In zh, this message translates to:
  /// **'近 N 天 / 今日'**
  String get periodDayLabel;

  /// No description provided for @periodWeek.
  ///
  /// In zh, this message translates to:
  /// **'本周'**
  String get periodWeek;

  /// No description provided for @periodMonth.
  ///
  /// In zh, this message translates to:
  /// **'指定月份'**
  String get periodMonth;

  /// No description provided for @todayLabel.
  ///
  /// In zh, this message translates to:
  /// **'今日'**
  String get todayLabel;

  /// No description provided for @nearNDays.
  ///
  /// In zh, this message translates to:
  /// **'近 {d} 天'**
  String nearNDays(Object d);

  /// No description provided for @daysUnit.
  ///
  /// In zh, this message translates to:
  /// **'{d} 天'**
  String daysUnit(Object d);

  /// No description provided for @researchPhase1.
  ///
  /// In zh, this message translates to:
  /// **'一期科研'**
  String get researchPhase1;

  /// No description provided for @researchPhase2.
  ///
  /// In zh, this message translates to:
  /// **'二期科研'**
  String get researchPhase2;

  /// No description provided for @researchPhase3.
  ///
  /// In zh, this message translates to:
  /// **'三期科研'**
  String get researchPhase3;

  /// No description provided for @researchPhase4.
  ///
  /// In zh, this message translates to:
  /// **'四期科研'**
  String get researchPhase4;

  /// No description provided for @researchPhase5.
  ///
  /// In zh, this message translates to:
  /// **'五期科研'**
  String get researchPhase5;

  /// No description provided for @researchPhase6.
  ///
  /// In zh, this message translates to:
  /// **'六期科研'**
  String get researchPhase6;

  /// No description provided for @researchPhase7.
  ///
  /// In zh, this message translates to:
  /// **'七期科研'**
  String get researchPhase7;

  /// No description provided for @researchPhase8.
  ///
  /// In zh, this message translates to:
  /// **'八期科研'**
  String get researchPhase8;

  /// No description provided for @researchPhase9.
  ///
  /// In zh, this message translates to:
  /// **'九期科研'**
  String get researchPhase9;

  /// No description provided for @researchConsumable.
  ///
  /// In zh, this message translates to:
  /// **'消耗品'**
  String get researchConsumable;

  /// No description provided for @evConfirmed.
  ///
  /// In zh, this message translates to:
  /// **'已确认'**
  String get evConfirmed;

  /// No description provided for @evRecognition.
  ///
  /// In zh, this message translates to:
  /// **'识别'**
  String get evRecognition;

  /// No description provided for @evObserved.
  ///
  /// In zh, this message translates to:
  /// **'观测'**
  String get evObserved;

  /// No description provided for @evAdjustment.
  ///
  /// In zh, this message translates to:
  /// **'校准'**
  String get evAdjustment;

  /// No description provided for @taskUnattributed.
  ///
  /// In zh, this message translates to:
  /// **'未归因变更'**
  String get taskUnattributed;

  /// No description provided for @taskOilControl.
  ///
  /// In zh, this message translates to:
  /// **'油量控制'**
  String get taskOilControl;

  /// No description provided for @oilTargetInvalid.
  ///
  /// In zh, this message translates to:
  /// **'目标油量需在 1000 - 24999 之间'**
  String get oilTargetInvalid;

  /// No description provided for @oilControlSaved.
  ///
  /// In zh, this message translates to:
  /// **'油量控制已保存'**
  String get oilControlSaved;

  /// No description provided for @colTime.
  ///
  /// In zh, this message translates to:
  /// **'时间'**
  String get colTime;

  /// No description provided for @colResource.
  ///
  /// In zh, this message translates to:
  /// **'资源'**
  String get colResource;

  /// No description provided for @colTask.
  ///
  /// In zh, this message translates to:
  /// **'任务'**
  String get colTask;

  /// No description provided for @colOperation.
  ///
  /// In zh, this message translates to:
  /// **'操作'**
  String get colOperation;

  /// No description provided for @colNetChange.
  ///
  /// In zh, this message translates to:
  /// **'净变化'**
  String get colNetChange;

  /// No description provided for @colEvidence.
  ///
  /// In zh, this message translates to:
  /// **'确认'**
  String get colEvidence;

  /// No description provided for @colMetric.
  ///
  /// In zh, this message translates to:
  /// **'指标'**
  String get colMetric;

  /// No description provided for @colUnit.
  ///
  /// In zh, this message translates to:
  /// **'单位'**
  String get colUnit;

  /// No description provided for @colValue.
  ///
  /// In zh, this message translates to:
  /// **'数值'**
  String get colValue;

  /// No description provided for @colSource.
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get colSource;

  /// No description provided for @colNote.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get colNote;

  /// No description provided for @colIncome.
  ///
  /// In zh, this message translates to:
  /// **'收入'**
  String get colIncome;

  /// No description provided for @colExpense.
  ///
  /// In zh, this message translates to:
  /// **'支出'**
  String get colExpense;

  /// No description provided for @colCount.
  ///
  /// In zh, this message translates to:
  /// **'次数'**
  String get colCount;

  /// No description provided for @colStock.
  ///
  /// In zh, this message translates to:
  /// **'当前库存'**
  String get colStock;

  /// No description provided for @colCategory.
  ///
  /// In zh, this message translates to:
  /// **'分类'**
  String get colCategory;

  /// No description provided for @colStatus.
  ///
  /// In zh, this message translates to:
  /// **'状态'**
  String get colStatus;

  /// No description provided for @colAmount.
  ///
  /// In zh, this message translates to:
  /// **'数量'**
  String get colAmount;

  /// No description provided for @copiedDemoFlows.
  ///
  /// In zh, this message translates to:
  /// **'已复制示例流水 CSV ({n} 条)'**
  String copiedDemoFlows(Object n);

  /// No description provided for @copiedAllFlowsCsv.
  ///
  /// In zh, this message translates to:
  /// **'已导出并复制全量流水 CSV ({n} 条)'**
  String copiedAllFlowsCsv(Object n);

  /// No description provided for @tableDetailFallback.
  ///
  /// In zh, this message translates to:
  /// **'明细表'**
  String get tableDetailFallback;

  /// No description provided for @copiedReportCsv.
  ///
  /// In zh, this message translates to:
  /// **'已复制报表 CSV 到剪贴板'**
  String get copiedReportCsv;

  /// No description provided for @reportManagerTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义报表分类与显示'**
  String get reportManagerTitle;

  /// No description provided for @showTrendChart.
  ///
  /// In zh, this message translates to:
  /// **'显示趋势图表'**
  String get showTrendChart;

  /// No description provided for @showRawTable.
  ///
  /// In zh, this message translates to:
  /// **'显示原始记录表'**
  String get showRawTable;

  /// No description provided for @moveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get moveDown;

  /// No description provided for @applyLabel.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get applyLabel;

  /// No description provided for @customFlowRangeTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义流水时间区间'**
  String get customFlowRangeTitle;

  /// No description provided for @startTimeHint.
  ///
  /// In zh, this message translates to:
  /// **'开始时间 (YYYY-MM-DD HH:MM)'**
  String get startTimeHint;

  /// No description provided for @endTimeHint.
  ///
  /// In zh, this message translates to:
  /// **'结束时间 (YYYY-MM-DD HH:MM)'**
  String get endTimeHint;

  /// No description provided for @customRangeBothRequired.
  ///
  /// In zh, this message translates to:
  /// **'自定义区间需同时填写开始和结束时间'**
  String get customRangeBothRequired;

  /// No description provided for @clearMeowReportTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空指挥喵评分报告'**
  String get clearMeowReportTitle;

  /// No description provided for @confirmClear.
  ///
  /// In zh, this message translates to:
  /// **'确认清空'**
  String get confirmClear;

  /// No description provided for @clearMeowReportBody.
  ///
  /// In zh, this message translates to:
  /// **'将删除当前实例已生成的评分报告文件，之后需重新运行「指挥喵评分」任务生成。'**
  String get clearMeowReportBody;

  /// No description provided for @demoReportCleared.
  ///
  /// In zh, this message translates to:
  /// **'已清空示例评分报告'**
  String get demoReportCleared;

  /// No description provided for @meowReportCleared.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵评分报告已清空'**
  String get meowReportCleared;

  /// No description provided for @exitDemoPreview.
  ///
  /// In zh, this message translates to:
  /// **'退出示例预览'**
  String get exitDemoPreview;

  /// No description provided for @demoDataPreview.
  ///
  /// In zh, this message translates to:
  /// **'示例数据预览'**
  String get demoDataPreview;

  /// No description provided for @previewDemoData.
  ///
  /// In zh, this message translates to:
  /// **'预览示例数据'**
  String get previewDemoData;

  /// No description provided for @previewDemoDesc.
  ///
  /// In zh, this message translates to:
  /// **'填充模拟报表、流水与指挥喵评分以查看页面效果'**
  String get previewDemoDesc;

  /// No description provided for @tabCharts.
  ///
  /// In zh, this message translates to:
  /// **'趋势'**
  String get tabCharts;

  /// No description provided for @tabReport.
  ///
  /// In zh, this message translates to:
  /// **'报表'**
  String get tabReport;

  /// No description provided for @tabFlows.
  ///
  /// In zh, this message translates to:
  /// **'流水'**
  String get tabFlows;

  /// No description provided for @tabMeow.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵'**
  String get tabMeow;

  /// No description provided for @demoPreviewOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启示例数据预览（点击右上角烧瓶图标退出）'**
  String get demoPreviewOn;

  /// No description provided for @filterConditions.
  ///
  /// In zh, this message translates to:
  /// **'筛选条件'**
  String get filterConditions;

  /// No description provided for @resourceType.
  ///
  /// In zh, this message translates to:
  /// **'资源类型'**
  String get resourceType;

  /// No description provided for @statPeriod.
  ///
  /// In zh, this message translates to:
  /// **'统计周期'**
  String get statPeriod;

  /// No description provided for @chartStyle.
  ///
  /// In zh, this message translates to:
  /// **'图表样式'**
  String get chartStyle;

  /// No description provided for @chartCandlestick.
  ///
  /// In zh, this message translates to:
  /// **'K 线（开高低收）'**
  String get chartCandlestick;

  /// No description provided for @chartStackedRise.
  ///
  /// In zh, this message translates to:
  /// **'涨跌染色曲线'**
  String get chartStackedRise;

  /// No description provided for @chartLine.
  ///
  /// In zh, this message translates to:
  /// **'折线'**
  String get chartLine;

  /// No description provided for @noTrendData.
  ///
  /// In zh, this message translates to:
  /// **'暂无趋势数据，运行任务后自动记录'**
  String get noTrendData;

  /// No description provided for @latestNow.
  ///
  /// In zh, this message translates to:
  /// **'当前最新'**
  String get latestNow;

  /// No description provided for @rangePeak.
  ///
  /// In zh, this message translates to:
  /// **'区间峰值'**
  String get rangePeak;

  /// No description provided for @reportFilters.
  ///
  /// In zh, this message translates to:
  /// **'报表筛选'**
  String get reportFilters;

  /// No description provided for @reportCategory.
  ///
  /// In zh, this message translates to:
  /// **'报表分类'**
  String get reportCategory;

  /// No description provided for @timeGranularity.
  ///
  /// In zh, this message translates to:
  /// **'时间粒度'**
  String get timeGranularity;

  /// No description provided for @statDays.
  ///
  /// In zh, this message translates to:
  /// **'统计天数'**
  String get statDays;

  /// No description provided for @statMonth.
  ///
  /// In zh, this message translates to:
  /// **'统计月份'**
  String get statMonth;

  /// No description provided for @monthLockedHint.
  ///
  /// In zh, this message translates to:
  /// **'{month} · 仅「指定月份」粒度可切换'**
  String monthLockedHint(Object month);

  /// No description provided for @chipLocked.
  ///
  /// In zh, this message translates to:
  /// **'已锁定'**
  String get chipLocked;

  /// No description provided for @researchPhases.
  ///
  /// In zh, this message translates to:
  /// **'科研期数'**
  String get researchPhases;

  /// No description provided for @opsiTasks.
  ///
  /// In zh, this message translates to:
  /// **'大世界任务'**
  String get opsiTasks;

  /// No description provided for @refreshingLoot.
  ///
  /// In zh, this message translates to:
  /// **'正在刷新掉落…'**
  String get refreshingLoot;

  /// No description provided for @customCategories.
  ///
  /// In zh, this message translates to:
  /// **'自定义分类与显示'**
  String get customCategories;

  /// No description provided for @enabledOfTotal.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {enabled}/{total}'**
  String enabledOfTotal(Object enabled, Object total);

  /// No description provided for @withSeries.
  ///
  /// In zh, this message translates to:
  /// **'含序列'**
  String get withSeries;

  /// No description provided for @skipSeries.
  ///
  /// In zh, this message translates to:
  /// **'跳过序列查询'**
  String get skipSeries;

  /// No description provided for @exportReport.
  ///
  /// In zh, this message translates to:
  /// **'导出报表'**
  String get exportReport;

  /// No description provided for @exportCsvSafe.
  ///
  /// In zh, this message translates to:
  /// **'导出 CSV（防公式注入）'**
  String get exportCsvSafe;

  /// No description provided for @exportJson.
  ///
  /// In zh, this message translates to:
  /// **'导出 JSON'**
  String get exportJson;

  /// No description provided for @copiedReportJson.
  ///
  /// In zh, this message translates to:
  /// **'已复制报表 JSON'**
  String get copiedReportJson;

  /// No description provided for @categoryTrendDetail.
  ///
  /// In zh, this message translates to:
  /// **'{label} · 趋势与细节'**
  String categoryTrendDetail(Object label);

  /// No description provided for @rawRecordOf.
  ///
  /// In zh, this message translates to:
  /// **'{label} · 原始记录'**
  String rawRecordOf(Object label);

  /// No description provided for @rawSampleRecords.
  ///
  /// In zh, this message translates to:
  /// **'原始采样记录'**
  String get rawSampleRecords;

  /// No description provided for @noStatRecords.
  ///
  /// In zh, this message translates to:
  /// **'当前时间范围暂无统计记录'**
  String get noStatRecords;

  /// No description provided for @backToMetricCards.
  ///
  /// In zh, this message translates to:
  /// **'切回指标卡片'**
  String get backToMetricCards;

  /// No description provided for @harvestMetrics.
  ///
  /// In zh, this message translates to:
  /// **'{label} · 收获指标'**
  String harvestMetrics(Object label);

  /// No description provided for @coreHarvestMetrics.
  ///
  /// In zh, this message translates to:
  /// **'核心收获指标'**
  String get coreHarvestMetrics;

  /// No description provided for @tableView.
  ///
  /// In zh, this message translates to:
  /// **'表格模式'**
  String get tableView;

  /// No description provided for @flowFilters.
  ///
  /// In zh, this message translates to:
  /// **'流水筛选'**
  String get flowFilters;

  /// No description provided for @timeRange.
  ///
  /// In zh, this message translates to:
  /// **'时间范围'**
  String get timeRange;

  /// No description provided for @last24h.
  ///
  /// In zh, this message translates to:
  /// **'近 24 小时'**
  String get last24h;

  /// No description provided for @last7d.
  ///
  /// In zh, this message translates to:
  /// **'近 7 天'**
  String get last7d;

  /// No description provided for @last30d.
  ///
  /// In zh, this message translates to:
  /// **'近 30 天'**
  String get last30d;

  /// No description provided for @customRange.
  ///
  /// In zh, this message translates to:
  /// **'自定义区间'**
  String get customRange;

  /// No description provided for @taskFilter.
  ///
  /// In zh, this message translates to:
  /// **'任务筛选'**
  String get taskFilter;

  /// No description provided for @allTasks.
  ///
  /// In zh, this message translates to:
  /// **'全部任务'**
  String get allTasks;

  /// No description provided for @exportFlows.
  ///
  /// In zh, this message translates to:
  /// **'导出流水'**
  String get exportFlows;

  /// No description provided for @exportingCsv.
  ///
  /// In zh, this message translates to:
  /// **'正在分页导出 CSV…'**
  String get exportingCsv;

  /// No description provided for @exportAllFlowsCsvLabel.
  ///
  /// In zh, this message translates to:
  /// **'导出全部流水 CSV'**
  String get exportAllFlowsCsvLabel;

  /// No description provided for @exportPageJson.
  ///
  /// In zh, this message translates to:
  /// **'导出当前页 JSON'**
  String get exportPageJson;

  /// No description provided for @copiedFlowsJson.
  ///
  /// In zh, this message translates to:
  /// **'已复制资源流水 JSON'**
  String get copiedFlowsJson;

  /// No description provided for @allResources.
  ///
  /// In zh, this message translates to:
  /// **'全部资源'**
  String get allResources;

  /// No description provided for @taskChipLabel.
  ///
  /// In zh, this message translates to:
  /// **'任务: {task}'**
  String taskChipLabel(Object task);

  /// No description provided for @oilControlTitle.
  ///
  /// In zh, this message translates to:
  /// **'油量控制'**
  String get oilControlTitle;

  /// No description provided for @enableOilControl.
  ///
  /// In zh, this message translates to:
  /// **'启用油量控制'**
  String get enableOilControl;

  /// No description provided for @oilTargetLabel.
  ///
  /// In zh, this message translates to:
  /// **'目标油量'**
  String get oilTargetLabel;

  /// No description provided for @unsavedSuffix.
  ///
  /// In zh, this message translates to:
  /// **'（未保存）'**
  String get unsavedSuffix;

  /// No description provided for @setOilTargetTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置目标油量 (1000 - 24999)'**
  String get setOilTargetTitle;

  /// No description provided for @oilTargetValidator.
  ///
  /// In zh, this message translates to:
  /// **'请输入 1000 到 24999 之间的整数'**
  String get oilTargetValidator;

  /// No description provided for @savingLabel.
  ///
  /// In zh, this message translates to:
  /// **'正在保存…'**
  String get savingLabel;

  /// No description provided for @saveOilControl.
  ///
  /// In zh, this message translates to:
  /// **'保存油量控制'**
  String get saveOilControl;

  /// No description provided for @chipPendingSave.
  ///
  /// In zh, this message translates to:
  /// **'待保存'**
  String get chipPendingSave;

  /// No description provided for @inventorySummaryTitle.
  ///
  /// In zh, this message translates to:
  /// **'资源库存与收支汇总'**
  String get inventorySummaryTitle;

  /// No description provided for @searchResourceHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索资源名称…'**
  String get searchResourceHint;

  /// No description provided for @resourceBalance.
  ///
  /// In zh, this message translates to:
  /// **'资源收支'**
  String get resourceBalance;

  /// No description provided for @colCalibration.
  ///
  /// In zh, this message translates to:
  /// **'校准'**
  String get colCalibration;

  /// No description provided for @flowLedger.
  ///
  /// In zh, this message translates to:
  /// **'流水明细 ({total})'**
  String flowLedger(Object total);

  /// No description provided for @byTaskAggregate.
  ///
  /// In zh, this message translates to:
  /// **'按任务聚合'**
  String get byTaskAggregate;

  /// No description provided for @meowScoreTitle.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵评分 ({count})'**
  String meowScoreTitle(Object count);

  /// No description provided for @refreshReport.
  ///
  /// In zh, this message translates to:
  /// **'刷新报告'**
  String get refreshReport;

  /// No description provided for @meowDisclaimer.
  ///
  /// In zh, this message translates to:
  /// **'评分结果来自最近一次「指挥喵评分」任务，每 5 秒在前台自动同步；仅供参考，请结合实际配队需求取舍。'**
  String get meowDisclaimer;

  /// No description provided for @searchMeowHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索猫名、标签或备注…'**
  String get searchMeowHint;

  /// No description provided for @sortScore.
  ///
  /// In zh, this message translates to:
  /// **'按评分'**
  String get sortScore;

  /// No description provided for @sortLevel.
  ///
  /// In zh, this message translates to:
  /// **'按等级'**
  String get sortLevel;

  /// No description provided for @noMeowReport.
  ///
  /// In zh, this message translates to:
  /// **'暂无评分报告'**
  String get noMeowReport;

  /// No description provided for @noMeowReportHint.
  ///
  /// In zh, this message translates to:
  /// **'在「配置 → 工具 → 指挥喵评分」运行一次任务后即可自动展示结果'**
  String get noMeowReportHint;

  /// No description provided for @noMeowMatch.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的指挥喵'**
  String get noMeowMatch;

  /// No description provided for @scoreListHint.
  ///
  /// In zh, this message translates to:
  /// **'评分列表（点击查看口径明细与洗点建议）'**
  String get scoreListHint;

  /// No description provided for @meowFallbackName.
  ///
  /// In zh, this message translates to:
  /// **'指挥喵'**
  String get meowFallbackName;

  /// No description provided for @chipMaxed.
  ///
  /// In zh, this message translates to:
  /// **'满级'**
  String get chipMaxed;

  /// No description provided for @chipLockedShort.
  ///
  /// In zh, this message translates to:
  /// **'已锁'**
  String get chipLockedShort;

  /// No description provided for @chipInferred.
  ///
  /// In zh, this message translates to:
  /// **'含推断'**
  String get chipInferred;

  /// No description provided for @storageItemOverview.
  ///
  /// In zh, this message translates to:
  /// **'物品概览'**
  String get storageItemOverview;

  /// No description provided for @historyGranularity.
  ///
  /// In zh, this message translates to:
  /// **'历史粒度'**
  String get historyGranularity;

  /// No description provided for @historyDays.
  ///
  /// In zh, this message translates to:
  /// **'历史天数'**
  String get historyDays;

  /// No description provided for @itemHistoryTitle.
  ///
  /// In zh, this message translates to:
  /// **'{name} · 历史库存'**
  String itemHistoryTitle(Object name);

  /// No description provided for @historyRecords.
  ///
  /// In zh, this message translates to:
  /// **'历史记录'**
  String get historyRecords;

  /// No description provided for @noItemHistory.
  ///
  /// In zh, this message translates to:
  /// **'暂无该物品的历史库存记录'**
  String get noItemHistory;

  /// No description provided for @axisXFallback.
  ///
  /// In zh, this message translates to:
  /// **'X 轴'**
  String get axisXFallback;

  /// No description provided for @axisYFallback.
  ///
  /// In zh, this message translates to:
  /// **'Y 轴'**
  String get axisYFallback;

  /// No description provided for @rubricFallback.
  ///
  /// In zh, this message translates to:
  /// **'口径'**
  String get rubricFallback;

  /// No description provided for @primaryRubricSuffix.
  ///
  /// In zh, this message translates to:
  /// **'（主口径）'**
  String get primaryRubricSuffix;

  /// No description provided for @rubricSource.
  ///
  /// In zh, this message translates to:
  /// **'口径出处：{source}'**
  String rubricSource(Object source);

  /// No description provided for @chipMaxLevelFull.
  ///
  /// In zh, this message translates to:
  /// **'已满级'**
  String get chipMaxLevelFull;

  /// No description provided for @inferredWarning.
  ///
  /// In zh, this message translates to:
  /// **'部分天赋为图像识别推断，建议在游戏内二次核对'**
  String get inferredWarning;

  /// No description provided for @rerollAdviceFallback.
  ///
  /// In zh, this message translates to:
  /// **'洗点建议'**
  String get rerollAdviceFallback;

  /// No description provided for @otherRubrics.
  ///
  /// In zh, this message translates to:
  /// **'其他参考口径 ({count})'**
  String otherRubrics(Object count);

  /// No description provided for @talentsTitle.
  ///
  /// In zh, this message translates to:
  /// **'天赋 ({count})'**
  String talentsTitle(Object count);

  /// No description provided for @chipInferredShort.
  ///
  /// In zh, this message translates to:
  /// **'推断'**
  String get chipInferredShort;

  /// No description provided for @noHits.
  ///
  /// In zh, this message translates to:
  /// **'无命中'**
  String get noHits;

  /// No description provided for @sourceScreenshot.
  ///
  /// In zh, this message translates to:
  /// **'来源截图：{source}'**
  String sourceScreenshot(Object source);

  /// No description provided for @pointsInvested.
  ///
  /// In zh, this message translates to:
  /// **'已投入点数：{points}'**
  String pointsInvested(Object points);

  /// No description provided for @doneLabel.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get doneLabel;

  /// No description provided for @pointsCount.
  ///
  /// In zh, this message translates to:
  /// **'{n} 点'**
  String pointsCount(Object n);

  /// No description provided for @nextPageOf.
  ///
  /// In zh, this message translates to:
  /// **'下一页 ({pos}/{total})'**
  String nextPageOf(Object pos, Object total);

  /// No description provided for @scorePointsNum.
  ///
  /// In zh, this message translates to:
  /// **'{score} 分'**
  String scorePointsNum(Object score);

  /// No description provided for @rollbackRuntime.
  ///
  /// In zh, this message translates to:
  /// **'切换到上一版运行环境'**
  String get rollbackRuntime;

  /// No description provided for @rollbackRuntimePrompt.
  ///
  /// In zh, this message translates to:
  /// **'将暂停任务并切换运行环境；实例配置会保留。是否继续？'**
  String get rollbackRuntimePrompt;

  /// No description provided for @noPreviousRuntime.
  ///
  /// In zh, this message translates to:
  /// **'没有可用的上一版运行环境'**
  String get noPreviousRuntime;

  /// No description provided for @enterFraction.
  ///
  /// In zh, this message translates to:
  /// **'请输入 0 到 1 之间的小数'**
  String get enterFraction;

  /// No description provided for @floatingWindowSection.
  ///
  /// In zh, this message translates to:
  /// **'悬浮窗'**
  String get floatingWindowSection;

  /// No description provided for @floatingBallTitle.
  ///
  /// In zh, this message translates to:
  /// **'悬浮球'**
  String get floatingBallTitle;

  /// No description provided for @floatingBallDesc.
  ///
  /// In zh, this message translates to:
  /// **'显示可拖拽悬浮球，点击展开快捷控制与实时日志'**
  String get floatingBallDesc;

  /// No description provided for @borderOverlayTitle.
  ///
  /// In zh, this message translates to:
  /// **'运行边框提示'**
  String get borderOverlayTitle;

  /// No description provided for @borderOverlayDesc.
  ///
  /// In zh, this message translates to:
  /// **'自动化运行时在屏幕边缘显示动态光效边框'**
  String get borderOverlayDesc;

  /// No description provided for @overlayPermissionRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先授予悬浮窗权限'**
  String get overlayPermissionRequired;

  /// No description provided for @overlayStatusRunning.
  ///
  /// In zh, this message translates to:
  /// **'调度器运行中'**
  String get overlayStatusRunning;

  /// No description provided for @overlayStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'调度器已就绪'**
  String get overlayStatusReady;

  /// No description provided for @overlayStatusBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在处理…'**
  String get overlayStatusBusy;

  /// No description provided for @overlayStatusDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'未连接运行环境'**
  String get overlayStatusDisconnected;

  /// No description provided for @overlayCurrentTask.
  ///
  /// In zh, this message translates to:
  /// **'当前任务 · {task}'**
  String overlayCurrentTask(Object task);

  /// No description provided for @overlayStartRunner.
  ///
  /// In zh, this message translates to:
  /// **'开始挂机'**
  String get overlayStartRunner;

  /// No description provided for @overlayStopRunner.
  ///
  /// In zh, this message translates to:
  /// **'停止挂机'**
  String get overlayStopRunner;

  /// No description provided for @overlayScreensaver.
  ///
  /// In zh, this message translates to:
  /// **'息屏运行'**
  String get overlayScreensaver;

  /// No description provided for @overlayLockPosition.
  ///
  /// In zh, this message translates to:
  /// **'锁定位置'**
  String get overlayLockPosition;

  /// No description provided for @overlayUnlockPosition.
  ///
  /// In zh, this message translates to:
  /// **'解除锁定'**
  String get overlayUnlockPosition;

  /// No description provided for @overlayBackToApp.
  ///
  /// In zh, this message translates to:
  /// **'回到应用'**
  String get overlayBackToApp;

  /// No description provided for @overlayLiveLogs.
  ///
  /// In zh, this message translates to:
  /// **'实时日志'**
  String get overlayLiveLogs;

  /// No description provided for @overlayNoLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无实时日志'**
  String get overlayNoLogs;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
