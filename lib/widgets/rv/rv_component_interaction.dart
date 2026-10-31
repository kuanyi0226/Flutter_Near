import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../services/rv/rv_service.dart';
import '../../services/station/radio_service.dart';
import '../../screens/diary_page.dart';
import 'rv_records_sheet.dart';
import 'rv_flowerpot_sheet.dart';
import 'rv_message_board_sheet.dart';
import 'rv_avatar_projector_sheet.dart';

/// 集中管理功能槽開啟的頁面；新增功能槽時不需要把專屬 Widget 塞進 RVPage。
abstract final class RVComponentInteractionLauncher {
  /// BottomSheet 是獨立路由；在彈層內建立 Messenger，確保房車互動提示
  /// 顯示在卡片上方，不會被底層頁面的 Messenger 擋住。
  static Widget _sheetWithMessenger(Widget child) => ScaffoldMessenger(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Builder(
            builder: (context) => GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: child,
            ),
          ),
        ],
      ),
    ),
  );

  static Future<void> open({
    required BuildContext context,
    required String uid,
    required String ownerName,
    required RVComponent component,
    required RadioService radio,
    required bool editable,
    required RVService service,
    required int flowerpotNumber,
    required ValueChanged<RVStatus> onStatusChanged,
    required Future<bool> Function(List<String>) onRecordsSave,
    required Future<bool> Function(
      String text,
      RVMessageBoardTextAlignment alignment,
    )
    onMessageBoardTextSave,
    required Future<bool> Function(String? avatarId, bool effectEnabled)
    onAvatarProjectionSave,
    ValueChanged<bool>? onRecordsEditingChanged,
  }) async {
    switch (component.info.interaction) {
      case RVComponentInteraction.none:
        return;
      case RVComponentInteraction.diary:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DiaryPage(userId: uid, userName: ownerName),
          ),
        );
      case RVComponentInteraction.records:
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => _sheetWithMessenger(
            SizedBox(
              height: MediaQuery.sizeOf(context).height * .9,
              child: RVRecordsSheet(
                uid: uid,
                component: component,
                radio: radio,
                editable: editable,
                onSave: onRecordsSave,
                onEditingChanged: onRecordsEditingChanged,
              ),
            ),
          ),
        );
      case RVComponentInteraction.flowerpot:
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => _sheetWithMessenger(
            RVFlowerpotSheet(
              ownerUid: uid,
              potNumber: flowerpotNumber,
              component: component,
              owner: editable,
              service: service,
              onStatusChanged: onStatusChanged,
            ),
          ),
        );
      case RVComponentInteraction.messageBoard:
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => _sheetWithMessenger(
            FractionallySizedBox(
              heightFactor: .9,
              child: RVMessageBoardSheet(
                ownerUid: uid,
                owner: editable,
                component: component,
                service: service,
                onTextSave: onMessageBoardTextSave,
              ),
            ),
          ),
        );
      case RVComponentInteraction.avatarProjector:
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => _sheetWithMessenger(
            FractionallySizedBox(
              heightFactor: .9,
              child: RVAvatarProjectorSheet(
                ownerUid: uid,
                owner: editable,
                component: component,
                service: service,
                onSave: onAvatarProjectionSave,
              ),
            ),
          ),
        );
    }
  }
}
