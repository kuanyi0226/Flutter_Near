import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'crash_reporting_service.dart';

enum ContactRecordMethod { custom, matching }

class ContactEntry {
  final String nickname;
  final String callSign;
  final String uid;
  final ContactRecordMethod recordMethod;
  final Map<String, dynamic> interestContent;
  final String avatarPath;

  const ContactEntry({
    required this.nickname,
    required this.callSign,
    required this.uid,
    required this.recordMethod,
    required this.interestContent,
    required this.avatarPath,
  });

  bool get isMatched => recordMethod == ContactRecordMethod.matching;

  factory ContactEntry.fromMap(Map<String, dynamic> data) {
    final method = data['recordMethod']?.toString();
    return ContactEntry(
      nickname: data['nickname']?.toString().trim() ?? '',
      callSign: data['callSign']?.toString().trim() ?? '',
      uid: data['uid']?.toString().trim() ?? '',
      recordMethod: method == ContactRecordMethod.matching.name
          ? ContactRecordMethod.matching
          : ContactRecordMethod.custom,
      interestContent: data['interestContent'] is Map
          ? Map<String, dynamic>.from(data['interestContent'] as Map)
          : const <String, dynamic>{},
      avatarPath: data['avatarPath']?.toString().trim() ?? '',
    );
  }

  factory ContactEntry.manual({
    required String nickname,
    required String callSign,
  }) {
    return ContactEntry(
      nickname: nickname.trim(),
      callSign: callSign.trim(),
      uid: '',
      recordMethod: ContactRecordMethod.custom,
      interestContent: const <String, dynamic>{},
      avatarPath: '',
    );
  }

  factory ContactEntry.fromMatchCard(Map<String, dynamic> cardData) {
    final sharedCategoryIds = cardData['sharedCategoryIds'] is List
        ? (cardData['sharedCategoryIds'] as List)
              .whereType<String>()
              .take(50)
              .toList(growable: false)
        : const <String>[];
    final commonQuestionIds = cardData['commonQuestionIds'] is List
        ? (cardData['commonQuestionIds'] as List)
              .whereType<String>()
              .take(3)
              .toList(growable: false)
        : const <String>[];
    final reasonIds = cardData['reasonIds'] is List
        ? (cardData['reasonIds'] as List)
              .whereType<String>()
              .take(3)
              .toList(growable: false)
        : const <String>[];
    final topicPreviews = <Map<String, String>>[];
    final rawTopicPreviews = cardData['topicPreviews'];
    if (rawTopicPreviews is List) {
      for (final rawPreview in rawTopicPreviews.take(3)) {
        if (rawPreview is! Map) continue;
        final preview = Map<String, dynamic>.from(rawPreview);
        final questionId = preview['questionId']?.toString().trim() ?? '';
        final optionId = preview['optionId']?.toString().trim() ?? '';
        if (questionId.isEmpty || optionId.isEmpty) continue;
        topicPreviews.add(<String, String>{
          'questionId': questionId,
          'optionId': optionId,
          'relation': preview['relation']?.toString().trim() ?? 'both_answered',
        });
      }
    }

    return ContactEntry(
      nickname: cardData['displayName']?.toString().trim() ?? '',
      callSign: cardData['callSign']?.toString().trim() ?? '',
      uid: cardData['uid']?.toString().trim() ?? '',
      recordMethod: ContactRecordMethod.matching,
      interestContent: <String, dynamic>{
        'sharedCategoryIds': sharedCategoryIds,
        'commonQuestionIds': commonQuestionIds,
        'reasonIds': reasonIds,
        'topicPreviews': topicPreviews,
      },
      avatarPath: cardData['avatarUrl']?.toString().trim() ?? '',
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'nickname': nickname,
    'callSign': callSign,
    'uid': uid,
    'recordMethod': recordMethod.name,
    'interestContent': interestContent,
    'avatarPath': avatarPath,
  };

  Map<String, dynamic> toResonanceCard() => <String, dynamic>{
    ...interestContent,
    'displayName': nickname,
    'callSign': callSign,
    'avatarUrl': avatarPath.isEmpty ? null : avatarPath,
  };
}

class ContactService {
  ContactService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const int maximumContacts = 200;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _contactsRef(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .collection('data')
      .doc('contacts');

  Future<List<ContactEntry>> loadContacts(String uid) {
    return CrashReportingService.runBoundary(
      feature: 'contacts',
      operation: 'load_contacts',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final snapshot = await _contactsRef(uid).get();
        return _contactsFromData(snapshot.data());
      },
    );
  }

