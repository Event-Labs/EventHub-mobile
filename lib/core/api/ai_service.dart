import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'api_config.dart';
import '../models/event_model.dart';

const String kDefaultAiGreetingVi =
    'Xin chào bạn! Mình là Eve – Trợ lý AI của EventHub.\n\n'
    'Eve luôn sẵn sàng hỗ trợ bạn tìm kiếm sự kiện, tra cứu giá vé, đặt chỗ nhanh và giải đáp thắc mắc. Hôm nay bạn đang quan tâm đến sự kiện nào nè?';

const String kDefaultAiGreetingEn =
    'Hello! I\'m Eve – EventHub\'s AI Assistant.\n\n'
    'Eve is always ready to assist you with exploring events, checking ticket prices, booking seats quickly, and answering questions. What event are you interested in today?';

String resolveAiSessionLocale({String? locale, String? title, List<AiChatMessage>? messages}) {
  if (locale == 'en' || locale == 'vi') return locale!;
  final firstMsg = (messages != null && messages.isNotEmpty) ? messages.first.content : '';
  if (firstMsg.contains('Hello!') ||
      firstMsg.contains('Eve – EventHub\'s AI Assistant') ||
      title == 'New chat') {
    return 'en';
  }
  return 'vi';
}

String defaultAiGreetingForLocale(String locale) {
  return locale == 'en' ? kDefaultAiGreetingEn : kDefaultAiGreetingVi;
}

class AiChatMessage {
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;

