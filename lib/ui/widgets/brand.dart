import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/app_colors.dart';
import '../../l10n/app_localizations.dart';

/// Full Sweet Whisk by Laura badge. Used on splash/About and settings only.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 120, this.radius});

  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? size * 0.18;
    return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: SvgPicture.asset(
        'assets/brand/logo.svg',
        width: size,
        height: size,
        semanticsLabel: '${context.tr('app_name')} ${context.tr('app_tagline')}',
      ),
    );
  }
}

/// Whisk-and-heart emblem derived from the logo, for empty states and
/// decorative moments.
class BrandEmblem extends StatelessWidget {
  const BrandEmblem({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/brand/emblem.svg',
      width: size,
      height: size,
    );
  }
}

/// Wordmark used in headers and the About card.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.align = CrossAxisAlignment.center});

  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.tr('app_name'),
          style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                fontSize: 28,
                letterSpacing: -0.2,
              ),
        ),
        const SizedBox(height: 2),
        DottedText(l10n.tr('app_tagline')),
      ],
    );
  }
}

class DottedText extends StatelessWidget {
  const DottedText(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.7,
        color: color ?? AppColors.sageDark,
      ),
    );
  }
}
