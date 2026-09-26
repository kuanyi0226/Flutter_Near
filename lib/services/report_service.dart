// lib/services/report_service.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'crash_reporting_service.dart';

class ReportService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instance;

  /// 提交一筆檢舉
  ///
  /// [reportedUserId] 被檢舉人的 ID (若為系統或完全匿名可帶 'unknown')
  /// [stationId] 發生的站點 ID
  /// [contentType] 檢舉的內容類型，例如：'mirage_note', 'chat_message', 'canvas_pixel'
  /// [contentId] 該內容的唯一 ID (供後台追蹤)
  /// [contentSummary] 內容快照。對於「閱後即焚」極度重要，需將當下的文字直接存入
  /// [imageUrl] 圖片快照；目前用於旅行日記檢舉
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
    String? imageUrl,
    String? wikiId,
    String? commentId,
  }) async {
    final authenticatedUser = FirebaseAuth.instance.currentUser;
    if (authenticatedUser == null) {
      throw Exception('使用者未登入');
    }

    final payload = <String, dynamic>{
      'reportedUserId': reportedUserId,
      'stationId': stationId,
      'contentType': contentType,
      'contentId': contentId,
      'contentSummary': contentSummary,
      'reportReason': reportReason,
      'reportDetails': reportDetails,
    };
    if (imageUrl != null && imageUrl.isNotEmpty) {
      payload['imageUrl'] = imageUrl;
    }
    if (wikiId != null) payload['wikiId'] = wikiId;
    if (commentId != null) payload['commentId'] = commentId;

    await CrashReportingService.runBoundary<void>(
      feature: 'report',
      operation: 'submit',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        await _functions
            .httpsCallable('submitUserReport')
            .call<Map<String, dynamic>>(payload);
      },
    );
  }
}
