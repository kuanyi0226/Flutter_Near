// lib/services/radio_service.dart

import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';
import 'package:near/materials/app_data.dart';

class RadioService {
  final String stationId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final Random _random = Random();

  RadioService({required this.stationId});

  /// 檢查並更新每日轉台次數 (每個站點獨立計算)
  Future<bool> canTuneRadio(String userId) async {
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final tuneRef = _firestore
        .collection('users')
        .doc(userId)
        .collection('radio_tunes')
        .doc(stationId);

    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(tuneRef);

      String? lastTuneDate;
      int tuneCount = 0;

      if (snapshot.exists) {
        final data = snapshot.data()!;
        lastTuneDate = data['lastTuneDate'] as String?;
        tuneCount = data['tuneCount'] ?? 0;
      }

      if (lastTuneDate != todayStr) {
        transaction.set(tuneRef, {'lastTuneDate': todayStr, 'tuneCount': 1});
        return true;
      } else if (tuneCount < AppData.RadioUseLimit) {
        transaction.update(tuneRef, {'tuneCount': tuneCount + 1});
        return true;
      }
      return false;
    });
  }

  /// 20% 記憶殘片 / 20% 系統音 / 60% 全世界錄音
  Future<String> getTunedAudioUrl() async {
    int roll = _random.nextInt(100);

    if (roll < 25) {
      // 20%: 截獲記憶殘片
      // 隨機抽選碎片序號 (1~50)，目前只有 basketball_boy
      int fragIndex = _random.nextInt(50) + 1;

      final List<String> memoryCharacters = [
        'basketball_boy',
        'ballerina',
        'dame',
        'supreme_empress',
      ];
      String selectedCharacter =
          memoryCharacters[_random.nextInt(memoryCharacters.length)];

      // 🌟 回傳一個特殊格式的字串給前端判定
      return '[MEMORY]$selectedCharacter:$fragIndex';
    } else if (roll < 40) {
      // 20%: 播放官方/系統音檔
      return await _getRandomAudioFromFolder('radio/official');
    } else {
      // 60%: 播放全世界倖存者的留言 (統一讀取 radio/stations)
      String globalUrl = await _getRandomAudioFromFolder('radio/stations');

      // 防呆：如果全世界都還沒有人錄音，就退回播放雜音
      if (globalUrl.isEmpty) {
        return await _storage.ref('radio/noise.m4a').getDownloadURL();
      }
      return globalUrl;
    }
  }

  /// 從指定資料夾隨機抽取一個音檔
  Future<String> _getRandomAudioFromFolder(String folderPath) async {
    try {
      final ListResult result = await _storage.ref(folderPath).listAll();
      if (result.items.isEmpty) return '';

      final randomRef = result.items[_random.nextInt(result.items.length)];
      return await randomRef.getDownloadURL();
    } catch (e) {
      return '';
    }
  }

  /// 上傳玩家錄音 (儲存至全世界共用的 radio/stations 資料夾)
  Future<void> uploadStationRecord(String filePath, String userId) async {
    // 🌟 統一存入全域資料夾
    final folderRef = _storage.ref('radio/stations');

    try {
      final ListResult result = await folderRef.listAll();

      // 🌟 因為是全世界共用，將保留上限擴充到 1000 則
      if (result.items.length >= 1000) {
        final refToDelete = result.items[_random.nextInt(result.items.length)];
        await refToDelete.delete();
      }

      // 檔名加入 stationId 方便後續追蹤來源
      final fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${stationId}_$userId.m4a';
      final fileRef = folderRef.child(fileName);

      await fileRef.putFile(
        File(filePath),
        SettableMetadata(contentType: 'audio/mp4'),
      );
    } catch (e) {
      throw Exception('上傳全域廣播紀錄失敗');
    }
  }
}
