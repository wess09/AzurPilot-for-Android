import 'l10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as p;

import 'host.dart';
import 'press_buttons.dart';

/// 输入框退场后才返回，让调用方安全释放控制器。
/// Waits for editor fields to unmount before callers dispose their controllers.
Future<T?> showEditorDialog<T>({
  required BuildContext context,
  required Widget child,
}) async {
  ModalRoute<dynamic>? route;
  final result = await p.showFloatingDialog<T>(
    context: context,
    child: Builder(
      builder: (dialogContext) {
        route = ModalRoute.of(dialogContext);
        return child;
      },
    ),
  );
  await route?.completed;
  return result;
}

/// 页面标准容器：统一采用 `prism_ui` 排版与滚动布局。
class Sheet extends StatelessWidget {
  const Sheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.leading,
    this.trailing,
    this.includeDockInset = true,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final Widget? leading;
  final Widget? trailing;
  final bool includeDockInset;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 840;
    final topPad = MediaQuery.paddingOf(context).top + 16;
    final bottomPad = includeDockInset && compact
        ? p.NavigationDock.insetOf(context) + 12
        : 28.0;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(16, topPad, 16, bottomPad),
          itemCount: children.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: p.AppTextStyle.title1.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: p.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: children[index - 1],
            );
          },
        ),
      ),
    );
  }
}

/// 顶栏图标按钮：直接使用 `prism_ui` `IconButton`。
class CircleAction extends StatelessWidget {
  const CircleAction({
    super.key,
    required this.icon,
    required this.onPressed,
    this.color,
    this.backgroundColor,
    this.size = 38,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? backgroundColor;
  final double size;

  @override
  Widget build(BuildContext context) => AppIconButton(
    onPressed: onPressed,
    iconSize: size * 0.52,
    icon: Icon(icon, color: color),
  );
}

/// 卡片容器：直接使用 `prism_ui` `Card`。
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.all(18),
  });

  final String title;
  final List<Widget> children;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return p.Card(
      inert: true,
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: p.AppTextStyle.headline.of(context, emphasized: true),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// 内嵌子卡片：直接使用 `prism_ui` `Card`。
class BentoTile extends StatelessWidget {
  const BentoTile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return p.Card(
      inert: onTap == null,
      onPressed: onTap,
      fill: cs.surfaceContainerLow,
      padding: padding,
      child: child,
    );
  }
}

/// 图标展示：直接使用主题配色图标。
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.color,
    this.foreground,
    this.size = 36,
  });

  final IconData icon;
  final Color? color;
  final Color? foreground;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return Icon(icon, size: size * 0.65, color: color ?? cs.primary);
  }
}

/// 复用开关行：直接使用 `prism_ui` `ListRow` + `Switch`。
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return p.ListRow(
      padding: const EdgeInsets.symmetric(vertical: 4),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: iconColor ?? cs.primary),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: p.AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: p.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      trailing: p.Switch(value: value, onChanged: onChanged),
    );
  }
}

/// 状态胶囊：直接使用 `prism_ui` `Chip`。
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.active = false,
    this.dot = false,
    this.tone,
  });

  final String label;
  final bool active;
  final bool dot;
  final Color? tone;

  @override
  Widget build(BuildContext context) => p.Chip(label: label, selected: active);
}

/// 标准 Host 命令按钮。
Widget action(
  Host host,
  String title,
  String command, [
  Map<String, dynamic> args = const {},
]) => AppFilledButton(
  onPressed: host.state['busy'] == true
      ? null
      : () => host.command(command, args),
  child: Text(title),
);

String formatBytes(num bytes) {
  final value = bytes.isFinite && bytes > 0 ? bytes.toDouble() : 0.0;
  if (value >= 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  if (value >= 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (value >= 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  return '${value.toInt()} B';
}

Future<void> copyTextToClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// Mirror酱 CDK 输入弹窗：输入框下面直接给出去哪儿领取的提示与入口。
/// CDK prompt that keeps the place to get one right under the field.
class CdkDialog extends StatefulWidget {
  const CdkDialog({
    super.key,
    required this.title,
    required this.tip,
    required this.getLabel,
    required this.onGet,
    this.hintText,
    this.cancelLabel,
    this.submitLabel,
  });

  final String title;

  /// 没有 CDK 时显示的说明文字。 / Shown under the field when no CDK is set.
  final String tip;
  final String getLabel;
  final VoidCallback onGet;
  final String? hintText;
  /// 缺省时按界面语言取「取消/保存」。/ Falls back to localized Cancel/Save when null.
  final String? cancelLabel;
  final String? submitLabel;

  @override
  State<CdkDialog> createState() => _CdkDialogState();
}

class _CdkDialogState extends State<CdkDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return p.AlertDialog(
      title: widget.title,
      hasFields: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          p.SecretTextFormField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: p.InputDecoration(hintText: widget.hintText),
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(widget.tip),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: p.TextButton(
              onPressed: widget.onGet,
              child: Text(widget.getLabel),
            ),
          ),
        ],
      ),
      actions: [
        p.TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel ?? AppLocalizations.of(context).cancel),
        ),
        p.TextButton(
          onPressed: _submit,
          child: Text(widget.submitLabel ?? AppLocalizations.of(context).save),
        ),
      ],
    );
  }
}
