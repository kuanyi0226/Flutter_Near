// lib/widgets/report_dialog.dart

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../services/report_service.dart';

class ReportDialog extends StatefulWidget {
  static const List<String> defaultReasons = <String>[
    '惡意攻擊與謾罵',
    '色情或令人不適的內容',
    '廣告與垃圾訊息',
    '洗版或惡意破壞',
    '其他',
  ];

  final String reportedUserId;
  final String stationId;
  final String contentType;
  final String contentId;
  final String contentSummary;
  final String? imageUrl;
  final List<String> reasons;
  final String? wikiId;
  final String? commentId;

  const ReportDialog({
    super.key,
    required this.reportedUserId,
    required this.stationId,
    required this.contentType,
    required this.contentId,
    required this.contentSummary,
    this.imageUrl,
    this.reasons = defaultReasons,
    this.wikiId,
    this.commentId,
  });

  /// 提供一個快速呼叫的靜態方法，讓其他頁面可以一行程式碼叫出檢舉框
  static Future<void> show({
    required BuildContext context,
    required String reportedUserId,
    required String stationId,
    required String contentType,
    required String contentId,
    required String contentSummary,
    String? imageUrl,
    List<String> reasons = defaultReasons,
    String? wikiId,
    String? commentId,
    VoidCallback? onSubmitted,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => ReportDialog(
        reportedUserId: reportedUserId,
        stationId: stationId,
        contentType: contentType,
        contentId: contentId,
        contentSummary: contentSummary,
        imageUrl: imageUrl,
        reasons: reasons,
        wikiId: wikiId,
        commentId: commentId,
      ),
    );
    if (submitted == true && onSubmitted != null) {
      onSubmitted();
    } else if (submitted == true && messenger != null && messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('檢舉已送出，我們將盡快審核'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  late String _selectedReason;
  final TextEditingController _detailsController = TextEditingController();
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _selectedReason = widget.reasons.isEmpty
        ? ReportDialog.defaultReasons.first
        : widget.reasons.first;
  }

  String _errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      final message = error.message?.trim();
      if (message != null &&
          message.isNotEmpty &&
          const <String>{
            'unauthenticated',
            'invalid-argument',
            'permission-denied',
            'resource-exhausted',
          }.contains(error.code)) {
        return message;
      }
      return '檢舉送出失敗，請檢查網路後再試';
    }
    if (error is FirebaseException && error.code == 'permission-denied') {
      return '目前無法送出檢舉，請稍後再試';
    }
    return '檢舉送出失敗，請檢查網路後再試';
  }

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      await ReportService.submitReport(
        reportedUserId: widget.reportedUserId,
        stationId: widget.stationId,
        contentType: widget.contentType,
        contentId: widget.contentId,
        contentSummary: widget.contentSummary,
        imageUrl: widget.imageUrl,
        reportReason: _selectedReason,
        reportDetails: _detailsController.text.trim(),
        wikiId: widget.wikiId,
        commentId: widget.commentId,
      );

      if (mounted) {
        Navigator.pop(context, true); // 關閉檢舉框
      }
    } catch (error, stackTrace) {
      debugPrint('ReportDialog._submitReport failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() => _submitError = _errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.report_problem_rounded, color: Colors.redAccent),
          SizedBox(width: 8),
          Text(
            '提出檢舉',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '請選擇檢舉原因：',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedReason,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items:
                  (widget.reasons.isEmpty
                          ? ReportDialog.defaultReasons
                          : widget.reasons)
                      .map(
                        (reason) => DropdownMenuItem(
                          value: reason,
                          child: Text(reason),
                        ),
                      )
                      .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedReason = val);
              },
            ),
            const SizedBox(height: 16),
            const Text(
              '補充說明 (選填)：',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _detailsController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: '請簡述違規情況，幫助我們更快審核...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 12),
              Text(
                _submitError!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('取消', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submitReport,
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text('確認送出', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
