import '../classes/station_user.dart';

class AppData {
  static const String app_version = "V1.1.0";
  static const String email = 'near.taiwan@gmail.com';

  static StationUser? stationUser;
  static Set<String> blockedUserIds = <String>{};
  static String? checkinDate; // for daliy check in

  static int MascotFullLimit = 2;
  static const int RadioUseLimit = 10;
  static const int CheckInCoin = 1;
  static const int DimTime = 20; //Dimensional Connection Minutes
  static const int MirageNoteLength = 10;
  // Guardian gacha configuration
  static const double guardianBaseRate = 0.01;
  static const double guardianFeaturedShare = 0.70;
  static const int guardianPityPulls = 80;
  static const int guardianNormalTicketCost = 1;
  static const int guardianSacredGoldCost = 10;

  // 一般祈願池尚未決定，因此保持空陣列，UI 會停用一般祈願。
  static const List<String> guardianNormalPool = <String>[
    'konohanasakuya_hime',
    'caishen',
  ];

  static const String house_name = "星火小屋";
}
