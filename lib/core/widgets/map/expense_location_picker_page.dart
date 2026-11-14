import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:safaeh/safaeh.dart';

import '../../../domain/expense_location.dart';
import '../../services/location_service.dart';
import '../../services/permission_service.dart';
import '../../theme/theme_config.dart';
import '../toast.dart';
import 'expense_pin_marker.dart';
import 'hisab_tile_layer.dart';

/// Default camera when no location or device fix is available (Riyadh).
const kDefaultMapCenter = LatLng(24.7136, 46.6753);

/// Full-screen map picker. Returns an [ExpenseLocation] when confirmed.
class ExpenseLocationPickerPage extends ConsumerStatefulWidget {
  final ExpenseLocation? initial;
  final bool readOnly;

  const ExpenseLocationPickerPage({
    super.key,
    this.initial,
    this.readOnly = false,
  });

  @override
  ConsumerState<ExpenseLocationPickerPage> createState() =>
      _ExpenseLocationPickerPageState();
}

class _ExpenseLocationPickerPageState
    extends ConsumerState<ExpenseLocationPickerPage> {
  static const _mapInteractionFlags =
      InteractiveFlag.drag |
      InteractiveFlag.flingAnimation |
      InteractiveFlag.pinchMove |
      InteractiveFlag.pinchZoom |
      InteractiveFlag.scrollWheelZoom |
      InteractiveFlag.doubleTapZoom;

  final _mapController = MapController();
  final _searchController = TextEditingController();
  late LatLng _center;
  String? _address;
  String? _searchError;
  bool _geocoding = false;
  bool _pinRaised = false;
  bool _usingDefault = false;
  bool _locating = false;
  bool _searching = false;
  Timer? _geocodeDebounce;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      _center = LatLng(initial.latitude, initial.longitude);
      _address = initial.address;
      if (initial.address?.trim().isNotEmpty == true) {
        _searchController.text = initial.address!;
      }
    } else {
      _center = kDefaultMapCenter;
      _usingDefault = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initial == null) {
        _jumpToDevice(silent: true);
      } else {
        _scheduleGeocode();
      }
    });
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onMapEvent(MapEvent event) {
    if (widget.readOnly) return;
    if (event is MapEventMove) {
      if (!_pinRaised) setState(() => _pinRaised = true);
    }
    if (event is MapEventMoveEnd) {
      _center = event.camera.center;
      setState(() {
        _pinRaised = false;
        _usingDefault = false;
      });
      _scheduleGeocode();
    }
  }

  void _scheduleGeocode() {
    _geocodeDebounce?.cancel();
    setState(() => _geocoding = true);
    _geocodeDebounce = Timer(const Duration(milliseconds: 600), () async {
      final address = await ref
          .read(locationServiceProvider)
          .reverseGeocode(_center.latitude, _center.longitude);
      if (!mounted) return;
      setState(() {
        _address = address;
        _geocoding = false;
      });
    });
  }

  Future<void> _searchLocation() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _searching) return;

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final location = await ref
        .read(locationServiceProvider)
        .resolveQuery(query);
    if (!mounted) return;

    if (location == null) {
      setState(() {
        _searching = false;
        _searchError = 'expense_location_search_not_found'.tr();
      });
      return;
    }

    final point = LatLng(location.latitude, location.longitude);
    _center = point;
    _address = location.address;
    _usingDefault = false;
    _searchController.text = location.address?.trim().isNotEmpty == true
        ? location.address!
        : query;
    _searchController.selection = TextSelection.collapsed(
      offset: _searchController.text.length,
    );
    setState(() {
      _searching = false;
      _searchError = null;
    });
    _mapController.move(point, 15);
  }

  Future<void> _jumpToDevice({bool silent = false}) async {
    if (_locating) return;
    setState(() => _locating = true);
    if (!silent) {
      final granted = await PermissionService.requestForegroundLocation(
        context,
      );
      if (!granted) {
        if (mounted) {
          setState(() => _locating = false);
          context.showToast('expense_location_permission_denied'.tr());
        }
        return;
      }
    }
    final loc = await ref.read(locationServiceProvider).currentLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (loc == null) {
      if (!silent) {
        context.showToast('expense_location_permission_denied'.tr());
      }
      return;
    }
    _center = LatLng(loc.latitude, loc.longitude);
    _address = loc.address;
    _usingDefault = false;
    _mapController.move(_center, 15);
    setState(() {});
  }

  void _confirm() {
    Navigator.of(context).pop(
      ExpenseLocation(
        latitude: _center.latitude,
        longitude: _center.longitude,
        address: _address,
        source:
            widget.initial?.source == ExpenseLocationSource.scanner &&
                widget.initial != null &&
                widget.initial!.latitude == _center.latitude &&
                widget.initial!.longitude == _center.longitude
            ? ExpenseLocationSource.scanner
            : ExpenseLocationSource.manual,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.readOnly
              ? 'expense_location'.tr()
              : 'expense_location_pick_on_map'.tr(),
        ),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: widget.initial == null ? 11 : 15,
              onMapEvent: _onMapEvent,
              interactionOptions: const InteractionOptions(
                flags: _mapInteractionFlags,
              ),
            ),
            children: [
              const HisabTileLayer(),
              if (widget.readOnly)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _center,
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      child: const ExpensePinMarker(selected: true),
                    ),
                  ],
                ),
              const HisabMapAttribution(),
            ],
          ),
          if (!widget.readOnly)
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                color: colorScheme.surface,
                elevation: 4,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchLocation(),
                      onChanged: (_) {
                        if (_searchError != null) {
                          setState(() => _searchError = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'expense_location_search_hint'.tr(),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : IconButton(
                                onPressed: _searchLocation,
                                tooltip: 'expense_location_search'.tr(),
                                icon: const Icon(Icons.arrow_forward),
                              ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                    if (_searchError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _searchError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.error,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (!widget.readOnly)
            IgnorePointer(
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  transform: Matrix4.translationValues(
                    0,
                    _pinRaised ? -12 : 0,
                    0,
                  ),
                  child: const ExpensePinMarker(selected: true),
                ),
              ),
            ),
          if (_usingDefault && !widget.readOnly)
            Positioned(
              top: 76,
              left: 16,
              right: 16,
              child: Material(
                color: colorScheme.inverseSurface,
                borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    'expense_location_jump_hint'.tr(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onInverseSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
            child: DecoratedBox(
              decoration: SafaehAccentSurfaces.flatPanel(colorScheme).copyWith(
                borderRadius: BorderRadius.circular(ThemeConfig.radiusXL),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _geocoding
                              ? Row(
                                  children: [
                                    const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text('expense_location_locating'.tr()),
                                  ],
                                )
                              : Text(
                                  _address?.trim().isNotEmpty == true
                                      ? _address!
                                      : ExpenseLocation.formatCoordinates(
                                          _center.latitude,
                                          _center.longitude,
                                        ),
                                  style: theme.textTheme.titleSmall,
                                ),
                        ),
                        if (!widget.readOnly)
                          FloatingActionButton.small(
                            onPressed: _locating ? null : () => _jumpToDevice(),
                            tooltip: 'expense_location_my_location'.tr(),
                            child: _locating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ExpenseLocation.formatCoordinates(
                        _center.latitude,
                        _center.longitude,
                      ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!widget.readOnly) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _confirm,
                        child: Text('expense_location_use_this'.tr()),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
