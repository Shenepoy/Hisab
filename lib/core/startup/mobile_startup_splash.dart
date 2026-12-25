import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../widgets/hisab_logo_loader.dart';

/// Keeps the native launch mark in place until the localized app can paint.
class MobileStartupSplash extends StatefulWidget {
  const MobileStartupSplash({super.key, this.child, this.onReady});

  final Widget? child;
  final VoidCallback? onReady;

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Called from the localized MaterialApp builder. The child is already
  /// mounted behind the splash, including its original router and providers.
  static void pageBuilt(BuildContext context) {
    if (isSupported) {
      context.findAncestorStateOfType<_MobileStartupSplashState>()?._reveal();
    }
  }

  @override
  State<MobileStartupSplash> createState() => _MobileStartupSplashState();
}

class _MobileStartupSplashState extends State<MobileStartupSplash> {
  bool _showLogo = true;
  bool _revealScheduled = false;

  void _reveal() {
    if (_revealScheduled) return;
    _revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _showLogo = false);
      widget.onReady?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final arabic =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar';
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(
          excluding: _showLogo,
          child: widget.child ?? const SizedBox.shrink(),
        ),
        if (_showLogo)
          Directionality(
            textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
            child: ColoredBox(
              color: const Color(0xFF000000),
              child: Center(
                child: HisabLogoLoader(
                  size: 64,
                  semanticsLabel: arabic ? 'جارٍ التحميل…' : 'Loading…',
                ),
              ),
            ),
          ),
      ],
    );
  }
}
