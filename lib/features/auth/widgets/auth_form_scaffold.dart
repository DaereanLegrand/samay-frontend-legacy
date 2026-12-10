import 'package:flutter/material.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/theme/app_palette_context.dart';
import 'package:samay/shared/widgets/v_display_text.dart';
import 'package:samay/shared/widgets/v_header_bar.dart';

/// Shared layout for the login and register screens.
///
/// The hero title is anchored at the SAME vertical position on both screens
/// (a fraction of the available height, clamped), so "iniciar sesión" and
/// "crea tu cuenta" sit at one height and the rest of the form flows below it.
/// The body scrolls, so the keyboard never clips the fields.
class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  /// Where the title sits, as a fraction of the body height. Chosen so the
  /// login hero keeps its current (approved) optical position.
  static const double _titleAnchor = 0.18;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      body: VHeaderBar(
        // As the first screen there is nothing to pop.
        showBack: Navigator.of(context).canPop(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final topGap = (constraints.maxHeight * _titleAnchor)
                .clamp(AppSpacing.xxl, 200.0)
                .toDouble();
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    0,
                    AppSpacing.screenHorizontal,
                    AppSpacing.screenHorizontal,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: topGap),
                      VDisplayText(text: title, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.xl),
                      ...children,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
