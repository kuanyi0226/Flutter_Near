// lib/services/info_center_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class InfoCenterService {
  final String stationId;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  InfoCenterService({required this.stationId});

  // 統一使用 info_center/events 單一文件記錄所有活動，節省讀取次數
  DocumentReference get _eventsDoc => _db
      .collection('stations')
      .doc(stationId)
      .collection('info_center')
      .doc('events');

  Stream<DocumentSnapshot> streamEvents() {
    return _eventsDoc.snapshots();
  }

  Future<void> createEvent({
    required String title,
    required DateTime time,
    required String location,
    required int requiredPeople,
    required String proposerId,
    required String proposerName,
    required String notes,
  }) async {
    final eventId = 'event_${DateTime.now().millisecondsSinceEpoch}';

    final newEvent = {
      'id': eventId,
      'title': title,
      'time': Timestamp.fromDate(time),
      'location': location,
      'requiredPeople': requiredPeople,
      'proposerId': proposerId,
      'proposerName': proposerName,
      'notes': notes,
      'participants': [proposerId], // 發起人預設加入
    };

    // 使用 merge: true 寫入單一 Document 中的 Map
    await _eventsDoc.set({
      'events': {eventId: newEvent},
    }, SetOptions(merge: true));
  }

  Future<void> joinEvent(String eventId, String userId) async {
    await _eventsDoc.update({
      'events.$eventId.participants': FieldValue.arrayUnion([userId]),
    });
  }

  Future<void> deleteEvent(String eventId) async {
    await _eventsDoc.update({'events.$eventId': FieldValue.delete()});
  }
}
