import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../classes/station_user.dart';
import '../../materials/app_colors.dart';
import '../../services/badge_service.dart';

/// 製作個人檔案卡片的背景快取。背景是分享頁常用資源，保留 15 天即可。
class ProfileBackgroundCacheManager {
  ProfileBackgroundCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_profile_background_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 20,
      repo: JsonCacheInfoRepository(
        databaseName: 'near_profile_background_cache_v1',
      ),
      fileService: HttpFileService(),
    ),
  );
}

class ProfileCardStyle {
  final String id;
  final String nameZh;
  final String backgroundPath;
  final Color textColor;
  final Color mutedTextColor;
  final Color accentColor;
  final Color panelColor;
  final String? directImageUrl;

  const ProfileCardStyle({
    required this.id,
    required this.nameZh,
    required this.backgroundPath,
    required this.textColor,
    required this.mutedTextColor,
    required this.accentColor,
    required this.panelColor,
    this.directImageUrl,
  });

  factory ProfileCardStyle.fromJson(Map<String, dynamic> json) {
    return ProfileCardStyle(
      id: json['id']?.toString().trim() ?? '',
      nameZh: json['nameZh']?.toString().trim() ?? 'Near 風格',
      backgroundPath: json['backgroundPath']?.toString().trim() ?? '',
      textColor: _color(json['textColor'], Colors.white),
      mutedTextColor: _color(json['mutedTextColor'], const Color(0xFFD5D8DF)),
      accentColor: _color(json['accentColor'], const Color(0xFFE2B86B)),
      panelColor: _color(json['panelColor'], const Color(0xB51B1820)),
      directImageUrl: json['imageUrl']?.toString().trim().isNotEmpty == true
          ? json['imageUrl'].toString().trim()
          : null,
    );
  }

  static Color _color(dynamic value, Color fallback) {
    final raw = value?.toString().replaceFirst('#', '').trim() ?? '';
    if (raw.isEmpty) return fallback;
    final normalized = raw.length == 6 ? 'FF$raw' : raw;
    final parsed = int.tryParse(normalized, radix: 16);
    return parsed == null ? fallback : Color(parsed);
  }
}

class _ProfileStatOption {
  final String id;
  final String label;
  final int value;

  const _ProfileStatOption({
    required this.id,
    required this.label,
    required this.value,
  });
}

class MakingProfilePage extends StatefulWidget {
  final StationUser user;
  final Map<String, dynamic> profileData;

  const MakingProfilePage({
    super.key,
    required this.user,
    required this.profileData,
  });

  @override
  State<MakingProfilePage> createState() => _MakingProfilePageState();
}

class _MakingProfilePageState extends State<MakingProfilePage> {
  static const String _styleConfigKey = 'profile_card_styles';
  static const String _storeConfigKey = 'profile_store_links';
  static const String _fallbackStoreJson = '''{
    "schemaVersion": 1,
    "redirectUrl": "https://near-6dcb3.web.app/download",
    "androidStoreUrl": "https://play.google.com/store/apps/details?id=tw.near.app",
    "iosStoreUrl": "https://apps.apple.com/tw/search?term=NEAR"
  }''';

  final GlobalKey _cardKey = GlobalKey();
  final TextEditingController _customTextController = TextEditingController();

