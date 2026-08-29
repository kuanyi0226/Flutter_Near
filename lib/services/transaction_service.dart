import 'package:cloud_functions/cloud_functions.dart';

import 'crash_reporting_service.dart';

/// coin、old_world_gold 與 inventory 的唯一 Flutter 寫入入口。
///
/// Client 不直接寫入上述三個欄位；所有交易都交由
/// executeEconomyTransaction Callable Function 以 Admin SDK transaction
/// 驗證並提交。
class EconomyTransactionService {
  EconomyTransactionService._();

  static const String _functionName = 'executeEconomyTransaction';

  static Future<Map<String, dynamic>> execute({
    required String operation,
    Map<String, dynamic> payload = const <String, dynamic>{},
    FirebaseFunctions? functions,
  }) async {
    final callable = (functions ?? FirebaseFunctions.instance).httpsCallable(
      _functionName,
    );

    try {
      final response = await CrashReportingService.runBoundary(
        feature: 'economy',
        operation: operation,
        shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
        action: () => callable.call<Map<String, dynamic>>(<String, dynamic>{
          'operation': operation,
          ...payload,
        }),
      );
      return Map<String, dynamic>.from(response.data);
    } on FirebaseFunctionsException catch (error) {
      final message = error.message?.trim();
      throw Exception(
        message == null || message.isEmpty ? '交易失敗，請稍後再試。' : message,
      );
    }
  }
}
