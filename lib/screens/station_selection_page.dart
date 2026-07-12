import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../classes/station.dart';
import '../materials/app_colors.dart';
import '../services/location_service.dart';
import '../services/station_service.dart';
import 'chat_room_page.dart';
import 'dart:io';

class StationSelectionPage extends StatefulWidget {
  const StationSelectionPage({super.key});

  @override
  State<StationSelectionPage> createState() => _StationSelectionPageState();
}

class _StationSelectionPageState extends State<StationSelectionPage> {
  List<Station> _nearbyStations = [];
  bool _isLoading = true;
  bool _hasPermission = true;
  String _errorMessage = ''; // Stores error message if location fails
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _initializePage();
  }

  /// Initializes data and sets up the 10-second refresh timer
  Future<void> _initializePage() async {
    // 1. Load the JSON data into memory
    await StationService.ensureLoaded();

    // 2. Do an initial fetch for location and nearby stations
    await _updateNearbyStations();

    // 3. Set up a periodic timer to update every 10 seconds
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (!_isLoading) {
        _updateNearbyStations();
      }
    });
  }

  /// Fetches current location and calculates which stations are in range
  Future<void> _updateNearbyStations() async {
    try {
      // 1. 先檢查基本定位權限
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _errorMessage = '需要定位權限才能尋找附近的站點。';
            _isLoading = false;
          });
        }
        return; // 提早結束
      }

      // 2. 檢查精確度 (攔截「準確位置」未開啟的狀態)
      var accuracy = await Geolocator.getLocationAccuracy();
      if (accuracy == LocationAccuracyStatus.reduced) {
        if (mounted) {
          setState(() {
            // 故意設為 false，讓畫面顯示錯誤訊息與 Retry 按鈕
            _hasPermission = false;
            _errorMessage = '請允許「準確位置」，Near才能精準為您尋找附近站點。';
            _isLoading = false;
          });
        }
        return; // 提早結束，不浪費資源抓取無用的模糊定位
      }

      // 3. 權限與精確度都完美通過，開始真實定位
      Position? currentPos = await LocationService.getCurrentPosition();

      if (currentPos == null) {
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _errorMessage = '無法取得定位，請確認是否已開啟手機的 GPS 功能。';
            _isLoading = false;
          });
        }
        return;
      }

      // 成功取得定位，計算距離過濾站點
      List<Station> allStations = StationService.getAllStations();
      List<Station> inRangeStations = StationService.getStationsInRange(
        currentPos,
        allStations,
      );

      if (mounted) {
        setState(() {
          _hasPermission = true;
          _nearbyStations = inRangeStations;
          _errorMessage = ''; // 清除錯誤訊息
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching location: $e");
      if (mounted) {
        setState(() {
          _hasPermission = false;
          _errorMessage = '存取定位失敗，請至系統設定檢查權限狀態。';
          _isLoading = false;
        });
      }
    }
  }

  /// Manually trigger a refresh, request permission, or open settings if permanently denied
  Future<void> _retryFetchingLocation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      // 1. 檢查基本權限狀態
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
        if (mounted) {
          setState(() {
            _errorMessage = '權限已被永久拒絕。請至系統設定中開啟定位權限並重試。';
          });
        }
        return;
      }

      // 2. 基本權限通過後，檢查「準確位置」狀態
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        var accuracy = await Geolocator.getLocationAccuracy();

        if (accuracy == LocationAccuracyStatus.reduced) {
          // 🌟 關鍵：根據平台進行分流處理
          if (Platform.isIOS) {
            // iOS 支持彈出臨時準確位置請求
            accuracy = await Geolocator.requestTemporaryFullAccuracy(
              purposeKey: "PreciseLocationForNear",
            );
          } else if (Platform.isAndroid) {
            // Android 12+ 升級精確定位的方式：再次要求一次權限即可
            permission = await Geolocator.requestPermission();
            accuracy = await Geolocator.getLocationAccuracy();
          }

          // 如果使用者在彈窗中還是堅持拒絕給予準確位置
          if (accuracy == LocationAccuracyStatus.reduced) {
            if (mounted) {
              setState(() {
                _hasPermission = false;
                _errorMessage = '請允許「準確位置/精確定位」，否則站緣無法為您找到附近的站點。';
              });
            }
            return; // 提早結束
          }
        }

        // 3. 權限與精確度都完美通過，開始抓取附近站點
        await _updateNearbyStations();
      } else {
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _errorMessage = '需要定位權限才能尋找附近的站點。';
          });
        }
      }
    } catch (e) {
      // 擷取任何潛在的平台錯誤，避免讓 UI 卡死
      debugPrint("Error during location retry: $e");
      if (mounted) {
        setState(() {
          _hasPermission = false;
          _errorMessage = '定位設定發生錯誤，請重試或至系統設定檢查。';
        });
      }
    } finally {
      // 🌟 無論 try 裡面成功還是 catch 失敗，最後一定會執行 finally
      // 這樣就能保證轉圈圈絕對會停下來！
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    // Prevent memory leaks by canceling the timer when leaving the page
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('附近站點'), centerTitle: true),
      body: _buildBody(),
    );
  }

  /// Decides what to show based on loading and permission state
  Widget _buildBody() {
    // 1. Loading State
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryBlue),
      );
    }

    // 2. Permission Denied or Error State
    if (!_hasPermission) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.location_off_rounded,
                size: 60,
                color: Colors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: AppColors.textBody),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _retryFetchingLocation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '重試/打開設定(App/開啟定位準確位置)',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 3. Empty State (No stations in range)
    if (_nearbyStations.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.radar, size: 60, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              '你的附近沒有站點或是GPS定位不良(十秒刷新一次)',
              style: TextStyle(fontSize: 16, color: AppColors.textBody),
            ),
          ],
        ),
      );
    }

    // 4. Success State (List of nearby stations)
    return ListView.builder(
      padding: const EdgeInsets.all(16.0),
      itemCount: _nearbyStations.length,
      itemBuilder: (context, index) {
        final station = _nearbyStations[index];
        return _buildStationCard(station);
      },
    );
  }

  /// Builds a clickable card for a nearby station
  Widget _buildStationCard(Station station) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            // Record the visit into history
            StationService.trackStationVisit(station.id);
            // Navigate to the chat room for this specific station
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ChatRoomPage(station: station),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.place_rounded,
                    color: AppColors.primaryBlue,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        station.nameZh,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textTitle,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        station.nameEn,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textBody,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
