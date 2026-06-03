/// Represents a location or station where users can chat.
class Station {
  final String parentId;
  final String id;
  final String nameZh;
  final String nameEn;
  final double lat;
  final double lon;
  final int radius;
  final List<String> tags;

  Station({
    required this.parentId,
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.lat,
    required this.lon,
    required this.radius,
    required this.tags,
  });

  /// Factory constructor to create a Station from a JSON map.
  factory Station.fromJson(Map<String, dynamic> json) {
    return Station(
      parentId: json['parentId'] ?? '',
      id: json['id'] ?? '',
      nameZh: json['nameZh'] ?? '',
      nameEn: json['nameEn'] ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0.0,
      radius: json['radius'] ?? 100,
      tags: List<String>.from(json['tags'] ?? []),
    );
  }
}