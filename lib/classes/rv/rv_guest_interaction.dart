import 'package:cloud_firestore/cloud_firestore.dart';

enum RVGuestInteractionType { visit, water, fertilize }

class RVGuestInteraction {
  final String id;
  final RVGuestInteractionType type;
  final String actorUid;
  final String actorName;
  final DateTime at;
  final String? targetItemId;
  final String? componentId;

  const RVGuestInteraction({
    required this.id,
    required this.type,
    required this.actorUid,
    required this.actorName,
    required this.at,
    this.targetItemId,
    this.componentId,
  });

  static RVGuestInteraction? fromMap({
    required String id,
    required Map<String, dynamic> map,
  }) {
    final type = switch (map['type']) {
      'visit' => RVGuestInteractionType.visit,
      'water' => RVGuestInteractionType.water,
      'fertilize' => RVGuestInteractionType.fertilize,
      _ => null,
    };
    final actorUid = map['actorUid'];
    final atValue = map['at'];
    final at = switch (atValue) {
      Timestamp value => value.toDate(),
      DateTime value => value,
      _ => null,
    };
    if (type == null || actorUid is! String || actorUid.isEmpty || at == null) {
      return null;
    }
    final rawName = map['actorName'];
    final actorName = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : '旅人';
    return RVGuestInteraction(
      id: id,
      type: type,
      actorUid: actorUid,
      actorName: actorName,
      at: at,
      targetItemId: map['targetItemId'] is String
          ? map['targetItemId'] as String
          : null,
      componentId: map['componentId'] is String
          ? map['componentId'] as String
          : null,
    );
  }
}
