// lib/services/report_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_data.dart';

class ReportService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // 建議將檢舉資料統一放在根目錄的 'reports' 集合，方便後台管理員一次拉取所有站點的檢舉
  static CollectionReference get _reportsCol => _db.collection('reports');

  /// 提交一筆檢舉
  ///
  /// [reportedUserId] 被檢舉人的 ID (若為系統或完全匿名可帶 'unknown')
  /// [stationId] 發生的站點 ID
  /// [contentType] 檢舉的內容類型，例如：'mirage_note', 'chat_message', 'canvas_pixel'
  /// [contentId] 該內容的唯一 ID (供後台追蹤)
  /// [contentSummary] 內容快照。對於「閱後即焚」極度重要，需將當下的文字直接存入
  /// [reportReason] 檢舉主旨 (例如：洗版、惡意言論)
  /// [reportDetails] 用戶補充的詳細說明
  static Future<void> submitReport({
    required String reportedUserId,
    required String stationId,
    required String contentType,
    required String contentId,
    required String contentSummary,
    required String reportReason,
    String reportDetails = '',
  }) async {
    final currentUser = AppData.stationUser;
    if (currentUser == null) throw Exception('使用者未登入');

    await _reportsCol.add({
      'reporterId': currentUser.uid, // 檢舉人
      'reportedUserId': reportedUserId, // 被檢舉人
      'stationId': stationId, // 發生站點
      'contentType': contentType, // 內容類型
      'contentId': contentId, // 內容ID
      'contentSummary': contentSummary, // 證據快照 (Snapshot)
      'reportReason': reportReason, // 檢舉分類
      'reportDetails': reportDetails, // 詳細說明
      'status':
          'pending', // 處理狀態: pending (待處理), resolved (已解決), dismissed (駁回)
      'timestamp': FieldValue.serverTimestamp(), // 檢舉時間
    });
  }
}
