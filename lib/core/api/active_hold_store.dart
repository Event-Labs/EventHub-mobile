import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/event_model.dart';
import 'auth_service.dart';
import 'events_service.dart';

class ActiveHoldDraft {
  final String eventId;
  final String eventTitle;
  final String? sessionId;
  final int seatCount;
  final DateTime expiresAt;
  final EventModel? event;

  const ActiveHoldDraft({
    required this.eventId,
    required this.eventTitle,
    this.sessionId,
    required this.seatCount,
    required this.expiresAt,
    this.event,
  });

  int get remainingSeconds {
    final diff = expiresAt.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Map<String, dynamic> toPrefsJson() => {
        'eventId': eventId,
        'eventTitle': eventTitle,
        'sessionId': sessionId,
        'seatCount': seatCount,
        'expiresAt': expiresAt.toIso8601String(),
      };

  static ActiveHoldDraft? fromPrefsJson(Map<String, dynamic> json) {
    final eventId = json['eventId']?.toString();
    final expiresAtStr = json['expiresAt']?.toString();
    if (eventId == null || eventId.isEmpty || expiresAtStr == null) return null;
    final expiresAt = DateTime.tryParse(expiresAtStr)?.toLocal();
    if (expiresAt == null || expiresAt.isBefore(DateTime.now())) return null;
    return ActiveHoldDraft(
      eventId: eventId,
      eventTitle: json['eventTitle']?.toString() ?? 'Đơn đặt vé sự kiện',
      sessionId: json['sessionId']?.toString(),
      seatCount: (json['seatCount'] as num?)?.toInt() ?? 0,
      expiresAt: expiresAt,
    );
  }
}

class ActiveHoldStore {
  static final ActiveHoldStore instance = ActiveHoldStore._();
  ActiveHoldStore._();

  static const String _prefsKey = 'eventhub_active_hold_draft';

  final ValueNotifier<ActiveHoldDraft?> notifier = ValueNotifier<ActiveHoldDraft?>(null);
  bool _dismissed = false;
  bool _initialized = false;

  bool get isDismissed => _dismissed;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final draft = ActiveHoldDraft.fromPrefsJson(decoded);
          if (draft != null) {
            notifier.value = draft;
            await verifyWithServer();
          } else {
            await prefs.remove(_prefsKey);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> setHold(ActiveHoldDraft draft) async {
    if (draft.remainingSeconds <= 0) {
      await clearHold(draft.eventId);
      return;
    }
    _dismissed = false;
    final prev = notifier.value;
    notifier.value = ActiveHoldDraft(
      eventId: draft.eventId,
      eventTitle: draft.eventTitle,
      sessionId: draft.sessionId ?? prev?.sessionId,
      seatCount: draft.seatCount,
      expiresAt: draft.expiresAt,
      event: draft.event ?? (prev?.eventId == draft.eventId ? prev?.event : null),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(notifier.value!.toPrefsJson()));
    } catch (_) {}
  }

  Future<void> clearHold([String? eventId]) async {
    if (eventId != null && notifier.value != null && notifier.value!.eventId != eventId) {
      return;
    }
    _dismissed = false;
    notifier.value = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
  }

  void dismiss() {
    _dismissed = true;
    notifier.value = notifier.value;
  }

  Future<void> verifyWithServer() async {
    final current = notifier.value;
    if (current == null || AuthService().currentUser == null) return;
    try {
      final res = await EventsService().getActiveHold(current.eventId);
      if (res['hasActiveHold'] == true && res['hold'] is Map) {
        final hold = res['hold'] as Map;
        final remaining = (hold['remainingSeconds'] as num?)?.toInt() ?? 0;
        if (hold['orderId'] == null && remaining > 0) {
          final expiresAt = hold['expiresAt'] != null
              ? (DateTime.tryParse(hold['expiresAt'].toString())?.toLocal() ??
                  DateTime.now().add(Duration(seconds: remaining)))
              : DateTime.now().add(Duration(seconds: remaining));
          final seatCount = (hold['selectedSeatIds'] is List && (hold['selectedSeatIds'] as List).isNotEmpty)
              ? (hold['selectedSeatIds'] as List).length
              : current.seatCount;
          await setHold(ActiveHoldDraft(
            eventId: current.eventId,
            eventTitle: current.eventTitle,
            sessionId: hold['eventSessionId']?.toString() ?? current.sessionId,
            seatCount: seatCount,
            expiresAt: expiresAt,
            event: current.event,
          ));
          return;
        }
      }
      await clearHold(current.eventId);
    } catch (_) {}
  }
}
