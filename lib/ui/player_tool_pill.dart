import 'package:flutter/material.dart';

class PlayerToolPill extends StatelessWidget {
  const PlayerToolPill({
    super.key,
    required this.label,
    this.icon,
    this.active = true,
    this.width,
    this.foreground,
    this.onPressed,
  });

  final String label;
  final IconData? icon;
  final bool active;
  final double? width;
  final Color? foreground;
  final VoidCallback? onPressed;

  static TextStyle labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge!
          .copyWith(fontSize: 14, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final Color fg =
        foreground ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.7));
    final Color bg = active ? const Color(0x24FFFFFF) : Colors.transparent;
    final Alignment align = width == null
        ? Alignment.center
        : Alignment.centerLeft;
    final Widget text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: labelStyle(context).copyWith(color: fg),
    );
    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 6),
        ],
        if (width == null) text else Flexible(child: text),
      ],
    );
    if (onPressed == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          height: 36,
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: align,
          decoration: ShapeDecoration(shape: const StadiumBorder(), color: bg),
          child: content,
        ),
      );
    }
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size(width ?? 0, 36),
        fixedSize: Size(width ?? double.infinity, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        backgroundColor: bg,
        foregroundColor: fg,
        alignment: align,
        visualDensity: VisualDensity.standard,
      ),
      child: content,
    );
  }
}
