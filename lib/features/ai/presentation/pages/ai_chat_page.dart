import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../../../core/api/active_hold_store.dart';
import '../../../../core/api/ai_service.dart';
import '../../../../core/api/auth_service.dart';
import '../../../../core/api/events_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../home/presentation/pages/event_detail_page.dart';
import '../../../home/presentation/pages/ticket_booking_page.dart';
import '../../../tickets/presentation/pages/my_tickets_page.dart';
import '../../../tickets/presentation/pages/ticket_detail_page.dart';

// ── Text sanitization helpers (ported from web CustomerAiAssistantWidget.jsx) ──

String _stripIcons(String text) {
  if (text.isEmpty) return text;
  return text
      .replaceAll(
        RegExp(
          r'[\u{1F300}-\u{1F9FF}\u{1FA00}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}\u{1F1E6}-\u{1F1FF}\u{1F600}-\u{1F64F}\u{1F680}-\u{1F6FF}]',
          unicode: true,
        ),
        '',
      )
      .replaceAll(
        RegExp(r'[✓➔✏️🔄🪑🎭📍💰📝🔗🛡️✨🎫ℹ️🎟️🌟💡🥺🥰🎉💎]', unicode: true),
        '',
      )
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'^[ \t]+', multiLine: true), '')
      .trim();
}

