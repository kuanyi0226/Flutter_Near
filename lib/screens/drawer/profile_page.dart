// lib/screens/drawer/profile_page.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import '../../classes/station_user.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _isLoading = false;

  /// notivation bar
  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// edit name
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

  /// pick photo, to jpg, scaling, upload
  Future<void> _handleEditAvatar() async {
    final picker = ImagePicker();
    try {
      // 1. pick photo from gallery
      final XFile? pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
      );
      if (pickedFile == null) return;

      setState(() => _isLoading = true);

      // 2. read image bytes
      final bytes = await pickedFile.readAsBytes();

      // 3. image processing
      img.Image? originalImage = img.decodeImage(bytes);
      if (originalImage == null) throw Exception('圖片解析失敗');

      // cut to sqaure
      int minLength = originalImage.width < originalImage.height
          ? originalImage.width
          : originalImage.height;

      // caculate the origine of X, Y, make sure it's centered
      int x = (originalImage.width - minLength) ~/ 2;
      int y = (originalImage.height - minLength) ~/ 2;

      // cut
      img.Image croppedImage = img.copyCrop(
        originalImage,
        x: x,
        y: y,
        width: minLength,
        height: minLength,
      );
      // --------------------------------------------------------

      // 4. scaling to 256x256
      img.Image resizedImage = img.copyResize(
        croppedImage, // 注意這裡傳入的是裁切後的 croppedImage
        width: 256,
        height: 256,
      );

      // 5. tranfer to jpg
      List<int> jpgBytes = img.encodeJpg(resizedImage, quality: 85);

      // 6. upload
      await AuthService.updateProfileImage(Uint8List.fromList(jpgBytes));

      _showMessage('大頭貼已更新');
    } catch (e) {
      _showMessage('上傳圖片失敗：$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppData.stationUser;

    return Scaffold(
      backgroundColor: AppColors.backgroundIvory,
      appBar: AppBar(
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
      ),
      body: user == null
          ? const Center(child: Text('無法取得使用者資料'))
          : Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Column(
                    children: [
                      _buildProfileHeader(context, user),
                      const SizedBox(height: 24),
                      _buildWalletCard(user),
                      const SizedBox(height: 24),
                      _buildSettingsList(context),
                    ],
                  ),
                ),
                // Loading
                if (_isLoading)
                  Container(
                    color: Colors.black.withOpacity(0.3),
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  /// Top: avataar, nickname, uid
  Widget _buildProfileHeader(BuildContext context, StationUser user) {
    return Column(
      children: [
        // avatar
        GestureDetector(
          onTap: _handleEditAvatar,
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.1),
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
              // avatar edit icon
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

        // nickname
        Text(
          user.userName,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ),
        const SizedBox(height: 8),

        // UID
        GestureDetector(
          onTap: () {
            Clipboard.setData(ClipboardData(text: user.uid));
            _showMessage('已複製 UID');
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
                  Icons.tag_rounded,
                  size: 14,
                  color: AppColors.bodyText,
                ),
                const SizedBox(width: 4),
                Text(
                  'UID: ${user.uid.length > 8 ? user.uid.substring(0, 8) + "..." : user.uid}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.bodyText,
                  ),
                ),
                const SizedBox(width: 6),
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

  /// Near coin card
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

  /// settings and function list
  Widget _buildSettingsList(BuildContext context) {
    return Container(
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
      child: Column(
        children: [
          _buildListTile(
            icon: Icons.edit_rounded,
            title: '編輯個人暱稱',
            onTap: _handleEditName,
          ),
          const Divider(height: 1, indent: 56, color: Colors.black12),
          _buildListTile(
            icon: Icons.notifications_rounded,
            title: '通知設定',
            onTap: () {
              _showMessage('通知設定開發中...');
            },
          ),
          const Divider(height: 1, indent: 56, color: Colors.black12),
          _buildListTile(
            icon: Icons.privacy_tip_rounded,
            title: '隱私權與安全',
            onTap: () {
              _showMessage('隱私權設定開發中...');
            },
          ),
        ],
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
