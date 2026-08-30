import 'package:cloud_functions/cloud_functions.dart';

import '../classes/station.dart';
import 'crash_reporting_service.dart';

/// 只負責在使用者進站後通知後端檢查天氣。
///
/// CWA API 金鑰、冷卻時間、競態鎖與訊息內容都由 Cloud Functions 管理；
/// Flutter 不讀取天氣 API，也不會傳送任何座標或使用者 GPS。
class WeatherService {
  final FirebaseFunctions _functions;

  WeatherService({FirebaseFunctions? functions})
    : _functions = functions ?? FirebaseFunctions.instance;

  Future<void> triggerStationWeather(Station station) {
    return CrashReportingService.runBoundary<void>(
      feature: 'station_weather',
      operation: 'trigger_on_station_entry',
      action: () => _functions
          .httpsCallable('triggerStationWeather')
          .call<void>(<String, dynamic>{'stationId': station.id}),
    );
  }
}
