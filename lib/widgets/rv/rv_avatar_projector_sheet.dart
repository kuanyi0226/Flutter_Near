import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../materials/app_colors.dart';
import '../../materials/avatar_info.dart';
import '../../services/rv/rv_service.dart';
import 'rv_avatar_projector_art.dart';
import 'rv_room_scene.dart';

class RVAvatarProjectorSheet extends StatefulWidget {
  final String ownerUid;
  final bool owner;
  final RVComponent component;
  final RVService service;
  final Future<bool> Function(String? avatarId, bool effectEnabled) onSave;

  const RVAvatarProjectorSheet({
    super.key,
    required this.ownerUid,
    required this.owner,
    required this.component,
    required this.service,
    required this.onSave,
  });

  @override
  State<RVAvatarProjectorSheet> createState() => _RVAvatarProjectorSheetState();
}

class _RVAvatarProjectorSheetState extends State<RVAvatarProjectorSheet> {
  late RVComponent _component;
  Future<List<String>>? _ownedAvatarIds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _component = widget.component;
    if (widget.owner) {
      _ownedAvatarIds = widget.service.loadOwnedAvatarIds(widget.ownerUid);
    }
  }

  Future<void> _chooseAvatar() async {
    if (_saving) return;
    try {
      final ids = await _ownedAvatarIds ?? const <String>[];
      if (!mounted) return;
      final available = ids
          .where(AvatarDictionary.avatars.containsKey)
          .toList(growable: false);
      if (available.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('目前沒有可使用的英靈投影。')));
        return;
      }
      final selected = await showDialog<String?>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '選擇英靈投影',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: SizedBox(
            width: 360,
            height: MediaQuery.sizeOf(context).height * .52,
            child: ListView.builder(
              itemCount: available.length,
              itemBuilder: (context, index) {
                final avatar = AvatarDictionary.get(available[index]);
                final isSelected = avatar.id == _component.avatarId;
                return ListTile(
                  selected: isSelected,
                  selectedTileColor: avatar.color.withValues(alpha: .1),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      avatar.imagePath,
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                    ),
                  ),
                  title: Text(
                    avatar.nameZh,
                    style: const TextStyle(color: AppColors.titleText),
                  ),
                  subtitle: Text(
                    avatar.nameEn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.bodyText),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle, color: avatar.color)
                      : null,
                  onTap: () => Navigator.pop(context, avatar.id),
                );
              },
            ),
          ),
          actions: [
            if (_component.avatarId != null)
              TextButton(
                onPressed: () => Navigator.pop(context, ''),
                child: const Text('清除投影'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
          ],
        ),
      );
      if (!mounted || selected == null) return;
      final nextId = selected.isEmpty ? null : selected;
      if (nextId == _component.avatarId) return;
      setState(() => _saving = true);
      final saved = await widget.onSave(nextId, _component.avatarEffectEnabled);
      if (!mounted) return;
      if (saved) {
        setState(() => _component = _component.withAvatarId(nextId));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(nextId == null ? '已清除英靈投影。' : '已更換英靈投影。')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setEffectEnabled(bool enabled) async {
    if (_saving || enabled == _component.avatarEffectEnabled) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave(_component.avatarId, enabled);
      if (!mounted) return;
      if (saved) {
        setState(
          () => _component = _component.withAvatarProjection(
            avatarId: _component.avatarId,
            effectEnabled: enabled,
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(enabled ? '已開啟投影特效。' : '已關閉投影特效。')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarId = _component.avatarId;
    final avatar = avatarId == null ? null : AvatarDictionary.get(avatarId);
    final fragments = avatar == null
        ? const <AvatarMemoryFragment>[]
        : ([...avatar.fragments]..sort((a, b) => a.index.compareTo(b.index)));

    return Material(
      color: AppColors.cardBackground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.bodyText.withValues(alpha: .42),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  const Icon(Icons.view_in_ar_outlined, color: RVPalette.cream),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      avatar?.nameZh ?? '英靈投影儀',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.owner)
                    TextButton.icon(
                      onPressed: _saving ? null : _chooseAvatar,
                      icon: _saving
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.swap_horiz_rounded),
                      label: Text(avatar == null ? '選擇投影' : '更換投影'),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 190,
              child: Center(
                child: SizedBox(
                  width: 108,
                  height: 189,
                  child: RVAvatarProjectorArt(component: _component),
                ),
              ),
            ),
            if (widget.owner && avatar != null)
              SwitchListTile.adaptive(
                key: const ValueKey('rv-avatar-projector-effect-toggle'),
                value: _component.avatarEffectEnabled,
                onChanged: _saving ? null : _setEffectEnabled,
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: const Text(
                  '投影特效',
                  style: TextStyle(color: AppColors.titleText),
                ),
                subtitle: Text(
                  _component.avatarEffectEnabled ? '顯示動態英靈投影' : '顯示原始英靈投影',
                  style: const TextStyle(color: AppColors.bodyText),
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: avatar == null
                  ? Center(
                      child: Text(
                        widget.owner ? '目前是空的，請選擇要展示的英靈投影。' : '主人尚未設定英靈投影。',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.bodyText),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: fragments.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final fragment = fragments[index];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.backgroundDark,
                            borderRadius: BorderRadius.circular(14),
                            border: Border(
                              left: BorderSide(color: avatar.color, width: 3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '殘片 #${fragment.index}',
                                style: TextStyle(
                                  color: avatar.color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                fragment.content,
                                style: const TextStyle(
                                  color: AppColors.titleText,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
