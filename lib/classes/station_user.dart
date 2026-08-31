import 'package:cloud_firestore/cloud_firestore.dart';

class StationUser {
  final String uid;
  final String userName;
  final String? imgUrl;
  final int coin;
  final int old_world_gold;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> energy;
  final String? civilizationEchoCharacter;
  final List<String> guardian_ids;
  final bool isBanned;
  final DateTime? bannedAt;
  final String? banReason;
  final DateTime? banExpiresAt;

  StationUser({
    required this.uid,
    this.userName = '匿名用戶',
    this.imgUrl,
    this.coin = 0,
    this.old_world_gold = 0,
    this.settings = const {'mail_notification': true, 'bgmMuted': false},
    this.energy = const {'current': 100, 'lastUpdated': ''},
    this.civilizationEchoCharacter,
    this.guardian_ids = const <String>[],
    this.isBanned = false,
    this.bannedAt,
    this.banReason,
    this.banExpiresAt,
  });

  static DateTime? _readDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  bool isBanActive([DateTime? now]) {
    if (!isBanned) return false;
    final expiresAt = banExpiresAt;
    return expiresAt == null || expiresAt.isAfter(now ?? DateTime.now());
  }

  factory StationUser.fromJson(Map<String, dynamic> json) {
    return StationUser(
      uid: json['uid'] ?? '',
      userName: json['userName'] ?? '匿名用戶',
      imgUrl: json['imgUrl'],
      coin: (json['coin'] as num?)?.toInt() ?? 0,
      old_world_gold: (json['old_world_gold'] as num?)?.toInt() ?? 0,
      settings: Map<String, dynamic>.from(
        json['settings'] as Map? ??
            const <String, dynamic>{
              'mailNotification': true,
              'bgmMuted': false,
            },
      ),
      energy: json['energy'] != null
          ? Map<String, dynamic>.from(json['energy'])
          : {'current': 100, 'lastUpdated': ''},
      civilizationEchoCharacter: json['civilization_echo_character'] is String
          ? json['civilization_echo_character'] as String
          : null,
      guardian_ids: List<String>.from(
        json['guardian_ids'] as List? ?? const <String>[],
      ),
      isBanned: json['isBanned'] == true,
      bannedAt: _readDateTime(json['bannedAt']),
      banReason: json['banReason'] is String
          ? json['banReason'] as String
          : null,
      banExpiresAt: _readDateTime(json['banExpiresAt']),
    );
  }

  StationUser copyWith({
    String? userName,
    String? imgUrl,
    int? coin,
    int? oldWorldGold,
    Map<String, dynamic>? notification,
    Map<String, dynamic>? settings,
    Map<String, dynamic>? energy,
    String? civilizationEchoCharacter,
    List<String>? guardianIds,
    bool? isBanned,
    DateTime? bannedAt,
    String? banReason,
    DateTime? banExpiresAt,
  }) {
    return StationUser(
      uid: uid,
      userName: userName ?? this.userName,
      imgUrl: imgUrl ?? this.imgUrl,
      coin: coin ?? this.coin,
      old_world_gold: oldWorldGold ?? old_world_gold,
      settings: settings ?? this.settings,
      energy: energy ?? this.energy,
      civilizationEchoCharacter:
          civilizationEchoCharacter ?? this.civilizationEchoCharacter,
      guardian_ids: guardianIds ?? guardian_ids,
      isBanned: isBanned ?? this.isBanned,
      bannedAt: bannedAt ?? this.bannedAt,
      banReason: banReason ?? this.banReason,
      banExpiresAt: banExpiresAt ?? this.banExpiresAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'userName': userName,
      'imgUrl': imgUrl,
      'coin': coin,
      'old_world_gold': old_world_gold,
      'settings': settings,
      'energy': energy,
      if (civilizationEchoCharacter != null)
        'civilization_echo_character': civilizationEchoCharacter,
      'guardian_ids': guardian_ids,
    };
  }
}
