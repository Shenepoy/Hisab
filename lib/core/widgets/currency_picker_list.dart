import 'package:currency_picker/currency_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

/// In-app currency list for the picker bottom sheet.
///
/// - Sorts all lists alphabetically by currency code.
/// - Favourites at top; rest list excludes favourites (no duplicates).
/// - When searching, shows only matching currencies (no favourites section).
/// - Excludes certain currencies from the list (e.g. ILS, AED).
class AppCurrencyPickerList extends StatefulWidget {
  /// Currency codes to hide from the picker (e.g. ['ILS', 'AED']).
  static const excludedCurrencyCodes = {'ILS', 'AED'};
  const AppCurrencyPickerList({
    super.key,
    required this.onSelect,
    this.favorite,
    this.currencyFilter,
    this.showSearchField = true,
    this.showFlag = true,
    this.showCurrencyCode = true,
    this.showCurrencyName = true,
  }) : assert(
         showCurrencyCode || showCurrencyName,
         'showCurrencyCode and showCurrencyName cannot be both false',
       );

  final ValueChanged<Currency> onSelect;
  final List<String>? favorite;
  final List<String>? currencyFilter;
  final bool showSearchField;
  final bool showFlag;
  final bool showCurrencyCode;
  final bool showCurrencyName;

  @override
  State<AppCurrencyPickerList> createState() => _AppCurrencyPickerListState();
}

class _AppCurrencyPickerListState extends State<AppCurrencyPickerList> {
  final CurrencyService _currencyService = CurrencyService();
  final TextEditingController _searchController = TextEditingController();

  late List<Currency> _fullList;
  late List<Currency> _favoritesList;
  late List<Currency> _restList;

  static int _compareByCode(Currency a, Currency b) => a.code.compareTo(b.code);

  @override
  void initState() {
    super.initState();
    _buildLists();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _buildLists() {
    List<Currency> list = _currencyService.getAll();
    list = list
        .where(
          (c) => !AppCurrencyPickerList.excludedCurrencyCodes.contains(c.code),
        )
        .toList();

    if (widget.currencyFilter != null) {
      final codes = widget.currencyFilter!
          .map((e) => e.trim().toUpperCase())
          .where((e) => e.isNotEmpty)
          .toSet();
      list = list.where((c) => codes.contains(c.code)).toList();
    }

    list = List<Currency>.from(list)..sort(_compareByCode);
    _fullList = list;

    final orderedFavoriteCodes =
        widget.favorite != null && widget.favorite!.isNotEmpty
        ? widget.favorite!
              .map((e) => e.trim().toUpperCase())
              .where((e) => e.isNotEmpty)
              .toList()
        : <String>[];
    final favoriteCodes = orderedFavoriteCodes.toSet();

    // Preserve user settings order for favourites (no alphabetical sort).
    final codeToCurrency = {for (final c in list) c.code: c};
    _favoritesList = orderedFavoriteCodes
        .where((code) => codeToCurrency.containsKey(code))
        .map((code) => codeToCurrency[code]!)
        .toList();

    _restList =
        favoriteCodes.isEmpty
              ? list
              : list.where((c) => !favoriteCodes.contains(c.code)).toList()
          ..sort(_compareByCode);
  }

  List<Currency> _searchResults(String query) {
    if (query.isEmpty) return _fullList;
    final q = query.toLowerCase();
    return _fullList
        .where(
          (c) =>
              c.code.toLowerCase().contains(q) ||
              c.name.toLowerCase().contains(q),
        )
        .toList()
      ..sort(_compareByCode);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim();
    final isSearching = query.isNotEmpty;
    final searchList = isSearching ? _searchResults(query) : <Currency>[];

    return Column(
      children: <Widget>[
        const SizedBox(height: 12),
        if (widget.showSearchField)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'search'.tr(),
                hintText: 'search'.tr(),
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.2,
                    ),
                  ),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        Expanded(
          child: ListView(
            // The sheet host owns safe-area insets. An implicit ListView
            // padding would reapply the screen's top inset between the search
            // field and the first currency row.
            padding: EdgeInsets.zero,
            children: [
              if (isSearching) ...[
                ...searchList.map((currency) => _listRow(context, currency)),
              ] else ...[
                if (_favoritesList.isNotEmpty) ...[
                  ..._favoritesList.map((c) => _listRow(context, c)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20.0),
                    child: Divider(thickness: 1),
                  ),
                ],
                ..._restList.map((c) => _listRow(context, c)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _listRow(BuildContext context, Currency currency) {
    return AppCurrencyListRow(
      currency: currency,
      showFlag: widget.showFlag,
      showCurrencyCode: widget.showCurrencyCode,
      showCurrencyName: widget.showCurrencyName,
      onTap: () {
        widget.onSelect(currency);
        final navigator = Navigator.of(context, rootNavigator: true);
        if (navigator.canPop()) navigator.pop();
      },
    );
  }
}

/// Currency row shared by pickers and custom currency editors.
class AppCurrencyListRow extends StatelessWidget {
  const AppCurrencyListRow({
    super.key,
    required this.currency,
    this.onTap,
    this.trailing,
    this.showFlag = true,
    this.showCurrencyCode = true,
    this.showCurrencyName = true,
  }) : assert(showCurrencyCode || showCurrencyName);

  static const _rowHorizontalPadding = 16.0;
  static const _symbolHorizontalPadding = 16.0;
  static const _leadingGap = 16.0;
  static const _flagSize = 28.0;
  static const _symbolMaxWidth = 80.0;

  final Currency currency;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showFlag;
  final bool showCurrencyCode;
  final bool showCurrencyName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleMedium;
    final subtitleStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 9,
        horizontal: _rowHorizontalPadding,
      ),
      child: Row(
        children: [
          if (showFlag) ...[_flag(context), const SizedBox(width: _leadingGap)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showCurrencyCode)
                  Text(
                    currency.code,
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (showCurrencyName)
                  Text(
                    currency.name,
                    style: showCurrencyCode
                        ? (subtitleStyle ?? titleStyle)
                        : titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _symbolHorizontalPadding,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _symbolMaxWidth),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  currency.symbol,
                  maxLines: 1,
                  softWrap: false,
                  style: titleStyle?.copyWith(height: 1.0),
                ),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: onTap == null
          ? row
          : InkWell(canRequestFocus: false, onTap: onTap, child: row),
    );
  }

  Widget _flag(BuildContext context) {
    final child = (currency.flag != null && !currency.isFlagImage)
        ? Text(
            CurrencyUtils.currencyToEmoji(currency),
            style: Theme.of(context).textTheme.headlineSmall,
            maxLines: 1,
          )
        : const SizedBox.shrink();
    return SizedBox(
      width: _flagSize,
      height: _flagSize,
      child: FittedBox(fit: BoxFit.contain, child: child),
    );
  }
}
