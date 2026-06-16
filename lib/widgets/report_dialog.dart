// lib/widgets/report_dialog.dart

import 'package:flutter/material.dart';
import '../services/report_service.dart';

class ReportDialog extends StatefulWidget {
  final String reportedUserId;
  final String stationId;
  final String contentType;
  final String contentId;
  final String contentSummary;

  const ReportDialog({
    super.key,
    required this.reportedUserId,
    required this.stationId,
    required this.contentType,
    required this.contentId,
    required this.contentSummary,
  });

  /// 提供一個快速呼叫的靜態方法，讓其他頁面可以一行程式碼叫出檢舉框
  static Future<void> show({
    required BuildContext context,
    required String reportedUserId,
    required String stationId,
    required String contentType,
    required String contentId,
    required String contentSummary,
  }) async {
    return showDialog(
      context: context,
      builder: (context) => ReportDialog(
        reportedUserId: reportedUserId,
        stationId: stationId,
        contentType: contentType,
        contentId: contentId,
        contentSummary: contentSummary,
      ),
    );
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  String _selectedReason = '惡意攻擊與謾罵';
  final TextEditingController _detailsController = TextEditingController();
  bool _isSubmitting = false;

  final List<String> _reasons = [
    '惡意攻擊與謾罵',
    '色情或令人不適的內容',
    '廣告與垃圾訊息',
    '洗版或惡意破壞',
    '其他',
  ];

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    setState(() => _isSubmitting = true);
    try {
      await ReportService.submitReport(
        reportedUserId: widget.reportedUserId,
        stationId: widget.stationId,
        contentType: widget.contentType,
        contentId: widget.contentId,
        contentSummary: widget.contentSummary,
        reportReason: _selectedReason,
        reportDetails: _detailsController.text.trim(),
      );

      if (mounted) {
        Navigator.pop(context); // 關閉檢舉框
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ 檢舉已送出，我們將盡快審核'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('檢舉送出失敗，請稍後再試')));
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
              items: _reasons
                  .map(
                    (reason) =>
                        DropdownMenuItem(value: reason, child: Text(reason)),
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
