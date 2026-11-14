/// Rechecks for updates when the app returns to the foreground.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_update_providers.dart';

class AppUpdateHost extends ConsumerStatefulWidget {
  const AppUpdateHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateHost> createState() => _AppUpdateHostState();
}

class _AppUpdateHostState extends ConsumerState<AppUpdateHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final controller = ref.read(appUpdateControllerProvider.notifier);
    unawaited(controller.onAppResumed());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
