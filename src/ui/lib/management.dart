import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart' as p;

import 'connections.dart';
import 'embedded_shizuku.dart';
import 'dashboard_kit.dart';
import 'data.dart';
import 'fl_ui/fl_ui.dart' as fl;
import 'host.dart';
import 'l10n.dart';
import 'press_buttons.dart';
import 'runtime_install.dart';
import 'update_dialog.dart';
import 'widgets.dart';

/// 管理页：按 FlClash 工具页分组导航到连接、日志、存储、主题、显示、保活、更新与 OCR 子页面。
class Management extends StatefulWidget {
  const Management({super.key, required this.host});
  final Host host;

  @override
  State<Management> createState() => _ManagementState();
}

const _mirrors = [
  ('direct', 'GitHub'),
  ('cdn', 'Cloudflare CDN'),
];

/// 连接状态显示名；后端原始枚举不直接暴露给用户。
/// Localizes the raw backend connection state instead of showing its enum name.
String _connectionLabel(AppLocalizations l10n, String value) => switch (value) {
  'connected' => l10n.overviewConnected,
  'connecting' => l10n.connectingShort,
  'failed' => l10n.connectionFailed,
  'authenticationRequired' => l10n.connectionAuthRequired,
  _ => l10n.notConnectedShort,
};

/// 运行环境副标题只给三个最简状态：未运行 / 更新中 / 运行中，具体原因留到页面里。
/// The runtime row keeps three plain states only: not running, updating, running.
/// Reasons stay on the runtime page instead of overflowing the row.
String _runtimeSubtitle(AppLocalizations l10n, Host host) {
  if (host.state['installed'] != true) return l10n.installRuntime;
  final updates = dataMap(host.state['updates']);
  final phase = '${updates['phase'] ?? ''}'.trim();
  final updating = phase == 'downloading' ||
      phase == 'unpacking' ||
      '${host.state['installation'] ?? ''}' == 'Extracting' ||
      updates['busy'] == true;
  if (updating) return l10n.statusUpdating;
  return '${host.state['runtime'] ?? ''}' == 'running'
      ? l10n.statusRunning
      : l10n.statusNotRunning;
}

/// 镜像显示名;Mirror酱 的品牌译名由调用方按语言传入。
String _mirrorDisplayLabel(String id, {bool mirrorChyan = false, String? chyanLabel}) {
  if (mirrorChyan) return chyanLabel ?? 'Mirror酱';
  for (final m in _mirrors) {
    if (m.$1 == id) return m.$2;
  }
  return id;
}

class _ManagementState extends State<Management> {
  Host get host => widget.host;
  Record? _lastSignature;

  // Subpages listen independently. Log traffic and download byte counts
  // do not affect any of the labels on this page.
  Record _signature() {
    final state = host.state;
    final updates = state['updates'];
    return (
      host.local,
      state['connection'],
      state['transport'],
      state['installed'],
      state['installation'],
      updates is Map ? updates['phase'] : null,
      updates is Map && updates['busy'] == true,
      state['runtime'],
      state['mirrorId'],
      state['mirrorChyanEnabled'],
      state['localeTag'],
      state['name'],
    );
  }

  void _onHostChanged() {
    if (!mounted) return;
    final signature = _signature();
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _lastSignature = _signature();
    host.addListener(_onHostChanged);
  }

  @override
  void didUpdateWidget(Management oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      oldWidget.host.removeListener(_onHostChanged);
      _lastSignature = _signature();
      widget.host.addListener(_onHostChanged);
    }
  }

  @override
  void dispose() {
    host.removeListener(_onHostChanged);
    super.dispose();
  }

  String _languageLabel(String tag) => switch (tag) {
    'zh-CN' => '简体中文',
    'en' => 'English',
    'ja' => '日本語',
    'zh-TW' => '繁體中文',
    _ => AppLocalizations.of(context).oobeFollowSystem,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mirrorId = '${host.state['mirrorId'] ?? 'direct'}';
    final mirrorChyan = host.state['mirrorChyanEnabled'] == true;
    final localeTag = '${host.state['localeTag'] ?? 'system'}';
    final connName = host.local
        ? l10n.localDevice
        : '${host.state['name'] ?? l10n.localDevice}';
    final connLabel = host.connected
        ? '$connName · ${l10n.transportLabel(host.transport) ?? l10n.overviewConnected}'
        : '$connName · ${_connectionLabel(l10n, '${host.state['connection'] ?? 'disconnected'}')}';

    Widget buildConnectionsSection({String? title}) => p.generateSection(
      title: title,
      items: [
              fl.ListItem.open(
                leading: const Icon(Icons.hub_outlined, size: 20),
                title: Text(AppLocalizations.of(context).connectionsAndPairing),
                subtitle: Text(connLabel),
                builder: (_) => _ConnectionsSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.article_outlined, size: 20),
                title: Text(AppLocalizations.of(context).logViewer),
                builder: (_) => _LogsMenuSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.pie_chart_outline_rounded, size: 20),
                title: Text(AppLocalizations.of(context).storageSpace),
                builder: (_) => _StorageSubPage(host: host),
              ),
            ],
          );
    final settingsSection = p.generateSection(
      title: AppLocalizations.of(context).settingsLabel,
            items: [
              if (host.local)
                fl.ListItem.open(
                  leading: const Icon(Icons.download_for_offline_outlined, size: 20),
                  title: Text(AppLocalizations.of(context).runtimeLabel),
                  subtitle: Text(
                    _runtimeSubtitle(AppLocalizations.of(context), host),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  builder: (_) => RuntimeInstallPage(
                    host: host,
                    autoStart: false,
                  ),
                ),
              fl.ListItem<String>.options(
                leading: const Icon(Icons.translate_rounded, size: 20),
                title: Text(AppLocalizations.of(context).language),
                options: const ['system', 'zh-CN', 'en', 'ja', 'zh-TW'],
                value: const {'system', 'zh-CN', 'en', 'ja', 'zh-TW'}
                        .contains(localeTag)
                    ? localeTag
                    : 'system',
                textBuilder: _languageLabel,
                onChanged: (v) =>
                    unawaited(host.command('setUiPrefs', {'localeTag': v})),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.palette_outlined, size: 20),
                title: Text(AppLocalizations.of(context).theme),
                builder: (_) => _ThemeSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.touch_app_outlined, size: 20),
                title: Text(AppLocalizations.of(context).virtualDisplaySection),
                builder: (_) => _DisplaySubPage(host: host),
              ),
              if (host.local)
                fl.ListItem.open(
                  leading: const Icon(Icons.shield_outlined, size: 20),
                  title: Text(AppLocalizations.of(context).embeddedShizukuTitle),
                  builder: (_) => EmbeddedShizukuPage(host: host),
                ),
              fl.ListItem.open(
                leading: const Icon(Icons.health_and_safety_outlined, size: 20),
                title: Text(AppLocalizations.of(context).keepAliveSection),
                builder: (_) => _KeepAliveSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.extension_outlined, size: 20),
                title: Text(AppLocalizations.of(context).extrasSection),
                builder: (_) => _ExtrasSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.system_update_rounded, size: 20),
                title: Text(AppLocalizations.of(context).updatesMirrorsSection),
                subtitle: Text(
                  _mirrorDisplayLabel(mirrorId, mirrorChyan: mirrorChyan, chyanLabel: AppLocalizations.of(context).oobeMirrorChyan),
                ),
                builder: (_) => _UpdatesSubPage(host: host),
              ),
              if (host.local)
                fl.ListItem.open(
                  leading: const Icon(Icons.memory_rounded, size: 20),
                  title: Text(AppLocalizations.of(context).ocrEngine),
                  builder: (_) => _OcrSubPage(host: host),
                ),
            ],
          );
    final othersSection = p.generateSection(
      title: AppLocalizations.of(context).others,
            items: [
              fl.ListItem.open(
                leading: const Icon(Icons.gavel_rounded, size: 20),
                title: Text(AppLocalizations.of(context).licensesTitle),
                builder: (_) => _LicensesSubPage(host: host),
              ),
              fl.ListItem.open(
                leading: const Icon(Icons.info_outline_rounded, size: 20),
                title: Text(AppLocalizations.of(context).about),
                builder: (_) => _AboutSubPage(host: host),
              ),
            ],
          );

    return fl.Scaffold(
      title: l10n.manageTitle,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 700;
          return ListView(
            padding: fl.pageListPadding(context),
            children: wide
                ? [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              buildConnectionsSection(title: l10n.navManage),
                              const SizedBox(height: 14),
                              othersSection,
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(child: settingsSection),
                      ],
                    ),
                  ]
                : [
                    buildConnectionsSection(),
                    const SizedBox(height: 14),
                    settingsSection,
                    const SizedBox(height: 14),
                    othersSection,
                  ],
          );
        },
      ),
    );
  }
}

