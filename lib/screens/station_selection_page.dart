// lib/screens/station_selection_page.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

import '../classes/station.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/location_service.dart';
import '../services/station_service.dart';
import '../widgets/station_expedition_scene.dart';
import 'chat_room_page.dart';
import 'rv_page.dart';

class StationSelectionPage extends StatefulWidget {
  const StationSelectionPage({super.key});

  @override
  State<StationSelectionPage> createState() => _StationSelectionPageState();
}

class _StationSelectionPageState extends State<StationSelectionPage>
    with WidgetsBindingObserver {
  List<Station> _nearbyStations = [];
  bool _isLoading = true;
  bool _hasPermission = true;
  String _errorMessage = ''; // Stores error message if location fails
  Timer? _refreshTimer;
  bool _isUpdatingLocation = false;
  bool _isEnteringStation = false;
  bool _isAppActive = true;
  bool _isStationRouteOpen = false;
  bool _refreshAfterCurrentLocation = false;
  final ValueNotifier<List<Station>> _nearbyStationsListenable =
      ValueNotifier<List<Station>>(const []);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializePage();
  }

  /// Initializes data and sets up the 10-second refresh timer
  Future<void> _initializePage() async {
    // 1. Load the JSON data into memory
    await StationService.ensureLoaded();
    if (!mounted) return;

    // 2. Do an initial fetch for location and nearby stations
    await _updateNearbyStations();
    if (!mounted) return;

    // 3. Set up a periodic timer to update every 10 seconds
    _startRefreshTimer();
  }

  void _startRefreshTimer() {
    if (!_isAppActive || _isStationRouteOpen) return;
    if (_refreshTimer?.isActive ?? false) return;

    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (!_isLoading) {
        unawaited(_updateNearbyStations());
      }
    });
  }

  void _stopRefreshTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;

    if (_isAppActive && !_isStationRouteOpen) {
      if (_isUpdatingLocation) {
        _refreshAfterCurrentLocation = true;
      } else {
        unawaited(_updateNearbyStations());
      }
      _startRefreshTimer();
    } else {
      _refreshAfterCurrentLocation = false;
      _stopRefreshTimer();
    }
  }

  /// Fetches current location and calculates which stations are in range
  Future<void> _updateNearbyStations() async {
    if (_isUpdatingLocation) return;
    _isUpdatingLocation = true;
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
          _nearbyStationsListenable.value = const [];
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
          _nearbyStationsListenable.value = const [];
        }
        return; // 提早結束，不浪費資源抓取無用的模糊定位
      }

      // 3. 權限與精確度都完美通過，開始真實定位
      Position? currentPos = await LocationService.getCurrentPosition();

      if (!mounted || !_isAppActive || _isStationRouteOpen) return;

      if (currentPos == null) {
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _errorMessage = '無法取得定位，請確認是否已開啟手機的 GPS 功能。';
            _isLoading = false;
          });
          _nearbyStationsListenable.value = const [];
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
        _nearbyStationsListenable.value = List.unmodifiable(inRangeStations);
      }
    } catch (e) {
      debugPrint("Error fetching location: $e");
      if (mounted) {
        setState(() {
          _hasPermission = false;
          _errorMessage = '存取定位失敗，請至系統設定檢查權限狀態。';
          _isLoading = false;
        });
        _nearbyStationsListenable.value = const [];
      }
    } finally {
      _isUpdatingLocation = false;
      if (_refreshAfterCurrentLocation &&
          mounted &&
          _isAppActive &&
          !_isStationRouteOpen) {
        _refreshAfterCurrentLocation = false;
        unawaited(_updateNearbyStations());
      }
    }
  }

  Future<void> _offerLocationSettings() async {
    if (!mounted) return;
    final shouldOpenSettings = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '定位權限目前已關閉',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: const Text(
            'Near 會尊重你的選擇，不會自動開啟系統設定。若你想使用附近站點功能，可以自行前往設定開啟定位權限。',
            style: TextStyle(color: AppColors.bodyText, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('稍後再說'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('前往設定'),
            ),
          ],
        );
      },
    );
    if (shouldOpenSettings == true) {
      await Geolocator.openAppSettings();
    }
  }

  /// Manually trigger a refresh, request permission, or offer a Settings link.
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
        if (mounted) {
          setState(() {
            _hasPermission = false;
            _errorMessage = '定位權限目前已關閉；你可以稍後再試，或自行前往系統設定開啟。';
          });
          _nearbyStationsListenable.value = const [];
        }
        await _offerLocationSettings();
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
              _nearbyStationsListenable.value = const [];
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
          _nearbyStationsListenable.value = const [];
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
        _nearbyStationsListenable.value = const [];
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
    WidgetsBinding.instance.removeObserver(this);
    _stopRefreshTimer();
    _nearbyStationsListenable.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090A),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return StationExpeditionScene(
      stations: _hasPermission ? _nearbyStations : const [],
      isLoading: _isLoading,
      errorMessage: !_isLoading && !_hasPermission ? _errorMessage : null,
      onRetry: _retryFetchingLocation,
      onBack: () => Navigator.maybePop(context),
      onOpenRV: _openOwnRV,
      onOpenStationList: _showStationList,
      onStationTap: _enterStation,
    );
  }

  Future<void> _openOwnRV() async {
    if (_isStationRouteOpen) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('請先登入，再進入自己的房車。')));
      return;
    }
    _isStationRouteOpen = true;
    _stopRefreshTimer();
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RVPage(
            uid: uid,
            ownerName: AppData.stationUser?.uid == uid
                ? AppData.stationUser?.userName
                : null,
          ),
        ),
      );
    } finally {
      if (mounted) {
        _isStationRouteOpen = false;
        if (_isAppActive) {
          await _updateNearbyStations();
          if (mounted) _startRefreshTimer();
        }
      }
    }
  }

  Future<void> _enterStation(Station station) async {
    if (_isEnteringStation) return;
    setState(() {
      _isEnteringStation = true;
      _isStationRouteOpen = true;
    });
    _stopRefreshTimer();

    try {
      // 每日走訪紀錄不影響聊天室讀取與站點權限，背景執行即可。
      // 服務內仍保留 SQLite 去重與 Firestore transaction，避免改變資料語意。
      unawaited(StationService.trackStationVisit(station.id));
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => ChatRoomPage(station: station)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isStationRouteOpen = false;
          _isEnteringStation = false;
        });
        if (_isAppActive) {
          _startRefreshTimer();
          // 返回選站頁後先恢復點擊；定位刷新不再阻塞下一次進站。
          unawaited(_updateNearbyStations());
        }
      }
    }
  }

  void _showStationList() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (sheetContext) {
        return FractionallySizedBox(
          heightFactor: 0.72,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0xFF15191A),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: Color(0xFF546F6D))),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  const SizedBox(height: 11),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF52615F),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 13),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '可停靠避難所',
                                style: TextStyle(
                                  color: AppColors.titleText,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                '即時定位範圍內的站點',
                                style: TextStyle(
                                  color: AppColors.bodyText,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                          color: AppColors.bodyText,
                          tooltip: '關閉',
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFF2E3938)),
                  Expanded(
                    child: ValueListenableBuilder<List<Station>>(
                      valueListenable: _nearbyStationsListenable,
                      builder: (context, stations, child) {
                        if (stations.isEmpty) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(28),
                              child: Text(
                                '風暴中暫時沒有可停靠訊號',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.bodyText),
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: stations.length,
                          itemBuilder: (context, index) {
                            final station = stations[index];
                            return _buildStationCard(
                              station,
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _enterStation(station);
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStationCard(Station station, {required VoidCallback onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF202526),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF354644)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.softShadow,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _isEnteringStation ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF263C3B),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF527C79)),
                  ),
                  child: const Icon(
                    Icons.cell_tower_rounded,
                    color: Color(0xFF78BDB8),
                    size: 24,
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
                          color: AppColors.titleText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        station.nameEn,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.bodyText,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF728B89),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
