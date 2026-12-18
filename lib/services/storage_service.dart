import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/download_item.dart';

class StorageService {
  StorageService([this._prefs]);

  static const String _downloadsKey = 'baixa_ai_downloads_v1';
  static const String _settingsKey = 'baixa_ai_settings_v1';
  static const String _lastYtdlpUpdateKey = 'baixa_ai_last_ytdlp_update_v1';
  static const String _lastUpdateCheckAtKey = 'last_update_check_at';
  static const String _ignoredUpdateVersionKey = 'ignored_update_version';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<List<DownloadItem>> loadDownloads({bool reload = false}) async {
    final prefs = await _getPrefs();
    if (reload) {
      await prefs.reload();
    }
    final raw = prefs.getString(_downloadsKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(DownloadItem.fromJson)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDownloads(List<DownloadItem> items) async {
    final prefs = await _getPrefs();
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_downloadsKey, encoded);
  }

  Future<List<DownloadItem>> upsertDownload(DownloadItem item) async {
    final items = await loadDownloads();
    final index = items.indexWhere((e) => e.id == item.id);
    if (index >= 0) {
      items[index] = item;
    } else {
      items.insert(0, item);
    }
    await saveDownloads(items);
    return items;
  }

  Future<List<DownloadItem>> deleteDownload(String id) async {
    final items = await loadDownloads();
    items.removeWhere((e) => e.id == id);
    await saveDownloads(items);
    return items;
  }

  Future<void> clearDownloads() async {
    final prefs = await _getPrefs();
    await prefs.remove(_downloadsKey);
  }

  Future<AppSettings> loadSettings({bool reload = false}) async {
    final prefs = await _getPrefs();
    if (reload) {
      await prefs.reload();
    }
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return const AppSettings();
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings.fromJson(decoded);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _getPrefs();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<DateTime?> loadLastYtdlpUpdate({bool reload = false}) async {
    final prefs = await _getPrefs();
    if (reload) {
      await prefs.reload();
    }
    final raw = prefs.getString(_lastYtdlpUpdateKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return DateTime.tryParse(raw);
  }

  Future<void> saveLastYtdlpUpdate(DateTime timestamp) async {
    final prefs = await _getPrefs();
    await prefs.setString(_lastYtdlpUpdateKey, timestamp.toIso8601String());
  }

  Future<DateTime?> loadLastUpdateCheckAt({bool reload = false}) async {
    final prefs = await _getPrefs();
    if (reload) {
      await prefs.reload();
    }
    final raw = prefs.getString(_lastUpdateCheckAtKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return DateTime.tryParse(raw);
  }

  Future<void> saveLastUpdateCheckAt(DateTime timestamp) async {
    final prefs = await _getPrefs();
    await prefs.setString(_lastUpdateCheckAtKey, timestamp.toIso8601String());
  }

  Future<String?> loadIgnoredUpdateVersion({bool reload = false}) async {
    final prefs = await _getPrefs();
    if (reload) {
      await prefs.reload();
    }
    final raw = prefs.getString(_ignoredUpdateVersionKey);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    return raw.trim();
  }

  Future<void> saveIgnoredUpdateVersion(String? version) async {
    final prefs = await _getPrefs();
    if (version == null || version.trim().isEmpty) {
      await prefs.remove(_ignoredUpdateVersionKey);
      return;
    }
    await prefs.setString(_ignoredUpdateVersionKey, version.trim());
  }
}