class _ConnectionsSubPage extends StatelessWidget {
  const _ConnectionsSubPage({required this.host});
  final Host host;

  Future<void> _copyInfo(BuildContext context, String value) async {
    if (value.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    var message = l10n.infoCopied;
    var ok = true;
    try {
      await copyTextToClipboard(value);
    } catch (_) {
      ok = false;
      message = l10n.clipboardUnavailable;
    }
    if (!context.mounted) return;
    p.BannerHost.maybeOf(context)
        ?.show(message, level: ok ? p.BannerLevel.info : p.BannerLevel.error);
  }

  Future<void> _scan(BuildContext context) async {
    final granted = await Host.channel.invokeMethod<bool>('camera.permission');
    if (!context.mounted || granted != true) return;
    await Navigator.of(
      context,
    ).push(p.CardPageRoute<void>(builder: (_) => PairingScanner(host: host)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final cs = p.Theme.of(context).colorScheme;
        final targets = dataRecords(host.state['targets'])
            .where((item) => item['id'] is String)
            .toList();
        final sections = <Widget>[
          p.generateSection(
            title: AppLocalizations.of(context).connectedNow,
            footer: host.state['connectionError'] != null
                ? '${host.state['connectionError']}'
                : null,
            items: [
              fl.ListItem(
                  leading: Icon(
                    host.local
                        ? Icons.smartphone_rounded
                        : Icons.cloud_done_rounded,
                    size: 20,
                    color: host.connected ? cs.primary : cs.outline,
                  ),
                  title: Text(
                    host.local
                        ? AppLocalizations.of(context).localDevice
                        : '${host.state['name'] ?? AppLocalizations.of(context).localDevice}',
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context).transportLabel(host.transport) ?? _connectionLabel(
                      AppLocalizations.of(context),
                      '${host.state['connection'] ?? 'disconnected'}',
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: DashChip(
                          label: host.connected
                              ? AppLocalizations.of(context).overviewConnected
                              : AppLocalizations.of(context).notConnectedShort,
                          tone: host.connected
                              ? DashChipTone.ok
                              : DashChipTone.idle,
                          dot: true,
                        ),
                      ),
                      const SizedBox(width: 4),
                      AppIconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        tooltip: AppLocalizations.of(context).copy,
                        onPressed: () => unawaited(
                          _copyInfo(context, '${host.state['target'] ?? ''}'),
                        ),
                      ),
                    ],
                  ),
                ),
              fl.ListItem(
                leading: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                title: Text(AppLocalizations.of(context).scanPairQr),
                onTap: host.state['busy'] == true
                    ? null
                    : () => unawaited(_scan(context)),
              ),
              if (!host.local)
                fl.ListItem(
                  leading: const Icon(Icons.phone_android_rounded, size: 20),
                  title: Text(AppLocalizations.of(context).backToLocal),
                  onTap: host.state['busy'] == true
                      ? null
                      : () => unawaited(host.command('connectLocal')),
                ),
              fl.ListItem(
                  leading: const Icon(Icons.refresh_rounded, size: 20),
                  title: Text(AppLocalizations.of(context).reconnect),
                  onTap: host.state['busy'] == true
                      ? null
                      : () => unawaited(host.command('reconnect')),
                ),
            ],
          ),
          if (targets.isNotEmpty) ...[
            const SizedBox(height: 14),
            p.generateSection(
              title: AppLocalizations.of(context).savedDevices,
              items: [
                for (final target in targets)
                  fl.ListItem(
                    leading: Icon(
                      Icons.devices_rounded,
                      size: 20,
                      color: target['active'] == true ? cs.primary : null,
                    ),
                    title: Text('${target['name']}'),
                    subtitle: Text(
                      target['active'] == true
                          ? AppLocalizations.of(context).connectedNow
                          : AppLocalizations.of(context).tapToConnect,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          tooltip: AppLocalizations.of(context).copy,
                          onPressed: () => unawaited(
                            _copyInfo(context, '${target['entry'] ?? ''}'),
                          ),
                        ),
                        AppTextButton(
                          onPressed: host.state['busy'] == true
                              ? null
                              : () => unawaited(
                                  host.command('forgetTarget', {
                                    'id': target['id'],
                                  }),
                                ),
                          child: Text(AppLocalizations.of(context).remove),
                        ),
                      ],
                    ),
                    onTap: host.state['busy'] == true
                        ? null
                        : () => unawaited(
                            host.command('connectSaved', {'id': target['id']}),
                          ),
                  ),
              ],
            ),
          ],
        ];
        return fl.Scaffold(
          title: AppLocalizations.of(context).connectionsAndPairing,
          body: ListView(
            padding: fl.pageListPadding(context),
            children: sections,
          ),
        );
      },
    );
  }
}

class _ThemeSubPage extends StatefulWidget {
  const _ThemeSubPage({required this.host});
  final Host host;

  @override
  State<_ThemeSubPage> createState() => _ThemeSubPageState();
}

class _ThemeSubPageState extends State<_ThemeSubPage> {
  double? _textScaleDraft;

  Host get host => widget.host;

  static const _swatches = [
    (0, Color(0xff1b6ef3)),
    (0xFF0284C7, Color(0xFF0284C7)),
    (0xFF059669, Color(0xFF059669)),
    (0xFF7C3AED, Color(0xFF7C3AED)),
    (0xFFE11D48, Color(0xFFE11D48)),
    (0xFFEF4444, Color(0xFFEF4444)),
    (0xFFF97316, Color(0xFFF97316)),
    (0xFFEAB308, Color(0xFFEAB308)),
  ];

