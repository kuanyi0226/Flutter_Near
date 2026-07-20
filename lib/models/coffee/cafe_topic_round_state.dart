import 'package:cloud_firestore/cloud_firestore.dart';

class CafeTopicRoundState {
  final String tableId;
  final String roundId;
  final int sessionSeed;
  final int sequence;
  final List<String> participantUids;
  final Set<String> completedUids;
  final DateTime? appearsAt;
  final DateTime? expiresAt;
  final DateTime? advanceAfter;
  final bool revealReady;

  const CafeTopicRoundState({
    required this.tableId,
    required this.roundId,
    required this.sessionSeed,
    required this.sequence,
    required this.participantUids,
    required this.completedUids,
    required this.appearsAt,
    required this.expiresAt,
    required this.advanceAfter,
    required this.revealReady,
  });

  factory CafeTopicRoundState.fromMap(String tableId, Object? raw) {
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
    return CafeTopicRoundState(
      tableId: tableId,
      roundId: data['roundId'] is String ? data['roundId'] as String : '',
      sessionSeed: (data['sessionSeed'] as num?)?.toInt() ?? 0,
      sequence: (data['sequence'] as num?)?.toInt() ?? 0,
      participantUids: _stringList(data['participantUids'], maxLength: 2),
      completedUids: _stringList(data['completedUids'], maxLength: 2).toSet(),
      appearsAt: _dateFrom(data['appearsAt']),
      expiresAt: _dateFrom(data['expiresAt']),
      advanceAfter: _dateFrom(data['advanceAfter']),
      revealReady: data['revealReady'] == true,
    );
  }

  bool get isValid =>
      roundId.isNotEmpty &&
      participantUids.length == 2 &&
      appearsAt != null &&
      expiresAt != null;

  bool includesUser(String uid) =>
      uid.isNotEmpty && participantUids.contains(uid);

  bool userCompleted(String uid) => completedUids.contains(uid);

  bool isVisibleAt(DateTime now) =>
      isValid &&
      !now.isBefore(appearsAt!) &&
      (revealReady || now.isBefore(expiresAt!));

  DateTime? get nextTransitionAt => revealReady ? advanceAfter : expiresAt;

  static List<String> _stringList(Object? raw, {required int maxLength}) {
    if (raw is! List) return const [];
    return raw
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .take(maxLength)
        .toList(growable: false);
  }

  static DateTime? _dateFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

class CafeTopicReveal {
  final String roundId;
  final List<CafeTopicAnswer> answers;

  const CafeTopicReveal({required this.roundId, required this.answers});

  factory CafeTopicReveal.fromMap(Map<String, dynamic> data) {
    final rawAnswers = data['answers'];
    return CafeTopicReveal(
      roundId: data['roundId'] is String ? data['roundId'] as String : '',
      answers: rawAnswers is List
          ? rawAnswers
                .map(CafeTopicAnswer.fromMap)
                .where((answer) => answer.userName.isNotEmpty)
                .take(2)
                .toList(growable: false)
          : const [],
    );
  }
}

class CafeTopicAnswer {
  final String userName;
  final String? answer;
  final bool skipped;
  final bool isMine;

  const CafeTopicAnswer({
    required this.userName,
    required this.answer,
    required this.skipped,
    required this.isMine,
  });

  factory CafeTopicAnswer.fromMap(Object? raw) {
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
    final rawAnswer = data['answer'];
    return CafeTopicAnswer(
      userName: data['userName'] is String
          ? (data['userName'] as String).trim()
          : '過客',
      answer: rawAnswer is String && rawAnswer.trim().isNotEmpty
          ? rawAnswer.trim()
          : null,
      skipped: data['skipped'] == true,
      isMine: data['isMine'] == true,
    );
  }
}
