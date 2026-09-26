// lib/screens/drawer/profile_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../classes/station_user.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart';
import '../../services/guard_service.dart';
import 'other_settings_page.dart';
import 'badge_wall_page.dart';
import 'making_profile_page.dart';
import '../../widgets/avatar_projection_widget.dart';
import '../../materials/avatar_info.dart';

/// 使用者大頭照專用快取。
///
/// 網路大頭照會保留 15 天；在期限內再次開啟個人頁面時，會優先使用
/// 本機快取，不需要重新下載相同圖片。
class ProfileAvatarCacheManager {
  ProfileAvatarCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_profile_avatar_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 100,
      repo: JsonCacheInfoRepository(
        databaseName: 'near_profile_avatar_cache_v1',
      ),
      fileService: HttpFileService(),
    ),
  );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ScrollController _scrollController = ScrollController();
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _profileStream;
  bool _isLoading = false;
  bool _isFocusMode = false;

  @override
  void initState() {
    super.initState();
    final uid = AppData.stationUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _profileStream = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<String?> _requestCurrentPassword() {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordConfirmationDialog(
        inputDecoration: _buildInputDecoration('輸入目前密碼'),
      ),
    );
  }

  Future<void> _handleDeleteAccount() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null || _isLoading) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            '永久刪除帳號？',
            style: TextStyle(
              color: Colors.redAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            '刪除後將無法復原，登入帳號與使用者資料都會被永久移除。',
            style: TextStyle(color: AppColors.bodyText, height: 1.55),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: const Text('永久刪除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    String? password;
    final usesPassword = firebaseUser.providerData.any(
      (provider) => provider.providerId == EmailAuthProvider.PROVIDER_ID,
    );
    if (usesPassword) {
      password = await _requestCurrentPassword();
      if (password == null || password.isEmpty || !mounted) return;
    }

    setState(() => _isLoading = true);
    try {
      await AuthService.deleteCurrentAccount(password: password);
      if (!mounted) return;

      // 回到最底層頁面；App 的登入狀態監聽會因 Firebase Auth 帳號
      // 已刪除而顯示登入頁。
      Navigator.of(
        context,
        rootNavigator: true,
      ).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (error) {
      final message = switch (error.code) {
        'wrong-password' || 'invalid-credential' => '密碼不正確，請重新輸入',
        'requires-recent-login' => '登入時間過久，請重新登入後再刪除帳號',
        'reauthentication-cancelled' => '已取消身分驗證',
        _ => error.message ?? '刪除帳號失敗',
      };
      _showMessage(message);
    } on FirebaseFunctionsException catch (error) {
      _showMessage(error.message ?? '伺服器無法刪除帳號，請稍後再試');
    } catch (error) {
      _showMessage('刪除帳號失敗：$error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // 💡 建立符合設計規範的統一輸入框樣式
  InputDecoration _buildInputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: AppColors.bodyText),
      filled: true,
      fillColor: AppColors.backgroundDark, // 💡 使用較深背景突出輸入框[cite: 26, 27]
      counterStyle: const TextStyle(color: AppColors.bodyText),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16.0), // 💡 採用溫馨的 16.0 圓角[cite: 26]
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16.0),
        borderSide: const BorderSide(color: Colors.transparent),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16.0),
        borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16.0,
        vertical: 14.0,
      ),
    );
  }

  Future<void> _handleEditName() async {
    final user = AppData.stationUser;
    if (user == null) return;

    final nameController = TextEditingController(text: user.userName);

    final String? newName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor:
              AppColors.cardBackground, // 💡 套用設計規範深色材質[cite: 26, 27]
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.0),
          ), // 💡 統一圓角[cite: 26]
          title: const Text(
            '修改暱稱',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextField(
            controller: nameController,
            style: const TextStyle(color: AppColors.titleText),
            decoration: _buildInputDecoration('輸入新的暱稱'),
            autofocus: true,
            maxLength: 15,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ), // 💡 採用內文灰[cite: 27]
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(context).pop(nameController.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor:
                    AppColors.backgroundDark, // 💡 高對比反白文字[cite: 27]
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                elevation: 0,
              ),
              child: const Text(
                '儲存',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (newName != null && newName.isNotEmpty && newName != user.userName) {
      setState(() => _isLoading = true);
      try {
        await AuthService.updateUserName(newName);
        _showMessage('暱稱已更新');
      } catch (e) {
        _showMessage('更新失敗：$e');
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleEditAvatar() async {
    final picker = ImagePicker();
    try {
      final XFile? pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
      );
      if (pickedFile == null) return;

      setState(() => _isLoading = true);
      unawaited(GuardService.preload().catchError((_) {}));

      final bytes = await pickedFile.readAsBytes();

      img.Image? originalImage = img.decodeImage(bytes);
      if (originalImage == null) throw Exception('圖片解析失敗');

      int minLength = originalImage.width < originalImage.height
          ? originalImage.width
          : originalImage.height;

      int x = (originalImage.width - minLength) ~/ 2;
      int y = (originalImage.height - minLength) ~/ 2;

      img.Image croppedImage = img.copyCrop(
        originalImage,
        x: x,
        y: y,
        width: minLength,
        height: minLength,
      );

      img.Image resizedImage = img.copyResize(
        croppedImage,
        width: 256,
        height: 256,
      );

      List<int> jpgBytes = img.encodeJpg(resizedImage, quality: 85);

      final avatarBytes = Uint8List.fromList(jpgBytes);
      final nsfwScore = await GuardService.simplePhotoAudit(avatarBytes);
      if (nsfwScore > GuardService.nsfwThreshold) {
        _showMessage('偵測到敏感圖片，更換頭像失敗');
        return;
      }

      await AuthService.updateProfileImage(avatarBytes);

      _showMessage('大頭貼已更新');
    } on GuardException catch (error) {
      _showMessage(error.message);
    } catch (e) {
      _showMessage('上傳圖片失敗：$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 🌟 修改：加入「無稱號」選項的處理邏輯
  Future<void> _handleSelectTitle(List<String> currentTitles) async {
    if (currentTitles.isEmpty) {
      _showMessage('目前沒有可用的稱號');
      return;
    }

    final user = AppData.stationUser;
    if (user == null) return;

    List<String> rawTitles = currentTitles
        .map((t) => t.replaceFirst('[selected]', ''))
        .toList();
    String currentlySelected = '';
    for (String t in currentTitles) {
      if (t.startsWith('[selected]')) {
        currentlySelected = t.replaceFirst('[selected]', '');
        break;
      }
    }

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor:
              AppColors.cardBackground, // 💡 套用設計規範深色材質[cite: 26, 27]
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.0),
          ), // 💡 統一圓角[cite: 26]
          title: const Text(
            '選擇稱號',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: rawTitles.length + 1, // 🌟 +1 給無稱號選項
              itemBuilder: (context, index) {
                // 🌟 選項 0: 無稱號
                if (index == 0) {
                  final isSelected = currentlySelected.isEmpty;
                  return ListTile(
                    title: Text(
                      '無稱號',
                      style: TextStyle(
                        color: isSelected
                            ? AppColors.primaryBlue
                            : AppColors.titleText,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppColors.primaryBlue,
                          )
                        : null,
                    onTap: () async {
                      Navigator.of(context).pop();
                      if (!isSelected) {
                        setState(() => _isLoading = true);
                        try {
                          // 拔除所有人的 selected 標籤
                          List<String> newTitles = currentTitles
                              .map((t) => t.replaceFirst('[selected]', ''))
                              .toList();

                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(user.uid)
                              .update({'titles': newTitles});
                          _showMessage('已卸下稱號');
                        } catch (e) {
                          _showMessage('更新失敗：$e');
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      }
                    },
                  );
                }

                // 選項 1~N: 實際的稱號
                final title = rawTitles[index - 1];
                final isSelected = title == currentlySelected;
                return ListTile(
                  title: Text(
                    title,
                    style: TextStyle(
                      color: isSelected
                          ? AppColors.primaryBlue
                          : AppColors.titleText,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check_circle,
                          color: AppColors.primaryBlue,
                        )
                      : null,
                  onTap: () async {
                    Navigator.of(context).pop();
                    if (!isSelected) {
                      setState(() => _isLoading = true);
                      try {
                        List<String> newTitles = currentTitles.map((t) {
                          String raw = t.replaceFirst('[selected]', '');
                          return raw == title ? '[selected]$raw' : raw;
                        }).toList();

                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.uid)
                            .update({'titles': newTitles});
                        _showMessage('稱號已更新');
                      } catch (e) {
                        _showMessage('更新失敗：$e');
                      } finally {
                        if (mounted) setState(() => _isLoading = false);
                      }
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ), // 💡 採用內文灰[cite: 27]
            ),
          ],
        );
      },
    );
  }

  // 🌟 修改：與稱號相同的 [selected] 邏輯
  Future<void> _handleSelectAvatar(List<String> currentAvatars) async {
    if (currentAvatars.isEmpty) {
      _showMessage('尚未解鎖任何英靈投影，請前往背包合成記憶殘片');
      return;
    }

    final user = AppData.stationUser;
    if (user == null) return;

    List<String> rawAvatars = currentAvatars
        .map((a) => a.replaceFirst('[selected]', ''))
        .toList();
    String currentlySelected = '';
    for (String a in currentAvatars) {
      if (a.startsWith('[selected]')) {
        currentlySelected = a.replaceFirst('[selected]', '');
        break;
      }
    }

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor:
              AppColors.cardBackground, // 💡 套用設計規範深色材質[cite: 26, 27]
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.0),
          ), // 💡 統一圓角[cite: 26]
          title: const Text(
            '選擇英靈投影',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: rawAvatars.length + 1, // +1 給無投影選項
              itemBuilder: (context, index) {
                // 🌟 選項 0: 無投影
                if (index == 0) {
                  final isSelected = currentlySelected.isEmpty;
                  return ListTile(
                    title: Text(
                      '無投影',
                      style: TextStyle(
                        color: isSelected
                            ? AppColors.primaryBlue
                            : AppColors.titleText,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppColors.primaryBlue,
                          )
                        : null,
                    onTap: () async {
                      Navigator.pop(context);
                      if (!isSelected) {
                        setState(() => _isLoading = true);
                        try {
                          // 拔除所有人身上的 [selected]
                          List<String> newAvatars = currentAvatars
                              .map((a) => a.replaceFirst('[selected]', ''))
                              .toList();
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(user.uid)
                              .update({'avatars': newAvatars});
                          _showMessage('已關閉英靈投影');
                        } catch (e) {
                          _showMessage('更新失敗：$e');
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      }
                    },
                  );
                }

                // 選項 1~N: 實際解鎖的投影
                final avatarId = rawAvatars[index - 1];
                final def = AvatarDictionary.get(avatarId);
                final isSelected = currentlySelected == avatarId;

                return ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      image: DecorationImage(
                        image: AssetImage(def.imagePath),
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                  ),
                  title: Text(
                    def.nameZh,
                    style: TextStyle(
                      color: isSelected
                          ? AppColors.primaryBlue
                          : AppColors.titleText,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(
                          Icons.check_circle,
                          color: AppColors.primaryBlue,
                        )
                      : null,
                  onTap: () async {
                    Navigator.pop(context);
                    if (!isSelected) {
                      setState(() => _isLoading = true);
                      try {
                        List<String> newAvatars = currentAvatars.map((a) {
                          String raw = a.replaceFirst('[selected]', '');
                          return raw == avatarId ? '[selected]$raw' : raw;
                        }).toList();
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.uid)
                            .update({'avatars': newAvatars});
                        _showMessage('已啟動英靈投影');
                      } catch (e) {
                        _showMessage('更新失敗：$e');
                      } finally {
                        if (mounted) setState(() => _isLoading = false);
                      }
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ), // 💡 採用內文灰[cite: 27]
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppData.stationUser;
    final profileStream = _profileStream;
    if (user == null || profileStream == null)
      return const Scaffold(body: Center(child: Text('無法取得使用者資料')));

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: profileStream,
      builder: (context, snapshot) {
        List<String> titles = [];
        List<String> badges = [];
        String callSign = '0000';
        Map<String, dynamic> profileData = <String, dynamic>{};
        List<String> currentAvatars = [];
        String? selectedAvatar;

        // 🌟 新增：用於儲存舊世金餘額
        int oldWorldGold = 0;

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data();
          if (data != null) {
            profileData = Map<String, dynamic>.from(data);
            if (data.containsKey('titles'))
              titles = List<String>.from(data['titles'] ?? []);
            if (data['badges'] is List) {
              badges = (data['badges'] as List).whereType<String>().toList(
                growable: false,
              );
            }
            if (data.containsKey('callSign'))
              callSign = data['callSign'].toString();

            // 🌟 新增：解析舊世金
            if (data.containsKey('old_world_gold')) {
              oldWorldGold = (data['old_world_gold'] ?? 0) as int;
            }

            // 解析 avatars 陣列找尋 [selected] 標籤
            if (data.containsKey('avatars')) {
              currentAvatars = List<String>.from(data['avatars'] ?? []);
              for (String a in currentAvatars) {
                if (a.startsWith('[selected]')) {
                  selectedAvatar = a.replaceFirst('[selected]', '');
                  break;
                }
              }
            }
          }
        }

        AvatarInfoDef? currentAvatarDef;
        if (selectedAvatar != null && selectedAvatar.isNotEmpty) {
          currentAvatarDef = AvatarDictionary.get(selectedAvatar);
        }

        return Scaffold(
          backgroundColor: _isFocusMode
              ? const Color(0xFF0A0A0F)
              : AppColors.backgroundDark,
          appBar: _isFocusMode
              ? null
              : AppBar(
                  backgroundColor: AppColors.backgroundDark,
                  elevation: 0,
                  centerTitle: true,
                  title: const Text(
                    '用戶中心',
                    style: TextStyle(
                      color: AppColors.titleText,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  iconTheme: const IconThemeData(color: AppColors.titleText),
                  actions: [
                    IconButton(
                      icon: const Icon(
                        Icons.account_box_rounded,
                        color: AppColors.primaryBlue,
                      ),
                      tooltip: '製作個人檔案',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MakingProfilePage(
                              user: user,
                              profileData: profileData,
                            ),
                          ),
                        );
                      },
                    ),
                    if (currentAvatarDef != null)
                      IconButton(
                        icon: const Icon(
                          Icons.zoom_out_map_rounded,
                          color: AppColors.primaryBlue,
                        ),
                        tooltip: '欣賞英靈投影',
                        onPressed: () {
                          setState(() => _isFocusMode = true);
                        },
                      ),
                  ],
                ),
          body: Stack(
            children: [
              if (currentAvatarDef != null)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.center,
                    child: AnimatedPadding(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.only(top: _isFocusMode ? 160 : 40),
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 500),
                        opacity: _isFocusMode ? 1.0 : 0.45,
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          scale: _isFocusMode ? 1.05 : 1.0,
                          child: AvatarProjectionWidget(
                            imagePath: currentAvatarDef.imagePath,
                            themeColor: currentAvatarDef.color,
                            width: 400,
                            height: 600,
                            showSparks: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              IgnorePointer(
                ignoring: _isFocusMode,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: _isFocusMode ? 0.0 : 1.0,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        _buildProfileHeader(context, user, titles, callSign),
                        const SizedBox(height: 24),

                        // 🌟 修改：將 oldWorldGold 傳入卡片中
                        _buildWalletCard(user, oldWorldGold),

                        const SizedBox(height: 24),
                        _buildSettingsList(
                          context,
                          titles,
                          currentAvatars,
                          badges,
                        ),
                        const SizedBox(height: 28),
                        TextButton(
                          onPressed: _isLoading ? null : _handleDeleteAccount,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                          ),
                          child: const Text(
                            '刪除帳號',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),

              if (_isFocusMode)
                Positioned(
                  top: 50,
                  right: 20,
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 500),
                    tween: Tween(begin: 0.0, end: 1.0),
                    builder: (context, value, child) {
                      return Opacity(
                        opacity: value,
                        child: IconButton(
                          icon: Icon(
                            Icons.close_fullscreen_rounded,
                            color: currentAvatarDef?.color ?? Colors.cyanAccent,
                            size: 28,
                          ),
                          onPressed: () {
                            setState(() => _isFocusMode = false);
                          },
                        ),
                      );
                    },
                  ),
                ),

              if (_isLoading)
                Container(
                  color: Colors.black.withOpacity(0.5),
                  child: const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileHeader(
    BuildContext context,
    StationUser user,
    List<String> titles,
    String callSign,
  ) {
    String displayTitle = '尚無稱號';
    for (String t in titles) {
      if (t.startsWith('[selected]')) {
        displayTitle = t.replaceFirst('[selected]', '');
        break;
      }
    }

    final String fullCallSign = '${user.userName}#$callSign';

    return Column(
      children: [
        GestureDetector(
          onTap: _handleEditAvatar,
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: user.imgUrl != null && user.imgUrl!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: user.imgUrl!,
                          cacheManager: ProfileAvatarCacheManager.instance,
                          fit: BoxFit.cover,
                          width: 100,
                          height: 100,
                          fadeInDuration: const Duration(milliseconds: 180),
                          placeholder: (_, __) => const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primaryBlue,
                              strokeWidth: 2,
                            ),
                          ),
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.person_rounded,
                            size: 50,
                            color: AppColors.primaryBlue,
                          ),
                        )
                      : const Icon(
                          Icons.person_rounded,
                          size: 50,
                          color: AppColors.primaryBlue,
                        ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                // 💡 修正：移除 BoxDecoration 前面的 const 關鍵字
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue, // 💡 採用科技藍[cite: 27]
                  shape: BoxShape.circle,
                  // 💡 修正：將 BorderSide 替換為 Border.all
                  border: Border.all(
                    color: AppColors.backgroundDark,
                    width: 2,
                  ), // 💡 邊框改為深色背景，減少突兀白[cite: 26]
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 16,
                  color: AppColors.backgroundDark, // 💡 高對比反白[cite: 27]
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 左側保留與右側按鈕等寬的空間，讓暱稱本身仍位於頁面正中央。
              const SizedBox(width: 52),
              Flexible(
                child: Text(
                  user.userName,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.titleText,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  tooltip: '修改暱稱',
                  onPressed: _isLoading ? null : _handleEditName,
                  icon: const Icon(
                    Icons.edit_rounded,
                    size: 19,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.15),
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: AppColors.primaryBlue.withOpacity(0.5)),
          ),
          child: Text(
            displayTitle,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryBlue,
            ),
          ),
        ),

        GestureDetector(
          onTap: () {
            Clipboard.setData(ClipboardData(text: fullCallSign));
            _showMessage('已複製呼號：$fullCallSign');
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors
                  .cardBackground, // 💡 採用 cardBackground 材質[cite: 26, 27]
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white10, width: 0.8), // 💡 精緻暗邊框
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.sensors_rounded,
                  size: 16,
                  color: AppColors.bodyText, // 💡 採用內文灰色[cite: 27]
                ),
                const SizedBox(width: 8),
                Text(
                  '呼號: $fullCallSign',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.bodyText, // 💡 採用內文灰色[cite: 27]
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: AppColors.primaryBlue, // 💡 採用主要科技藍[cite: 27]
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // 🌟 修改：加入 oldWorldGold 參數，並將 UI 改為水平分割設計
  Widget _buildWalletCard(StationUser user, int oldWorldGold) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20.0),
        boxShadow: const [
          BoxShadow(
            color: AppColors.softShadow,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // 左半部：站緣幣
          Expanded(
            child: Row(
              children: [
                const Icon(
                  Icons.monetization_on_rounded,
                  color: Colors.amber,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '站緣幣',
                      style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                    ),
                    Text(
                      '${user.coin}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.titleText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 中間：精緻的垂直分隔線
          Container(height: 36, width: 1, color: Colors.white12),
          const SizedBox(width: 16),

          // 右半部：舊世金
          Expanded(
            child: Row(
              children: [
                const Icon(
                  Icons.toll_rounded, // 與抽卡介面呼應的 icon
                  color: Colors.amber,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '舊世金',
                      style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                    ),
                    Text(
                      '$oldWorldGold',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color.fromARGB(
                          255,
                          142,
                          187,
                          255,
                        ), // 使用科技藍突顯特殊貨幣
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 🌟 將包含 [selected] 標籤的 currentAvatars 陣列傳入
  Widget _buildSettingsList(
    BuildContext context,
    List<String> titles,
    List<String> currentAvatars,
    List<String> badges,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(
        20.0,
      ), // 💡 採用 20.0 圓角，完美包裝列表[cite: 26]
      child: Material(
        color: AppColors.cardBackground, // 💡 採用卡片背景色[cite: 27]
        borderRadius: BorderRadius.circular(20.0),
        child: Column(
          children: [
            _buildListTile(
              icon: Icons.military_tech_rounded,
              title: '徽章牆',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BadgeWallPage(badges: badges),
                  ),
                );
              },
            ),
            const Divider(
              height: 1,
              indent: 56,
              color: Colors.white10,
            ), // 💡 採用極致暗邊界分割線
            _buildListTile(
              icon: Icons.workspace_premium_rounded,
              title: '選擇稱號',
              onTap: () => _handleSelectTitle(titles),
            ),
            const Divider(height: 1, indent: 56, color: Colors.white10),
            _buildListTile(
              icon: Icons.auto_awesome_rounded,
              title: '選擇英靈投影',
              onTap: () => _handleSelectAvatar(currentAvatars),
            ),
            const Divider(height: 1, indent: 56, color: Colors.white10),
            _buildListTile(
              icon: Icons.settings,
              title: '其他設定',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const OtherSettingsPage(),
                  ),
                ).then((_) => setState(() {}));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.backgroundDark, // 💡 設定列表圖示底色，使其具有視覺深度[cite: 27]
          borderRadius: BorderRadius.circular(10.0),
        ),
        child: Icon(
          icon,
          size: 20,
          color: AppColors.primaryBlue,
        ), // 💡 列表圖示採用科技藍增加靈動感[cite: 27]
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.titleText, // 💡 採用標題珍珠白[cite: 27]
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.bodyText,
      ), // 💡 次要箭頭採用內文灰[cite: 27]
      onTap: onTap,
    );
  }
}

class _PasswordConfirmationDialog extends StatefulWidget {
  final InputDecoration inputDecoration;

  const _PasswordConfirmationDialog({required this.inputDecoration});

  @override
  State<_PasswordConfirmationDialog> createState() =>
      _PasswordConfirmationDialogState();
}

class _PasswordConfirmationDialogState
    extends State<_PasswordConfirmationDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _controller.text.trim();
    if (password.isEmpty) return;
    Navigator.of(context).pop(password);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        '確認目前密碼',
        style: TextStyle(
          color: AppColors.titleText,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        style: const TextStyle(color: AppColors.titleText),
        decoration: widget.inputDecoration,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消', style: TextStyle(color: AppColors.bodyText)),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
          ),
          child: const Text('繼續刪除'),
        ),
      ],
    );
  }
}
