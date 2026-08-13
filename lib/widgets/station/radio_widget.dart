// lib/widgets/radio_widget.dart

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../services/station/radio_service.dart';
import '../../materials/app_data.dart';
import '../../services/avatar_service.dart';
import '../../materials/avatar_info.dart';
import '../../materials/app_colors.dart';
import 'studio_widget.dart';

class RadioWidget extends StatefulWidget {
  final String stationId;

  const RadioWidget({super.key, required this.stationId});

  @override
  State<RadioWidget> createState() => _RadioWidgetModeState();
}

class _RadioWidgetModeState extends State<RadioWidget> {
  int _selectedMode = 0;

  late final RadioService _studioService;
  Map<String, dynamic> _studioInventory = <String, dynamic>{};
  bool _studioInventoryLoading = true;
  String? _studioInventoryError;

  @override
  void initState() {
    super.initState();
    _studioService = RadioService(stationId: widget.stationId);
    _loadStudioInventoryOnce();
  }

  Future<void> _loadStudioInventoryOnce() async {
    final user = AppData.stationUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        _studioInventoryLoading = false;
        _studioInventoryError = '使用者尚未登入。';
      });
      return;
    }

    try {
      final inventory = await _studioService.loadUserInventory(user.uid);
      if (!mounted) return;
      setState(() {
        _studioInventory = inventory;
        _studioInventoryLoading = false;
        _studioInventoryError = null;
      });
    } catch (e) {
      debugPrint('[RadioWidget] initial inventory load failed: $e');
      if (!mounted) return;
      setState(() {
        _studioInventoryLoading = false;
        _studioInventoryError = '無法讀取背包資料，請稍後重新進入站點。';
      });
    }
  }

  void _updateStudioInventory(Map<String, dynamic> inventory) {
    if (!mounted) return;
    setState(() {
      _studioInventory = Map<String, dynamic>.from(inventory);
    });
  }

  @override
  void dispose() {
    unawaited(_studioService.disposeStudioAudio());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Container(
            height: 44,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _RadioModeButton(
                    selected: _selectedMode == 0,
                    icon: Icons.radio_rounded,
                    label: '收音機',
                    onTap: () => setState(() => _selectedMode = 0),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _RadioModeButton(
                    selected: _selectedMode == 1,
                    icon: Icons.graphic_eq_rounded,
                    label: '錄音室',
                    onTap: () => setState(() => _selectedMode = 1),
                  ),
                ),
              ],
            ),
          ),
        ),

        Expanded(
          child: IndexedStack(
            index: _selectedMode,
            sizing: StackFit.expand,
            children: [
              ColoredBox(
                color: const Color(0xFF2C2C2C),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _OriginalRadioWidget(stationId: widget.stationId),
                ),
              ),
              StudioWidget(
                stationId: widget.stationId,
                radioService: _studioService,
                inventory: _studioInventory,
                inventoryLoading: _studioInventoryLoading,
                inventoryError: _studioInventoryError,
                onInventoryChanged: _updateStudioInventory,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RadioModeButton extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _RadioModeButton({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primaryBlue : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? AppColors.backgroundDark : AppColors.bodyText,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? AppColors.backgroundDark
                    : AppColors.titleText,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OriginalRadioWidget extends StatefulWidget {
  final String stationId;

  const _OriginalRadioWidget({super.key, required this.stationId});

  @override
  State<_OriginalRadioWidget> createState() => _OriginalRadioWidgetState();
}

class _OriginalRadioWidgetState extends State<_OriginalRadioWidget>
    with TickerProviderStateMixin {
  late RadioService _radioService;

  final AudioPlayer _mainAudioPlayer = AudioPlayer();
  final AudioPlayer _staticAudioPlayer = AudioPlayer();

  final AudioRecorder _audioRecorder = AudioRecorder();
  String? _recordFilePath;
  String? _noiseUrl;
  bool _isPlaying = false;

  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  double _knobRotation = 0.0;
  double _tuningProgress = 0.0;
  bool _isTuning = false;

  late AnimationController _flickerController;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _radioService = RadioService(stationId: widget.stationId);
    _preloadNoiseUrl();

    _mainAudioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlaying = false);
    });

    _flickerController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 100),
        )..addStatusListener((status) {
          if (_isTuning && status == AnimationStatus.completed) {
            _flickerController.duration = Duration(
              milliseconds: 50 + _random.nextInt(150),
            );
            _flickerController.reverse();
          } else if (_isTuning && status == AnimationStatus.dismissed) {
            _flickerController.forward();
          }
        });
  }

  Future<void> _preloadNoiseUrl() async {
    try {
      _noiseUrl = await FirebaseStorage.instance
          .ref('radio/noise.m4a')
          .getDownloadURL();
    } catch (e) {
      debugPrint('Error preloading white noise from storage: $e');
    }
  }

  @override
  void dispose() {
    _mainAudioPlayer.dispose();
    _staticAudioPlayer.dispose();
    _audioRecorder.dispose();
    _recordTimer?.cancel();
    _flickerController.dispose();
    super.dispose();
  }

  void _onKnobPanUpdate(DragUpdateDetails details) {
    if (_isTuning || _isRecording) return;

    if (_isPlaying) {
      _mainAudioPlayer.stop();
      _isPlaying = false;
    }

    // Knob center coordinates (Size is 80x80, so center is at 40, 40)
    const double centerX = 40.0;
    const double centerY = 40.0;

    // Current and previous finger positions relative to the widget
    final Offset currentPosition = details.localPosition;
    final Offset previousPosition = currentPosition - details.delta;

    // Calculate absolute angles using atan2
    final double currentAngle = atan2(
      currentPosition.dy - centerY,
      currentPosition.dx - centerX,
    );
    final double previousAngle = atan2(
      previousPosition.dy - centerY,
      previousPosition.dx - centerX,
    );

    // Calculate the difference in angle
    double deltaAngle = currentAngle - previousAngle;

    // Handle the boundary wrap-around at -pi / pi to prevent jumping
    if (deltaAngle > pi) {
      deltaAngle -= 2 * pi;
    } else if (deltaAngle < -pi) {
      deltaAngle += 2 * pi;
    }

    setState(() {
      // Add the true rotation delta
      _knobRotation += deltaAngle;
      // Convert angular movement into tuning progress
      _tuningProgress += (deltaAngle.abs() * 100);
    });

    // Trigger radio tuning when progress reaches the threshold
    if (_tuningProgress > 250) {
      _tuningProgress = 0;
      _tuneRadio();
    }
  }

  Future<void> _tuneRadio() async {
    setState(() => _isTuning = true);
    _flickerController.forward();
    final userId = AppData.stationUser?.uid ?? '';

    try {
      if (_noiseUrl != null) {
        await _staticAudioPlayer.setReleaseMode(ReleaseMode.loop);
        await _staticAudioPlayer.play(UrlSource(_noiseUrl!), volume: 0.6);
      }

      final futures = await Future.wait([
        _radioService.canTuneRadio(userId),
        Future.delayed(Duration(milliseconds: 1000 + _random.nextInt(1000))),
      ]);

      bool canTune = futures[0] as bool;

      if (!canTune) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('收音機過熱... 本站點今天已轉台 ${AppData.RadioUseLimit} 次。'),
            ),
          );
        }
        await _staticAudioPlayer.stop();
        _stopTuningEffect();
        return;
      }

      // 🌟 獲取訊號 (可能是音檔 URL，也可能是記憶殘片特殊字串)
      String resultUrlOrMemory = await _radioService.getTunedAudioUrl();

      await _staticAudioPlayer.stop();

      // 🌟 判斷是否為記憶殘片
      if (resultUrlOrMemory.startsWith('[MEMORY]')) {
        // 解析字串 (例如: "[MEMORY]basketball_boy:15")
        final parts = resultUrlOrMemory.substring(8).split(':');
        final avatarId = parts[0];
        final fragIndex = int.parse(parts[1]);

        // 寫入背包 (自動防呆防重複，不浪費 Firebase 讀取次數)
        await AvatarService.saveMemoryFragment(userId, avatarId, fragIndex);

        // 跳出展示視窗
        if (mounted) _showMemoryDialog(avatarId, fragIndex);
      } else {
        // 播放正常的音檔
        await _mainAudioPlayer.play(UrlSource(resultUrlOrMemory));
        if (mounted) setState(() => _isPlaying = true);
      }
    } catch (e) {
      debugPrint('Radio tuning exception: $e');
      await _staticAudioPlayer.stop();
    } finally {
      _stopTuningEffect();
    }
  }

  // 🌟 新增：展示記憶殘片的華麗對話框
  void _showMemoryDialog(String avatarId, int index) {
    final def = AvatarDictionary.get(avatarId);
    // 找出對應的殘片
    final fragment = def.fragments.firstWhere(
      (f) => f.index == index,
      orElse: () => def.fragments.first,
    );

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF161816),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Column(
            children: [
              const Icon(
                Icons.memory_rounded,
                color: Colors.cyanAccent,
                size: 36,
              ),
              const SizedBox(height: 8),
              Text(
                '截獲記憶殘片 #${fragment.index}',
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顯示該角色的圓形小頭像
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.cyanAccent),
                    image: DecorationImage(
                      image: AssetImage(def.imagePath),
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${def.nameZh}',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 16),
                // 殘片內容展示區
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    fragment.content,
                    style: const TextStyle(
                      color: Colors.white,
                      height: 1.6,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Center(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  '封存',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _stopTuningEffect() {
    if (mounted) {
      setState(() => _isTuning = false);
      _flickerController.stop();
      _flickerController.value = 0.0;
    }
  }

  Future<void> _startRecording() async {
    if (await _audioRecorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      _recordFilePath = '${dir.path}/radio_temp.m4a';

      // 🌟 保留清晰的收音設定，確保不會變成一團糊糊的電流聲
      final config = const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
        autoGain: true,
      );

      await _audioRecorder.start(config, path: _recordFilePath!);

      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 5) {
          _stopRecordingAndUpload();
        }
      });
    }
  }

  Future<void> _stopRecordingAndUpload() async {
    if (!_isRecording) return;

    _recordTimer?.cancel();
    final path = await _audioRecorder.stop();
    await _radioService.prepareStudioAudioOutput();
    if (mounted) {
      setState(() => _isRecording = false);
    }

    if (path != null && AppData.stationUser != null) {
      try {
        await _radioService.uploadStationRecord(path, AppData.stationUser!.uid);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('全域廣播訊號已發射。'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        debugPrint('Failed to submit broadcast: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height, // 由整個手機高度決定；父層會約束為目前可用的剩餘高度
      padding: const EdgeInsets.all(24.0),
      decoration: const BoxDecoration(
        color: Color(0xFF2C2C2C),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        children: [
          // 🌟 新增這段情境說明文字
          const Text(
            '這是一台舊世界的收音機，\n會收到來自世界各地的聲音，也可能獲得記憶殘片，\n每天使用次數有限，小心使用過熱',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white54, // 廢土風稍微暗一點的字體
              fontSize: 13,
              height: 1.5, // 增加行距讓排版更好看
            ),
          ),
          const SizedBox(height: 16), // 與下方的頻率面板保持距離

          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade800, width: 3),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 🌟 加上 FittedBox 防止 108 掉下去
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: const Text(
                    '88  92  96  100  104  108',
                    style: TextStyle(
                      color: Colors.white54,
                      letterSpacing: 6,
                      fontSize: 12,
                    ),
                  ),
                ),

                // Red tuning needle (Moves horizontally left and right)
                Positioned(
                  bottom: 10,
                  left: 20,
                  right: 20,
                  child: Align(
                    // Map the infinite knob rotation to a -1.0 to 1.0 horizontal translation
                    alignment: Alignment(sin(_knobRotation), 0.0),
                    child: Container(
                      width: 2,
                      height: 70,
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        // Added a subtle glow effect for the post-apocalyptic vibe
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red,
                            blurRadius: 4,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                Positioned(
                  top: 12,
                  left: 16,
                  child: AnimatedBuilder(
                    animation: _flickerController,
                    builder: (context, child) {
                      double opacity = _isPlaying
                          ? 1.0
                          : (_isTuning ? _flickerController.value : 0.2);
                      return Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.redAccent.withValues(
                                alpha: opacity,
                              ),
                              boxShadow: opacity > 0.5
                                  ? [
                                      BoxShadow(
                                        color: Colors.redAccent,
                                        blurRadius: 8,
                                      ),
                                    ]
                                  : [],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'TUNE',
                            style: TextStyle(
                              color: Colors.redAccent.withValues(
                                alpha: opacity,
                              ),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          GestureDetector(
            onPanUpdate: _onKnobPanUpdate,
            child: Transform.rotate(
              angle: _knobRotation,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.grey.shade800,
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 10,
                      offset: Offset(0, 5),
                    ),
                  ],
                  gradient: RadialGradient(
                    center: const Alignment(-0.2, -0.2),
                    radius: 0.8,
                    colors: [Colors.grey.shade600, Colors.grey.shade900],
                  ),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    width: 4,
                    height: 12,
                    color: Colors.white54,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),
          const Text(
            '← 左右滑動旋鈕來搜索訊號 →',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),

          const Spacer(),

          GestureDetector(
            onLongPress: _startRecording,
            onLongPressUp: _stopRecordingAndUpload,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: _isRecording ? 70 : 60,
              height: _isRecording ? 70 : 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isRecording ? Colors.red : Colors.red.shade900,
                border: Border.all(color: Colors.white24, width: 2),
                boxShadow: _isRecording
                    ? [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.5),
                          blurRadius: 15,
                          spreadRadius: 5,
                        ),
                      ]
                    : [],
              ),
              child: Center(
                child: _isRecording
                    ? Text(
                        '00:0$_recordSeconds',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      )
                    : const Icon(Icons.mic, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '長按發送語音留言 (最長 5 秒)',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
