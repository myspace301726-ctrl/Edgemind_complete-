import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  static const String _sessionsKey = 'em_sessions_v1';
  static const String _sessionPrefix = 'em_session_';
  static const String _settingsKey = 'em_settings_v1';
  static const int _maxSessions = 10;

  Future<void> init() async {}

  Future<List<ChatSession>> getSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_sessionsKey) ?? [];
    return list
        .map((s) => ChatSession.fromJson(jsonDecode(s)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<String> createSession(String title) async {
    final prefs = await SharedPreferences.getInstance();
    var sessions = await getSessions();

    final newSession = ChatSession(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      createdAt: DateTime.now(),
    );

    sessions.insert(0, newSession);

    // Auto-delete oldest if over limit
    if (sessions.length > _maxSessions) {
      final oldest = sessions.removeLast();
      await prefs.remove('$_sessionPrefix${oldest.id}');
    }

    await prefs.setStringList(
      _sessionsKey,
      sessions.map((s) => jsonEncode(s.toJson())).toList(),
    );

    return newSession.id;
  }

  Future<void> saveMessage(String sessionId, Message message) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_sessionPrefix$sessionId';
    final current = prefs.getStringList(key) ?? [];

    final json = {
      'id': message.id,
      'role': message.role,
      'content': message.content,
      'timestamp': message.timestamp.toIso8601String(),
      'attachments': message.attachments
          ?.map((a) => {
                'id': a.id,
                'name': a.name,
                'type': a.type,
                'url': a.url,
              })
          .toList(),
    };

    current.add(jsonEncode(json));
    await prefs.setStringList(key, current);

    if (message.role == 'user' && current.length == 1) {
      await _updateSessionTitle(sessionId, message.content);
    }
  }

  Future<void> _updateSessionTitle(String sessionId, String text) async {
    final prefs = await SharedPreferences.getInstance();
    final sessions = await getSessions();
    final idx = sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final title = text.length > 30 ? '${text.substring(0, 30)}...' : text;
    sessions[idx] = ChatSession(
      id: sessions[idx].id,
      title: title,
      createdAt: sessions[idx].createdAt,
    );
    await prefs.setStringList(
      _sessionsKey,
      sessions.map((s) => jsonEncode(s.toJson())).toList(),
    );
  }

  Future<List<Message>> loadMessages(String sessionId) async {
    final prefs = await SharedPreferences.getInstance();
    final list =
        prefs.getStringList('$_sessionPrefix$sessionId') ?? [];
    return list.map((s) {
      final j = jsonDecode(s);
      return Message(
        id: j['id'],
        role: j['role'],
        content: j['content'],
        timestamp: DateTime.parse(j['timestamp']),
        attachments: (j['attachments'] as List?)
            ?.map((a) => Attachment(
                  id: a['id'],
                  name: a['name'],
                  type: a['type'],
                  url: a['url'],
                ))
            .toList(),
      );
    }).toList();
  }

  Future<void> deleteSession(String sessionId) async {
    final prefs = await SharedPreferences.getInstance();
    final sessions = await getSessions();
    sessions.removeWhere((s) => s.id == sessionId);
    await prefs.setStringList(
      _sessionsKey,
      sessions.map((s) => jsonEncode(s.toJson())).toList(),
    );
    await prefs.remove('$_sessionPrefix$sessionId');
  }

  Future<Map<String, dynamic>> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw != null) return jsonDecode(raw);
    return {
      'systemPrompt': 'You are EdgeMind, a helpful offline AI assistant. Provide concise answers.',
      'temperature': 0.7,
      'isDarkMode': true,
      'fontSize': 14.0,
      'autoRead': false,
    };
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings));
  }

  Future<String> getDocumentFolder() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('em_document_folder') ?? '';
  }

  Future<void> saveDocumentFolder(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('em_document_folder', path);
  }

  Future<double> getTemperature() async {
    final settings = await getSettings();
    return (settings['temperature'] as num?)?.toDouble() ?? 0.7;
  }

  Future<void> saveTemperature(double temp) async {
    final settings = await getSettings();
    settings['temperature'] = temp;
    await saveSettings(settings);
  }

  Future<double> getFontSize() async {
    final settings = await getSettings();
    return (settings['fontSize'] as num?)?.toDouble() ?? 14.0;
  }

  Future<void> saveFontSize(double size) async {
    final settings = await getSettings();
    settings['fontSize'] = size;
    await saveSettings(settings);
  }

  Future<void> clearAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }
}
