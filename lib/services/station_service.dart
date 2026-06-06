import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:geolocator/geolocator.dart';
import '../classes/station.dart';

/// Station data provider loaded from JSON assets.
class StationService {
  static bool _initialized = false;
  static final List<Station> _allStations = [];

  /// Loads stations from the JSON asset.
  /// Ensures it only loads once in the app's lifecycle.
  static Future<void> ensureLoaded() async {
    if (_initialized) return;

    try {
      final String raw = await rootBundle.loadString(
        'assets/data/stations.json',
      );
      final data = json.decode(raw);

      List<dynamic> jsonList = data is List ? data : [data];
      _allStations.clear();
      _allStations.addAll(
        jsonList.map((json) => Station.fromJson(json)).toList(),
      );

      _initialized = true;
    } catch (e) {
      // Fallback in case JSON is missing or corrupted
      print("Failed to load stations JSON: $e");
    }
  }

  /// Returns the cached list of all stations.
  static List<Station> getAllStations() {
    if (!_initialized) {
      throw StateError('Call await StationService.ensureLoaded() first.');
    }
    return List.unmodifiable(_allStations);
  }

  /// Takes the current location and a list of stations, returning only
  /// the stations where the current location is inside the station's radius.
  static List<Station> getStationsInRange(
    Position currentPos,
    List<Station> stations,
  ) {
    return stations.where((station) {
      double distanceInMeters = _haversineMeters(
        currentPos.latitude,
        currentPos.longitude,
        station.lat,
        station.lon,
      );

      // Check if the calculated distance is less than or equal to the station's radius
      return distanceInMeters <= station.radius;
    }).toList();
  }

  /// Calculates the distance between two geographic coordinates in meters
  /// using the Haversine formula.
  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double R = 6371000.0; // Earth's radius in meters
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);

    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  static double _deg2rad(double deg) => deg * math.pi / 180.0;

  // 🛡️ 新增：透過 ID 尋找特定站點
  static Station? getStationById(String id) {
    try {
      // 呼叫你現有的 getAllStations() 方法
      final List<Station> allStations = getAllStations();

      // 尋找符合 ID 的站點
      for (var station in allStations) {
        if (station.id == id) {
          return station;
        }
      }
      return null; // 找不到則回傳 null
    } catch (e) {
      debugPrint("Error finding station by ID: $e");
      return null;
    }
  }
}
