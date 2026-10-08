import 'package:shared_preferences/shared_preferences.dart';

class SearchHistoryService {
  static const String _key = 'global_search_recent_history';
  static const int _maxItems = 8;

  static final SearchHistoryService _instance = SearchHistoryService._internal();
  factory SearchHistoryService() => _instance;
  SearchHistoryService._internal();

  Future<List<String>> getRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_key) ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> addSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return await getRecentSearches();

    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> list = prefs.getStringList(_key) ?? [];
      // Remove if already exists to move to top
      list.removeWhere((item) => item.toLowerCase() == trimmed.toLowerCase());
      list.insert(0, trimmed);
      if (list.length > _maxItems) {
        list = list.sublist(0, _maxItems);
      }
      await prefs.setStringList(_key, list);
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> removeSearch(String query) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> list = prefs.getStringList(_key) ?? [];
      list.removeWhere((item) => item.toLowerCase() == query.trim().toLowerCase());
      await prefs.setStringList(_key, list);
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> clearAllSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}
