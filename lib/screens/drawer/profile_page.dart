// lib/screens/drawer/profile_page.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../classes/station_user.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart';
import 'notification_settings_page.dart';
import '../../widgets/avatar_projection_widget.dart';
import '../../materials/avatar_info.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _isLoading = false;
  bool _isFocusMode = false;

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleEditName() async {
    final user = AppData.stationUser;
    if (user == null) return;

    final nameController = TextEditingController(text: user.userName);

    final String? newName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('修改暱稱'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(hintText: '輸入新的暱稱'),
            autofocus: true,
            maxLength: 15,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(context).pop(nameController.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
              ),
              child: const Text('儲存', style: TextStyle(color: Colors.white)),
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

      await AuthService.updateProfileImage(Uint8List.fromList(jpgBytes));

      _showMessage('大頭貼已更新');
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
          title: const Text('選擇稱號'),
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
              child: const Text('取消', style: TextStyle(color: Colors.grey)),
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
          title: const Text('選擇英靈投影'),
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
              child: const Text('取消', style: TextStyle(color: Colors.grey)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppData.stationUser;
    if (user == null)
      return const Scaffold(body: Center(child: Text('無法取得使用者資料')));

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        List<String> titles = [];
        String callSign = '0000';

        // 🌟 改變讀取邏輯：讀取含有 [selected] 標籤的陣列
        List<String> currentAvatars = [];
        String? selectedAvatar;

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null) {
            if (data.containsKey('titles'))
              titles = List<String>.from(data['titles'] ?? []);
            if (data.containsKey('callSign'))
              callSign = data['callSign'].toString();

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
              ? const Color(0xFF050A0E)
              : AppColors.backgroundIvory,
          appBar: _isFocusMode
              ? null
              : AppBar(
                  backgroundColor: AppColors.backgroundIvory,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        _buildProfileHeader(context, user, titles, callSign),
                        const SizedBox(height: 24),
                        _buildWalletCard(user),
                        const SizedBox(height: 24),
                        // 🌟 把整個 currentAvatars 陣列傳進去供選單操作
                        _buildSettingsList(context, titles, currentAvatars),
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
                  color: Colors.black.withValues(alpha: 0.3),
                  child: const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryBlue,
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
                  color: AppColors.primaryBlue.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  image: user.imgUrl != null && user.imgUrl!.isNotEmpty
                      ? DecorationImage(
                          image: NetworkImage(user.imgUrl!),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: user.imgUrl == null || user.imgUrl!.isEmpty
                    ? const Icon(
                        Icons.person_rounded,
                        size: 50,
                        color: AppColors.primaryBlue,
                      )
                    : null,
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          user.userName,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ),
        const SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.primaryBlue.withValues(alpha: 0.5),
            ),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.black12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.sensors_rounded,
                  size: 16,
                  color: AppColors.bodyText,
                ),
                const SizedBox(width: 6),
                Text(
                  '呼號: $fullCallSign',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.bodyText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: AppColors.primaryBlue,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWalletCard(StationUser user) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: AppColors.softShadow,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            children: [
              Icon(
                Icons.monetization_on_rounded,
                color: Colors.amber,
                size: 28,
              ),
              SizedBox(width: 12),
              Text(
                '站緣幣',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.titleText,
                ),
              ),
            ],
          ),
          Text(
            '${user.coin}',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryBlue,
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
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(
        color: Colors.white,
        elevation: 4,
        shadowColor: AppColors.softShadow,
        borderRadius: BorderRadius.circular(24),
        child: Column(
          children: [
            _buildListTile(
              icon: Icons.edit_rounded,
              title: '編輯個人暱稱',
              onTap: _handleEditName,
            ),
            const Divider(height: 1, indent: 56, color: Colors.black12),
            _buildListTile(
              icon: Icons.military_tech_rounded,
              title: '選擇稱號',
              onTap: () => _handleSelectTitle(titles),
            ),
            const Divider(height: 1, indent: 56, color: Colors.black12),
            _buildListTile(
              icon: Icons.auto_awesome_rounded,
              title: '選擇英靈投影',
              onTap: () => _handleSelectAvatar(currentAvatars),
            ),
            const Divider(height: 1, indent: 56, color: Colors.black12),
            _buildListTile(
              icon: Icons.notifications_rounded,
              title: '通知設定',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const NotificationSettingsPage(),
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
          color: AppColors.backgroundIvory,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: AppColors.titleText),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.titleText,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black38),
      onTap: onTap,
    );
  }
}