  AiChatMessage({
    required this.role,
    required this.content,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  factory AiChatMessage.fromJson(Map<String, dynamic> json) {
    return AiChatMessage(
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'role': role,
      'content': content,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}

class AiChatSession {
  final String id;
  String title;
  String locale; // 'vi' or 'en'
  final int createdAt;
  int updatedAt;
  List<AiChatMessage> messages;

  AiChatSession({
    required this.id,
    required this.title,
    this.locale = 'vi',
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  bool get isEnglish => locale == 'en';

  static String _randomSuffix() {
    final rand = Random();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(5, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  factory AiChatSession.createDefault({String locale = 'vi'}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final resolvedLocale = locale == 'en' ? 'en' : 'vi';
    return AiChatSession(
      id: 'session_${now}_${_randomSuffix()}',
      title: resolvedLocale == 'en' ? 'New chat' : 'Đoạn chat mới',
      locale: resolvedLocale,
      createdAt: now,
      updatedAt: now,
      messages: [
        AiChatMessage(
          role: 'assistant',
          content: defaultAiGreetingForLocale(resolvedLocale),
        ),
      ],
    );
  }

  AiChatSession ensureGreeting() {
    final resolvedLocale = resolveAiSessionLocale(
      locale: locale,
      title: title,
      messages: messages,
    );
    locale = resolvedLocale;
    if (messages.isEmpty || messages.first.role != 'assistant') {
      messages = [
        AiChatMessage(
          role: 'assistant',
          content: defaultAiGreetingForLocale(resolvedLocale),
        ),
        ...messages,
      ];
    }
    return this;
  }

  factory AiChatSession.fromJson(Map<String, dynamic> json) {
    final msgList = json['messages'] is List ? (json['messages'] as List) : [];
    final parsedMessages = msgList
        .map((m) => AiChatMessage.fromJson(
              m is Map<String, dynamic> ? m : Map<String, dynamic>.from(m as Map),
            ))
        .toList();
    final title = json['title']?.toString();
    final resolvedLocale = resolveAiSessionLocale(
      locale: json['locale']?.toString(),
      title: title,
      messages: parsedMessages,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    final session = AiChatSession(
      id: json['id']?.toString() ??
          json['sessionId']?.toString() ??
          'session_${now}_${_randomSuffix()}',
      title: (title != null && title.isNotEmpty)
          ? title
          : (resolvedLocale == 'en' ? 'New chat' : 'Đoạn chat mới'),
      locale: resolvedLocale,
      createdAt: int.tryParse(json['createdAt']?.toString() ?? '') ?? now,
      updatedAt: int.tryParse(json['updatedAt']?.toString() ?? '') ?? now,
      messages: parsedMessages,
    );
    return session.ensureGreeting();
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sessionId': id,
      'title': title,
      'locale': locale,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'messages': messages.map((m) => m.toJson()).toList(),
    };
  }
}

class AiChatResponse {
  final String text;
  final String rawContent;
  final List<EventModel> suggestedEvents;
  final bool cancelled;
  final bool isError;
  final String? errorMessage;

  AiChatResponse({
    required this.text,
    required this.rawContent,
    this.suggestedEvents = const [],
    this.cancelled = false,
    this.isError = false,
    this.errorMessage,
  });
}

class AiService {
  static final AiService _instance = AiService._internal();
  factory AiService() => _instance;
  AiService._internal();

  static const String _sessionsKeyPrefix = 'eventhub_ai_chat_sessions_';
  static const String _activeSessionKeyPrefix = 'eventhub_ai_active_session_id_';
  static const Duration _chatTimeout = Duration(seconds: 90);

  String? _sessionsKey(String? userKey) =>
      (userKey != null && userKey.isNotEmpty) ? '$_sessionsKeyPrefix$userKey' : null;

  String? _activeSessionKey(String? userKey) =>
      (userKey != null && userKey.isNotEmpty) ? '$_activeSessionKeyPrefix$userKey' : null;

  /// Sends a chat message to backend /api/ai-assistant/chat with full web parity context
  Future<AiChatResponse> sendChatMessage(
    String message, {
    List<Map<String, String>> history = const [],
    String? sessionId,
    String? title,
    String? eventSlug,
    String? eventId,
    String locale = 'vi',
    http.Client? client,
  }) async {
    final payload = <String, dynamic>{
      'message': message,
      'history': history,
      'sessionId': sessionId ?? 'mobile_session',
      'title': title,
      'eventSlug': eventSlug,
      'eventId': eventId,
      'context': {
        'locale': locale == 'en' ? 'en' : 'vi',
      },
    };

    final response = await ApiClient().post(
      ApiConfig.aiChat,
      payload,
      timeout: _chatTimeout,
      client: client,
    );

    if (response is Map && response['cancelled'] == true) {
      return AiChatResponse(
        text: '',
        rawContent: '',
        cancelled: true,
      );
    }

    if (response is Map && response['success'] == true && response['data'] != null) {
      final data = response['data'];
      final rawContent = data['content']?.toString() ??
          data['answer']?.toString() ??
          (locale == 'en'
              ? 'Eve has received your request!'
              : 'Eve đã tiếp nhận thông tin của bạn!');
      final events = <EventModel>[];
      if (data['suggestedEvents'] is List) {
        for (final item in data['suggestedEvents'] as List) {
          try {
            if (item is Map) {
              events.add(EventModel.fromJson(Map<String, dynamic>.from(item)));
            }
          } catch (_) {}
        }
      }

      return AiChatResponse(
        text: rawContent,
        rawContent: rawContent,
        suggestedEvents: events,
      );
    }

    final serverMessage = (response is Map ? response['message']?.toString() : null)?.trim();
    final isNetworkError = serverMessage == null ||
        serverMessage.isEmpty ||
        serverMessage.toLowerCase().contains('network error') ||
        serverMessage.toLowerCase().contains('lỗi kết nối máy chủ') ||
        serverMessage.toLowerCase().contains('timeout');

    final errorText = !isNetworkError
        ? (locale == 'en'
            ? 'System notification: $serverMessage. Please try again.'
            : 'Dạ hệ thống thông báo: $serverMessage. Bạn vui lòng thử lại nhé.')
        : (locale == 'en'
            ? 'Sorry, network connection was interrupted. Please check your internet connection and try again.'
            : 'Xin lỗi, kết nối mạng tạm thời bị gián đoạn. Bạn vui lòng kiểm tra kết nối internet và thử lại nhé.');

    return AiChatResponse(
      text: errorText,
      rawContent: errorText,
      isError: true,
      errorMessage: serverMessage,
    );
  }

  /// Fetches saved sessions for authenticated user from DB
  Future<List<AiChatSession>> getSessions() async {
    final response = await ApiClient().get(ApiConfig.aiSessions);
    if (response is Map && response['success'] == true && response['data'] is List) {
      final List list = response['data'] as List;
      return list
          .whereType<Map>()
          .map((e) => AiChatSession.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }

  /// Saves or upserts a session to backend DB
  Future<bool> saveSession(AiChatSession session) async {
    final response = await ApiClient().post(ApiConfig.aiSessions, session.toJson());
    return response is Map && response['success'] == true;
  }

  /// Syncs multiple local sessions with backend DB and returns the merged list
  Future<List<AiChatSession>> syncSessions(List<AiChatSession> sessions) async {
    final response = await ApiClient().post(
      ApiConfig.aiSyncSessions,
      {'sessions': sessions.map((s) => s.toJson()).toList()},
    );
    if (response is Map && response['success'] == true && response['data'] is List) {
      final List list = response['data'] as List;
      return list
          .whereType<Map>()
          .map((e) => AiChatSession.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }

  /// Deletes a session from backend DB
  Future<bool> deleteSession(String sessionId) async {
    final response = await ApiClient().delete(ApiConfig.deleteAiSession(sessionId));
    return response is Map && response['success'] == true;
  }

  // ── User-scoped local cache (matches web localStorage caching) ──

  Future<List<AiChatSession>> loadCachedSessions(String? userKey) async {
    final key = _sessionsKey(userKey);
    if (key == null) return [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List && decoded.isNotEmpty) {
          return decoded
              .whereType<Map>()
              .map((e) => AiChatSession.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveCachedSessions(String? userKey, List<AiChatSession> sessions) async {
    final key = _sessionsKey(userKey);
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(sessions.map((s) => s.toJson()).toList()));
    } catch (_) {}
  }

  Future<String?> loadCachedActiveSessionId(String? userKey) async {
    final key = _activeSessionKey(userKey);
    if (key == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedActiveSessionId(String? userKey, String? sessionId) async {
    final key = _activeSessionKey(userKey);
    if (key == null || sessionId == null || sessionId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, sessionId);
    } catch (_) {}
  }
}
