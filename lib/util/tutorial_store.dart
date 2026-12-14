import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this device, which accounts have seen the welcome tutorial
/// and each page's guide.
class TutorialStore {
  static String _key(String uid, String? page) =>
      page == null ? 'tutorial_seen_$uid' : 'guide_seen_${page}_$uid';

  static Future<bool> hasSeen(String uid, {String? page}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key(uid, page)) ?? false;
    } catch (_) {
      // If storage is broken, don't show the tutorial on every launch.
      return true;
    }
  }

  static Future<void> markSeen(String uid, {String? page}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(uid, page), true);
    } catch (_) {
      /* Worst case, the tutorial shows once more. */
    }
  }
}
