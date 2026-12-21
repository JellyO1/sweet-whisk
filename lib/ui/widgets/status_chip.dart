import 'package:flutter/material.dart';

import '../../core/app_colors.dart';

enum BrandTone { neutral, sage, honey, terracotta, muted }

class BrandToneColors {
  const BrandToneColors(this.background, this.foreground);
  final Color background;
  final Color foreground;

  static BrandToneColors of(BrandTone tone) {
    return switch (tone) {
      BrandTone.neutral => const BrandToneColors(
          Color(0xFFF3E5CD),
          AppColors.cocoa,
        ),
      BrandTone.sage => const BrandToneColors(
          AppColors.sageLight,
          AppColors.sageDark,
        ),
      BrandTone.honey => const BrandToneColors(
          AppColors.honeyLight,
          Color(0xFF6F470B),
        ),
      BrandTone.terracotta => const BrandToneColors(
          AppColors.terracottaLight,
          AppColors.terracotta,
        ),
      BrandTone.muted => const BrandToneColors(
          Color(0xFFEFE8DC),
          AppColors.muted,
        ),
    };
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.tone = BrandTone.neutral,
    this.icon,
  });

  final String label;
  final BrandTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = BrandToneColors.of(tone);
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 9 : 7, 4, 9, 4),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13.5, color: colors.foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'DMSans',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.15,
              height: 1.25,
              color: colors.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tappable filter pill used on order, inventory and language lists.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.ivory : AppColors.cocoa;
    return Material(
      color: selected ? AppColors.cocoa : AppColors.ivory,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.cocoa : AppColors.lineStrong,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(icon == null ? 14 : 10, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'DMSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
