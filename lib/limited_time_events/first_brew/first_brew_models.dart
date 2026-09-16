import 'package:cloud_firestore/cloud_firestore.dart';

import '../../classes/artifact.dart';
import 'first_brew_config.dart';

class FirstBrewAttributes {
  final int sweetness;
  final int aroma;
  final int acidity;
  final int body;
  final int tannin;

  const FirstBrewAttributes({
    required this.sweetness,
    required this.aroma,
    required this.acidity,
    required this.body,
    required this.tannin,
  });

  int valueOf(FirstBrewAttribute attribute) => switch (attribute) {
    FirstBrewAttribute.sweetness => sweetness,
    FirstBrewAttribute.aroma => aroma,
    FirstBrewAttribute.acidity => acidity,
    FirstBrewAttribute.body => body,
    FirstBrewAttribute.tannin => tannin,
  };

  Map<String, int> toMap() => <String, int>{
    'sweetness': sweetness,
    'aroma': aroma,
    'acidity': acidity,
    'body': body,
    'tannin': tannin,
  };
}

class FirstBrewSlot {
  final int index;
  final String? userId;
  final String? userName;
  final DateTime? startedAt;
  final DateTime? readyAt;
  final DateTime? claimDeadlineAt;
  final Map<String, int> ingredients;
  final int brewHours;
  final int intensity;
  final FirstBrewAttributes? attributes;
  final int attributeSeed;
  final String state;

  const FirstBrewSlot({
    required this.index,
    this.userId,
    this.userName,
    this.startedAt,
    this.readyAt,
    this.claimDeadlineAt,
    this.ingredients = const <String, int>{},
    this.brewHours = 0,
    this.intensity = 0,
    this.attributes,
    this.attributeSeed = 0,
    this.state = 'empty',
  });

  bool get isEmpty => userId == null || userId!.isEmpty || state == 'empty';

  bool isReadyAt(DateTime now) =>
      !isEmpty && readyAt != null && !now.isBefore(readyAt!);

  bool isExpiredAt(DateTime now) =>
      !isEmpty && claimDeadlineAt != null && now.isAfter(claimDeadlineAt!);

  Duration remainingAt(DateTime now) {
    if (readyAt == null || !now.isBefore(readyAt!)) return Duration.zero;
    return readyAt!.difference(now);
  }

  factory FirstBrewSlot.empty(int index) => FirstBrewSlot(index: index);

  factory FirstBrewSlot.fromMap(int index, dynamic raw) {
    if (raw is! Map) return FirstBrewSlot.empty(index);
    final map = Map<String, dynamic>.from(raw);
    final userId = (map['userId'] ?? '').toString().trim();
    if (userId.isEmpty || (map['state'] ?? 'empty') == 'empty') {
      return FirstBrewSlot.empty(index);
    }

    final rawIngredients = map['ingredients'];
    final ingredients = <String, int>{};
    if (rawIngredients is Map) {
      for (final entry in rawIngredients.entries) {
        final amount = (entry.value as num?)?.toInt() ?? 0;
        if (amount > 0) ingredients[entry.key.toString()] = amount;
      }
    }

    return FirstBrewSlot(
      index: index,
      userId: userId,
      userName: (map['userName'] ?? '過客').toString(),
      startedAt: _parseTimestamp(map['startedAt']),
      readyAt: _parseTimestamp(map['readyAt']),
      claimDeadlineAt: _parseTimestamp(map['claimDeadlineAt']),
      ingredients: Map<String, int>.unmodifiable(ingredients),
      brewHours: (map['brewHours'] as num?)?.toInt() ?? 0,
      intensity: (map['intensity'] as num?)?.toInt() ?? 0,
      attributes: _parseAttributes(map['attributes']),
      attributeSeed: (map['attributeSeed'] as num?)?.toInt() ?? 0,
      state: (map['state'] ?? 'brewing').toString(),
    );
  }

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    return null;
  }

  static FirstBrewAttributes? _parseAttributes(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    return FirstBrewAttributes(
      sweetness: _parseAttributeValue(map['sweetness']),
      aroma: _parseAttributeValue(map['aroma']),
      acidity: _parseAttributeValue(map['acidity']),
      body: _parseAttributeValue(map['body']),
      tannin: _parseAttributeValue(map['tannin']),
    );
  }

  static int _parseAttributeValue(dynamic raw) {
    return ((raw as num?)?.toInt() ?? 0).clamp(0, 100).toInt();
  }
}

class FirstBrewCellarState {
  final List<FirstBrewSlot> slots;
  final DateTime loadedAt;

  const FirstBrewCellarState({required this.slots, required this.loadedAt});

  FirstBrewSlot? slotAt(int index) {
    if (index < 0 || index >= slots.length) return null;
    return slots[index];
  }
}

class FirstBrewStartResult {
  final Map<String, dynamic> updatedInventory;
  final FirstBrewSlot slot;

  const FirstBrewStartResult({
    required this.updatedInventory,
    required this.slot,
  });
}

class FirstBrewClaimResult {
  final CraftedArtifact artifact;
  final String collectableKey;
  final Map<String, dynamic> updatedInventory;

  const FirstBrewClaimResult({
    required this.artifact,
    required this.collectableKey,
    required this.updatedInventory,
  });
}
