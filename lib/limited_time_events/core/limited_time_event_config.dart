import 'dart:convert';

enum LimitedTimeEventPhase { upcoming, active, grace, archived }

class LimitedTimeEventConfig {
  final String id;
  final String type;
  final bool enabled;
  final String nameZh;
  final String nameEn;
  final String descriptionZh;
  final String descriptionEn;
  final DateTime startAt;
  final DateTime endAt;
  final DateTime graceEndAt;
  final int priority;
  final String bannerStoragePath;
  final Map<String, dynamic> config;

  const LimitedTimeEventConfig({
    required this.id,
    required this.type,
    required this.enabled,
    required this.nameZh,
    required this.nameEn,
    required this.descriptionZh,
    required this.descriptionEn,
    required this.startAt,
    required this.endAt,
    required this.graceEndAt,
    required this.priority,
    required this.bannerStoragePath,
    required this.config,
  });

  LimitedTimeEventPhase phaseAt(DateTime now) {
    if (now.isBefore(startAt)) return LimitedTimeEventPhase.upcoming;
    if (!now.isAfter(endAt)) return LimitedTimeEventPhase.active;
    if (!now.isAfter(graceEndAt)) return LimitedTimeEventPhase.grace;
    return LimitedTimeEventPhase.archived;
  }

  factory LimitedTimeEventConfig.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final type = (json['type'] ?? '').toString().trim();
    if (id.isEmpty) throw const FormatException('Limited Time Event 缺少 id');
    if (type.isEmpty) throw FormatException('Limited Time Event $id 缺少 type');

    final startAt = _parseDate(json['startAt'], '$id.startAt');
    final endAt = _parseDate(json['endAt'], '$id.endAt');
    final graceEndAt = _parseDate(json['graceEndAt'], '$id.graceEndAt');
    if (endAt.isBefore(startAt)) {
      throw FormatException('$id 的 endAt 不可早於 startAt');
    }
    if (graceEndAt.isBefore(endAt)) {
      throw FormatException('$id 的 graceEndAt 不可早於 endAt');
    }

    return LimitedTimeEventConfig(
      id: id,
      type: type,
      enabled: json['enabled'] == true,
      nameZh: (json['nameZh'] ?? id).toString().trim(),
      nameEn: (json['nameEn'] ?? type).toString().trim(),
      descriptionZh: (json['descriptionZh'] ?? '').toString().trim(),
      descriptionEn: (json['descriptionEn'] ?? '').toString().trim(),
      startAt: startAt,
      endAt: endAt,
      graceEndAt: graceEndAt,
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      bannerStoragePath: (json['bannerStoragePath'] ?? '').toString().trim(),
      config: Map<String, dynamic>.from(
        json['config'] as Map? ?? const <String, dynamic>{},
      ),
    );
  }

  static DateTime _parseDate(dynamic value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$field 缺少有效日期');
    }
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw FormatException('$field 日期格式不合法');
    return parsed;
  }
}

class LimitedTimeEventConfigBundle {
  final int schemaVersion;
  final List<LimitedTimeEventConfig> limitedTimeEvents;

  const LimitedTimeEventConfigBundle({
    required this.schemaVersion,
    required this.limitedTimeEvents,
  });

  factory LimitedTimeEventConfigBundle.fromRemoteConfig(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return const LimitedTimeEventConfigBundle(schemaVersion: 1, limitedTimeEvents: []);
    }

    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('limited_time_events 必須是 JSON object');
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawEvents = map['events'];
    if (rawEvents is! List) {
      throw const FormatException('limited_time_events.events 必須是陣列');
    }

    final limitedTimeEvents = rawEvents
        .whereType<Map>()
        .map((item) => LimitedTimeEventConfig.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);

    return LimitedTimeEventConfigBundle(
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      limitedTimeEvents: limitedTimeEvents,
    );
  }
}
