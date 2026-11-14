/// How an expense location was captured.
enum ExpenseLocationSource { manual, device, scanner }

/// Structured location attached to an expense (lat/lng plus optional address).
class ExpenseLocation {
  final double latitude;
  final double longitude;
  final String? address;
  final ExpenseLocationSource source;

  const ExpenseLocation({
    required this.latitude,
    required this.longitude,
    this.address,
    this.source = ExpenseLocationSource.manual,
  });

  /// Address when present, otherwise formatted coordinates.
  String get label {
    final trimmed = address?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return formatCoordinates(latitude, longitude);
  }

  static String formatCoordinates(double latitude, double longitude) =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
    'source': source.name,
  };

  factory ExpenseLocation.fromJson(Map<String, dynamic> json) {
    return ExpenseLocation(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      address: json['address'] as String?,
      source: ExpenseLocationSource.values.firstWhere(
        (e) => e.name == json['source'],
        orElse: () => ExpenseLocationSource.manual,
      ),
    );
  }

  /// Builds a location when both coordinates are present.
  static ExpenseLocation? fromColumns({
    required dynamic latitude,
    required dynamic longitude,
    String? address,
    String? source,
  }) {
    if (latitude == null || longitude == null) return null;
    if (latitude is! num || longitude is! num) return null;
    return ExpenseLocation(
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
      address: address,
      source: ExpenseLocationSource.values.firstWhere(
        (e) => e.name == source,
        orElse: () => ExpenseLocationSource.manual,
      ),
    );
  }

  ExpenseLocation copyWith({
    double? latitude,
    double? longitude,
    String? address,
    ExpenseLocationSource? source,
    bool clearAddress = false,
  }) {
    return ExpenseLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: clearAddress ? null : (address ?? this.address),
      source: source ?? this.source,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpenseLocation &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.address == address &&
        other.source == source;
  }

  @override
  int get hashCode => Object.hash(latitude, longitude, address, source);
}
