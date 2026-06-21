class StationUser {
  final String uid;
  final String userName;
  final String? imgUrl;
  final int coin;
  final Map<String, dynamic> notification;

  StationUser({
    required this.uid,
    this.userName = '匿名用戶',
    this.imgUrl,
    this.coin = 0,
    this.notification = const {'mail': false},
  });

  factory StationUser.fromJson(Map<String, dynamic> json) {
    return StationUser(
      uid: json['uid'] ?? '',
      userName: json['userName'] ?? '匿名用戶',
      imgUrl: json['imgUrl'],
      coin: json['coin'] ?? 0,
      notification: json['notification'] != null
          ? Map<String, dynamic>.from(json['notification'])
          : {'mail': false},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'userName': userName,
      'imgUrl': imgUrl,
      'coin': coin,
      'notification': notification,
    };
  }
}
