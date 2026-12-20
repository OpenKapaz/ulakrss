import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/config/app_constants.dart';

/// Displays the theme-aware UlakRSS logo asset.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.height = 56,
    this.markOnly = false,
  });

  final double height;
  final bool markOnly;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final asset = markOnly
        ? (isDark
              ? AppConstants.logoMarkDarkAsset
              : AppConstants.logoMarkLightAsset)
        : (isDark ? AppConstants.logoDarkAsset : AppConstants.logoLightAsset);

    return Image.asset(
      asset,
      height: height,
      fit: BoxFit.contain,
      semanticLabel: AppConstants.appName,
    );
  }
}
