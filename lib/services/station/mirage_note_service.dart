// lib/services/mirage_note_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../classes/mirage_note.dart';
import '../../materials/app_data.dart';

class MirageNoteService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  MirageNoteService({required this.stationId});

  /// Reference to the mirages collection for this specific station
  CollectionReference get _miragesCol =>
      _firestore.collection('stations').doc(stationId).collection('mirages');

  /// Creates and leaves a new mirage note at the station
  Future<void> leaveNote({
    required String content,
    required bool showOnCover,
  }) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('使用者未登入');

    final newNote = MirageNote(
      id: '', // Firestore will auto-generate the ID
      stationId: stationId,
      senderId: user.uid,
      senderName: user.userName,
      content: content,
      timestamp: DateTime.now(),
      showOnCover: showOnCover,
    );

    await _miragesCol.add(newNote.toJson());
  }

  /// Streams the list of available notes NOT written by the current user
  Stream<List<MirageNote>> streamAvailableNotes() {
    final currentUserId = AppData.stationUser?.uid ?? '';

    return _miragesCol
        .where('senderId', isNotEqualTo: currentUserId)
        .orderBy(
          'senderId',
        ) // Firestore requires ordering by the filtered field first
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return MirageNote.fromJson(data, doc.id);
              })
              .where((note) => !AppData.blockedUserIds.contains(note.senderId))
              .toList(),
        );
  }

  /// Atomically picks up a specific note using a Transaction.
  /// Guarantees "Burn After Reading" - if two users click the same tile exactly
  /// at the same time, only one gets it, and the document is permanently deleted.
  Future<MirageNote?> pickUpNote(String noteId) async {
    final targetDocRef = _miragesCol.doc(noteId);

    try {
      return await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(targetDocRef);

        if (!snapshot.exists) {
          // Note was snatched by someone else milliseconds ago!
          return null;
        }

        // Extract data
        final noteData = snapshot.data() as Map<String, dynamic>;
        final note = MirageNote.fromJson(noteData, snapshot.id);

        // Burn after reading: Delete immediately from database
        transaction.delete(targetDocRef);

        return note;
      });
    } catch (e) {
      debugPrint("Error picking up note: $e");
      rethrow;
    }
  }
}
