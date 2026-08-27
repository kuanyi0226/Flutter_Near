import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

/// 舊世金消費紀錄。
///
/// 消費紀錄依使用者與年份分開寫入：
/// official/transaction_record/old_world_gold/{uid}_{year}
class OldWorldGoldSpendRecord {
  OldWorldGoldSpendRecord({
    required this.category,
    required this.uid,
    required this.amount,
    required this.spentAt,
    required this.transactionId,
    this.metadata = const <String, dynamic>{},
  }) {
    if (category.trim().isEmpty) {
      throw ArgumentError.value(category, 'category', '消費類別不可為空');
    }
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'uid 不可為空');
    }
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', '消費數量必須大於 0');
    }
    if (transactionId.trim().isEmpty) {
      throw ArgumentError.value(transactionId, 'transactionId', '交易識別碼不可為空');
    }
  }

  final String category;
  final String uid;
  final int amount;
  final DateTime spentAt;
  final String transactionId;
  final Map<String, dynamic> metadata;

  Map<String, dynamic> toFirestore() => <String, dynamic>{
    'transaction_id': transactionId,
    'category': category,
    'uid': uid,
    'amount': amount,
    'spent_at': Timestamp.fromDate(spentAt.toUtc()),
    if (metadata.isNotEmpty) 'metadata': Map<String, dynamic>.from(metadata),
  };
}

class OldWorldGoldTransactionService {
  OldWorldGoldTransactionService._();

  static const String _transactionRecordCollection = 'old_world_gold';

  /// 建立一筆可在 transaction 重試時重複使用的紀錄。
  ///
  /// 必須在 Firestore transaction 外建立，避免 transaction callback 重試時
  /// 產生不同的 transaction_id，造成同一筆消費被追加多次。
  static OldWorldGoldSpendRecord createSpendRecord({
    required String category,
    required String uid,
    required int amount,
    DateTime? spentAt,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) {
    final time = spentAt ?? DateTime.now();
    final transactionId =
        '${time.microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32).toRadixString(16)}';

    return OldWorldGoldSpendRecord(
      category: category.trim(),
      uid: uid.trim(),
      amount: amount,
      spentAt: time,
      transactionId: transactionId,
      metadata: metadata,
    );
  }

  /// 獨立記錄一筆消費；只需一次 write，不會先讀取年度文件。
  static Future<void> recordSpend({
    required String category,
    required String uid,
    required int amount,
    DateTime? spentAt,
    Map<String, dynamic> metadata = const <String, dynamic>{},
    FirebaseFirestore? firestore,
  }) async {
    final record = createSpendRecord(
      category: category,
      uid: uid,
      amount: amount,
      spentAt: spentAt,
      metadata: metadata,
    );

    final db = firestore ?? FirebaseFirestore.instance;
    final recordRef = _documentRef(db, record);
    await recordRef.set(_recordDocumentData(record), SetOptions(merge: true));
  }

  /// 將消費紀錄追加至既有 transaction。
  ///
  /// transaction 不需要先讀取紀錄文件，使用 arrayUnion 以單次寫入追加，
  /// 讓消費扣除與消費紀錄在同一個原子操作中完成。
  static void appendRecordInTransaction({
    required OldWorldGoldSpendRecord record,
    required Transaction transaction,
    FirebaseFirestore? firestore,
  }) {
    final db = firestore ?? FirebaseFirestore.instance;
    final recordRef = _documentRef(db, record);
    transaction.set(
      recordRef,
      _recordDocumentData(record),
      SetOptions(merge: true),
    );
  }

  static Map<String, dynamic> _recordDocumentData(
    OldWorldGoldSpendRecord record,
  ) {
    return <String, dynamic>{
      'uid': record.uid,
      'year': record.spentAt.year,
      'transactions': FieldValue.arrayUnion(<dynamic>[record.toFirestore()]),
      'updated_at': FieldValue.serverTimestamp(),
    };
  }

  static DocumentReference<Map<String, dynamic>> _documentRef(
    FirebaseFirestore firestore,
    OldWorldGoldSpendRecord record,
  ) {
    return firestore
        .collection('official')
        .doc('transaction_record')
        .collection(_transactionRecordCollection)
        .doc('${record.uid}_${record.spentAt.year}');
  }
}
