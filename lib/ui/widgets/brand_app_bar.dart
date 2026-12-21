import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'brand.dart';

/// Header used on the five main tabs: a small letter-spaced brand eyebrow
/// above the page title in Fraunces.
AppBar brandAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  return AppBar(
    toolbarHeight: 80,
    titleSpacing: 20,
    automaticallyImplyLeading: false,
    title: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DottedText(context.l10n.tr('app_name')),
        const SizedBox(height: 3),
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'Fraunces',
            fontWeight: FontWeight.w600,
            fontSize: 29,
            height: 1.1,
            letterSpacing: -0.2,
            color: AppColors.cocoa,
          ),
        ),
      ],
    ),
    actions: actions == null
        ? null
        : [
            ...actions,
            const SizedBox(width: 8),
          ],
  );
}

/// Compact header for pushed screens such as forms and order details.
AppBar detailAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  return AppBar(
    toolbarHeight: 62,
    titleSpacing: 4,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Fraunces',
        fontWeight: FontWeight.w600,
        fontSize: 22,
        height: 1.15,
        color: AppColors.cocoa,
      ),
    ),
    actions: actions == null
        ? null
        : [
            ...actions,
            const SizedBox(width: 8),
          ],
  );
}
