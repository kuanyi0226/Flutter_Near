import '../classes/station_user.dart';

class AppData {
  static String app_version = "beta V0.0.0";

  static StationUser? stationUser;
  static String? checkinDate; // for daliy check in

  static int MascotFullLimit = 2;
  static const int RadioUseLimit = 1000;
  static const int CheckInCoin = 3;
  static const int DimTime = 20; //Dimensional Connection Minutes
  static const int MirageNoteLength = 10;

  static const String house_name = "星火小屋";
}
