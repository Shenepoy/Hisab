import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:safaeh/safaeh.dart';

import 'package:hisab/core/settings/providers/settings_framework_providers.dart';
import 'package:hisab/core/settings/settings_definitions.dart';

import '../../../core/navigation/nav_back_scope.dart';
import '../../../core/navigation/route_paths.dart';
import '../../../core/widgets/toast.dart';

import '../domain/transaction_intent.dart';
import '../providers/scanner_providers.dart';
import '../services/transaction_parser.dart';

/// Lets users paste an export containing many bank notifications, inspect the
/// detected message boundaries, and add valid results to the normal review
/// queue.
class ScannerBulkImportPage extends ConsumerStatefulWidget {
  const ScannerBulkImportPage({super.key});

  @override
  ConsumerState<ScannerBulkImportPage> createState() =>
      _ScannerBulkImportPageState();
}

class _ScannerBulkImportPageState extends ConsumerState<ScannerBulkImportPage> {
  late final TextEditingController _controller;
  List<ParsedNotification> _messages = const [];
  bool _parsing = false;
  bool _importing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    final text = _controller.text;
    if (text.trim().isEmpty) {
      setState(() {
        _messages = const [];
        _error = 'scanner_bulk_import_empty'.tr();
      });
      return;
    }

    setState(() {
      _parsing = true;
      _error = null;
    });
    try {
      final settings = ref.read(hisabSettingsProvidersProvider);
      final fallbackCurrency =
          (settings?.controller.get(displayCurrencySettingDef) ?? '')
              .toString()
              .trim();
      final defaultIntent = ScannerTransactionIntent.fromStorage(
        settings?.controller.get(scannerDefaultIntentSettingDef).toString(),
      );
      final patterns = await ref.read(scannerPatternsProvider.future);
      final parsed = TransactionParser.parseBatch(
        text,
        fallbackCurrency: fallbackCurrency.isEmpty ? 'SAR' : fallbackCurrency,
        customPatterns: patterns,
        defaultIntent: defaultIntent,
      );
      if (!mounted) return;
      setState(() => _messages = parsed);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages = const [];
        _error = 'error_with_details'.tr(namedArgs: {'details': '$error'});
      });
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _import() async {
    if (_messages.isEmpty || _importing) return;
    setState(() => _importing = true);
    try {
      final count = await ref
          .read(scannerControllerProvider)
          .importPastedNotifications(_messages);
      if (!mounted) return;
      if (count == 0) {
        context.showToast('scanner_bulk_import_no_valid'.tr());
        return;
      }
      context.showSuccess(
        'scanner_bulk_import_added'.tr(args: [count.toString()]),
      );
      setState(() {
        _messages = const [];
        _controller.clear();
      });
      await context.push(RoutePaths.scannerPending);
    } catch (error) {
      if (mounted) {
        context.showError(
          'error_with_details'.tr(namedArgs: {'details': '$error'}),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final validCount = _messages
        .where(
          (message) =>
              message.result.amountCents != null &&
              message.result.amountCents != 0 &&
              message.result.skipReason == ParseSkipReason.none,
        )
        .length;

    return NavBackScope(
      parentPath: RoutePaths.scanner,
      currentPath: RoutePaths.scannerBulkImport,
      child: SafaehContentAlignedPage(
        builder: (context, contentAreaWidth) => Scaffold(
          appBar: SafaehContentAlignedAppBar.forContentArea(
            context,
            contentAreaWidth: contentAreaWidth,
            leading: const NavBackButton(parentPath: RoutePaths.scanner),
            title: Text('scanner_bulk_import_title'.tr()),
          ),
          body: SafaehContentBand(
            railAware: true,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  'scanner_bulk_import_body'.tr(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _controller,
                  minLines: 9,
                  maxLines: 18,
                  keyboardType: TextInputType.multiline,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: InputDecoration(
                    labelText: 'scanner_bulk_import_input'.tr(),
                    hintText: 'scanner_bulk_import_hint'.tr(),
                    alignLabelWithHint: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _parsing ? null : _parse,
                  icon: _parsing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                  label: Text('scanner_bulk_import_parse'.tr()),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_messages.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'scanner_bulk_import_found'.tr(
                            namedArgs: {
                              'messages': _messages.length.toString(),
                              'valid': validCount.toString(),
                            },
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'clear'.tr(),
                        onPressed: () => setState(() {
                          _messages = const [];
                          _controller.clear();
                        }),
                        icon: const Icon(Icons.clear),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var index = 0; index < _messages.length; index++)
                    _BatchMessageCard(index: index, message: _messages[index]),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: validCount == 0 || _importing ? null : _import,
                    icon: _importing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.playlist_add),
                    label: Text('scanner_bulk_import_add'.tr()),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BatchMessageCard extends StatelessWidget {
  const _BatchMessageCard({required this.index, required this.message});

  final int index;
  final ParsedNotification message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = message.result;
    final valid =
        result.amountCents != null &&
        result.amountCents != 0 &&
        result.skipReason == ParseSkipReason.none;
    final color = valid ? theme.colorScheme.primary : theme.colorScheme.error;
    final amount = result.amountCents;
    final amountLabel = amount == null
        ? 'scanner_bulk_import_no_amount'.tr()
        : '${amount < 0 ? '+' : ''}${(amount.abs() / 100).toStringAsFixed(2)} ${result.currencyCode ?? ''}'
              .trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: SafaehGlyphAvatar(
          letter: '${index + 1}',
          backgroundColor: color.withValues(alpha: 0.14),
          foregroundColor: color,
        ),
        title: Text(
          result.merchantName?.isNotEmpty == true
              ? result.merchantName!
              : amountLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          valid
              ? '$amountLabel · ${result.intent.labelKey.tr()}'
              : result.skipReason == ParseSkipReason.otp
              ? 'scanner_bulk_import_skipped_otp'.tr()
              : 'scanner_bulk_import_no_amount'.tr(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SelectableText(
              message.text,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
