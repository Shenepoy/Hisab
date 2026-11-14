import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the given coordinates in the platform maps app (or Google Maps on web).
Future<bool> openInExternalMaps({
  required double latitude,
  required double longitude,
  String? label,
}) async {
  final lat = latitude.toString();
  final lng = longitude.toString();
  final query = label?.trim().isNotEmpty == true
      ? Uri.encodeComponent(label!.trim())
      : '$lat,$lng';
  final uri = switch (defaultTargetPlatform) {
    TargetPlatform.android => Uri.parse('geo:$lat,$lng?q=$lat,$lng($query)'),
    TargetPlatform.iOS => Uri.parse(
      'https://maps.apple.com/?ll=$lat,$lng&q=$query',
    ),
    _ => Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
  };
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
