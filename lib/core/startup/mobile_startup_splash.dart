import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/hisab_logo_loader.dart';
import 'startup_signal.dart';

/// Keeps the native launch mark in place until the first page has its content
/// and the logo has finished a loop. Leaving earlier shows the page's own
/// smaller loader, which reads as the logo shrinking and jumping. After a loop
/// the logo rests, so a page that is ready a moment later opens right away.
///
/// On the web the HTML shell owns the logo, so this only reports readiness.
class MobileStartupSplash extends StatefulWidget {
  const MobileStartupSplash({super.key, this.child, this.onReady});

  /// How long a page may keep loading before it is shown with its own loader.
  static const contentTimeout = Duration(seconds: 4);

  /// How long the logo rests before it plays another loop.
  static const _rest = Duration(seconds: 1);

  final Widget? child;

  /// Called once the first page is built, while the logo may still be up.
  final VoidCallback? onReady;

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Called from the localized MaterialApp builder. The child is already
  /// mounted behind the splash, including its original router and providers.
  static void pageBuilt(BuildContext context) {
    context.findAncestorStateOfType<_MobileStartupSplashState>()
      ?.._onPageBuilt()
      .._useBrightness(Theme.of(context).brightness);
  }

  @override
  State<MobileStartupSplash> createState() => _MobileStartupSplashState();
}

class _MobileStartupSplashState extends State<MobileStartupSplash> {
  final _page = GlobalKey();
  bool _waiting = true;
  bool _pageBuilt = false;
  bool _resting = false;
  Brightness? _brightness;
  Timer? _timeout;
  Timer? _poll;
  Timer? _restTimer;

  void _useBrightness(Brightness brightness) {
    if (_brightness == brightness) return;
    _brightness = brightness;
    // Called while the app builds, so the bar icons follow a frame later.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _onPageBuilt() {
    if (_pageBuilt) return;
    _pageBuilt = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onReady?.call();
      _timeout = Timer(MobileStartupSplash.contentTimeout, _reveal);
      final logoLoops =
          MobileStartupSplash.isSupported &&
          !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
      _poll = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if ((_resting || !logoLoops) && !_pageIsLoading) _reveal();
      });
    });
  }

  void _onLoop() {
    if (_timeout != null && !_pageIsLoading) return _reveal();
    setState(() => _resting = true);
    _restTimer = Timer(MobileStartupSplash._rest, () {
      if (mounted) setState(() => _resting = false);
    });
  }

  void _reveal() {
    if (!mounted || !_waiting) return;
    _timeout?.cancel();
    _poll?.cancel();
    _restTimer?.cancel();
    setState(() => _waiting = false);
    signalStartupContentReady();
  }

  /// Whether a page-sized logo loader is showing behind the splash.
  bool get _pageIsLoading {
    var loading = false;
    void visit(Element element) {
      if (loading) return;
      final widget = element.widget;
      if (widget is HisabLogoLoader && widget.size >= 36) {
        loading = true;
      } else if (widget is Offstage && widget.offstage ||
          widget is TickerMode && !widget.enabled) {
        // Hidden tabs and covered routes do not hold up the visible page.
      } else {
        element.visitChildren(visit);
      }
    }

    _page.currentContext?.visitChildElements(visit);
    return loading;
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _poll?.cancel();
    _restTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final arabic =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar';
    final showLogo = _waiting && !kIsWeb;
    final page = _brightness;
    final content = Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(
          key: _page,
          excluding: showLogo,
          child: widget.child ?? const SizedBox.shrink(),
        ),
        if (showLogo)
          Directionality(
            textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: _barStyle(Brightness.dark),
              child: ColoredBox(
                color: const Color(0xFF000000),
                child: Center(
                  child: HisabLogoLoader(
                    size: 64,
                    semanticsLabel: arabic ? 'جارٍ التحميل…' : 'Loading…',
                    onLoop: _onLoop,
                    resting: _resting,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // The system keeps the logo's light bar icons until something replaces
    // them, and not every page has an app bar that does.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _barStyle(page ?? Brightness.dark),
      child: content,
    );
  }

  /// Status bar only, so the navigation bar keeps its own look.
  static SystemUiOverlayStyle _barStyle(Brightness background) =>
      SystemUiOverlayStyle(
        statusBarBrightness: background,
        statusBarIconBrightness: background == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      );
}
