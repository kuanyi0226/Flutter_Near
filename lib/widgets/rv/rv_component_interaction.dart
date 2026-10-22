import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../services/rv/rv_service.dart';
import '../../services/station/radio_service.dart';
import '../../screens/diary_page.dart';
import 'rv_records_sheet.dart';
import 'rv_flowerpot_sheet.dart';
import 'rv_message_board_sheet.dart';

/// 集中管理功能槽開啟的頁面；新增功能槽時不需要把專屬 Widget 塞進 RVPage。
abstract final class RVComponentInteractionLauncher {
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
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => SizedBox(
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
        );
      case RVComponentInteraction.flowerpot:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => RVFlowerpotSheet(
            ownerUid: uid,
            potNumber: flowerpotNumber,
            component: component,
            owner: editable,
            service: service,
            onStatusChanged: onStatusChanged,
          ),
        );
      case RVComponentInteraction.messageBoard:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          useSafeArea: true,
          builder: (context) => FractionallySizedBox(
            heightFactor: .9,
            child: RVMessageBoardSheet(
              ownerUid: uid,
              owner: editable,
              service: service,
            ),
          ),
        );
    }
  }
}
