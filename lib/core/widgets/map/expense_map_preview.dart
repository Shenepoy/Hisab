import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../domain/expense_location.dart';
import '../../theme/theme_config.dart';
import 'expense_pin_marker.dart';
import 'hisab_static_map_image.dart';
import 'hisab_tile_layer.dart';

/// Non-interactive mini-map used on the expense form and detail page.
class ExpenseMapPreview extends StatelessWidget {
  final ExpenseLocation location;
  final double height;
  final VoidCallback? onTap;
  final bool showExpandAffordance;
  final IconData pinIcon;

  const ExpenseMapPreview({
    super.key,
    required this.location,
    this.height = 140,
    this.onTap,
    this.showExpandAffordance = true,
    this.pinIcon = Icons.place,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final point = LatLng(location.latitude, location.longitude);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
        child: Ink(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(ThemeConfig.radiusL),
            child: Stack(
              fit: StackFit.expand,
              children: [
                IgnorePointer(
                  child: _ExpenseMapPreviewBackdrop(
                    location: location,
                    point: point,
                    height: height,
                    pinIcon: pinIcon,
                  ),
                ),
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: HisabMapAttribution(),
                ),
                if (showExpandAffordance)
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(
                          ThemeConfig.radiusM,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.open_in_full,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpenseMapPreviewBackdrop extends StatelessWidget {
  final ExpenseLocation location;
  final LatLng point;
  final double height;
  final IconData pinIcon;

  const _ExpenseMapPreviewBackdrop({
    required this.location,
    required this.point,
    required this.height,
    required this.pinIcon,
  });

  @override
  Widget build(BuildContext context) {
    final liveMap = _LivePreviewMap(
      point: point,
      pinIcon: pinIcon,
      includePin: true,
    );
    final config = HisabMapConfig.current;
    if (!config.usesStaticPreview) return liveMap;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final width = _staticDimension(constraints.maxWidth, dpr);
        final imageHeight = _staticDimension(height, dpr);
        final url = config.staticMapUrl(
          latitude: location.latitude,
          longitude: location.longitude,
          zoom: 15,
          width: width,
          height: imageHeight,
        );
        Widget image = HisabStaticMapImage(
          url: url,
          headers: <String, String>{
            'User-Agent': config.userAgent,
            ...config.requestHeaders,
          },
          fallbackBuilder: (_) => _LivePreviewMap(
            point: point,
            pinIcon: pinIcon,
            includePin: false,
          ),
        );
        if (Theme.of(context).brightness == Brightness.dark) {
          image = ColorFiltered(colorFilter: kHisabMapDarkInvert, child: image);
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            image,
            Center(child: ExpensePinMarker(icon: pinIcon)),
          ],
        );
      },
    );
  }

  static int _staticDimension(double logical, double dpr) {
    return math.max(1, math.min(1280, (logical * dpr).round()));
  }
}

class _LivePreviewMap extends StatelessWidget {
  final LatLng point;
  final IconData pinIcon;
  final bool includePin;

  const _LivePreviewMap({
    required this.point,
    required this.pinIcon,
    this.includePin = true,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      options: MapOptions(
        initialCenter: point,
        initialZoom: 15,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.none,
        ),
      ),
      children: [
        const HisabTileLayer(),
        if (includePin)
          MarkerLayer(
            markers: [
              Marker(
                point: point,
                width: 36,
                height: 36,
                alignment: Alignment.center,
                child: ExpensePinMarker(icon: pinIcon),
              ),
            ],
          ),
      ],
    );
  }
}