  Future<void> addManualContact({
    required String ownerUid,
    required String nickname,
    required String callSign,
  }) {
    final contact = ContactEntry.manual(nickname: nickname, callSign: callSign);
    if (contact.nickname.isEmpty || contact.nickname.length > 40) {
      throw ArgumentError('暱稱須為 1 至 40 個字元');
    }
    if (!RegExp(r'^\d{4}$').hasMatch(contact.callSign)) {
      throw ArgumentError('呼號須為 4 位數字');
    }

    return CrashReportingService.runBoundary(
      feature: 'contacts',
      operation: 'add_manual_contact',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => _firestore.runTransaction<void>((transaction) async {
        final reference = _contactsRef(ownerUid);
        final snapshot = await transaction.get(reference);
        final contacts = _contactsFromData(snapshot.data());
        final duplicate = contacts.any(
          (item) =>
              !item.isMatched &&
              item.nickname == contact.nickname &&
              item.callSign == contact.callSign,
        );
        if (duplicate) throw StateError('這位聯絡人已存在');
        if (contacts.length >= maximumContacts) {
          throw StateError('通訊錄最多可保存 $maximumContacts 位聯絡人');
        }
        contacts.insert(0, contact);
        _writeContacts(transaction, reference, snapshot.exists, contacts);
      }),
    );
  }

  Future<bool> upsertMatchedContact({
    required String ownerUid,
    required Map<String, dynamic> cardData,
  }) {
    final contact = ContactEntry.fromMatchCard(cardData);
    if (contact.uid.isEmpty || contact.uid == ownerUid) {
      return Future<bool>.value(false);
    }

    return CrashReportingService.runBoundary(
      feature: 'contacts',
      operation: 'upsert_matched_contact',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => _firestore.runTransaction<bool>((transaction) async {
        final reference = _contactsRef(ownerUid);
        final snapshot = await transaction.get(reference);
        final contacts = _contactsFromData(snapshot.data());
        final existingIndex = contacts.indexWhere(
          (item) => item.uid == contact.uid,
        );
        if (existingIndex >= 0) {
          if (_sameMap(contacts[existingIndex].toMap(), contact.toMap())) {
            return false;
          }
          contacts[existingIndex] = contact;
        } else {
          if (contacts.length >= maximumContacts) {
            throw StateError('通訊錄最多可保存 $maximumContacts 位聯絡人');
          }
          contacts.insert(0, contact);
        }
        _writeContacts(transaction, reference, snapshot.exists, contacts);
        return true;
      }),
    );
  }

  Future<void> deleteContact({
    required String ownerUid,
    required ContactEntry contact,
  }) {
    return CrashReportingService.runBoundary(
      feature: 'contacts',
      operation: 'delete_contact',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => _firestore.runTransaction<void>((transaction) async {
        final reference = _contactsRef(ownerUid);
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) return;
        final contacts = _contactsFromData(snapshot.data());
        final index = contact.uid.isNotEmpty
            ? contacts.indexWhere((item) => item.uid == contact.uid)
            : contacts.indexWhere(
                (item) => _sameMap(item.toMap(), contact.toMap()),
              );
        if (index < 0) return;
        contacts.removeAt(index);
        _writeContacts(transaction, reference, true, contacts);
      }),
    );
  }

  static List<ContactEntry> _contactsFromData(Map<String, dynamic>? data) {
    final rawList = data?['list'];
    if (rawList is! List) return <ContactEntry>[];
    return rawList
        .whereType<Map>()
        .map((item) => ContactEntry.fromMap(Map<String, dynamic>.from(item)))
        .where((item) => item.nickname.isNotEmpty && item.callSign.isNotEmpty)
        .take(maximumContacts)
        .toList(growable: true);
  }

  static void _writeContacts(
    Transaction transaction,
    DocumentReference<Map<String, dynamic>> reference,
    bool exists,
    List<ContactEntry> contacts,
  ) {
    final data = <String, dynamic>{
      'list': contacts.map((item) => item.toMap()).toList(growable: false),
    };
    if (exists) {
      transaction.update(reference, data);
    } else {
      transaction.set(reference, data);
    }
  }

  static bool _sameMap(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
  ) => jsonEncode(first) == jsonEncode(second);
}