  Future<void> _openCustomColorDialog(int currentAccent) async {
    final initialHex = currentAccent != 0
        ? '#${(currentAccent & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}'
        : '#1B6EF3';
    final raw = await p.showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: p.InputDialog(
        title: AppLocalizations.of(context).customAccentColor,
        value: initialHex,
        hintText: '#1B6EF3',
      ),
    );
    if (!mounted || raw == null) return;
    final cleaned = raw.trim().replaceFirst('#', '');
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null || cleaned.length != 6) return;
    await host.command('setUiPrefs', {'customAccentArgb': 0xFF000000 | parsed});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final theme = '${host.state['theme'] ?? 'system'}';
        final pureBlack = host.state['pureBlack'] == true;
        final accent = (host.state['customAccentArgb'] as num?)?.toInt() ?? 0;
        final liquidGlass = '${host.state['liquidGlass'] ?? 'ultra'}';
        final savedScale = (host.state['textScale'] as num?)?.toDouble() ?? 0.0;
        final customScaleEnabled = _textScaleDraft != null || savedScale > 0;
        final scaleValue =
            (_textScaleDraft ?? (savedScale > 0 ? savedScale : 1.0))
                .clamp(0.8, 1.4);
        final cs = p.Theme.of(context).colorScheme;
        final darkPreview = theme == 'dark' ||
            (theme == 'system' &&
                MediaQuery.platformBrightnessOf(context) == Brightness.dark);
        final isCustomAccent =
            accent != 0 && _swatches.every((s) => s.$1 != accent);

        return fl.Scaffold(
          title: AppLocalizations.of(context).theme,
          body: ListView(
            padding: fl.pageListPadding(context).add(const EdgeInsets.only(top: 18)),
            children: [
              _ThemePhonePreviewCard(
                dark: darkPreview,
                pureBlack: pureBlack && darkPreview,
                accent: cs.primary,
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).themeMode,
                items: [
                  for (final mode in [
                    ('system', l10n.themeSystem),
                    ('light', l10n.themeLight),
                    ('dark', l10n.themeDark),
                  ])
                    fl.ListItem(
                      leading: _ThemeModeThumb(
                        mode: mode.$1,
                        accent: cs.primary,
                      ),
                      title: Text(mode.$2),
                      trailing: theme == mode.$1
                          ? Icon(Icons.check_rounded, size: 18, color: cs.primary)
                          : null,
                      onTap: () => unawaited(
                        host.command('setTheme', {'value': mode.$1}),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).pureBlackMode,
                items: [
                  for (final opt in [
                    (false, AppLocalizations.of(context).standardBlack),
                    (true, AppLocalizations.of(context).pureBlackLabel),
                  ])
                    fl.ListItem(
                      leading: _ThemeModeThumb(
                        mode: 'dark',
                        pureBlack: opt.$1,
                        accent: cs.primary,
                      ),
                      title: Text(opt.$2),
                      trailing: pureBlack == opt.$1
                          ? Icon(Icons.check_rounded, size: 18, color: cs.primary)
                          : null,
                      onTap: () => unawaited(
                        host.command('setUiPrefs', {'pureBlack': opt.$1}),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).accentColor,
                items: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Wrap(
                      spacing: 14,
                      runSpacing: 12,
                      children: [
                        for (final swatch in _swatches)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => unawaited(
                              host.command('setUiPrefs', {
                                'customAccentArgb': swatch.$1,
                              }),
                            ),
                            child: Container(
                              width: 42,
                              height: 42,
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: accent == swatch.$1
                                    ? Border.all(color: swatch.$2, width: 2)
                                    : null,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: swatch.$2,
                                  shape: BoxShape.circle,
                                ),
                                child: accent == swatch.$1
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 18,
                                        color: Color(0xFFFFFFFF),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        if (isCustomAccent)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => unawaited(_openCustomColorDialog(accent)),
                            child: Container(
                              width: 42,
                              height: 42,
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Color(accent),
                                  width: 2,
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Color(accent),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: Color(0xFFFFFFFF),
                                ),
                              ),
                            ),
                          ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => unawaited(_openCustomColorDialog(accent)),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.add_rounded,
                              size: 20,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).liquidGlass,
                items: [
                  for (final opt in [
                    ('none', AppLocalizations.of(context).offLabel),
                    ('standard', AppLocalizations.of(context).qualityStandard),
                    ('ultra', AppLocalizations.of(context).qualityUltra),
                  ])
                    fl.ListItem(
                      leading: _ThemeModeThumb(
                        mode: darkPreview ? 'dark' : 'light',
                        accent: cs.primary,
                      ),
                      title: Text(opt.$2),
                      trailing: liquidGlass == opt.$1
                          ? Icon(Icons.check_rounded, size: 18, color: cs.primary)
                          : null,
                      onTap: () => unawaited(
                        host.command('setUiPrefs', {'liquidGlass': opt.$1}),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).fontLabel,
                items: [
                  fl.ListItem(
                    leading: const Icon(Icons.text_fields_rounded, size: 20),
                    title: Text(AppLocalizations.of(context).appFontLabel),
                    trailing: const Text('MiSans VF'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                title: AppLocalizations.of(context).textScale,
                items: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        p.SegmentedControl<bool>(
                          segments: [
                            (false, AppLocalizations.of(context).oobeFollowSystem),
                            (true, AppLocalizations.of(context).customLabel),
                          ],
                          value: customScaleEnabled,
                          onChanged: (custom) {
                            setState(() {
                              _textScaleDraft = custom ? scaleValue : null;
                            });
                            unawaited(
                              host.command('setUiPrefs', {
                                'textScale': custom ? scaleValue : 0.0,
                              }),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Text(
                              'Aa',
                              style: p.AppTextStyle.title3.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            const Spacer(),
                            DashChip(
                              label: customScaleEnabled
                                  ? '${(scaleValue * 100).round()}%'
                                  : '100%',
                              tone: DashChipTone.idle,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocalizations.of(context).textScaleDesc,
                          style: p.AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: cs.onSurfaceVariant),
                        ),
                        if (customScaleEnabled) ...[
                          const SizedBox(height: 8),
                          p.Slider(
                            value: scaleValue,
                            min: 0.8,
                            max: 1.4,
                            onChanged: (v) =>
                                setState(() => _textScaleDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _textScaleDraft = null);
                              unawaited(
                                host.command('setUiPrefs', {'textScale': v}),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              p.generateSection(
                items: [
                  fl.ListItem(
                    leading: const Icon(Icons.replay_rounded, size: 20),
                    title: Text(AppLocalizations.of(context).replayOobe),
                    onTap: () => unawaited(
                      host.command('setUiPrefs', {'oobeCompleted': false}),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThemePhonePreviewCard extends StatelessWidget {
  const _ThemePhonePreviewCard({
    required this.dark,
    this.pureBlack = false,
    required this.accent,
  });
  final bool dark;
  final bool pureBlack;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final bg = dark
        ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF14161A))
        : const Color(0xFFF3F5F8);
    final card = dark ? const Color(0xFF1E2229) : const Color(0xFFFFFFFF);
    final line = dark ? const Color(0xFF3A414D) : const Color(0xFFD9DEE6);
    final cs = p.Theme.of(context).colorScheme;
    return p.Card(
      inert: true,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      child: Center(
        child: Container(
          width: 146,
          height: 206,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 6,
                    decoration: BoxDecoration(
                      color: line,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: line,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 34,
                            height: 5,
                            decoration: BoxDecoration(
                              color: line,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            width: 46,
                            height: 5,
                            decoration: BoxDecoration(
                              color: line,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pause_rounded,
                        size: 13,
                        color: Color(0xFFFFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 22,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 22,
                        decoration: BoxDecoration(
                          color: line.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 30,
                      height: 5,
                      decoration: BoxDecoration(
                        color: line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 22,
                      height: 11,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                height: 24,
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(999),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == 0 ? accent : line,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeModeThumb extends StatelessWidget {
  const _ThemeModeThumb({
    required this.mode,
    required this.accent,
    this.pureBlack = false,
  });
  final String mode;
  final Color accent;
  final bool pureBlack;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: 44,
        height: 30,
        decoration: BoxDecoration(
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: mode == 'system'
            ? Row(
                children: [
                  Expanded(child: _MiniThemePreview(dark: false, accent: accent)),
                  Expanded(
                    child: _MiniThemePreview(
                      dark: true,
                      pureBlack: pureBlack,
                      accent: accent,
                    ),
                  ),
                ],
              )
            : _MiniThemePreview(
                dark: mode == 'dark',
                pureBlack: pureBlack,
                accent: accent,
              ),
      ),
    );
  }
}

class _MiniThemePreview extends StatelessWidget {
  const _MiniThemePreview({
    required this.dark,
    this.pureBlack = false,
    required this.accent,
  });
  final bool dark;
  final bool pureBlack;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final bg = dark
        ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF14161A))
        : const Color(0xFFF3F5F8);
    final card = dark ? const Color(0xFF1E2229) : const Color(0xFFFFFFFF);
    return Container(
      color: bg,
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 3,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 3),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DisplaySubPage extends StatefulWidget {
  const _DisplaySubPage({required this.host});
  final Host host;

  @override
  State<_DisplaySubPage> createState() => _DisplaySubPageState();
}

class _DisplaySubPageState extends State<_DisplaySubPage> {
  double? _fpsDraft;

  Host get host => widget.host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final dev = dataMap(host.state['device']);
        final currentMode =
            '${dev['mode'] ?? dev['savedMode'] ?? 'VIRTUAL_DISPLAY'}';
        final isVd = currentMode == 'VIRTUAL_DISPLAY';
        final rawFps = dataNumber(
          dev['vdFps'],
          dataNumber(dev['refreshRate']),
        ).toDouble().clamp(0.0, 120.0);
        final sliderFps = _fpsDraft ?? rawFps;
        final displayFps = sliderFps < 15 ? 0 : sliderFps.round();

        final l10n = AppLocalizations.of(context);
        return fl.Scaffold(
          title: l10n.virtualDisplaySection,
          body: Builder(
            builder: (innerContext) => ListView(
              padding: fl
                  .pageListPadding(innerContext)
                  .add(const EdgeInsets.only(top: 18)),
              children: [
                p.generateSection(
                  title: l10n.displayMode,
                  footer: l10n.primaryScreen720pHint,
                  items: [
                    fl.ListItem<String>.options(
                      title: Text(l10n.modeLabel),
                      options: const ['VIRTUAL_DISPLAY', 'ACCESSIBILITY'],
                      value: isVd ? 'VIRTUAL_DISPLAY' : 'ACCESSIBILITY',
                      textBuilder: (m) => m == 'VIRTUAL_DISPLAY'
                          ? l10n.vdMode
                          : l10n.primaryA11yMode,
                      onChanged: (mode) =>
                          unawaited(host.command('startDevice', {'mode': mode})),
                    ),
                    if (isVd)
                      fl.ListItem(
                        title: Row(
                          children: [
                            Expanded(child: Text(l10n.refreshRate)),
                            Text(
                              displayFps == 0
                                  ? l10n.defaultLabel
                                  : '$displayFps FPS',
                              style: TextStyle(
                                color: p.Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        subtitle: p.Slider(
                          value: sliderFps,
                          min: 0,
                          max: 120,
                          onChanged: (v) => setState(() => _fpsDraft = v),
                          onChangeEnd: (v) {
                            final nextFps = v < 15 ? 0 : v.round();
                            setState(() => _fpsDraft = null);
                            unawaited(
                              host.command('setDisplayConfig', {
                                'width': 1280,
                                'height': 720,
                                'dpi': 0,
                                'fps': nextFps,
                              }),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ExtrasSubPage extends StatefulWidget {
  const _ExtrasSubPage({required this.host});
  final Host host;

  @override
  State<_ExtrasSubPage> createState() => _ExtrasSubPageState();
}

class _ExtrasSubPageState extends State<_ExtrasSubPage> {
  double? _brightnessDraft;

  Host get host => widget.host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final rawBrightness = dataNumber(
          host.state['screenSaverBrightness'],
          0.08,
        ).toDouble().clamp(0.01, 0.5);
        final brightness = (_brightnessDraft ?? rawBrightness).clamp(0.01, 0.5);

        return fl.Scaffold(
          title: l10n.extrasSection,
          body: Builder(
            builder: (innerContext) => ListView(
              padding: fl
                  .pageListPadding(innerContext)
                  .add(const EdgeInsets.only(top: 18)),
              children: [
                p.generateSection(
                  title: l10n.floatingWindowSection,
                  items: [
                    fl.ListItem.toggle(
                      title: Text(l10n.floatingBallTitle),
                      subtitle: Text(l10n.floatingBallDesc),
                      value: host.state['floatingBallEnabled'] == true,
                      onChanged: (v) {
                        unawaited(
                          host.command('setUiPrefs', {
                            'floatingBallEnabled': v,
                          }),
                        );
                        if (v && host.state['canDrawOverlays'] != true) {
                          p.BannerHost.maybeOf(context)?.show(
                            l10n.overlayPermissionRequired,
                            level: p.BannerLevel.info,
                          );
                          unawaited(host.openOverlaySettings());
                        }
                      },
                    ),
                    fl.ListItem.toggle(
                      title: Text(l10n.borderOverlayTitle),
                      subtitle: Text(l10n.borderOverlayDesc),
                      value: host.state['borderOverlayEnabled'] == true,
                      onChanged: (v) {
                        unawaited(
                          host.command('setUiPrefs', {
                            'borderOverlayEnabled': v,
                          }),
                        );
                        if (v && host.state['canDrawOverlays'] != true) {
                          p.BannerHost.maybeOf(context)?.show(
                            l10n.overlayPermissionRequired,
                            level: p.BannerLevel.info,
                          );
                          unawaited(host.openOverlaySettings());
                        }
                      },
                    ),
                    fl.ListItem(
                      leading: const Icon(Icons.layers_outlined, size: 20),
                      title: Text(l10n.overlayPermission),
                      trailing: Text(
                        host.state['canDrawOverlays'] == true
                            ? l10n.oobeGranted
                            : l10n.oobePending,
                      ),
                      onTap: host.openOverlaySettings,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                p.generateSection(
                  title: l10n.screensaverWidgetsSection,
                  items: [
                    fl.ListItem(
                      leading: const Icon(Icons.bedtime_outlined, size: 20),
                      title: Text(l10n.screenSaverNow),
                      onTap: () => unawaited(host.showScreenSaver()),
                    ),
                    fl.ListItem.toggle(
                      title: Text(l10n.autoScreensaver),
                      value: host.state['screenSaverAuto'] == true,
                      onChanged: (v) => unawaited(
                        host.command('setUiPrefs', {'screenSaverAuto': v}),
                      ),
                    ),
                    fl.ListItem(
                      title: Row(
                        children: [
                          Expanded(child: Text(l10n.screensaverBrightness)),
                          Text(
                            '${(brightness * 100).round()}%',
                            style: TextStyle(
                              color: p.Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      subtitle: p.Slider(
                        value: brightness,
                        min: 0.01,
                        max: 0.5,
                        onChanged: (v) => setState(() => _brightnessDraft = v),
                        onChangeEnd: (v) {
                          setState(() => _brightnessDraft = null);
                          unawaited(
                            host.command('setUiPrefs', {
                              'screenSaverBrightness': v,
                            }),
                          );
                        },
                      ),
                    ),
                    fl.ListItem(
                      leading: const Icon(Icons.widgets_outlined, size: 20),
                      title: Text(l10n.pinWidgetControl),
                      onTap: () async {
                        final ok = await host.pinWidget(control: true);
                        if (context.mounted) {
                          p.BannerHost.maybeOf(context)?.show(
                            ok
                                ? l10n.pinControlRequested
                                : l10n.pinUnsupported,
                            level: ok
                                ? p.BannerLevel.info
                                : p.BannerLevel.error,
                          );
                        }
                      },
                    ),
                    fl.ListItem(
                      leading: const Icon(Icons.toggle_on_outlined, size: 20),
                      title: Text(l10n.pinWidgetQuick),
                      onTap: () async {
                        final ok = await host.pinWidget(control: false);
                        if (context.mounted) {
                          p.BannerHost.maybeOf(context)?.show(
                            ok
                                ? l10n.pinQuickRequested
                                : l10n.pinUnsupported,
                            level: ok
                                ? p.BannerLevel.info
                                : p.BannerLevel.error,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KeepAliveSubPage extends StatelessWidget {
  const _KeepAliveSubPage({required this.host});
  final Host host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final keepalive = dataMap(host.state['keepalive']);
        final lockSupported = host.state['appLockSupported'] == true;
        return fl.Scaffold(
          title: AppLocalizations.of(context).keepAliveSection,
          body: ListView(
            padding: fl.pageListPadding(context),
            children: [
              p.generateSection(
                title: AppLocalizations.of(context).keepAlive,
                items: [
                  fl.ListItem.toggle(
                    title: Text(AppLocalizations.of(context).enableKeepAlive),
                    value: keepalive['enabled'] == true,
                    onChanged: (v) =>
                        unawaited(host.command('setKeepAlive', {'enabled': v})),
                  ),
                  fl.ListItem(
                    leading: const Icon(Icons.battery_saver_rounded, size: 20),
                    title: Text(AppLocalizations.of(context).batteryWhitelist),
                    onTap: host.openBatterySettings,
                  ),
                  fl.ListItem(
                    leading: const Icon(Icons.layers_outlined, size: 20),
                    title: Text(AppLocalizations.of(context).overlayPermission),
                    trailing: Text(
                      host.state['canDrawOverlays'] == true ? AppLocalizations.of(context).oobeGranted : AppLocalizations.of(context).oobePending,
                    ),
                    onTap: host.openOverlaySettings,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              p.generateSection(
                items: [
                  fl.ListItem.toggle(
                    title: Text(AppLocalizations.of(context).appLock),
                    subtitle: lockSupported
                        ? Text(AppLocalizations.of(context).appLockDesc)
                        : Text(AppLocalizations.of(context).noLockCredentials),
                    value: host.state['appLockEnabled'] == true,
                    onChanged: lockSupported
                        ? (v) => unawaited(
                            host.command('setAppLock', {'enabled': v}),
                          )
                        : null,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _UpdatesSubPage extends StatelessWidget {
  const _UpdatesSubPage({required this.host});
  final Host host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final updates = dataMap(host.state['updates']);
        final cs = p.Theme.of(context).colorScheme;
        return fl.Scaffold(
          title: AppLocalizations.of(context).updatesMirrorsSection,
          body: ListView(
            padding: fl.pageListPadding(context),
            children: [
              p.generateSection(
                title: AppLocalizations.of(context).versionCheck,
                footer: updates['error'] != null
                    ? localizeUpdateError(
                        AppLocalizations.of(context),
                        '${updates['error']}',
                      )
                    : null,
                items: [
                  fl.ListItem(
                    title: Text(AppLocalizations.of(context).hostVersion),
                    trailing: Text(
                      '${updates['currentApp'] ?? AppLocalizations.of(context).currentVersion} → ${updates['latestApp'] ?? (updates['checked'] == true ? AppLocalizations.of(context).upToDate : AppLocalizations.of(context).notChecked)}',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                  fl.ListItem(
                    leading: const Icon(Icons.system_update_alt_rounded, size: 20),
                    title: Text(AppLocalizations.of(context).checkUpdates),
                    onTap: updates['busy'] == true
                        ? null
                        : () => unawaited(
                            checkThenPromptDialog(
                              context,
                              host: host,
                              checkCommand: 'checkUpdates',
                              applyCommand: 'updateApp',
                              found: (response) =>
                                  response['app'] != null ||
                                  dataMap(host.state['updates'])['app'] != null,
                              upToDate: (_) =>
                                  AppLocalizations.of(context).upToDate,
                              prompt: (response) =>
                                  AppLocalizations.of(context)
                                      .installAppUpdate('${response['app'] ?? ''}'),
                              confirmLabel:
                                  AppLocalizations.of(context).updateInstallButton,
                              onPrompt: (dialogContext, response) {
                                final l10n = AppLocalizations.of(dialogContext);
                                final latest = dataMap(host.state['updates']);
                                final target =
                                    '${response['app'] ?? latest['app'] ?? latest['latestApp'] ?? ''}';
                                return showUpdateReadyDialog(
                                  dialogContext,
                                  currentVersion:
                                      '${latest['currentApp'] ?? ''}',
                                  targetVersion: target,
                                  description: l10n.updateAppReadyHint,
                                );
                              },
                              onApply: (dialogContext, response) {
                                final latest = dataMap(host.state['updates']);
                                final target =
                                    '${response['app'] ?? latest['app'] ?? latest['latestApp'] ?? ''}';
                                return startUpdateWithDialog(
                                  dialogContext,
                                  host: host,
                                  command: 'updateApp',
                                  currentVersion:
                                      '${latest['currentApp'] ?? ''}',
                                  targetVersion: target,
                                  formatError: localizeUpdateError,
                                );
                              },
                            ),
                          ),
                  ),
                  if (updates['app'] != null)
                    fl.ListItem(
                      leading: const Icon(Icons.install_mobile_rounded, size: 20),
                      title: Text(AppLocalizations.of(context).installAppUpdate('${updates['app']}')),
                      onTap: updates['busy'] == true
                          ? null
                          : () => unawaited(
                              confirmAvailableUpdate(
                                context,
                                host: host,
                                command: 'updateApp',
                                currentVersion:
                                    '${updates['currentApp'] ?? ''}',
                                targetVersion: '${updates['app'] ?? ''}',
                                formatError: localizeUpdateError,
                              ),
                            ),
                    ),
                  if (updates['needsInstallPermission'] == true)
                    fl.ListItem(
                      leading: const Icon(Icons.security_rounded, size: 20),
                      title: Text(AppLocalizations.of(context).grantInstallPermission),
                      onTap: updates['busy'] == true
                          ? null
                          : () => unawaited(host.command('installPermission')),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              // 自动检查属于运行环境的更新节拍，已随「版本与检查」一起移到运行环境页。
              // Auto checking is part of the runtime update cadence and moved there.
              MirrorSourceSection(host: host),
            ],
          ),
        );
      },
    );
  }
}

/// Mirror酱 CDK 的购买入口。
const _mirrorChyanSite =
    'https://mirrorchyan.com/zh/get-start?source=azurpilot_for_android';

/// 弹出 Mirror酱 CDK 输入框，供镜像下拉选择与管理入口复用。
/// Opens the MirrorChyan CDK dialog, shared by the mirror picker and CDK row.
Future<void> openMirrorCdkDialog(BuildContext context, Host host) async {
  final l10n = AppLocalizations.of(context);
  final value = await p.showFloatingDialog<String>(
    context: Navigator.of(context, rootNavigator: true).context,
    child: CdkDialog(
      title: l10n.oobeMirrorCdk,
      hintText: host.state['hasMirrorChyanCdk'] == true
          ? l10n.cdkInputNew
          : l10n.cdkInputPlaceholder,
      tip: l10n.oobeMirrorCdkTip,
      getLabel: l10n.oobeMirrorCdkGet,
      onGet: () => unawaited(host.openUrl(_mirrorChyanSite)),
    ),
  );
  if (value == null) return;
  await host.command('setReleaseSource', {
    'mirrorChyanEnabled': true,
    'mirrorChyanCdk': value.trim(),
  });
}

/// 下载镜像源下拉列表 + Mirror酱 CDK 管理，更新页与运行环境页共用。
/// Download mirror dropdown plus MirrorChyan CDK management, shared by pages.
class MirrorSourceSection extends StatelessWidget {
  const MirrorSourceSection({super.key, required this.host});
  final Host host;

  Future<void> _select(BuildContext context, String id) async {
    if (id == 'mirrorchyan') {
      if (host.state['hasMirrorChyanCdk'] != true) {
        if (context.mounted) await openMirrorCdkDialog(context, host);
      } else {
        await host.command('setReleaseSource', {'mirrorChyanEnabled': true});
      }
      return;
    }
    await host.command('setReleaseSource', {
      'mirrorId': id,
      'mirrorChyanEnabled': false,
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final mirrorId = '${host.state['mirrorId'] ?? 'direct'}';
        final mirrorChyan = host.state['mirrorChyanEnabled'] == true;
        final hasCdk = host.state['hasMirrorChyanCdk'] == true;
        return p.generateSection(
          title: l10n.downloadChannel,
          footer: l10n.sourceRestartHint,
          items: [
            fl.ListItem<String>.options(
              leading: const Icon(Icons.public_rounded, size: 20),
              title: Text(l10n.oobeMirrorSource),
              options: const ['direct', 'cdn', 'mirrorchyan'],
              value: mirrorChyan ? 'mirrorchyan' : mirrorId,
              textBuilder: (id) => switch (id) {
                'cdn' => 'Cloudflare CDN',
                'mirrorchyan' => l10n.oobeMirrorChyan,
                _ => 'GitHub',
              },
              onChanged: (id) => unawaited(_select(context, id)),
            ),
            // CDK 只属于 Mirror酱；选 GitHub / CDN 时不要多出一行无关入口。
            // The CDK row only applies to MirrorChyan; GitHub/CDN must not show it.
            if (mirrorChyan)
              fl.ListItem(
                leading: const Icon(Icons.key_rounded, size: 20),
                title: Text(hasCdk ? l10n.cdkUpdateClear : l10n.cdkSet),
                onTap: () => unawaited(openMirrorCdkDialog(context, host)),
              ),
          ],
        );
      },
    );
  }
}

class _OcrSubPage extends StatefulWidget {
  const _OcrSubPage({required this.host});
  final Host host;

  @override
  State<_OcrSubPage> createState() => _OcrSubPageState();
}

class _OcrSubPageState extends State<_OcrSubPage> {
  Map<String, dynamic>? diagnostics;
  bool busy = false;
  int generation = 0;

  Future<void> _runDiagnostics({bool retry = false}) async {
    final current = ++generation;
    if (!mounted) return;
    setState(() {
      busy = true;
      diagnostics = null;
    });
    try {
      final result = requireDataMap(
        await widget.host.call('ocrDiagnose', {'retry': retry}),
      );
      if (!mounted || current != generation) return;
      setState(() => diagnostics = result);
    } catch (error) {
      if (!mounted || current != generation) return;
      p.BannerHost.maybeOf(context)?.show(
        '$error',
        level: p.BannerLevel.error,
      );
    } finally {
      if (mounted && current == generation) setState(() => busy = false);
    }
  }

  String _statusLabel(AppLocalizations l10n) {
    final status = diagnostics?['status'];
    final reason = diagnostics?['reason'];
    return switch (status) {
      'passed' => l10n.ocrDiagnosticsPassed,
      'fallback' => l10n.ocrBackendFallback,
      'skipped' when reason == 'htp_unsupported_in_build' => l10n.ocrHtpUnsupported,
      'skipped' => l10n.ocrDiagnosticsSkipped,
      'failed' => l10n.ocrDiagnosticsFailed,
      _ => l10n.testSampleOcr,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.host,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final ocrConfig = dataMap(widget.host.state['ocrConfig']);
        final threads = dataNumber(ocrConfig['threads']).toInt();
        final threadVal = const {0, 2, 4, 6}.contains(threads) ? threads : 0;
        final precision = '${ocrConfig['precision'] ?? 'normal'}';
        final precVal = const {'normal', 'low', 'high'}.contains(precision)
            ? precision
            : 'normal';
        final requested = ocrConfig['hardwareAccelerationRequested'] == true;
        final active = diagnostics?['activeBackend'] ?? l10n.ocrBackendCpu;
        final model = '${diagnostics?['model'] ?? ''}';
        final shortModel = model.length > 8 ? model.substring(0, 8) : model;

        return fl.Scaffold(
          title: l10n.ocrEngine,
          body: ListView(
            padding: fl.pageListPadding(context),
            children: [
              p.generateSection(
                title: l10n.mnnStrategy,
                items: [
                  fl.ListItem<int>.options(
                    title: Text(l10n.inferenceThreads),
                    options: const [0, 2, 4, 6],
                    value: threadVal,
                    textBuilder: (t) => t == 0 ? l10n.autoThreads : l10n.nThreads(t),
                    onChanged: (t) => unawaited(
                      widget.host.command('setOcrConfig', {'threads': t}),
                    ),
                  ),
                  fl.ListItem<String>.options(
                    title: Text(l10n.inferencePrecision),
                    options: const ['normal', 'low', 'high'],
                    value: precVal,
                    textBuilder: (p) => switch (p) {
                      'low' => l10n.fp16Label,
                      'high' => l10n.highPrecision,
                      _ => l10n.stdPrecision,
                    },
                    onChanged: (p) => unawaited(
                      widget.host.command('setOcrConfig', {'precision': p}),
                    ),
                  ),
                  fl.ListItem.toggle(
                    title: Text(l10n.ocrHardwareAcceleration),
                    subtitle: Text(l10n.ocrHardwareAccelerationDesc),
                    value: requested,
                    onChanged: (v) => unawaited(
                      widget.host.command('setOcrConfig', {
                        'hardwareAcceleration': v,
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Builder(
                builder: (context) {
                  final cs = p.Theme.of(context).colorScheme;
                  final status = diagnostics?['status'];
                  final (chipLabel, chipTone, statusIcon) = switch (status) {
                    'passed' => (
                      l10n.ocrDiagnosticsPassed,
                      DashChipTone.ok,
                      Icons.check_circle_outline_rounded,
                    ),
                    'fallback' || 'skipped' => (
                      _statusLabel(l10n),
                      DashChipTone.warn,
                      Icons.info_outline_rounded,
                    ),
                    'failed' => (
                      l10n.ocrDiagnosticsFailed,
                      DashChipTone.warn,
                      Icons.error_outline_rounded,
                    ),
                    _ => (
                      l10n.testSampleOcr,
                      DashChipTone.idle,
                      Icons.speed_rounded,
                    ),
                  };
                  final elapsed = dataNumber(diagnostics?['elapsedMs']);
                  return DashCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DashHeader(
                          icon: statusIcon,
                          title: l10n.ocrDiagnostics,
                          trailing: [
                            DashChip(
                              label: chipLabel,
                              tone: chipTone,
                              dot: status == 'passed',
                            ),
                          ],
                        ),
                        if (diagnostics != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(
                                alpha: 0.5,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.ocrActiveBackend,
                                        style: p.AppTextStyle.caption1
                                            .of(context)
                                            .copyWith(
                                              color: cs.onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$active',
                                        style: p.AppTextStyle.title3.of(
                                          context,
                                          emphasized: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 32,
                                  color: cs.outlineVariant,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${elapsed.toStringAsFixed(1)} ms',
                                        style: p.AppTextStyle.title3.of(
                                          context,
                                          emphasized: true,
                                        ),
                                      ),
                                      if (shortModel.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          shortModel,
                                          style: p.AppTextStyle.caption1
                                              .of(context)
                                              .copyWith(
                                                color: cs.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        AppFilledButton(
                          onPressed: busy
                              ? null
                              : () => unawaited(
                                    _runDiagnostics(retry: diagnostics != null),
                                  ),
                          child: Text(
                            busy
                                ? l10n.ocrDiagnosticsRunning
                                : l10n.testSampleOcr,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LogsMenuSubPage extends StatelessWidget {
  const _LogsMenuSubPage({required this.host});
  final Host host;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return fl.Scaffold(
      title: AppLocalizations.of(context).logViewer,
      body: ListView(
        padding: fl.pageListPadding(context),
        children: [
          p.generateSection(
            items: [
              fl.ListItem.open(
                leading: const Icon(Icons.article_outlined, size: 20),
                title: Text(AppLocalizations.of(context).viewLocalCrashLogs),
                builder: (_) => _HostLogViewerPage(host: host),
              ),
              fl.ListItem(
                leading: const Icon(Icons.ios_share_rounded, size: 20),
                title: Text(l10n.exportApLogs),
                onTap: () => unawaited(
                  host.command('exportLogs', {'kind': 'AZURPILOT'}),
                ),
              ),
              fl.ListItem(
                leading: const Icon(Icons.ios_share_rounded, size: 20),
                title: Text(l10n.exportHostLogs),
                onTap: () => unawaited(
                  host.command('exportLogs', {'kind': 'LAUNCHER'}),
                ),
              ),
              fl.ListItem(
                leading: const Icon(Icons.cleaning_services_outlined, size: 20),
                title: Text(l10n.cleanOldLogs),
                onTap: () async {
                  final r = await host.call('cleanLogs');
                  if (context.mounted) {
                    p.BannerHost.maybeOf(context)?.show(
                      AppLocalizations.of(context).cleanedLogs(dataNumber(r['removed']).toInt()),
                      level: p.BannerLevel.info,
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StorageSubPage extends StatefulWidget {
  const _StorageSubPage({required this.host});
  final Host host;

  @override
  State<_StorageSubPage> createState() => _StorageSubPageState();
}

class _StorageSubPageState extends State<_StorageSubPage> {
  Map<String, dynamic>? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_measureStorage());
  }

  Future<void> _measureStorage() async {
    setState(() => _loading = true);
    try {
      final value = await widget.host.call('storageDiagnostics');
      if (mounted && value is Map) {
        setState(() {
          _stats = Map<String, dynamic>.from(value);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _cleaning = false;

  Future<void> _runCleanup(
    String command,
    String Function(dynamic res) messageOf,
  ) async {
    if (_cleaning) return;
    setState(() => _cleaning = true);
    try {
      final result = await widget.host.call(command);
      if (mounted) {
        p.BannerHost.maybeOf(context)?.show(
          messageOf(result),
          level: p.BannerLevel.info,
        );
      }
      await _measureStorage();
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = p.Theme.of(context).colorScheme;
    final groups = dataMap(_stats?['groups']);
    final totalBytes = dataNumber(_stats?['total_allocated_bytes']).toDouble();
    final scanning = _stats == null;

    double sumKeys(List<String> keys) => keys.fold<double>(
      0,
      (sum, k) => sum + dataNumber(dataMap(groups[k])['allocated_bytes']),
    );

    final runtimeBytes = sumKeys([
      'runtime_rootfs',
      'runtime_python_dependencies',
      'runtime_ap_code',
      'ocr_model_cache',
    ]);
    final cacheBytes = sumKeys([
      'cache',
      'external_cache',
      'runtime_staging',
      'runtime_downloads',
    ]);
    final logsBytes = sumKeys(['ap_logs', 'app_logs', 'crash_reports']);
    final rollbackBytes = sumKeys(['runtime_rollback']);
    final otherBytes =
        (totalBytes - runtimeBytes - cacheBytes - logsBytes - rollbackBytes)
            .clamp(0.0, double.infinity);

    final cards = <({
      String label,
      String desc,
      IconData icon,
      Color color,
      double bytes,
      Widget? trailing,
    })>[
      (
        label: l10n.runtimeLabel,
        desc: l10n.storageRuntimeRootfsDesc,
        icon: Icons.memory_rounded,
        color: cs.primary,
        bytes: runtimeBytes,
        trailing: null,
      ),
      (
        label: l10n.storageCache,
        desc: l10n.storageCacheDesc,
        icon: Icons.cleaning_services_outlined,
        color: const Color(0xFF06B6D4),
        bytes: cacheBytes,
        trailing: AppFilledButton(
          onPressed: _cleaning || scanning || cacheBytes <= 0
              ? null
              : () => unawaited(
                    _runCleanup(
                      'clearCaches',
                      (r) => l10n.cleanedCache(
                        formatBytes(dataNumber(dataMap(r)['reclaimed_bytes'])),
                      ),
                    ),
                  ),
          child: Text(l10n.clearAction),
        ),
      ),
      (
        label: l10n.storageLogs,
        desc: l10n.storageLogsDesc,
        icon: Icons.article_outlined,
        color: const Color(0xFFF59E0B),
        bytes: logsBytes,
        trailing: AppOutlinedButton(
          onPressed: _cleaning || scanning || logsBytes <= 0
              ? null
              : () => unawaited(
                    _runCleanup(
                      'cleanLogs',
                      (r) => l10n.cleanedLogs(
                        dataNumber(dataMap(r)['removed']).toInt(),
                      ),
                    ),
                  ),
          child: Text(l10n.clearAction),
        ),
      ),
      if (rollbackBytes > 0)
        (
          label: l10n.storageRollback,
          desc: l10n.storageRollbackDesc,
          icon: Icons.history_rounded,
          color: cs.tertiary,
          bytes: rollbackBytes,
          trailing: AppOutlinedButton(
            onPressed: _cleaning || scanning
                ? null
                : () => unawaited(
                      _runCleanup(
                        'clearRollback',
                        (r) => l10n.deletedRollback(
                          formatBytes(
                            dataNumber(dataMap(r)['reclaimed_bytes']),
                          ),
                        ),
                      ),
                    ),
            child: Text(l10n.clearAction),
          ),
        ),
      (
        label: l10n.storageOther,
        desc: l10n.storageApkDesc,
        icon: Icons.apps_rounded,
        color: const Color(0xFF10B981),
        bytes: otherBytes,
        trailing: null,
      ),
    ];

    return fl.Scaffold(
      title: l10n.storageSpace,
      actions: [
        AppIconButton(
          tooltip: l10n.refresh,
          onPressed: _loading ? null : _measureStorage,
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
      ],
      body: ListView(
        padding: fl.pageListPadding(context).add(const EdgeInsets.only(top: 18)),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                SizedBox(
                  width: 164,
                  height: 164,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(164, 164),
                        painter: _StorageRingPainter(
                          segments: [
                            for (final c in cards) (c.bytes, c.color),
                          ],
                          trackColor: cs.surfaceContainerHighest,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            scanning ? l10n.measuring : formatBytes(totalBytes),
                            style: p.AppTextStyle.title2.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.usedSpace,
                            style: p.AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final c in cards)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: c.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            c.label,
                            style: p.AppTextStyle.caption1.of(context),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final c in cards) ...[
            DashCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(c.icon, size: 18, color: c.color),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.label,
                              style: p.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              scanning ? l10n.measuring : formatBytes(c.bytes),
                              style: p.AppTextStyle.title3.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (c.trailing != null) c.trailing!,
                    ],
                  ),
                  if (c.desc.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      c.desc,
                      style: p.AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _StorageRingPainter extends CustomPainter {
  const _StorageRingPainter({
    required this.segments,
    required this.trackColor,
  });
  final List<(double, Color)> segments;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const stroke = 16.0;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final total = segments.fold<double>(0, (sum, s) => sum + s.$1);
    if (total <= 0) return;
    var startAngle = -math.pi / 2;
    for (final seg in segments) {
      if (seg.$1 <= 0) continue;
      final sweep = (seg.$1 / total) * math.pi * 2;
      final paint = Paint()
        ..color = seg.$2
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, math.max(0.03, sweep - 0.04), false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(_StorageRingPainter oldDelegate) =>
      oldDelegate.segments != segments || oldDelegate.trackColor != trackColor;
}

class _AboutSubPage extends StatelessWidget {
  const _AboutSubPage({required this.host});
  final Host host;

  @override
  Widget build(BuildContext context) {
    final updates = dataMap(host.state['updates']);
    return fl.Scaffold(
      title: AppLocalizations.of(context).about,
      body: ListView(
        padding: fl.pageListPadding(context),
        children: [
          p.generateSection(
            title: 'AzurPilot for Android',
            footer: AppLocalizations.of(context).aboutDesc,
            items: [
              fl.ListItem(
                title: Text(AppLocalizations.of(context).versionLabel),
                trailing: Text('${updates['currentApp'] ?? '1.3.300'}'),
              ),
              fl.ListItem(
                title: Text(AppLocalizations.of(context).licenseAgreement),
                trailing: const Text('AGPL-3.0'),
              ),
              fl.ListItem.open(
                title: Text(AppLocalizations.of(context).licensesTitle),
                builder: (_) => _LicensesSubPage(host: host),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> openHostLogViewer(
  BuildContext context,
  Host host,
  AppLocalizations l10n,
) async {
  await Navigator.of(context).push(
    p.CardPageRoute<void>(builder: (_) => _HostLogViewerPage(host: host)),
  );
}

class _HostLogViewerPage extends StatefulWidget {
  const _HostLogViewerPage({required this.host});
  final Host host;

  @override
  State<_HostLogViewerPage> createState() => _HostLogViewerPageState();
}

class _HostLogViewerPageState extends State<_HostLogViewerPage> {
  List<dynamic> files = const [];
  String? selectedPath;
  String logText = '';
  bool hasMore = false;
  int? fromOffset;
  String? err;
  int requestGeneration = 0;
  bool reading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFiles());
  }

  Future<void> _loadFiles() async {
    try {
      final res = await widget.host.call('listLogs');
      if (!mounted) return;
      if (res is List) {
        final next = dataRecords(res)
            .where((file) => file['path'] is String)
            .toList();
        setState(() {
          files = next;
          if (next.isNotEmpty) {
            selectedPath = '${next.first['path']}';
          }
        });
        if (selectedPath != null) {
          await _loadTail(selectedPath!);
        }
      }
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    }
  }

  Future<void> _loadTail(String path, {bool prepend = false}) async {
    final request = ++requestGeneration;
    reading = true;
    try {
      final chunk = requireDataMap(
        await widget.host.call('readLogTail', {
          'path': path,
          if (prepend && fromOffset != null) 'endOffset': fromOffset,
        }),
      );
      if (!mounted || request != requestGeneration) return;
      setState(() {
        final chunkText = '${chunk['text'] ?? ''}';
        logText = prepend ? '$chunkText$logText' : chunkText;
        fromOffset = chunk['fromOffset'] is num
            ? dataNumber(chunk['fromOffset']).toInt()
            : null;
        hasMore = chunk['hasMore'] == true;
        err = null;
      });
    } catch (e) {
      if (mounted && request == requestGeneration) {
        setState(() => err = '$e');
      }
    } finally {
      if (request == requestGeneration) reading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return fl.Scaffold(
      title: AppLocalizations.of(context).localCrashLogs,
      actions: [
        AppIconButton(
          tooltip: AppLocalizations.of(context).refresh,
          onPressed: _loadFiles,
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
      ],
      body: ListView(
        padding: fl.pageListPadding(context).add(const EdgeInsets.only(top: 18)),
        children: [
          if (files.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final f = files[i] as Map;
                  final path = '${f['path']}';
                  return p.Chip(
                    label: '${f['name']} (${formatBytes(dataNumber(f['sizeBytes']))})',
                    selected: selectedPath == path,
                    onPressed: () {
                      setState(() {
                        selectedPath = path;
                        logText = '';
                        fromOffset = null;
                        hasMore = false;
                      });
                      unawaited(_loadTail(path));
                    },
                  );
                },
              ),
            ),
          if (err != null) ...[
            const SizedBox(height: 10),
            Text(err!, style: TextStyle(color: cs.error)),
          ],
          if (hasMore && selectedPath != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: AppOutlinedButton(
                onPressed: () => _loadTail(selectedPath!, prepend: true),
                child: Text(AppLocalizations.of(context).loadOlderLogs),
              ),
            ),
          ],
          const SizedBox(height: 12),
          p.Card(
            inert: true,
            padding: const EdgeInsets.all(14),
            child: p.SelectableText(
              logText.isEmpty ? AppLocalizations.of(context).noContent : logText,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> openLicensesModal(
  BuildContext context,
  Host host,
  AppLocalizations l10n,
) async {
  await Navigator.of(context).push(
    p.CardPageRoute<void>(builder: (_) => _LicensesSubPage(host: host)),
  );
}

class _LicensesSubPage extends StatefulWidget {
  const _LicensesSubPage({required this.host});
  final Host host;

  @override
  State<_LicensesSubPage> createState() => _LicensesSubPageState();
}

class _LicensesSubPageState extends State<_LicensesSubPage> {
  List<dynamic> _all = const [];
  String _query = '';
  String _groupFilter = 'all';
  late final fl.AppBarSearchState _searchState;

  void _handleSearch(String value) {
    if (!mounted || _query == value) return;
    setState(() => _query = value);
  }

  @override
  void initState() {
    super.initState();
    _searchState = fl.AppBarSearchState(onSearch: _handleSearch);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final list = await widget.host.loadLicenses();
      if (mounted) {
        setState(() {
          _all = list;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _all.where((item) {
      if (item is! Map) return false;
      if (_groupFilter == 'core' && item['category'] != 'core') return false;
      if (_groupFilter == 'libs' && item['category'] == 'core') return false;
      if (q.isEmpty) return true;
      return '${item['name'] ?? ''}'.toLowerCase().contains(q) ||
          '${item['license'] ?? item['spdx'] ?? ''}'.toLowerCase().contains(q);
    }).toList();

    return fl.Scaffold(
      title: AppLocalizations.of(context).openComponents(_all.length),
      searchState: _searchState,
      searchInBar: true,
      body: _all.isEmpty
          ? const Center(child: p.ActivityIndicator(size: 40))
          : ListView(
        padding: fl.pageListPadding(context).add(const EdgeInsets.only(top: 18)),
        children: [
          p.SegmentedControl<String>(
            segments: [
              ('all', AppLocalizations.of(context).filterAll),
              ('core', AppLocalizations.of(context).filterCore),
              ('libs', AppLocalizations.of(context).filterLibs),
            ],
            value: _groupFilter,
            onChanged: (v) => setState(() => _groupFilter = v),
          ),
          const SizedBox(height: 12),
          if (filtered.isNotEmpty)
            p.generateSection(
              items: [
                for (final item in filtered)
                  if (item is Map)
                    fl.ListItem.open(
                      title: Text('${item['name'] ?? ''}'),
                      trailing: Text('${item['license'] ?? item['spdx'] ?? ''}'),
                      builder: (_) => _LicenseDetailSubPage(
                        item: Map<String, dynamic>.from(item),
                      ),
                    ),
              ],
            ),
        ],
      ),
    );
  }
}

class _LicenseDetailSubPage extends StatelessWidget {
  const _LicenseDetailSubPage({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final text =
        '${item['licenseText'] ?? item['description'] ?? item['license'] ?? ''}';
    return fl.Scaffold(
      title: '${item['name'] ?? ''}',
      body: ListView(
        padding: fl.pageListPadding(context).add(const EdgeInsets.only(top: 18)),
        children: [
          p.Card(
            inert: true,
            padding: const EdgeInsets.all(16),
            child: p.SelectableText(text),
          ),
        ],
      ),
    );
  }
}
