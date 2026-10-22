class HalloweenStatus {
  final int redCandy;
  final int blueCandyReceived;
  final int halloweenEnergy;
  final int claimedFireLevels;
  final int halloweenWisps;
  final bool pumpkinBadgeClaimed;
  final Set<String> purchasedOnceItems;

  const HalloweenStatus({
    required this.redCandy,
    required this.blueCandyReceived,
    required this.halloweenEnergy,
    required this.claimedFireLevels,
    required this.halloweenWisps,
    required this.pumpkinBadgeClaimed,
    required this.purchasedOnceItems,
  });

  factory HalloweenStatus.fromMap(Map<String, dynamic> map) {
    int count(String key) {
      final value = map[key];
      return value is num ? value.toInt().clamp(0, 1 << 30).toInt() : 0;
    }

    return HalloweenStatus(
      redCandy: count('redCandy'),
      blueCandyReceived: count('blueCandyReceived'),
      halloweenEnergy: count('halloweenEnergy'),
      claimedFireLevels: count('claimedFireLevels'),
      halloweenWisps: count('halloweenWisps'),
      pumpkinBadgeClaimed: map['pumpkinBadgeClaimed'] == true,
      purchasedOnceItems:
          (map['purchasedOnceItems'] as List? ?? const <dynamic>[])
              .whereType<String>()
              .toSet(),
    );
  }
}
