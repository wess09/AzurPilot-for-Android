import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as p;

/// 按下期间切换可用状态时，先释放旧 Prism 按压状态，避免构建中的通知回到父按钮。
/// Replaces Prism's pressed state when enabledness changes, avoiding reentrant builds.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.onPressed,
    required this.icon,
    this.tooltip,
    this.style,
    this.iconSize,
    this.padding,
    this.isSelected,
    this.selectedIcon,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final String? tooltip;
  final p.ButtonStyle? style;
  final double? iconSize;
  final EdgeInsetsGeometry? padding;
  final bool? isSelected;
  final Widget? selectedIcon;

  @override
  Widget build(BuildContext context) => p.IconButton(
    key: ValueKey((onPressed != null, isSelected)),
    onPressed: onPressed,
    icon: icon,
    tooltip: tooltip,
    style: style,
    iconSize: iconSize,
    padding: padding,
    isSelected: isSelected,
    selectedIcon: selectedIcon,
  );
}

class AppTextButton extends StatelessWidget {
  const AppTextButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final p.ButtonStyle? style;

  @override
  Widget build(BuildContext context) => p.TextButton(
    key: ValueKey(onPressed != null),
    onPressed: onPressed,
    style: style,
    child: child,
  );
}

class AppFilledButton extends StatelessWidget {
  const AppFilledButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final p.ButtonStyle? style;

  @override
  Widget build(BuildContext context) => p.FilledButton(
    key: ValueKey(onPressed != null),
    onPressed: onPressed,
    style: style,
    child: child,
  );
}

class AppOutlinedButton extends StatelessWidget {
  const AppOutlinedButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final p.ButtonStyle? style;

  @override
  Widget build(BuildContext context) => p.OutlinedButton(
    key: ValueKey(onPressed != null),
    onPressed: onPressed,
    style: style,
    child: child,
  );
}
