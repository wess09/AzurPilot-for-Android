import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as p;
import 'package:prism_ui/shapes/shapes.dart';

/// 对齐 FlClash `DashboardColors`，全部取自 `prism_ui` `SurfaceLevel` 与 `ColorScheme`。
class DashColors {
  const DashColors._({
    required this.page,
    required this.card,
    required this.tone,
    required this.tone2,
    required this.ok,
    required this.okContainer,
    required this.onOkContainer,
    required this.warnContainer,
    required this.onWarnContainer,
  });

  factory DashColors.of(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return DashColors._(
      page: p.SurfaceLevel.page.colorOf(cs),
      card: p.SurfaceLevel.card.colorOf(cs),
      tone: p.SurfaceLevel.block.colorOf(cs),
      tone2: p.SurfaceLevel.inset.colorOf(cs),
      ok: cs.success,
      okContainer: cs.successContainer,
      onOkContainer: cs.onSuccessContainer,
      warnContainer: cs.warningContainer,
      onWarnContainer: cs.onWarningContainer,
    );
  }

  final Color page;
  final Color card;
  final Color tone;
  final Color tone2;
  final Color ok;
  final Color okContainer;
  final Color onOkContainer;
  final Color warnContainer;
  final Color onWarnContainer;
}

/// 对齐 FlClash `DashboardShadows.e1`。
abstract final class DashShadows {
  static List<BoxShadow> e1(BuildContext context) =>
      p.Theme.of(context).colorScheme.brightness == Brightness.dark
      ? _e1Dark
      : _e1Light;

  static BoxShadow _shadow(
    int alpha,
    double y,
    double cssBlur, [
    double spread = 0,
  ]) => BoxShadow(
    color: Color.fromARGB(alpha, 0, 0, 0),
    offset: Offset(0, y),
    blurRadius: cssBlur <= 1 ? 0 : (cssBlur / 2 - 0.5) / 0.57735,
    spreadRadius: spread,
  );

  static final _e1Light = [
    _shadow(0x0D, 0.5, 1),
    _shadow(0x0A, 2, 6),
    _shadow(0x17, 12, 32, -6),
  ];

  static final _e1Dark = [
    _shadow(0x80, 1, 2),
    _shadow(0x8C, 10, 28, -6),
  ];
}

/// 对齐 FlClash `DashboardCard`（`AppShape.all(34)` 超椭圆 + `e1` 阴影 + `SurfaceLevel.card`）。
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.child,
    this.padding,
    this.clipBehavior = Clip.none,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Clip clipBehavior;
  final VoidCallback? onTap;

  static const double mobileRadius = 34.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 840;
    final compact = !wide && size.width >= 600 && size.width > size.height;
    final shape = p.AppShape.all(wide || compact ? 32 : mobileRadius);
    final insets = EdgeInsets.symmetric(
      horizontal: wide ? 24 : 20,
      vertical: wide ? 20 : (compact ? 16 : 18),
    );
    final color = DashColors.of(context).card;
    final content = Padding(padding: padding ?? insets, child: child);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: shape,
        shadows: DashShadows.e1(context),
      ),
      child: ClipPath(
        clipBehavior: clipBehavior,
        clipper: ShapeBorderClipper(
          shape: shape,
          textDirection: Directionality.of(context),
        ),
        child: onTap == null
            ? content
            : p.PressSurface(
                fill: const Color(0x00000000),
                shape: shape,
                onPressed: onTap,
                childFills: true,
                child: content,
              ),
      ),
    );
  }
}

/// 对齐 FlClash `DashboardBlock`（卡片内次级色块，如开关行、指标子块）。
class DashBlock extends StatelessWidget {
  const DashBlock({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.radius = 20.0,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = p.AppShape.all(radius);
    final fill = DashColors.of(context).tone;
    final content = Padding(padding: padding, child: child);
    if (onTap == null) {
      return DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: shape),
        child: content,
      );
    }
    return p.PressSurface(
      fill: fill,
      shape: shape,
      onPressed: onTap,
      childFills: true,
      child: content,
    );
  }
}

/// 对齐 FlClash `DashboardCardHeader`。
class DashHeader extends StatelessWidget {
  const DashHeader({
    super.key,
    this.icon,
    required this.title,
    this.leading = const [],
    this.trailing = const [],
  });

