import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

/// Sticky confirmation for bulk expenses in the local-only app.
class LocalExpenseBatchAction<T> extends StatefulWidget {
  const LocalExpenseBatchAction({
    super.key,
    required this.actionLabel,
    required this.buttonKey,
    required this.body,
    required this.onSubmit,
    required this.enabled,
    this.onCompleted,
    this.failureMessage,
    this.destructive = false,
    this.cooldownSeconds = 0,
    this.bodyOwnsScroll = false,
    this.secondaryAction,
  });

  final String actionLabel;
  final Key buttonKey;
  final Widget body;
  final FutureOr<T> Function() onSubmit;
  final bool enabled, destructive;
  final int cooldownSeconds;
  final ValueChanged<T>? onCompleted;
  final String? Function(Object)? failureMessage;
  final bool bodyOwnsScroll;
  final Widget? secondaryAction;

  @override
  State<LocalExpenseBatchAction<T>> createState() =>
      _LocalExpenseBatchActionState<T>();
}

class _LocalExpenseBatchActionState<T>
    extends State<LocalExpenseBatchAction<T>> {
  bool _working = false;
  late bool _ready = widget.cooldownSeconds == 0;
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!_ready) {
      _timer = Timer(
        Duration(seconds: widget.cooldownSeconds),
        () => setState(() => _ready = true),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working || !_ready || !widget.enabled) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit();
      if (!mounted) return;
      setState(() => _working = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        final complete = widget.onCompleted;
        if (complete == null) {
          Navigator.of(context).pop<T>(result);
        } else {
          complete(result);
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = widget.failureMessage?.call(error) ?? 'generic_error'.tr();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final submit = FilledButton(
      key: widget.buttonKey,
      style: widget.destructive
          ? FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            )
          : null,
      onPressed: _ready && widget.enabled && !_working ? _submit : null,
      child: _working
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(widget.actionLabel),
    );
    final secondary = widget.secondaryAction;
    return PopScope(
      canPop: !_working,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: AbsorbPointer(
              absorbing: _working,
              child: widget.bodyOwnsScroll
                  ? widget.body
                  : SingleChildScrollView(child: widget.body),
            ),
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error, style: TextStyle(color: colors.error)),
            ),
          const SizedBox(height: 12),
          if (secondary == null)
            submit
          else
            Row(
              children: [
                ExcludeFocus(
                  excluding: _working,
                  child: IgnorePointer(ignoring: _working, child: secondary),
                ),
                const SizedBox(width: 8),
                Expanded(child: submit),
              ],
            ),
        ],
      ),
    );
  }
}
