import 'package:flutter/material.dart';
import 'package:micro_lending_app/shared/design_system/constants/sizes.dart';

/// What's behind a row while it is swiped: a tinted strip with an icon and
/// the action's name, on the side the swipe reveals. Use as a Dismissible's
/// `background` (swipe right, [alignStart] true) or `secondaryBackground`.
class SwipeActionBackground extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool alignStart;
  final BorderRadius? borderRadius;

  const SwipeActionBackground({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.alignStart = false,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final children = [
      Icon(icon, color: color, size: AppSizes.iconMd),
      const SizedBox(width: AppSizes.sm),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: color.withAlpha(38),
        borderRadius: borderRadius ?? BorderRadius.circular(AppSizes.radiusMd),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
      alignment: alignStart ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alignStart ? children : children.reversed.toList(),
      ),
    );
  }
}
