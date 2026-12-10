import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:samay/core/design_tokens/app_colors.dart';
import 'package:samay/core/theme/app_palette_context.dart';

/// The provider sign-in controls used by the login and register screens:
/// logo-only 44pt discs (Apple first on Apple platforms, then Google), never
/// text buttons. The caller owns the actions; this widget only renders them
/// and dims while [busy].
class SocialAuthButtons extends StatelessWidget {
  const SocialAuthButtons({
    super.key,
    required this.busy,
    required this.onApple,
    required this.onGoogle,
    required this.appleLabel,
    required this.googleLabel,
  });

  final bool busy;
  final VoidCallback onApple;
  final VoidCallback onGoogle;
  final String appleLabel;
  final String googleLabel;

  static bool get _isApplePlatform =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Apple first on iOS (App Store guideline 4.8).
        if (_isApplePlatform) ...[
          _iconButton(
            context,
            label: appleLabel,
            onPressed: busy ? null : onApple,
            child: _appleMark(context),
          ),
          const SizedBox(width: 16),
        ],
        _iconButton(
          context,
          label: googleLabel,
          onPressed: busy ? null : onGoogle,
          child: _googleMark(context),
        ),
      ],
    );
  }

  Widget _iconButton(
    BuildContext context, {
    required String label,
    required VoidCallback? onPressed,
    required Widget child,
  }) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: Tooltip(
        message: label,
        child: SizedBox(
          width: 44,
          height: 44,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const CircleBorder(),
              foregroundColor: context.palette.foreground,
              backgroundColor: AppColors.transparent,
              overlayColor: context.palette.foreground,
            ),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: onPressed == null ? 0.4 : 1,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  /// Official Google "G" (full colour, on a white disc) at its supplied 18pt.
  Widget _googleMark(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.palette.foreground,
        shape: BoxShape.circle,
      ),
      child: Image.asset(
        'assets/icons/google.png',
        width: 18,
        height: 18,
        filterQuality: FilterQuality.high,
      ),
    );
  }

  /// Apple's logo-only artwork, masked to the HIG circular shape.
  Widget _appleMark(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.palette.foreground,
        shape: BoxShape.circle,
      ),
      child: Transform.scale(
        // The artwork canvas is 56pt and its coloured square is 44pt.
        scale: 56 / 44,
        child: SvgPicture.asset(
          'assets/icons/apple_logo_only.svg',
          width: 44,
          height: 44,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
