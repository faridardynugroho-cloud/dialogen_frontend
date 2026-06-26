import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UuidService {
  static const _key = 'player_uuid';

  static Future<String> getOrCreate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String? uuid = prefs.getString(_key);
      if (uuid == null) {
        uuid = const Uuid().v4();
        await prefs.setString(_key, uuid);
      }
      return uuid;
    } catch (e) {
      // Fallback: generate UUID sementara (tidak persistent)
      // tapi ini jarang terjadi di production
      return const Uuid().v4();
    }
  }
}