String _stripLinks(String text) {
  if (text.isEmpty) return text;
  return text
      .replaceAll(
        RegExp(
          r'(?:[•\-\*]\s*)?(?:\*\*)?(?:Xem chi tiết|Chi tiết|View details|Details)(?: & sơ đồ vé)?(?:\*\*)?:\s*(?:https?://[^\s\)]+|/events/[^\s\)]+)',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAllMapped(
        RegExp(r'\[([^\]]+)\]\((?:https?://[^\s)]+|/events/[^\s)]+)\)', caseSensitive: false),
        (m) => m.group(1) ?? '',
      )
      .replaceAll(RegExp(r'/events/[a-zA-Z0-9_\-]+', caseSensitive: false), '')
      .replaceAll(RegExp(r'https?://[^\s\)]+', caseSensitive: false), '')
      .replaceAll(
        RegExp(
          r'^[•\-\*]\s*(?:\*\*)?(?:Xem chi tiết|Chi tiết|View details|Details)(?:\*\*)?:?\s*$',
          caseSensitive: false,
          multiLine: true,
        ),
        '',
      )
      .replaceAll(RegExp(r'(?:\s+(?:hoặc|hay|và|or|and)\s*)+$', caseSensitive: false, multiLine: true), '')
      .replaceAll(RegExp(r'^\s*(?:hoặc|hay|và|or|and)\s+', caseSensitive: false, multiLine: true), '')
      .replaceAll(RegExp(r'\s+(?:hoặc|hay|và|or|and)\s+(?=[.,!?;:\n]|$)', caseSensitive: false), '')
      .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

String _stripMixedEnglishInVietnamese(String text, {bool isEn = false}) {
  if (text.isEmpty || isEn) return text;
  return text
      .replaceAll(
        RegExp(r"(?:Now,?\s*)?let(?:'s|s)\s*see\s*what\s*other\s*events\s*are\s*available(?:\s*for\s*you)?!?[ \t]*", caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'(?:Here\s*(?:are|is)\s*(?:some|the)\s*(?:featured\s*)?events(?:\s*currently)?(?:\s*available)?(?:\s*on\s*EventHub)?(?:\s*for\s*you)?(?:\s*to\s*explore)?:?[ \t]*)', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'(?:Would\s*you\s*like\s*(?:Eve\s*)?to\s*help\s*you\s*(?:book\s*tickets|with\s*anything|find\s*events)[^?\n]*\??[ \t]*)', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'(?:Let\s*me\s*know\s*if\s*you\s*(?:have\s*any\s*questions|need\s*any\s*help)[^.\n]*\.?[ \t]*)', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'(?:Sure(?:ly)?,?\s*I\s*can\s*help\s*you(?:\s*with\s*that)?[.!]?[ \t]*)', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

String _sanitizeAssistantText(String text, {bool isEn = false}) {
  return _stripMixedEnglishInVietnamese(
    _stripLinks(_stripIcons(text)),
    isEn: isEn,
  );
}

int _secondsLeft(String? isoExpiresAt) {
  if (isoExpiresAt == null || isoExpiresAt.isEmpty) return 0;
  final expiry = DateTime.tryParse(isoExpiresAt)?.toLocal();
  if (expiry == null) return 0;
  final diff = expiry.difference(DateTime.now()).inSeconds;
  return diff > 0 ? diff : 0;
}

String _formatCountdown(int totalSeconds) {
  final safe = totalSeconds > 0 ? totalSeconds : 0;
  final mins = safe ~/ 60;
  final secs = safe % 60;
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

String _safeDecode(String? str) {
  if (str == null || str.isEmpty) return '';
  try {
    return Uri.decodeComponent(str).trim();
  } catch (_) {
    return str.trim();
  }
}

String _formatMoney(num value, {bool isEn = false}) {
  if (isEn) {
    return '${NumberFormat('#,##0', 'en_US').format(value)} VND';
  }
  return '${NumberFormat('#,##0', 'vi_VN').format(value)} đ';
}

String _translateSessionName(String name, bool isEn) {
  if (!isEn) return name;
  final normalized = name.toLowerCase();
  if (normalized.contains('suất chính') || normalized.contains('suat chinh') || normalized.contains('main session')) {
    return 'Main Session';
  }
  return name
      .replaceAll(RegExp(r'^(?:Suất|Suat)\s*', caseSensitive: false), 'Session ')
      .replaceAll(RegExp(r'^Ca\s*', caseSensitive: false), 'Shift ');
}

String _translateTierName(String name, bool isEn) {
  if (!isEn) return name;
  return name
      .replaceAllMapped(RegExp(r'(?:Khu\s*vực|Khu\s*vuc|Khu)\s*(\d+)', caseSensitive: false), (m) => 'Zone ${m.group(1)}')
      .replaceAllMapped(RegExp(r'(?:Khu\s*vực|Khu\s*vuc|Khu)\s*([A-Za-z])', caseSensitive: false), (m) => 'Zone ${m.group(1)}')
      .replaceAllMapped(RegExp(r'(?:Hàng\s*ghế|Hang\s*ghe|Hàng|Hang)\s*([A-Za-z\d]+)', caseSensitive: false), (m) => 'Row ${m.group(1)}')
      .replaceAll(RegExp(r'(?:Tiêu\s*chuẩn|Tieu\s*chuan)', caseSensitive: false), 'Standard')
      .replaceAll(RegExp(r'(?:Phổ\s*thông|Pho\s*thong)', caseSensitive: false), 'Regular');
}

class AiChatPage extends StatefulWidget {
  const AiChatPage({super.key});

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<AiChatPage> {
  static final RegExp _actionRegex = RegExp(r'\[ACTION:([A-Z_]+):?([^\]]*)\]');

  List<AiChatSession> _sessions = [];
  String? _activeSessionId;
  String? _loadedUserKey;
  bool _isLoadingSessions = true;
  bool _isTyping = false;
  bool _showHistoryDrawer = false;
  bool _hasInputText = false;
  http.Client? _activeRequestClient;
  Timer? _countdownTimer;

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Set<String> _handledClearActions = {};

  final List<String> _quickPromptsVi = const [
    'Sự kiện hot nhất tuần này?',
    'Đặt vé sự kiện giúp tôi',
    'Hướng dẫn check-in QR tại cổng?',
    'Chính sách hoàn tiền vé thế nào?',
    'Phương thức thanh toán được hỗ trợ?',
    'Kiểm tra vé đã mua của tôi',
  ];

  final List<String> _quickPromptsEn = const [
    'Hottest events this week?',
    'Help me book tickets',
    'How to check in with QR code?',
    'What is the refund policy?',
    'Supported payment methods?',
    'Check my purchased tickets',
  ];

  String? get _currentUserKey {
    final user = AuthService().currentUser;
    if (user == null) return null;
    if (user.id.isNotEmpty) return user.id;
    if (user.email.isNotEmpty) return user.email.toLowerCase();
    return null;
  }

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
    _loadedUserKey = _currentUserKey;
    _loadSessions(_loadedUserKey);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_activeSessionHasCountdown()) {
        setState(() {});
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final key = _currentUserKey;
    if (key != _loadedUserKey) {
      _loadedUserKey = key;
      _loadSessions(key);
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _activeRequestClient?.close();
    _activeRequestClient = null;
    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    final hasText = _inputController.text.trim().isNotEmpty;
    if (hasText != _hasInputText && mounted) {
      setState(() => _hasInputText = hasText);
    }
  }

  bool _activeSessionHasCountdown() {
    if (_sessions.isEmpty) return false;
    final session = _sessions.firstWhere(
      (s) => s.id == _activeSessionId,
      orElse: () => _sessions.first,
    );
    for (final msg in session.messages) {
      if (msg.role == 'assistant' &&
          msg.content.contains('[ACTION:BOOKING_PROPOSAL:') &&
          msg.content.contains('holdExpiresAt')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _loadSessions(String? userKey) async {
    setState(() => _isLoadingSessions = true);

    if (userKey == null || AuthService().currentUser == null) {
      final fresh = AiChatSession.createDefault();
      if (mounted) {
        setState(() {
          _sessions = [fresh];
          _activeSessionId = fresh.id;
          _isLoadingSessions = false;
        });
      }
      return;
    }

    // 1. Instant load from user-scoped local cache
    final cachedSessions = await AiService().loadCachedSessions(userKey);
    final cachedActiveId = await AiService().loadCachedActiveSessionId(userKey);
    if (mounted) {
      if (cachedSessions.isNotEmpty) {
        final resolvedActive = (cachedActiveId != null &&
                cachedSessions.any((s) => s.id == cachedActiveId))
            ? cachedActiveId
            : cachedSessions.first.id;
        setState(() {
          _sessions = cachedSessions;
          _activeSessionId = resolvedActive;
          _isLoadingSessions = false;
        });
      }
    }

    // 2. Sync with backend PostgreSQL database (same algorithm as web)
    try {
      final remoteSessions = await AiService().getSessions();
      if (!mounted || userKey != _currentUserKey) return;

      final dbIds = remoteSessions.map((s) => s.id).toSet();
      final unsyncedLocal = cachedSessions
          .where((local) => !dbIds.contains(local.id) && local.messages.length > 1)
          .toList();

      if (unsyncedLocal.isNotEmpty) {
        try {
          final synced = await AiService().syncSessions(unsyncedLocal);
          if (mounted && synced.isNotEmpty) {
            final nextActive = (cachedActiveId != null && synced.any((s) => s.id == cachedActiveId))
                ? cachedActiveId
                : synced.first.id;
            setState(() {
              _sessions = synced;
              _activeSessionId = nextActive;
              _isLoadingSessions = false;
            });
            await AiService().saveCachedSessions(userKey, synced);
            await AiService().saveCachedActiveSessionId(userKey, nextActive);
            return;
          }
        } catch (_) {}
      }

      if (remoteSessions.isNotEmpty) {
        final nextActive = (_activeSessionId != null &&
                remoteSessions.any((s) => s.id == _activeSessionId))
            ? _activeSessionId!
            : (cachedActiveId != null &&
                    remoteSessions.any((s) => s.id == cachedActiveId))
                ? cachedActiveId
                : remoteSessions.first.id;
        setState(() {
          _sessions = remoteSessions;
          _activeSessionId = nextActive;
        });
        await AiService().saveCachedSessions(userKey, remoteSessions);
        await AiService().saveCachedActiveSessionId(userKey, nextActive);
      } else if (cachedSessions.any((s) => s.messages.length > 1)) {
        AiService().syncSessions(cachedSessions).catchError((_) => <AiChatSession>[]);
      } else if (_sessions.isEmpty) {
        final defaultSession = AiChatSession.createDefault();
        setState(() {
          _sessions = [defaultSession];
          _activeSessionId = defaultSession.id;
        });
        await AiService().saveCachedSessions(userKey, _sessions);
        await AiService().saveCachedActiveSessionId(userKey, defaultSession.id);
        AiService().saveSession(defaultSession).catchError((_) => false);
      }
    } catch (_) {
      if (mounted && _sessions.isEmpty) {
        final defaultSession = AiChatSession.createDefault();
        setState(() {
          _sessions = [defaultSession];
          _activeSessionId = defaultSession.id;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingSessions = false);
      }
    }
  }

  AiChatSession get _activeSession {
    if (_sessions.isEmpty) {
      final fallback = AiChatSession.createDefault();
      _sessions.add(fallback);
      _activeSessionId = fallback.id;
      return fallback;
    }
    return _sessions.firstWhere(
      (s) => s.id == _activeSessionId,
      orElse: () => _sessions.first,
    )..ensureGreeting();
  }

  void _persistLocalCache() {
    final userKey = _currentUserKey;
    if (userKey == null) return;
    AiService().saveCachedSessions(userKey, _sessions);
    AiService().saveCachedActiveSessionId(userKey, _activeSessionId);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleCreateNewChat() {
    final newSession = AiChatSession.createDefault(locale: 'vi');
    setState(() {
      _sessions.insert(0, newSession);
      _activeSessionId = newSession.id;
      _showHistoryDrawer = false;
      _inputController.clear();
    });
    _persistLocalCache();
    if (AuthService().currentUser != null) {
      AiService().saveSession(newSession).catchError((_) => false);
    }
  }

  void _handleSelectSession(String sessionId) {
    setState(() {
      _activeSessionId = sessionId;
      _showHistoryDrawer = false;
    });
    _persistLocalCache();
    _scrollToBottom();
  }

  Future<void> _handleDeleteSession(String sessionId) async {
    if (AuthService().currentUser != null) {
      AiService().deleteSession(sessionId).catchError((_) => false);
    }
    setState(() {
      _sessions.removeWhere((s) => s.id == sessionId);
      if (_sessions.isEmpty) {
        final fresh = AiChatSession.createDefault();
        _sessions.add(fresh);
        _activeSessionId = fresh.id;
        if (AuthService().currentUser != null) {
          AiService().saveSession(fresh).catchError((_) => false);
        }
      } else if (_activeSessionId == sessionId) {
        _activeSessionId = _sessions.first.id;
      }
    });
    _persistLocalCache();
  }

  void _handleClearBookingAction(String targetEventId, String actionKey) {
    if (_handledClearActions.contains(actionKey)) return;
    _handledClearActions.add(actionKey);

    final eventId = targetEventId.trim().isNotEmpty ? targetEventId.trim() : null;
    ActiveHoldStore.instance.clearHold(eventId);
    ActiveHoldStore.instance.clearHold();
    if (AuthService().currentUser != null) {
      EventsService().releaseSeatHolds({
        if (eventId != null) 'event_id': eventId,
        'session_seat_ids': const <String>[],
      }).catchError((_) => <String, dynamic>{});
    }
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty || _isTyping) return;

    _inputController.clear();

    final currentSession = _activeSession;
    final sessionLocale = currentSession.locale;
    final isEn = sessionLocale == 'en';
    final isFirstUserMessage = !currentSession.messages.any((m) => m.role == 'user');
    final isDefaultTitle =
        currentSession.title == 'Đoạn chat mới' || currentSession.title == 'New chat';
    final newTitle = (isFirstUserMessage || isDefaultTitle)
        ? (text.length > 28 ? '${text.substring(0, 28)}...' : text)
        : currentSession.title;

    // Match web: empty history when only the initial greeting exists
    final historyPayload = (currentSession.messages.length == 1 &&
            currentSession.messages.first.role == 'assistant')
        ? <Map<String, String>>[]
        : currentSession.messages
            .map((m) => {'role': m.role, 'content': m.content})
            .toList();

    final userMessage = AiChatMessage(role: 'user', content: text);
    final requestClient = http.Client();
    _activeRequestClient = requestClient;

    setState(() {
      currentSession.messages.add(userMessage);
      currentSession.title = newTitle;
      currentSession.updatedAt = DateTime.now().millisecondsSinceEpoch;
      _isTyping = true;
    });
    _persistLocalCache();
    _scrollToBottom();

    final activeHold = ActiveHoldStore.instance.notifier.value;

    try {
      final response = await AiService().sendChatMessage(
        text,
        history: historyPayload,
        sessionId: currentSession.id,
        title: newTitle,
        eventId: activeHold?.eventId,
        eventSlug: activeHold?.eventId,
        locale: sessionLocale,
        client: requestClient,
      );

      if (!mounted) return;
      if (_activeRequestClient != requestClient) {
        // Already stopped/cancelled by user
        return;
      }

      if (response.cancelled) {
        _appendStoppedMessage(currentSession, isEn);
        return;
      }

      final assistantMessage = AiChatMessage(
        role: 'assistant',
        content: response.rawContent,
      );

      setState(() {
        currentSession.messages.add(assistantMessage);
        currentSession.updatedAt = DateTime.now().millisecondsSinceEpoch;
        _isTyping = false;
      });
      _persistLocalCache();
      _scrollToBottom();

      // Run CLEAR_BOOKING side effect only for newly received assistant responses
      final clearMatch = RegExp(r'\[ACTION:CLEAR_BOOKING:?([^\]]*)\]').firstMatch(response.rawContent);
      if (clearMatch != null) {
        final clearKey = '${currentSession.id}_${currentSession.messages.length - 1}_clear';
        _handleClearBookingAction(clearMatch.group(1) ?? '', clearKey);
      }

      if (!response.isError && AuthService().currentUser != null) {
        AiService().saveSession(currentSession).catchError((_) => false);
      }
    } catch (_) {
      if (!mounted || _activeRequestClient != requestClient) return;
      final fallback = isEn
          ? 'Sorry, network connection was interrupted. Please check your internet connection and try again.'
          : 'Xin lỗi, kết nối mạng tạm thời bị gián đoạn. Bạn vui lòng kiểm tra kết nối internet và thử lại nhé.';
      setState(() {
        currentSession.messages.add(AiChatMessage(role: 'assistant', content: fallback));
        currentSession.updatedAt = DateTime.now().millisecondsSinceEpoch;
        _isTyping = false;
      });
      _persistLocalCache();
      _scrollToBottom();
    } finally {
      if (_activeRequestClient == requestClient) {
        _activeRequestClient = null;
      }
      requestClient.close();
    }
  }

  void _appendStoppedMessage(AiChatSession session, bool isEn) {
    final stoppedText = isEn
        ? '_Response stopped by your request._'
        : '_Đã dừng phản hồi theo yêu cầu của bạn._';
    setState(() {
      _isTyping = false;
      session.messages.add(AiChatMessage(role: 'assistant', content: stoppedText));
      session.updatedAt = DateTime.now().millisecondsSinceEpoch;
    });
    _persistLocalCache();
    if (AuthService().currentUser != null) {
      AiService().saveSession(session).catchError((_) => false);
    }
    _scrollToBottom();
  }

  void _stopGeneration() {
    if (!_isTyping) return;
    final clientToClose = _activeRequestClient;
    _activeRequestClient = null;
    clientToClose?.close();
    _inputController.clear();
    final currentSession = _activeSession;
    _appendStoppedMessage(currentSession, currentSession.isEnglish);
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = _activeSession;
    final isEn = activeSession.isEnglish;
    final quickPrompts = isEn ? _quickPromptsEn : _quickPromptsVi;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0D162E).withValues(alpha: 0.92),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          ),
          leading: IconButton(
            icon: Icon(
              _showHistoryDrawer ? Icons.close : Icons.menu,
              color: _showHistoryDrawer ? const Color(0xFF06B6D4) : Colors.white70,
            ),
            onPressed: () => setState(() => _showHistoryDrawer = !_showHistoryDrawer),
            tooltip: isEn ? 'Chat history' : 'Lịch sử trò chuyện',
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF06B6D4).withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF06B6D4).withValues(alpha: 0.35)),
                ),
                child: const Icon(Icons.smart_toy_outlined, color: Color(0xFF06B6D4), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'EventHub AI',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      (activeSession.title != 'Đoạn chat mới' && activeSession.title != 'New chat')
                          ? activeSession.title
                          : (isEn ? 'Event & Ticket Assistant' : 'Trợ lý hỗ trợ sự kiện & vé'),
                      style: const TextStyle(color: Color(0xFF06B6D4), fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.add, color: Colors.white70),
              onPressed: _handleCreateNewChat,
              tooltip: isEn ? 'New chat' : 'Đoạn chat mới',
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Stack(
          children: [
            // Main Chat Area
            Column(
              children: [
                // Message List
                Expanded(
                  child: _isLoadingSessions
                      ? const Center(child: CircularProgressIndicator(color: AppColors.primaryContainer))
                      : ListView.builder(
                          controller: _scrollController,
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          itemCount: activeSession.messages.length + (_isTyping ? 1 : 0),
                          itemBuilder: (ctx, idx) {
                            if (_isTyping && idx == activeSession.messages.length) {
                              return const _TypingIndicatorBubble();
                            }
                            final msg = activeSession.messages[idx];
                            final isGreeting = idx == 0 &&
                                msg.role == 'assistant' &&
                                (msg.content == kDefaultAiGreetingVi ||
                                    msg.content == kDefaultAiGreetingEn ||
                                    msg.content.startsWith('Xin chào bạn! Mình là Eve') ||
                                    msg.content.startsWith("Hello! I'm Eve"));
                            final displayContent = isGreeting
                                ? defaultAiGreetingForLocale(activeSession.locale)
                                : msg.content;
                            return _buildMessageItem(msg, displayContent, isEn);
                          },
                        ),
                ),

                // Quick Prompts Carousel
                if (!_isTyping && activeSession.messages.length <= 3)
                  Container(
                    height: 38,
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      itemCount: quickPrompts.length,
                      itemBuilder: (ctx, i) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            backgroundColor: const Color(0xFF101932),
                            side: BorderSide(color: const Color(0xFFE6C17A).withValues(alpha: 0.3)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            avatar: const Icon(Icons.bolt, color: Color(0xFFE6C17A), size: 14),
                            label: Text(
                              quickPrompts[i],
                              style: const TextStyle(color: Color(0xFFDAE2FF), fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                            onPressed: () {
                              FocusScope.of(context).unfocus();
                              _sendMessage(quickPrompts[i]);
                            },
                          ),
                        );
                      },
                    ),
                  ),

                // Input Bar + Disclaimer (matching web)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D162E),
                    border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF131D38),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                                ),
                                child: TextField(
                                  controller: _inputController,
                                  maxLines: 4,
                                  minLines: 1,
                                  textInputAction: TextInputAction.send,
                                  style: const TextStyle(color: Colors.white, fontSize: 14),
                                  onSubmitted: (_) => _isTyping ? null : _sendMessage(),
                                  decoration: InputDecoration(
                                    hintText: isEn
                                        ? 'Ask about events, ticket prices...'
                                        : 'Hỏi về sự kiện, giá vé...',
                                    hintStyle: const TextStyle(color: Color(0xFF8B9CB5), fontSize: 13),
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (_isTyping)
                              GestureDetector(
                                onTap: _stopGeneration,
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF43F5E),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFF43F5E).withValues(alpha: 0.45),
                                        blurRadius: 12,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(Icons.stop_rounded, color: Colors.white, size: 22),
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: _hasInputText ? () => _sendMessage() : null,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: _hasInputText
                                        ? const Color(0xFF06B6D4)
                                        : const Color(0xFF06B6D4).withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    Icons.send_rounded,
                                    color: const Color(0xFF081126).withValues(alpha: _hasInputText ? 1 : 0.6),
                                    size: 20,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isEn
                              ? 'AI can make mistakes. Please review important information.'
                              : 'AI có thể mắc lỗi. Vui lòng kiểm tra lại thông tin quan trọng.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.42), fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Slide-in History Drawer Overlay
            if (_showHistoryDrawer)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _showHistoryDrawer = false),
                  child: Container(
                    color: Colors.black54,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        onTap: () {},
                        child: Container(
                          width: MediaQuery.of(context).size.width * 0.82,
                          height: double.infinity,
                          decoration: const BoxDecoration(
                            color: Color(0xFF090F1F),
                            border: Border(right: BorderSide(color: Colors.white12)),
                          ),
                          child: SafeArea(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF0D162E),
                                    border: Border(bottom: BorderSide(color: Colors.white12)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.history, color: Color(0xFF06B6D4), size: 18),
                                          const SizedBox(width: 8),
                                          Text(
                                            isEn ? 'Chat History' : 'Lịch sử trò chuyện',
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                        ],
                                      ),
                                      TextButton.icon(
                                        onPressed: _handleCreateNewChat,
                                        icon: const Icon(Icons.add, color: Color(0xFF06B6D4), size: 16),
                                        label: Text(
                                          isEn ? 'New' : 'Mới',
                                          style: const TextStyle(color: Color(0xFF06B6D4), fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                        style: TextButton.styleFrom(
                                          backgroundColor: const Color(0xFF06B6D4).withValues(alpha: 0.16),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            side: BorderSide(color: const Color(0xFF06B6D4).withValues(alpha: 0.4)),
                                          ),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: ListView.builder(
                                    padding: const EdgeInsets.all(12),
                                    itemCount: _sessions.length,
                                    itemBuilder: (ctx, idx) {
                                      final s = _sessions[idx];
                                      final isActive = s.id == _activeSessionId;
                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        decoration: BoxDecoration(
                                          color: isActive
                                              ? const Color(0xFF06B6D4).withValues(alpha: 0.16)
                                              : const Color(0xFF121C38),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isActive
                                                ? const Color(0xFF06B6D4).withValues(alpha: 0.6)
                                                : Colors.white.withValues(alpha: 0.08),
                                            width: isActive ? 1.2 : 1,
                                          ),
                                        ),
                                        child: ListTile(
                                          onTap: () => _handleSelectSession(s.id),
                                          dense: true,
                                          leading: Icon(
                                            Icons.chat_bubble_outline,
                                            color: isActive ? const Color(0xFF06B6D4) : const Color(0xFF8B9CB5),
                                            size: 18,
                                          ),
                                          title: Text(
                                            s.title,
                                            style: TextStyle(
                                              color: isActive ? Colors.white : const Color(0xFFDAE2FF),
                                              fontSize: 13,
                                              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            DateFormat('HH:mm dd/MM').format(
                                              DateTime.fromMillisecondsSinceEpoch(s.updatedAt),
                                            ),
                                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                                          ),
                                          trailing: IconButton(
                                            icon: const Icon(Icons.delete_outline, color: Color(0xFF94A3B8), size: 18),
                                            onPressed: () => _handleDeleteSession(s.id),
                                            tooltip: isEn ? 'Delete this chat' : 'Xóa đoạn chat',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(AiChatMessage msg, String displayContent, bool isEn) {
    final isUser = msg.role == 'user';

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isUser) ...[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFF12192E),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: const Icon(Icons.smart_toy_outlined, color: Color(0xFFE6C17A), size: 16),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: isUser ? const Color(0xFF06B6D4) : const Color(0xFF12192E),
                  borderRadius: BorderRadius.circular(18).copyWith(
                    bottomRight: isUser ? const Radius.circular(4) : const Radius.circular(18),
                    bottomLeft: !isUser ? const Radius.circular(4) : const Radius.circular(18),
                  ),
                  border: isUser
                      ? null
                      : Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: isUser
                    ? Text(
                        displayContent,
                        style: const TextStyle(
                          color: Color(0xFF081126),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      )
                    : _buildActionOrTextContent(displayContent, isEn),
              ),
            ),
            if (isUser) ...[
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Color(0xFF06B6D4),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_outline, color: Color(0xFF081126), size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionOrTextContent(String content, bool isEn) {
    final matches = _actionRegex.allMatches(content).toList();
    if (matches.isEmpty) {
      final cleaned = _sanitizeAssistantText(content, isEn: isEn);
      return cleaned.isEmpty ? const SizedBox.shrink() : _buildFormattedMarkdown(cleaned);
    }

    final widgets = <Widget>[];
    int lastIndex = 0;

    for (final match in matches) {
      if (match.start > lastIndex) {
        final textPart = _sanitizeAssistantText(content.substring(lastIndex, match.start), isEn: isEn);
        if (textPart.isNotEmpty) {
          widgets.add(_buildFormattedMarkdown(textPart));
        }
      }

      final action = match.group(1);
      final rawArgs = match.group(2) ?? '';

      if (action == 'CLEAR_BOOKING') {
        // Rendered invisible; side effect executed once when response arrives
      } else if (action == 'BOOKING_PROPOSAL') {
        final card = _buildBookingProposalCard(rawArgs, isEn);
        if (card != null) widgets.add(card);
      } else if (action == 'BOOKING') {
        widgets.add(_buildBookingButton(rawArgs, isEn));
      } else if (action == 'PREFILL_BOOKING') {
        widgets.add(_buildPrefillBookingButton(rawArgs, content, isEn));
      } else if (action == 'VIEW_EVENT') {
        widgets.add(_buildViewEventButton(rawArgs, isEn));
      } else if (action == 'VIEW_TICKET') {
        widgets.add(_buildViewTicketButton(rawArgs, isEn));
      }

      lastIndex = match.end;
    }

    if (lastIndex < content.length) {
      final remaining = _sanitizeAssistantText(content.substring(lastIndex), isEn: isEn);
      if (remaining.isNotEmpty) {
        widgets.add(_buildFormattedMarkdown(remaining));
      }
    }

    if (widgets.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < widgets.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          widgets[i],
        ],
      ],
    );
  }

  // ── Markdown Renderer (supports headers, bullets, numbered lists, tables, bold, italic, inline code) ──

  Widget _buildFormattedMarkdown(String text) {
    final lines = text.split('\n');
    final widgets = <Widget>[];
    int i = 0;

    while (i < lines.length) {
      final raw = lines[i];
      final trimmed = raw.trim();

      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        i++;
        continue;
      }

      // Markdown table detection
      if (trimmed.contains('|') &&
          i + 1 < lines.length &&
          RegExp(r'^\|?[\s:\-\|]+\|?$').hasMatch(lines[i + 1].trim()) &&
          lines[i + 1].contains('-')) {
        final tableLines = <String>[trimmed];
        i += 2; // skip separator
        while (i < lines.length && lines[i].trim().contains('|')) {
          tableLines.add(lines[i].trim());
          i++;
        }
        widgets.add(_buildMarkdownTable(tableLines));
        continue;
      }

      // Headings
      if (trimmed.startsWith('### ') || trimmed.startsWith('## ') || trimmed.startsWith('# ')) {
        final headerText = trimmed.replaceFirst(RegExp(r'^#{1,3}\s*'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: _buildRichText(
              headerText,
              baseStyle: const TextStyle(color: Color(0xFFE6C17A), fontWeight: FontWeight.bold, fontSize: 14, height: 1.4),
            ),
          ),
        );
        i++;
        continue;
      }

      // Bullet list
      if (trimmed.startsWith('• ') || trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        final bulletText = trimmed.substring(2).trim();
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• ', style: TextStyle(color: Color(0xFF06B6D4), fontSize: 13.5, fontWeight: FontWeight.bold)),
                Expanded(child: _buildRichText(bulletText)),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Numbered list
      final numberedMatch = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(trimmed);
      if (numberedMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${numberedMatch.group(1)}. ',
                  style: const TextStyle(color: Color(0xFF06B6D4), fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                Expanded(child: _buildRichText(numberedMatch.group(2) ?? '')),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      // Regular paragraph
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: _buildRichText(trimmed),
        ),
      );
      i++;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildMarkdownTable(List<String> rows) {
    List<String> parseCells(String row) {
      var clean = row;
      if (clean.startsWith('|')) clean = clean.substring(1);
      if (clean.endsWith('|')) clean = clean.substring(0, clean.length - 1);
      return clean.split('|').map((c) => c.trim()).toList();
    }

    final parsed = rows.map(parseCells).toList();
    if (parsed.isEmpty) return const SizedBox.shrink();
    final colCount = parsed.first.length;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.symmetric(
            inside: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
          children: [
            for (int r = 0; r < parsed.length; r++)
              TableRow(
                decoration: r == 0
                    ? BoxDecoration(color: const Color(0xFF1B365D).withValues(alpha: 0.5))
                    : null,
                children: [
                  for (int c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: _buildRichText(
                        c < parsed[r].length ? parsed[r][c] : '',
                        baseStyle: TextStyle(
                          color: r == 0 ? const Color(0xFFE6C17A) : const Color(0xFFDAE2FF),
                          fontWeight: r == 0 ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRichText(String text, {TextStyle? baseStyle}) {
    final defaultStyle = baseStyle ??
        const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5, height: 1.45);
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|_[^_]+_|`[^`]+`)');
    int lastEnd = 0;

    for (final match in tokenRegex.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start), style: defaultStyle));
      }
      final token = match.group(0) ?? '';
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: defaultStyle.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        );
      } else if ((token.startsWith('*') && token.endsWith('*')) ||
          (token.startsWith('_') && token.endsWith('_'))) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: defaultStyle.copyWith(fontStyle: FontStyle.italic, color: const Color(0xFFCBD5E1)),
          ),
        );
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                token.substring(1, token.length - 1),
                style: defaultStyle.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: const Color(0xFFE6C17A),
                ),
              ),
            ),
          ),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: defaultStyle));
    }

    if (spans.isEmpty) {
      return Text(text, style: defaultStyle);
    }

    return Text.rich(TextSpan(children: spans));
  }

  // ── Action: BOOKING_PROPOSAL (full web parity) ──

  Widget? _buildBookingProposalCard(String rawPayload, bool isEn) {
    Map<String, dynamic>? proposal;
    final payloadArg = rawPayload.split(':').first;
    try {
      proposal = Map<String, dynamic>.from(jsonDecode(Uri.decodeComponent(payloadArg)) as Map);
    } catch (_) {
      try {
        proposal = Map<String, dynamic>.from(jsonDecode(rawPayload) as Map);
      } catch (_) {
        proposal = null;
      }
    }

    if (proposal == null) return null;

    final eventTitle = proposal['eventTitle']?.toString() ?? 'Sự kiện EventHub';
    final eventId = proposal['eventId']?.toString() ?? '';
    final eventSlug = proposal['eventSlug']?.toString();
    final session = proposal['session'] is Map
        ? Map<String, dynamic>.from(proposal['session'] as Map)
        : null;
    final sessionName = session?['name']?.toString();
    final sessionStartTime = session?['start_time']?.toString();
    final venueSummary = proposal['venueSummary']?.toString();
    final seats = proposal['seats'] is List ? (proposal['seats'] as List) : const [];
    final items = proposal['items'] is List ? (proposal['items'] as List) : const [];
    final attendees = proposal['attendees'] is List ? (proposal['attendees'] as List) : const [];
    final note = proposal['note']?.toString();
    final hasSeatMap = proposal['hasSeatMap'] == true || seats.isNotEmpty;
    final requireAttendeeInfo = proposal['requireAttendeeInfo'] == true;
    final isComplete = proposal['isAttendeesComplete'] == true;
    final quantity = int.tryParse(proposal['quantity']?.toString() ?? '') ?? 1;
    final totalAmountNum = num.tryParse(proposal['totalAmount']?.toString() ?? '0') ?? 0;
    final holdExpiresAt = proposal['holdExpiresAt']?.toString();
    final secondsLeft = _secondsLeft(holdExpiresAt);
    final isProposalExpired = holdExpiresAt != null && holdExpiresAt.isNotEmpty && secondsLeft <= 0;

    final String statusBadgeText;
    if (isProposalExpired) {
      statusBadgeText = isEn ? 'Hold time expired' : 'Đã hết hạn giữ vé';
    } else if (holdExpiresAt != null && holdExpiresAt.isNotEmpty) {
      statusBadgeText = isEn
          ? 'Holding (${_formatCountdown(secondsLeft)})'
          : 'Giữ chỗ (${_formatCountdown(secondsLeft)})';
    } else if (hasSeatMap) {
      statusBadgeText = isEn ? 'Temporary hold' : 'Tạm giữ chỗ';
    } else {
      statusBadgeText = isEn ? 'Ready to book' : 'Sẵn sàng đặt';
    }

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111728).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155).withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Badge
          Container(
            padding: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: const Color(0xFF334155).withValues(alpha: 0.6))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    isEn ? 'SMART BOOKING RECOMMENDATION' : 'ĐỀ XUẤT ĐẶT VÉ THÔNG MINH',
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isProposalExpired
                        ? const Color(0xFF4C0519).withValues(alpha: 0.5)
                        : const Color(0xFFC99A47).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isProposalExpired
                          ? const Color(0xFFF43F5E).withValues(alpha: 0.45)
                          : const Color(0xFFC99A47).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    statusBadgeText,
                    style: TextStyle(
                      color: isProposalExpired ? const Color(0xFFFB7185) : const Color(0xFFE6C17A),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Event Title
          Text(
            eventTitle,
            style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold, height: 1.3),
          ),

          if (sessionName != null && sessionName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  isEn ? 'Showtime:' : 'Suất diễn:',
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                ),
                Text(
                  _translateSessionName(sessionName, isEn),
                  style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12, fontWeight: FontWeight.w600),
                ),
                if (sessionStartTime != null && DateTime.tryParse(sessionStartTime) != null)
                  Text(
                    '(${DateFormat(isEn ? 'MM/dd/yyyy' : 'dd/MM/yyyy').format(DateTime.parse(sessionStartTime).toLocal())})',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                  ),
              ],
            ),
          ],

          if (venueSummary != null && venueSummary.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: isEn ? 'Venue: ' : 'Địa điểm: ',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                  ),
                  TextSpan(
                    text: venueSummary,
                    style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),

          // Seats or Ticket tiers
          Text(
            hasSeatMap
                ? (isEn ? 'Recommended seats:' : 'Vị trí ghế đề xuất:')
                : (isEn ? 'Ticket tier:' : 'Hạng vé:'),
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
          ),
          const SizedBox(height: 6),
          if (seats.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: seats.map((s) {
                final map = s is Map ? s : const {};
                final label = map['label']?.toString() ?? map['name']?.toString() ?? '';
                final rawType = map['ticketTypeName']?.toString() ?? '';
                final typeName = rawType.isNotEmpty ? _translateTierName(rawType, isEn) : '';
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: isEn ? 'Seat $label' : 'Ghế $label',
                          style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        if (typeName.isNotEmpty)
                          TextSpan(
                            text: ' ($typeName)',
                            style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 10.5),
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            )
          else if (items.isNotEmpty)
            Column(
              children: items.map((it) {
                final itemMap = it is Map ? it : const {};
                final qty = int.tryParse(itemMap['quantity']?.toString() ?? '1') ?? 1;
                final ticketType = itemMap['ticketType'] is Map ? itemMap['ticketType'] as Map : const {};
                final tierName = ticketType['name']?.toString() ?? itemMap['ticketTypeName']?.toString() ?? '';
                final price = num.tryParse((ticketType['price'] ?? itemMap['price'] ?? 0).toString()) ?? 0;
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '$qty ${isEn ? (qty > 1 ? 'tickets' : 'ticket') : 'vé'} $tierName',
                          style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatMoney(price * qty, isEn: isEn),
                        style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              }).toList(),
            )
          else
            Text(
              '$quantity ${isEn ? (quantity > 1 ? 'tickets' : 'ticket') : 'vé'}',
              style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 12, fontWeight: FontWeight.w600),
            ),

          // Organizer / alternative row note
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B).withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF334155).withValues(alpha: 0.8)),
              ),
              child: Text(
                note,
                style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11, height: 1.4),
              ),
            ),
          ],

          // Attendee Status (only when event requires attendee info)
          if (requireAttendeeInfo) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: isComplete
                    ? const Color(0xFF064E3B).withValues(alpha: 0.35)
                    : const Color(0xFF78350F).withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isComplete
                      ? const Color(0xFF10B981).withValues(alpha: 0.35)
                      : const Color(0xFFF59E0B).withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isComplete
                        ? (isEn
                            ? 'Attendee details completed (${attendees.length}/$quantity people)'
                            : 'Đã đủ thông tin người tham gia (${attendees.length}/$quantity người)')
                        : (isEn
                            ? 'Need info for ${quantity - attendees.length} remaining attendee(s) (message Eve in chat)'
                            : 'Cần bổ sung thông tin ${quantity - attendees.length} người tham gia còn lại (nhắn Eve trong chat)'),
                    style: TextStyle(
                      color: isComplete ? const Color(0xFF6EE7B7) : const Color(0xFFFCD34D),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (attendees.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    if (!isComplete)
                      Text(
                        isEn ? 'Recorded:' : 'Đã ghi nhận:',
                        style: const TextStyle(color: Color(0xFFFBBF24), fontSize: 10.5, fontWeight: FontWeight.w500),
                      ),
                    ...attendees.map((att) {
                      final m = att is Map ? att : const {};
                      return Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '• ${m['name'] ?? ''} (${m['email'] ?? ''})',
                          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 10.5),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],

          // Hold Expiration Notice
          if (isProposalExpired) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFF4C0519).withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFFB7185), size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEn
                          ? 'Ticket hold time (15 minutes) for this suggestion has expired. Please chat to select tickets again.'
                          : 'Thời gian giữ vé (15 phút) cho đề xuất này đã hết hạn. Vui lòng chat để chọn lại vé mới.',
                      style: const TextStyle(color: Color(0xFFFDA4AF), fontSize: 11, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Total Price
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: const Color(0xFF334155).withValues(alpha: 0.6))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEn ? 'Total payment:' : 'Tổng thanh toán:',
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500),
                ),
                Text(
                  _formatMoney(totalAmountNum, isEn: isEn),
                  style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Primary CTA Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                if (isProposalExpired) {
                  await ActiveHoldStore.instance.clearHold(eventId);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isEn
                              ? 'Hold time (15 minutes) has expired. Booking was cancelled.'
                              : 'Thời gian giữ vé (15 phút) đã hết hạn. Đơn đặt vé đã bị hủy.',
                        ),
                      ),
                    );
                  }
                  return;
                }
                await _confirmProposal(proposal!, eventId, eventSlug, session, items, quantity, hasSeatMap, holdExpiresAt);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: isProposalExpired ? const Color(0xFF881337).withValues(alpha: 0.7) : Colors.transparent,
                shadowColor: Colors.transparent,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: isProposalExpired
                      ? BorderSide(color: const Color(0xFFF43F5E).withValues(alpha: 0.4))
                      : BorderSide.none,
                ),
              ),
              child: Ink(
                decoration: isProposalExpired
                    ? null
                    : BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFC99A47), Color(0xFFE6C17A)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  child: Text(
                    isProposalExpired
                        ? (isEn ? 'Hold time has expired' : 'Thời gian giữ vé đã hết hạn')
                        : (isEn ? 'Confirm & Proceed to Payment' : 'Xác nhận & Đi tới Thanh toán'),
                    style: TextStyle(
                      color: isProposalExpired ? const Color(0xFFFECDD3) : const Color(0xFF0D1B2A),
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Secondary Links (matching web)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 6,
            children: [
              if (hasSeatMap)
                _buildProposalLink(
                  label: isEn ? 'I want to pick seats on map' : 'Tôi muốn tự chọn trên sơ đồ',
                  onTap: () => _openManualSeatSelection(eventId, eventSlug, session, proposal!),
                ),
              _buildProposalLink(
                label: hasSeatMap
                    ? (isEn ? 'Change seating row' : 'Đổi hàng ghế khác')
                    : (isEn ? 'Change ticket type / quantity' : 'Đổi loại vé / số lượng'),
                onTap: () {
                  final prefill = isEn
                      ? (hasSeatMap ? 'Change to row ' : 'I want to change ticket to ')
                      : (hasSeatMap ? 'Đổi sang hàng ghế ' : 'Tôi muốn đổi sang vé ');
                  _inputController.text = prefill;
                  _inputController.selection = TextSelection.fromPosition(TextPosition(offset: prefill.length));
                },
              ),
              _buildProposalLink(
                label: isEn ? 'Change event' : 'Đổi sự kiện khác',
                onTap: () {
                  ActiveHoldStore.instance.clearHold(eventId);
                  if (AuthService().currentUser != null) {
                    EventsService().releaseSeatHolds({
                      if (eventId.isNotEmpty) 'event_id': eventId,
                      'session_seat_ids': const <String>[],
                    }).catchError((_) => <String, dynamic>{});
                  }
                  _sendMessage(
                    isEn ? 'I want to change to another event' : 'Tôi muốn đổi sang sự kiện khác',
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProposalLink({required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF94A3B8),
          fontSize: 11,
          decoration: TextDecoration.underline,
          decorationColor: Color(0xFF64748B),
        ),
      ),
    );
  }

  Future<void> _confirmProposal(
    Map<String, dynamic> proposal,
    String eventId,
    String? eventSlug,
    Map<String, dynamic>? session,
    List items,
    int quantity,
    bool hasSeatMap,
    String? holdExpiresAt,
  ) async {
    final targetId = (eventId.isNotEmpty ? eventId : (eventSlug ?? '')).trim();
    if (targetId.isEmpty) return;

    try {
      final event = await EventsService().getEventDetail(targetId);
      final buyer = proposal['buyer'] is Map ? proposal['buyer'] as Map : const {};
      final user = AuthService().currentUser;

      String? firstTicketTypeId;
      if (items.isNotEmpty && items.first is Map) {
        final firstItem = items.first as Map;
        final tt = firstItem['ticketType'] is Map ? firstItem['ticketType'] as Map : const {};
        firstTicketTypeId = (tt['id'] ?? firstItem['ticket_type_id'])?.toString();
      }

      if (holdExpiresAt != null && holdExpiresAt.isNotEmpty) {
        final expiry = DateTime.tryParse(holdExpiresAt)?.toLocal();
        if (expiry != null && expiry.isAfter(DateTime.now())) {
          await ActiveHoldStore.instance.setHold(
            ActiveHoldDraft(
              eventId: event.id,
              eventTitle: event.title,
              sessionId: session?['id']?.toString(),
              seatCount: quantity,
              expiresAt: expiry,
              event: event,
            ),
          );
        }
      }

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TicketBookingPage(
            event: event,
            initialSessionId: session?['id']?.toString(),
            initialTicketTypeId: firstTicketTypeId,
            initialQuantity: quantity,
            initialBuyerName: (buyer['name']?.toString().trim().isNotEmpty ?? false)
                ? buyer['name'].toString().trim()
                : user?.fullName,
            initialBuyerEmail: (buyer['email']?.toString().trim().isNotEmpty ?? false)
                ? buyer['email'].toString().trim()
                : user?.email,
            initialBuyerPhone: (buyer['phone']?.toString().trim().isNotEmpty ?? false)
                ? buyer['phone'].toString().trim()
                : user?.phone,
            resumeActiveHold: hasSeatMap && holdExpiresAt != null && holdExpiresAt.isNotEmpty,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EventDetailPage(eventId: targetId)),
        );
      }
    }
  }

  Future<void> _openManualSeatSelection(
    String eventId,
    String? eventSlug,
    Map<String, dynamic>? session,
    Map<String, dynamic> proposal,
  ) async {
    final targetId = (eventId.isNotEmpty ? eventId : (eventSlug ?? '')).trim();
    if (targetId.isEmpty) return;
    try {
      final event = await EventsService().getEventDetail(targetId);
      final buyer = proposal['buyer'] is Map ? proposal['buyer'] as Map : const {};
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TicketBookingPage(
            event: event,
            initialSessionId: session?['id']?.toString(),
            initialBuyerName: buyer['name']?.toString(),
            initialBuyerEmail: buyer['email']?.toString(),
            initialBuyerPhone: buyer['phone']?.toString(),
            resumeActiveHold: false,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EventDetailPage(eventId: targetId)),
        );
      }
    }
  }

  Widget _buildGoldActionButton({required String label, required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFC99A47), Color(0xFFE6C17A)]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            alignment: Alignment.center,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF0D1B2A), fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookingButton(String args, bool isEn) {
    final parts = args.split(':');
    final eventId = parts.isNotEmpty ? parts[0] : '';
    final sessionId = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;

    return _buildGoldActionButton(
      label: isEn ? 'Click here to choose seats on seat map' : 'Nhấn vào đây để chọn ghế trên sơ đồ',
      onPressed: () async {
        if (eventId.isEmpty) return;
        try {
          final event = await EventsService().getEventDetail(eventId);
          final user = AuthService().currentUser;
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TicketBookingPage(
                event: event,
                initialSessionId: sessionId,
                initialBuyerName: user?.fullName,
                initialBuyerEmail: user?.email,
                initialBuyerPhone: user?.phone,
              ),
            ),
          );
        } catch (_) {
          if (mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => EventDetailPage(eventId: eventId)),
            );
          }
        }
      },
    );
  }

  Widget _buildPrefillBookingButton(String args, String fullContent, bool isEn) {
    final parts = args.split(':');
    final eventId = parts.isNotEmpty ? parts[0] : '';
    final sessionId = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;
    final rawTicketSpec = parts.length > 2 ? parts[2] : '';
    final quantityFallback = parts.length > 3 ? (int.tryParse(parts[3]) ?? 1) : 1;
    final buyerPhone = parts.length > 4 ? _safeDecode(parts[4]) : '';
    final buyerName = parts.length > 5 ? _safeDecode(parts[5]) : '';
    final buyerEmail = parts.length > 6 ? _safeDecode(parts[6]) : '';

    String? ticketTypeId;
    int quantity = quantityFallback;
    if (rawTicketSpec.contains('*') || rawTicketSpec.contains(',')) {
      final firstPair = rawTicketSpec.split(',').first.split('*');
      ticketTypeId = firstPair.isNotEmpty && firstPair[0].isNotEmpty ? firstPair[0] : null;
      if (firstPair.length > 1) {
        quantity = int.tryParse(firstPair[1]) ?? quantityFallback;
      }
    } else if (rawTicketSpec.isNotEmpty) {
      ticketTypeId = rawTicketSpec;
    }

    final lower = fullContent.toLowerCase();
    final isSeatBooking = lower.contains('ghế') || lower.contains('sơ đồ') || lower.contains('seat');

    return _buildGoldActionButton(
      label: isSeatBooking
          ? (isEn ? 'Click here to choose seats on seat map' : 'Nhấn vào đây để chọn ghế trên sơ đồ')
          : (isEn ? 'Click here to review & confirm tickets' : 'Nhấn vào đây để xem lại & xác nhận vé'),
      onPressed: () async {
        if (eventId.isEmpty) return;
        try {
          final event = await EventsService().getEventDetail(eventId);
          final user = AuthService().currentUser;
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TicketBookingPage(
                event: event,
                initialSessionId: sessionId,
                initialTicketTypeId: ticketTypeId,
                initialQuantity: quantity,
                initialBuyerName: buyerName.isNotEmpty ? buyerName : user?.fullName,
                initialBuyerEmail: buyerEmail.isNotEmpty ? buyerEmail : user?.email,
                initialBuyerPhone: buyerPhone.isNotEmpty ? buyerPhone : user?.phone,
              ),
            ),
          );
        } catch (_) {
          if (mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => EventDetailPage(eventId: eventId)),
            );
          }
        }
      },
    );
  }

  Widget _buildViewEventButton(String args, bool isEn) {
    final slugOrId = args.trim();
    return ElevatedButton.icon(
      onPressed: () {
        if (slugOrId.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => EventDetailPage(eventId: slugOrId)),
          );
        }
      },
      icon: const Icon(Icons.calendar_today, color: Color(0xFFE6C17A), size: 14),
      label: Text(
        isEn ? 'View event details' : 'Xem chi tiết sự kiện này',
        style: const TextStyle(color: Color(0xFFE6C17A), fontWeight: FontWeight.bold, fontSize: 12),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF16254F),
        side: const BorderSide(color: Color(0xFFE6C17A)),
        minimumSize: const Size(double.infinity, 42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildViewTicketButton(String ticketId, bool isEn) {
    return ElevatedButton.icon(
      onPressed: () {
        if (ticketId.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TicketDetailPage(ticketId: ticketId)),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MyTicketsPage()),
          );
        }
      },
      icon: const Icon(Icons.confirmation_number_outlined, color: Color(0xFF06B6D4), size: 14),
      label: Text(
        isEn ? 'View ticket in your wallet' : 'Xem vé của bạn trong ví',
        style: const TextStyle(color: Color(0xFF06B6D4), fontWeight: FontWeight.bold, fontSize: 12),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF16254F),
        side: const BorderSide(color: Color(0xFF06B6D4)),
        minimumSize: const Size(double.infinity, 42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ── Animated 3-dot Typing Indicator (matches web) ──

class _TypingIndicatorBubble extends StatefulWidget {
  const _TypingIndicatorBubble();

  @override
  State<_TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<_TypingIndicatorBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFF12192E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: const Icon(Icons.smart_toy_outlined, color: Color(0xFFE6C17A), size: 16),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: const Color(0xFF12192E),
                borderRadius: BorderRadius.circular(18).copyWith(
                  bottomLeft: const Radius.circular(4),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (index) {
                      final phase = (_controller.value - index * 0.18) % 1.0;
                      final bounce = (phase < 0.5 ? phase * 2 : (1.0 - phase) * 2);
                      return Padding(
                        padding: EdgeInsets.only(right: index < 2 ? 5 : 0),
                        child: Transform.translate(
                          offset: Offset(0, -4 * bounce),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: const Color(0xFF06B6D4).withValues(alpha: 0.55 + 0.45 * bounce),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