  List<ProfileCardStyle> _styles = const <ProfileCardStyle>[];
  ProfileCardStyle? _selectedStyle;
  List<_ProfileStatOption> _stats = const <_ProfileStatOption>[];
  List<String> _selectedStatIds = <String>[];
  final Map<String, Future<String?>> _backgroundUrlCache =
      <String, Future<String?>>{};
  final Map<String, String?> _preloadedBackgroundUrls = <String, String?>{};
  String? _selectedBadgeId;
  String _shareQrData = '';
  bool _showCallSign = true;
  bool _showBadge = true;
  bool _isLoading = true;
  bool _isBusy = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedBadgeId = BadgeService.selectedBadgeId(widget.profileData);
    _customTextController.addListener(_onCardChanged);
    _loadPageData();
  }

  @override
  void dispose() {
    _customTextController
      ..removeListener(_onCardChanged)
      ..dispose();
    super.dispose();
  }

  void _onCardChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPageData() async {
    try {
      final styles = _readStyles(
        FirebaseRemoteConfig.instance.getString(_styleConfigKey),
      );
      final storeConfig = _readStoreConfig(
        FirebaseRemoteConfig.instance.getString(_storeConfigKey),
      );
      await _preloadBackgrounds(styles);

      final results = await Future.wait<Object>([
        FirebaseFirestore.instance
            .collection('users')
            .doc(widget.user.uid)
            .collection('history')
            .doc('station_history')
            .get(),
        FirebaseFirestore.instance
            .collection('users')
            .doc(widget.user.uid)
            .collection('achievements')
            .get(),
      ]);

      final history = results[0] as DocumentSnapshot<Map<String, dynamic>>;
      final achievements = results[1] as QuerySnapshot<Map<String, dynamic>>;
      final statValues = _readStatValues(
        history.data(),
        achievements.docs,
        widget.profileData,
      );
      final availableStats = _statDefinitions(statValues);
      final selected = availableStats.take(5).map((item) => item.id).toList();

      if (!mounted) return;
      setState(() {
        _styles = styles;
        _selectedStyle = styles.isEmpty ? null : styles.first;
        _stats = availableStats;
        _selectedStatIds = selected.isEmpty && availableStats.isNotEmpty
            ? <String>[availableStats.first.id]
            : selected;
        _shareQrData = _buildQrData(storeConfig);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _styles = _readStyles('');
        _selectedStyle = _styles.isEmpty ? null : _styles.first;
        _stats = _statDefinitions(<String, int>{});
        _selectedStatIds = <String>[_stats.first.id];
        _shareQrData = _buildQrData(_readStoreConfig(''));
        _isLoading = false;
        _errorMessage = '部分 Near 資料暫時無法讀取，仍可製作基本檔案卡。';
      });
      debugPrint('MakingProfilePage data load failed: $error');
    }
  }

  List<ProfileCardStyle> _readStyles(String raw) {
    final source = raw.trim();
    if (source.isEmpty) return const <ProfileCardStyle>[];
    try {
      final decoded = jsonDecode(source);
      final entries = decoded is Map ? decoded['styles'] : decoded;
      if (entries is List) {
        final styles = entries
            .whereType<Map>()
            .map(
              (item) =>
                  ProfileCardStyle.fromJson(Map<String, dynamic>.from(item)),
            )
            .where((style) => style.id.isNotEmpty)
            .toList(growable: false);
        if (styles.isNotEmpty) return styles;
      }
    } catch (_) {
      // Invalid Remote Config leaves the style list empty until the next fetch.
    }
    return const <ProfileCardStyle>[];
  }

  Map<String, dynamic> _readStoreConfig(String raw) {
    try {
      final decoded = jsonDecode(raw.trim().isEmpty ? _fallbackStoreJson : raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  String _buildQrData(Map<String, dynamic> config) {
    final redirect = config['redirectUrl']?.toString().trim().isNotEmpty == true
        ? config['redirectUrl'].toString().trim()
        : 'https://near-6dcb3.web.app/download';
    final android = config['androidStoreUrl']?.toString().trim() ?? '';
    final ios = config['iosStoreUrl']?.toString().trim() ?? '';
    try {
      return Uri.parse(redirect)
          .replace(
            queryParameters: <String, String>{'android': android, 'ios': ios},
          )
          .toString();
    } catch (_) {
      return redirect;
    }
  }

  Map<String, int> _readStatValues(
    Map<String, dynamic>? history,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> achievementDocs,
    Map<String, dynamic> profileData,
  ) {
    final values = <String, int>{};
    final stationIds = <String>{};
    for (final key in <String>['station_list', 'station list of map']) {
      final rawEntries = history?[key];
      if (rawEntries is! List) continue;
      for (final item in rawEntries) {
        if (item is Map) {
          final id = item['id']?.toString().trim() ?? '';
          if (id.isNotEmpty) stationIds.add(id);
        }
      }
    }
    values['station_count'] = stationIds.length;

    final inventory = profileData['inventory'] is Map
        ? Map<String, dynamic>.from(profileData['inventory'] as Map)
        : <String, dynamic>{};
    values['vinyl_count'] = _sumInventory(inventory, '[collectable]vinyl_');
    values['brew_count'] = _sumInventory(inventory, '[collectable]brew_');

    for (final doc in achievementDocs) {
      final raw = doc.data()['currentProgress'];
      values[doc.id] = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    }
    return values;
  }

  int _sumInventory(Map<String, dynamic> inventory, String prefix) {
    var total = 0;
    for (final entry in inventory.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final count = entry.value is num
          ? (entry.value as num).toInt()
          : int.tryParse('${entry.value}') ?? 0;
      total += count < 0 ? 0 : count;
    }
    return total;
  }

  List<_ProfileStatOption> _statDefinitions(Map<String, int> values) {
    const labels = <String, String>{
      'station_count': '探索站點',
      'vinyl_count': '收藏唱片',
      'brew_count': '擁有佳釀',
      'chat_count': '聊天室發言',
      'mascot_feed_count': '餵食光精靈',
      'pixel_count': '塗鴉像素',
      'mirage_count': '留下幻象字條',
      'house_count': '星火小屋',
      'coffee_leave_count': '留下咖啡',
      'market_earned_coin_count': '交易所賺取站緣幣',
      'vinyl_craft_count': '製作唱片',
      'regional_event_complete_count': '完成區域異常',
      'civilization_echo_complete_count': '完成文明回響',
      'travel_diary_count': '寫下站點日記',
      'station_wiki_count': '建立站點Wiki',
    };
    return labels.entries
        .map(
          (entry) => _ProfileStatOption(
            id: entry.key,
            label: entry.value,
            value: values[entry.key] ?? 0,
          ),
        )
        .toList(growable: false);
  }

  List<_ProfileStatOption> get _selectedStats {
    final byId = <String, _ProfileStatOption>{
      for (final stat in _stats) stat.id: stat,
    };
    return _selectedStatIds
        .map((id) => byId[id])
        .whereType<_ProfileStatOption>()
        .toList(growable: false);
  }

  String _callSign() {
    final raw = widget.profileData['callSign']?.toString().trim() ?? '';
    return raw.isEmpty ? '0000' : raw;
  }

  Future<String?> _imageUrl(ProfileCardStyle style) {
    return _backgroundUrlCache.putIfAbsent(style.id, () async {
      final directUrl = style.directImageUrl;
      if (directUrl != null) return directUrl;

      final path = style.backgroundPath.trim();
      if (path.isEmpty) return null;

      if (path.startsWith('https://') || path.startsWith('http://')) {
        return path;
      }

      try {
        final reference = path.startsWith('gs://')
            ? FirebaseStorage.instance.refFromURL(path)
            : FirebaseStorage.instance.ref(path);
        return await reference.getDownloadURL();
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> _preloadBackgrounds(List<ProfileCardStyle> styles) async {
    await Future.wait(
      styles.map((style) async {
        final url = await _imageUrl(style);
        _preloadedBackgroundUrls[style.id] = url;
        if (url == null || !mounted) return;
        try {
          await ProfileBackgroundCacheManager.instance.getSingleFile(url);
          if (!mounted) return;
          await precacheImage(
            CachedNetworkImageProvider(
              url,
              cacheManager: ProfileBackgroundCacheManager.instance,
            ),
            context,
          );
        } catch (error) {
          debugPrint('Profile background preload failed (${style.id}): $error');
        }
      }),
    );
  }

  Future<Uint8List> _captureCard({bool forSharing = false}) async {
    final style = _selectedStyle;
    if (style == null) throw StateError('尚未準備卡片風格');

    final backgroundUrl = await _imageUrl(style);
    if (backgroundUrl != null) {
      await ProfileBackgroundCacheManager.instance.getSingleFile(backgroundUrl);
      if (mounted) {
        await precacheImage(
          CachedNetworkImageProvider(
            backgroundUrl,
            cacheManager: ProfileBackgroundCacheManager.instance,
          ),
          context,
        );
      }
    }
    if (_selectedBadgeId != null) {
      final badgeUrl = await BadgeService.imageUrl(_selectedBadgeId!);
      if (badgeUrl != null && mounted) {
        await precacheImage(
          CachedNetworkImageProvider(
            badgeUrl,
            cacheManager: BadgeImageCacheManager.instance,
          ),
          context,
        );
      }
    }
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('卡片尚未完成繪製');
    const pixelRatio = 3.0;
    final sourceImage = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final imageBounds = ui.Rect.fromLTWH(
        0,
        0,
        sourceImage.width.toDouble(),
        sourceImage.height.toDouble(),
      );
      final roundedBounds = ui.RRect.fromRectAndRadius(
        imageBounds,
        const ui.Radius.circular(_ProfileShareCard.cornerRadius * pixelRatio),
      );
      if (forSharing) {
        // 社群 App 可能將 PNG 轉為 JPEG；先鋪深色底，避免透明角被補成白色。
        canvas.drawRect(
          imageBounds,
          ui.Paint()..color = AppColors.backgroundDark,
        );
      }
      canvas.clipRRect(roundedBounds, doAntiAlias: true);
      canvas.drawImage(
        sourceImage,
        ui.Offset.zero,
        ui.Paint()
          ..isAntiAlias = true
          ..filterQuality = ui.FilterQuality.high,
      );

      final picture = recorder.endRecording();
      final roundedImage = await picture.toImage(
        sourceImage.width,
        sourceImage.height,
      );
      picture.dispose();
      try {
        final data = await roundedImage.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) throw StateError('卡片圖片輸出失敗');
        return data.buffer.asUint8List();
      } finally {
        roundedImage.dispose();
      }
    } finally {
      sourceImage.dispose();
    }
  }

  Future<File> _writeShareFile(Uint8List bytes) async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/near_profile_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _shareCard() async {
    if (_isBusy) return;
    final shareBox = context.findRenderObject() as RenderBox?;
    final sharePositionOrigin = shareBox == null
        ? null
        : shareBox.localToGlobal(Offset.zero) & shareBox.size;
    setState(() => _isBusy = true);
    try {
      final bytes = await _captureCard(forSharing: true);
      final file = await _writeShareFile(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'image/png')],
          text: '讓廢土慢慢透過互動的溫暖而升溫 - ${widget.user.userName}',
          subject: 'Near 個人檔案',
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } catch (error) {
      _showMessage('分享失敗，請稍後再試');
      debugPrint('Profile card share failed: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveCard() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final bytes = await _captureCard();
      var granted = await Gal.hasAccess();
      if (!granted) granted = await Gal.requestAccess();
      if (!granted) {
        _showMessage('沒有相簿存取權限');
        return;
      }
      await Gal.putImageBytes(
        bytes,
        album: 'Near',
        name: 'near_profile_${DateTime.now().millisecondsSinceEpoch}',
      );
      _showMessage('已保存到相簿');
    } catch (error) {
      _showMessage('保存圖片失敗，請稍後再試');
      debugPrint('Profile card save failed: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _toggleStat(String id) {
    setState(() {
      if (_selectedStatIds.contains(id)) {
        if (_selectedStatIds.length > 1) _selectedStatIds.remove(id);
      } else if (_selectedStatIds.length < 5) {
        _selectedStatIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: const Text('製作個人檔案'),
        actions: [
          IconButton(
            tooltip: '分享個人檔案',
            onPressed: _isLoading || _isBusy ? null : _shareCard,
            icon: _isBusy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
              children: [
                _buildPreview(),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _buildDisplayControls(),
                const SizedBox(height: 18),
                _buildSectionTitle('Near 資料', '最多選 5 項，長按左側拖曳調整順序'),
                _buildStatsControls(),
                const SizedBox(height: 18),
                _buildSectionTitle('卡片風格', '選擇你喜歡的卡片樣式'),
                _buildStyleControls(),
                const SizedBox(height: 18),
                _buildSectionTitle('卡片文字', '留下一句在 NEAR 的心得'),
                _buildTextControl(),
              ],
            ),
    );
  }

  Widget _buildPreview() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: RepaintBoundary(
          key: _cardKey,
          child: AspectRatio(
            aspectRatio: 4 / 5,
            child: _ProfileShareCard(
              user: widget.user,
              profileData: widget.profileData,
              style: _selectedStyle,
              statItems: _selectedStats,
              showCallSign: _showCallSign,
              showBadge: _showBadge,
              badgeId: _selectedBadgeId,
              customText: _customTextController.text.trim(),
              qrData: _shareQrData,
              creationTime:
                  FirebaseAuth.instance.currentUser?.metadata.creationTime,
              backgroundUrl: _selectedStyle == null
                  ? null
                  : _preloadedBackgroundUrls[_selectedStyle!.id],
              backgroundUrlLoader: _selectedStyle == null
                  ? null
                  : () => _imageUrl(_selectedStyle!),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayControls() {
    return _ControlCard(
      child: Column(
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '顯示呼號',
              style: TextStyle(color: AppColors.titleText),
            ),
            subtitle: Text(
              '#${_callSign()}',
              style: const TextStyle(color: AppColors.bodyText),
            ),
            value: _showCallSign,
            onChanged: (value) => setState(() => _showCallSign = value),
          ),
          const Divider(color: Color(0x223D526A), height: 1),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '顯示佩戴徽章',
              style: TextStyle(color: AppColors.titleText),
            ),
            subtitle: Text(
              _selectedBadgeId == null ? '目前沒有佩戴徽章' : '顯示目前佩戴的徽章',
              style: const TextStyle(color: AppColors.bodyText),
            ),
            value: _showBadge && _selectedBadgeId != null,
            onChanged: _selectedBadgeId == null
                ? null
                : (value) => setState(() => _showBadge = value),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsControls() {
    return _ControlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _selectedStats.length,
            onReorderItem: (oldIndex, newIndex) {
              setState(() {
                final id = _selectedStatIds.removeAt(oldIndex);
                _selectedStatIds.insert(newIndex, id);
              });
            },
            itemBuilder: (context, index) {
              final stat = _selectedStats[index];
              return Container(
                key: ValueKey(stat.id),
                margin: const EdgeInsets.only(bottom: 7),
                decoration: BoxDecoration(
                  color: const Color(0x1A4D94FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          color: AppColors.bodyText,
                          size: 19,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        stat.label,
                        style: const TextStyle(color: AppColors.titleText),
                      ),
                    ),
                    Text(
                      '${stat.value}',
                      style: const TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      tooltip: '移除',
                      onPressed: _selectedStats.length == 1
                          ? null
                          : () => _toggleStat(stat.id),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: AppColors.bodyText,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _stats.map((stat) {
              final selected = _selectedStatIds.contains(stat.id);
              return FilterChip(
                label: Text(stat.label),
                selected: selected,
                onSelected: (_) => _toggleStat(stat.id),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : AppColors.bodyText,
                  fontSize: 12,
                ),
                selectedColor: AppColors.primaryBlue.withOpacity(.85),
                backgroundColor: const Color(0x141E2938),
                checkmarkColor: Colors.white,
                side: BorderSide(
                  color: selected
                      ? AppColors.primaryBlue
                      : const Color(0x223D526A),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleControls() {
    return SizedBox(
      height: 116,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _styles.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final style = _styles[index];
          final selected = style.id == _selectedStyle?.id;
          return GestureDetector(
            onTap: () => setState(() => _selectedStyle = style),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 148,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? style.accentColor : Colors.transparent,
                  width: 2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: style.accentColor.withOpacity(.22),
                          blurRadius: 16,
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FutureBuilder<String?>(
                      future: _imageUrl(style),
                      builder: (context, snapshot) => snapshot.hasData
                          ? CachedNetworkImage(
                              imageUrl: snapshot.data!,
                              cacheManager:
                                  ProfileBackgroundCacheManager.instance,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  Container(color: AppColors.cardBackground),
                            )
                          : Container(color: AppColors.cardBackground),
                    ),
                    Container(color: Colors.black.withOpacity(.35)),
                    Center(
                      child: Text(
                        style.nameZh,
                        style: TextStyle(
                          color: style.textColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTextControl() {
    return _ControlCard(
      child: TextField(
        controller: _customTextController,
        maxLength: 70,
        maxLines: 2,
        style: const TextStyle(color: AppColors.titleText),
        decoration: const InputDecoration(
          hintText: '例如：I Love NEAR !!',
          hintStyle: TextStyle(color: AppColors.bodyText),
          border: InputBorder.none,
          counterStyle: TextStyle(color: AppColors.bodyText),
        ),
      ),
    );
  }
}

class _ControlCard extends StatelessWidget {
  final Widget child;

  const _ControlCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x223D526A)),
      ),
      child: Material(color: Colors.transparent, child: child),
    );
  }
}

class _ProfileShareCard extends StatelessWidget {
  static const double _designWidth = 440;
  static const double _designHeight = 550;
  static const double cornerRadius = 24;

  final StationUser user;
  final Map<String, dynamic> profileData;
  final ProfileCardStyle? style;
  final List<_ProfileStatOption> statItems;
  final bool showCallSign;
  final bool showBadge;
  final String? badgeId;
  final String customText;
  final String qrData;
  final DateTime? creationTime;
  final String? backgroundUrl;
  final Future<String?> Function()? backgroundUrlLoader;

  const _ProfileShareCard({
    required this.user,
    required this.profileData,
    required this.style,
    required this.statItems,
    required this.showCallSign,
    required this.showBadge,
    required this.badgeId,
    required this.customText,
    required this.qrData,
    required this.creationTime,
    required this.backgroundUrl,
    required this.backgroundUrlLoader,
  });

  @override
  Widget build(BuildContext context) {
    final activeStyle =
        style ??
        const ProfileCardStyle(
          id: 'fallback',
          nameZh: 'Near',
          backgroundPath: '',
          textColor: Colors.white,
          mutedTextColor: Color(0xFFD5D8DF),
          accentColor: Color(0xFFE2B86B),
          panelColor: Color(0xC91B1519),
        );
    final days = creationTime == null
        ? null
        : DateTime.now().difference(creationTime!).inDays + 1;
    final dateText = creationTime == null
        ? '加入於 Near'
        : '加入於 ${creationTime!.year.toString().padLeft(4, '0')}/${creationTime!.month.toString().padLeft(2, '0')}/${creationTime!.day.toString().padLeft(2, '0')}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _CardBackground(
            style: activeStyle,
            url: backgroundUrl,
            urlLoader: backgroundUrlLoader,
          ),
          _CardToneOverlay(style: activeStyle),
          FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: _designWidth,
              height: _designHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBranding(activeStyle),
                    const SizedBox(height: 12),
                    _buildIdentity(activeStyle),
                    const SizedBox(height: 8),
                    if (customText.isNotEmpty) ...[
                      FractionallySizedBox(
                        widthFactor: .72,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: double.infinity,
                          height: 28,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.topLeft,
                            child: Text(
                              customText,
                              maxLines: 2,
                              style: TextStyle(
                                color: activeStyle.mutedTextColor,
                                fontSize: 10,
                                height: 1.25,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _buildStats(activeStyle),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: DefaultTextStyle(
                            style: TextStyle(
                              color: activeStyle.mutedTextColor,
                              fontSize: 10,
                              height: 1.5,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '在 NEAR 的第 ${days ?? '-'} 天',
                                  style: TextStyle(
                                    color: activeStyle.textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(dateText),
                              ],
                            ),
                          ),
                        ),
                        if (qrData.isNotEmpty)
                          Container(
                            width: 84,
                            height: 84,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(.18),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            // 高密度 QR 先放大繪製，再縮入白框，避免模組取整後只佔中央。
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: SizedBox(
                                width: 420,
                                height: 420,
                                child: QrImageView(
                                  data: qrData,
                                  version: QrVersions.auto,
                                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                                  padding: const EdgeInsets.all(12),
                                  backgroundColor: Colors.white,
                                  eyeStyle: QrEyeStyle(
                                    eyeShape: QrEyeShape.square,
                                    color: Colors.black,
                                  ),
                                  dataModuleStyle: QrDataModuleStyle(
                                    dataModuleShape: QrDataModuleShape.square,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranding(ProfileCardStyle style) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: style.textColor.withOpacity(.12),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: style.accentColor.withOpacity(.72)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset('assets/img/app_icon.png', fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'NEAR',
                    style: TextStyle(
                      color: style.textColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    ),
                  ),
                  TextSpan(
                    text: ' / SURVIVOR ARCHIVE',
                    style: TextStyle(
                      color: style.mutedTextColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.05,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIdentity(ProfileCardStyle style) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: style.accentColor, width: 1.7),
            boxShadow: [
              BoxShadow(
                color: style.accentColor.withOpacity(.22),
                blurRadius: 12,
              ),
            ],
          ),
          child: ClipOval(
            child: user.imgUrl?.isNotEmpty == true
                ? CachedNetworkImage(
                    imageUrl: user.imgUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        const Icon(Icons.person, color: Colors.white),
                  )
                : const Icon(Icons.person, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        user.userName,
                        maxLines: 1,
                        style: TextStyle(
                          color: style.textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (showBadge && badgeId != null) ...[
                    const SizedBox(width: 7),
                    _BadgeMark(
                      badgeId: badgeId!,
                      accentColor: style.accentColor,
                    ),
                  ],
                ],
              ),
              if (showCallSign)
                Text(
                  '#${profileData['callSign']?.toString().trim().isNotEmpty == true ? profileData['callSign'] : '0000'}',
                  style: TextStyle(
                    color: style.accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: .4,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStats(ProfileCardStyle style) {
    return Align(
      alignment: Alignment.topLeft,
      child: FractionallySizedBox(
        widthFactor: .72,
        alignment: Alignment.topLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: style.panelColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: style.accentColor.withOpacity(.62)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.12),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: statItems.map((stat) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Flexible(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          stat.label,
                          maxLines: 1,
                          style: TextStyle(
                            color: style.textColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 3,
                      child: LayoutBuilder(
                        builder: (context, constraints) => CustomPaint(
                          size: Size(constraints.maxWidth, 8),
                          painter: _DottedLinePainter(style.accentColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${stat.value}',
                          maxLines: 1,
                          style: TextStyle(
                            color: style.textColor,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _CardToneOverlay extends StatelessWidget {
  final ProfileCardStyle style;

  const _CardToneOverlay({required this.style});

  @override
  Widget build(BuildContext context) {
    final lightText = style.textColor.computeLuminance() > .52;
    final tint = lightText ? Colors.black : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tint.withOpacity(lightText ? .22 : .08),
            tint.withOpacity(lightText ? .10 : .02),
            tint.withOpacity(lightText ? .28 : .12),
          ],
        ),
      ),
    );
  }
}

class _CardBackground extends StatelessWidget {
  final ProfileCardStyle style;
  final String? url;
  final Future<String?> Function()? urlLoader;

  const _CardBackground({
    required this.style,
    required this.url,
    required this.urlLoader,
  });

  @override
  Widget build(BuildContext context) {
    if (url != null && url!.isNotEmpty) return _image(url!);
    if (urlLoader == null) return Container(color: const Color(0xFF202331));
    return FutureBuilder<String?>(
      future: urlLoader!(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Container(color: const Color(0xFF202331));
        }
        return _image(snapshot.data!);
      },
    );
  }

  Widget _image(String imageUrl) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: ProfileBackgroundCacheManager.instance,
      fit: BoxFit.cover,
      placeholder: (_, __) => Container(color: const Color(0xFF202331)),
      errorWidget: (_, __, ___) => Container(
        color: const Color(0xFF202331),
        child: const Icon(
          Icons.image_not_supported_outlined,
          color: Colors.white38,
        ),
      ),
    );
  }
}

class _BadgeMark extends StatelessWidget {
  final String badgeId;
  final Color accentColor;

  const _BadgeMark({required this.badgeId, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: BadgeService.imageUrl(badgeId),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.isNotEmpty) {
          return SizedBox.square(
            dimension: 28,
            child: CachedNetworkImage(
              imageUrl: snapshot.data!,
              cacheManager: BadgeImageCacheManager.instance,
              fit: BoxFit.contain,
              placeholder: (_, __) => const SizedBox.shrink(),
              errorWidget: (_, __, ___) => Icon(
                Icons.workspace_premium_rounded,
                color: accentColor,
                size: 22,
              ),
            ),
          );
        }
        return Icon(
          Icons.workspace_premium_rounded,
          color: accentColor,
          size: 22,
        );
      },
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  final Color color;

  const _DottedLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(.65)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 5) {
      canvas.drawCircle(Offset(x, size.height / 2), .75, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
