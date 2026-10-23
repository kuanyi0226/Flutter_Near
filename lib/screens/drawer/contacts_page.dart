import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/avatar_cache_manager.dart';
import '../../services/contact_service.dart';
import '../../widgets/interest_widgets.dart';

class ContactsPage extends StatefulWidget {
  final bool selectionMode;

  const ContactsPage({super.key, this.selectionMode = false});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  final ContactService _contactService = ContactService();

  List<ContactEntry> _contacts = const <ContactEntry>[];
  bool _isLoading = true;
  String? _errorMessage;

  String? get _uid {
    final uid = AppData.stationUser?.uid.trim();
    return uid == null || uid.isEmpty ? null : uid;
  }

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    final uid = _uid;
    if (uid == null) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = '目前無法取得使用者資料';
      });
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final contacts = await _contactService.loadContacts(uid);
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = _displayError(error);
      });
    }
  }

  Future<void> _showAddContactDialog() async {
    final uid = _uid;
    if (uid == null) return;
    final nicknameController = TextEditingController();
    final callSignController = TextEditingController();
    bool submitting = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: AppColors.cardBackground,
            title: const Text(
              '新增聯絡人',
              style: TextStyle(color: AppColors.titleText),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nicknameController,
                    enabled: !submitting,
                    maxLength: 40,
                    style: const TextStyle(color: AppColors.titleText),
                    decoration: const InputDecoration(
                      labelText: '暱稱',
                      labelStyle: TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: callSignController,
                    enabled: !submitting,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    style: const TextStyle(color: AppColors.titleText),
                    decoration: const InputDecoration(
                      labelText: '呼號（4 位數字）',
                      labelStyle: TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final nickname = nicknameController.text.trim();
                        final callSign = callSignController.text.trim();
                        if (nickname.isEmpty ||
                            !RegExp(r'^\d{4}$').hasMatch(callSign)) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(content: Text('請輸入暱稱與 4 位數字呼號')),
                          );
                          return;
                        }
                        setDialogState(() => submitting = true);
                        try {
                          await _contactService.addManualContact(
                            ownerUid: uid,
                            nickname: nickname,
                            callSign: callSign,
                          );
                          if (!dialogContext.mounted) return;
                          Navigator.of(dialogContext).pop();
                          await _loadContacts();
                        } catch (error) {
                          if (!mounted || !dialogContext.mounted) return;
                          setDialogState(() => submitting = false);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text(_displayError(error))),
                          );
                        }
                      },
                child: submitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('新增'),
              ),
            ],
          ),
        ),
      );
    } finally {
      nicknameController.dispose();
      callSignController.dispose();
    }
  }

  Future<void> _confirmDelete(ContactEntry contact) async {
    final uid = _uid;
    if (uid == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text(
          '刪除聯絡人？',
          style: TextStyle(color: AppColors.titleText),
        ),
        content: Text(
          '確定要刪除「${contact.nickname}」的聯絡資訊嗎？',
          style: const TextStyle(color: AppColors.bodyText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _contactService.deleteContact(ownerUid: uid, contact: contact);
      await _loadContacts();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_displayError(error))));
    }
  }

  void _showInterestCard(ContactEntry contact) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ResonanceCard(
          data: contact.toResonanceCard(),
          messenger: messenger,
        ),
      ),
    );
  }

  String _displayError(Object error) => error
      .toString()
      .replaceFirst('Invalid argument(s): ', '')
      .replaceFirst('Bad state: ', '')
      .replaceFirst('Exception: ', '');

  Widget _buildAvatar(ContactEntry contact) {
    if (contact.avatarPath.isEmpty) {
      return const CircleAvatar(
        radius: 24,
        backgroundColor: Color(0xFF27313A),
        child: Icon(Icons.person_outline_rounded, color: AppColors.bodyText),
      );
    }
    return ClipOval(
      child: SizedBox.square(
        dimension: 48,
        child: CachedNetworkImage(
          imageUrl: contact.avatarPath,
          cacheManager: NearAvatarCacheManager.instance,
          fit: BoxFit.cover,
          placeholder: (_, _) => const ColoredBox(
            color: Color(0xFF27313A),
            child: Center(
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          errorWidget: (_, _, _) => const ColoredBox(
            color: Color(0xFF27313A),
            child: Icon(
              Icons.person_outline_rounded,
              color: AppColors.bodyText,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: Text(widget.selectionMode ? '選擇聯絡人' : '通訊錄'),
        actions: [
          IconButton(
            tooltip: '新增聯絡人',
            onPressed: _showAddContactDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.bodyText),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _loadContacts, child: const Text('重試')),
            ],
          ),
        ),
      );
    }
    if (_contacts.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '通訊錄還沒有聯絡人\n可以手動新增，或在配對後交換呼號。',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.bodyText, height: 1.6),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadContacts,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _contacts.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final contact = _contacts[index];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            onTap: widget.selectionMode
                ? () => Navigator.of(context).pop(contact)
                : null,
            onLongPress: () => _confirmDelete(contact),
            leading: _buildAvatar(contact),
            title: Text(
              contact.nickname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              '呼號 ${contact.callSign}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.bodyText),
            ),
            trailing: contact.isMatched
                ? IconButton(
                    tooltip: '查看興趣小卡',
                    onPressed: () => _showInterestCard(contact),
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFD7B56D),
                    ),
                  )
                : widget.selectionMode
                ? const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.bodyText,
                  )
                : null,
          );
        },
      ),
    );
  }
}
