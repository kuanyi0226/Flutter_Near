import 'package:flutter/material.dart';

import '../../materials/inventory_dictionary.dart';

// Keep this enum inside First Brew gameplay. Permanent artifact renderers must
// read craftData strings instead of importing this file.
enum FirstBrewAttribute { sweetness, aroma, acidity, body, tannin }

class FirstBrewDurationOption {
  final int hours;
  final int intensity;

  const FirstBrewDurationOption({required this.hours, required this.intensity});

  factory FirstBrewDurationOption.fromJson(Map<String, dynamic> json) {
    final hours = (json['hours'] as num?)?.toInt() ?? 0;
    final intensity = (json['intensity'] as num?)?.toInt() ?? 0;
    if (hours <= 0 || intensity < 1 || intensity > 5) {
      throw const FormatException('初釀祭 brewDurations 設定不合法');
    }
    return FirstBrewDurationOption(hours: hours, intensity: intensity);
  }
}

class FirstBrewMaterialDefinition {
  final String inventoryKey;
  final FirstBrewAttribute attribute;

  const FirstBrewMaterialDefinition({
    required this.inventoryKey,
    required this.attribute,
  });

  InventoryItemDef get inventoryDefinition =>
      InventoryDictionary.get(inventoryKey);
}

class FirstBrewConfig {
  static const String starDewFruitKey = '[material]star_dew_fruit';
  static const String firstBloomKey = '[material]first_bloom';
  static const String wastelandBerryKey = '[material]wasteland_berry';
  static const String septemberWheatKey = '[material]september_wheat';
  static const String twilightSpiceKey = '[material]twilight_spice';
  static const String oakBarrelKey = '[material]oak_barrel';

  static const List<FirstBrewMaterialDefinition> materialDefinitions =
      <FirstBrewMaterialDefinition>[
        FirstBrewMaterialDefinition(
          inventoryKey: starDewFruitKey,
          attribute: FirstBrewAttribute.sweetness,
        ),
        FirstBrewMaterialDefinition(
          inventoryKey: firstBloomKey,
          attribute: FirstBrewAttribute.aroma,
        ),
        FirstBrewMaterialDefinition(
          inventoryKey: wastelandBerryKey,
          attribute: FirstBrewAttribute.acidity,
        ),
        FirstBrewMaterialDefinition(
          inventoryKey: septemberWheatKey,
          attribute: FirstBrewAttribute.body,
        ),
        FirstBrewMaterialDefinition(
          inventoryKey: twilightSpiceKey,
          attribute: FirstBrewAttribute.tannin,
        ),
      ];

  // Tie-breaking order is intentionally identical to this list.
  static const List<FirstBrewAttribute> dominantPriority =
      <FirstBrewAttribute>[
        FirstBrewAttribute.sweetness,
        FirstBrewAttribute.aroma,
        FirstBrewAttribute.acidity,
        FirstBrewAttribute.body,
        FirstBrewAttribute.tannin,
      ];

  static const Map<FirstBrewAttribute, Color> baseColors =
      <FirstBrewAttribute, Color>{
        FirstBrewAttribute.sweetness: Color(0xFFD76B86),
        FirstBrewAttribute.aroma: Color(0xFF8E67C7),
        FirstBrewAttribute.acidity: Color(0xFF4BA6B8),
        FirstBrewAttribute.body: Color(0xFFC58A43),
        FirstBrewAttribute.tannin: Color(0xFF8B3945),
      };

  final int schemaVersion;
  final String limitedTimeEventId;
  final int cellarSlotCount;
  final int claimWindowHours;
  final int maxIngredientUnits;
  final int oakBarrelEventLimit;
  final List<FirstBrewDurationOption> brewDurations;

  const FirstBrewConfig({
    required this.schemaVersion,
    required this.limitedTimeEventId,
    required this.cellarSlotCount,
    required this.claimWindowHours,
    required this.maxIngredientUnits,
    required this.oakBarrelEventLimit,
    required this.brewDurations,
  });

  factory FirstBrewConfig.fromJson(
    Map<String, dynamic> json, {
    required String fallbackLimitedTimeEventId,
  }) {
    final rawDurations = json['brewDurations'];
    final durations = rawDurations is List
        ? rawDurations
              .whereType<Map>()
              .map(
                (value) => FirstBrewDurationOption.fromJson(
                  Map<String, dynamic>.from(value),
                ),
              )
              .toList(growable: false)
        : const <FirstBrewDurationOption>[];

    if (durations.isEmpty) {
      throw const FormatException('初釀祭缺少 brewDurations');
    }

    final slotCount = (json['cellarSlotCount'] as num?)?.toInt() ?? 6;
    final claimHours = (json['claimWindowHours'] as num?)?.toInt() ?? 24;
    final maxIngredients =
        (json['maxIngredientUnits'] as num?)?.toInt() ?? 20;
    final barrelLimit = (json['oakBarrelEventLimit'] as num?)?.toInt() ?? 10;

    if (slotCount <= 0 || slotCount > 20) {
      throw const FormatException('cellarSlotCount 必須介於 1 到 20');
    }
    if (claimHours <= 0 || claimHours > 168) {
      throw const FormatException('claimWindowHours 必須介於 1 到 168');
    }
    if (maxIngredients <= 0 || maxIngredients > 100) {
      throw const FormatException('maxIngredientUnits 必須介於 1 到 100');
    }
    if (barrelLimit < 0 || barrelLimit > 1000) {
      throw const FormatException('oakBarrelEventLimit 設定不合法');
    }

    return FirstBrewConfig(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      limitedTimeEventId:
          (json['eventId'] ?? fallbackLimitedTimeEventId).toString().trim().isEmpty
          ? fallbackLimitedTimeEventId
          : (json['eventId'] ?? fallbackLimitedTimeEventId).toString().trim(),
      cellarSlotCount: slotCount,
      claimWindowHours: claimHours,
      maxIngredientUnits: maxIngredients,
      oakBarrelEventLimit: barrelLimit,
      brewDurations: List<FirstBrewDurationOption>.unmodifiable(durations),
    );
  }

  FirstBrewDurationOption durationForHours(int hours) {
    for (final option in brewDurations) {
      if (option.hours == hours) return option;
    }
    throw ArgumentError('不支援的釀造時間：$hours 小時');
  }

  static String attributeKey(FirstBrewAttribute attribute) => switch (attribute) {
    FirstBrewAttribute.sweetness => 'sweetness',
    FirstBrewAttribute.aroma => 'aroma',
    FirstBrewAttribute.acidity => 'acidity',
    FirstBrewAttribute.body => 'body',
    FirstBrewAttribute.tannin => 'tannin',
  };

  static String attributeNameZh(FirstBrewAttribute attribute) => switch (attribute) {
    FirstBrewAttribute.sweetness => '甜',
    FirstBrewAttribute.aroma => '香',
    FirstBrewAttribute.acidity => '酸',
    FirstBrewAttribute.body => '醇',
    FirstBrewAttribute.tannin => '澀',
  };
}
