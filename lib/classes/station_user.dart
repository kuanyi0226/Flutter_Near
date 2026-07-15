class StationUser {
  final String uid;
  final String userName;
  final String? imgUrl;
  final int coin;
  final int old_world_gold;
  final Map<String, dynamic> notification;
  final Map<String, dynamic> energy;

  StationUser({
    required this.uid,
    this.userName = '匿名用戶',
    this.imgUrl,
    this.coin = 0,
    this.old_world_gold = 0,
    this.notification = const {'mail': false},
    this.energy = const {'current': 100, 'lastUpdated': ''},
  });

  factory StationUser.fromJson(Map<String, dynamic> json) {
    return StationUser(
      uid: json['uid'] ?? '',
      userName: json['userName'] ?? '匿名用戶',
      imgUrl: json['imgUrl'],
      coin: json['coin'] ?? 0,
      old_world_gold: json['old_world_gold'] ?? 0,
      notification: json['notification'] != null
          ? Map<String, dynamic>.from(json['notification'])
          : {'mail': false},
      energy: json['energy'] != null
          ? Map<String, dynamic>.from(json['energy'])
          : {'current': 100, 'lastUpdated': ''},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'userName': userName,
      'imgUrl': imgUrl,
      'coin': coin,
      'notification': notification,
      'energy': energy,
    };
  }
}