  final IconData? icon;
  final String title;
  final List<Widget> leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 17, color: cs.onSurfaceVariant),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: p.AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                ),
                for (final w in leading) ...[const SizedBox(width: 8), w],
              ],
            ),
          ),
          for (final w in trailing) ...[const SizedBox(width: 8), w],
        ],
      ),
    );
  }
}

enum DashChipTone { idle, ok, warn }

/// 对齐 FlClash `DashboardChip`（24px 紧凑胶囊 + 可选 6px 圆点）。
class DashChip extends StatelessWidget {
  const DashChip({
    super.key,
    required this.label,
    this.tone = DashChipTone.idle,
    this.dot = false,
  });

  final String label;
  final DashChipTone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    final (bg, fg) = switch (tone) {
      DashChipTone.idle => (colors.tone, cs.onSurfaceVariant),
      DashChipTone.ok => (colors.okContainer, colors.onOkContainer),
      DashChipTone.warn => (colors.warnContainer, colors.onWarnContainer),
    };
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: ShapeDecoration(color: bg, shape: p.AppShape.full),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p.AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(color: fg, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

final _shapePaths = Expando<Path>();

Path _pathOf(RoundedPolygon shape) => _shapePaths[shape] ??= shape.toPath();

/// 对齐 FlClash `ShapeBadge`：直接使用 `prism_ui/shapes/shapes.dart` 的 `MaterialShapes`。
class ShapeBadge extends StatelessWidget {
  const ShapeBadge({
    super.key,
    required this.shape,
    required this.color,
    required this.size,
    this.rotation = 0,
    this.child,
  });

  final RoundedPolygon shape;
  final Color color;
  final double size;
  final double rotation;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _UnitShapePainter(
      path: _pathOf(shape),
      color: color,
      rotation: rotation,
    ),
    child: SizedBox.square(
      dimension: size,
      child: child == null ? null : Center(child: child),
    ),
  );
}

/// 对齐 FlClash `_StartToggle`：使用 `prism_ui` `Morph(circle -> cookie12Sided)` 变形按钮。
class MorphToggleButton extends StatelessWidget {
  const MorphToggleButton({
    super.key,
    required this.active,
    required this.onTap,
    required this.icon,
    this.size = 86,
  });

  final bool active;
  final VoidCallback? onTap;
  final IconData icon;
  final double size;

  static final _morph = Morph(
    MaterialShapes.circle,
    MaterialShapes.cookie12Sided,
  );

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final color = onTap == null
        ? cs.primary.withValues(alpha: 0.45)
        : cs.primary;
    return p.PressRegion(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: active ? 1.0 : 0.0),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        builder: (context, progress, child) => CustomPaint(
          painter: _UnitShapePainter(
            path: _morph.toPath(progress: progress.clamp(0.0, 1.0)),
            color: color,
            rotation: progress * 0.52,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Icon(icon, size: size * 0.36, color: cs.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitShapePainter extends CustomPainter {
  const _UnitShapePainter({
    required this.path,
    required this.color,
    this.rotation = 0,
  });

  final Path path;
  final Color color;
  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(rotation)
      ..scale(size.width, size.height)
      ..translate(-0.5, -0.5)
      ..drawPath(path, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(_UnitShapePainter old) =>
      old.path != path || old.color != color || old.rotation != rotation;
}

/// 对齐 FlClash `DashboardSwitchRow`：左侧 `MaterialShapes.cookie6Sided` 图标 + 标题/副标题 + `prism_ui` `Switch`。
class DashSwitchRow extends StatelessWidget {
  const DashSwitchRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = p.Theme.of(context).colorScheme;
    final colors = DashColors.of(context);
    return DashBlock(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Row(
        children: [
          ShapeBadge(
            shape: value ? MaterialShapes.cookie6Sided : MaterialShapes.circle,
            color: value ? cs.primary : colors.tone2,
            size: 38,
            child: Icon(
              icon,
              size: 19,
              color: value ? cs.onPrimary : cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: p.AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: p.AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: p.Switch.trackWidth,
            height: p.Switch.trackHeight,
            child: OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: p.Switch(value: value, onChanged: onChanged),
            ),
          ),
        ],
      ),
    );
  }
}
