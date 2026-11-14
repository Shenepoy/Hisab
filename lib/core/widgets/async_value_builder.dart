import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:safaeh/safaeh.dart';

import 'error_content.dart';

class AsyncValueBuilder<T> extends StatelessWidget {
  final AsyncValue<T> value;
  final Widget Function(BuildContext context, T data) data;
  final Widget Function(BuildContext context, Object error, StackTrace stack)?
  error;
  final Widget Function(BuildContext context)? loading;
  final Widget Function(BuildContext context)? empty;

  /// When true, keep showing the previous [data] while a reload is in flight
  /// instead of swapping to [loading] (avoids disposing child [State]).
  final bool skipLoadingOnReload;

  const AsyncValueBuilder({
    super.key,
    required this.value,
    required this.data,
    this.error,
    this.loading,
    this.empty,
    this.skipLoadingOnReload = false,
  });

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnReload: skipLoadingOnReload,
      data: (data) {
        return SafaehAsyncBody(
          isLoading: false,
          isEmpty: data == null && empty != null,
          empty: empty,
          data: (context) => this.data(context, data),
        );
      },
      loading: () => SafaehAsyncBody(
        isLoading: true,
        loading: loading,
        data: (_) => const SizedBox.shrink(),
      ),
      error: (error, stack) => SafaehAsyncBody(
        isLoading: false,
        error: error,
        stackTrace: stack,
        errorBuilder: this.error != null
            ? (context, e, st) =>
                  this.error!(context, e, st ?? StackTrace.empty)
            : (context, e, st) => ErrorContentWidget(
                message: e.toString(),
                details: e.toString(),
                stackTrace: st,
              ),
        data: (_) => const SizedBox.shrink(),
      ),
    );
  }
}
