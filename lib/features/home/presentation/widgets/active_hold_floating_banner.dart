import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/api/active_hold_store.dart';
import '../../../../core/api/auth_service.dart';
import '../../../../core/api/events_service.dart';
import '../../../../core/api/waiting_room_service.dart';
import '../pages/ticket_booking_page.dart';
import '../pages/waiting_room_page.dart';

class ActiveHoldFloatingBanner extends StatefulWidget {
  final VoidCallback? onHoldCleared;
  final VoidCallback? onResumeCompleted;

  const ActiveHoldFloatingBanner({
    super.key,
    this.onHoldCleared,
    this.onResumeCompleted,
  });

  @override
  State<ActiveHoldFloatingBanner> createState() => _ActiveHoldFloatingBannerState();
}

class _ActiveHoldFloatingBannerState extends State<ActiveHoldFloatingBanner> {
  Timer? _tickTimer;
  int _remainingSeconds = 0;
  bool _isCancelling = false;
  bool _isResuming = false;
  bool _isHiddenByDismiss = false;

  @override
  void initState() {
    super.initState();
    ActiveHoldStore.instance.notifier.addListener(_onDraftChanged);
    _syncFromDraft();
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    ActiveHoldStore.instance.notifier.removeListener(_onDraftChanged);
    super.dispose();
  }

  void _onDraftChanged() {
    if (!mounted) return;
    _isHiddenByDismiss = ActiveHoldStore.instance.isDismissed;
    _syncFromDraft();
  }

  void _syncFromDraft() {
    _tickTimer?.cancel();
    final draft = ActiveHoldStore.instance.notifier.value;
    if (draft == null || draft.remainingSeconds <= 0) {
      if (mounted) {
        setState(() => _remainingSeconds = 0);
      }
      return;
    }

    setState(() {
      _remainingSeconds = draft.remainingSeconds;
      _isHiddenByDismiss = ActiveHoldStore.instance.isDismissed;
    });

    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final current = ActiveHoldStore.instance.notifier.value;
      if (current == null) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
        return;
      }
      final left = current.remainingSeconds;
      if (left <= 0) {
        timer.cancel();
        ActiveHoldStore.instance.clearHold(current.eventId);
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds = left);
      }
    });
  }

  String _formatCountdown(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _handleCancelHold(ActiveHoldDraft draft) async {
    if (_isCancelling) return;
    setState(() => _isCancelling = true);
    try {
      await EventsService().cancelActiveHold(draft.eventId);
      await ActiveHoldStore.instance.clearHold(draft.eventId);
      widget.onHoldCleared?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã hủy giữ chỗ thành công.'),
            backgroundColor: Color(0xFF22C55E),
          ),
        );
      }
    } catch (_) {
      await ActiveHoldStore.instance.clearHold(draft.eventId);
    } finally {
      if (mounted) {
        setState(() => _isCancelling = false);
      }
    }
  }

  Future<void> _handleResume(ActiveHoldDraft draft) async {
    if (_isResuming) return;
    setState(() => _isResuming = true);
    try {
      final event = draft.event ?? await EventsService().getEventDetail(draft.eventId);
      if (!mounted) return;
      final user = AuthService().currentUser;

      String? bookingToken;
      if (event.isWaitingRoomEnabled) {
        bookingToken = await WaitingRoomService().getSavedBookingToken(event.id);
        if ((bookingToken == null || bookingToken.isEmpty) && mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WaitingRoomPage(
                event: event,
                selectedSessionId: draft.sessionId,
              ),
            ),
          );
          widget.onResumeCompleted?.call();
          return;
        }
      }

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TicketBookingPage(
            event: event,
            initialSessionId: draft.sessionId,
            initialBuyerName: user?.fullName,
            initialBuyerEmail: user?.email,
            initialBuyerPhone: user?.phone,
            bookingToken: bookingToken,
            resumeActiveHold: true,
          ),
        ),
      );
      await ActiveHoldStore.instance.verifyWithServer();
      widget.onResumeCompleted?.call();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể tải lại thông tin giữ chỗ. Vui lòng thử lại.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isResuming = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ActiveHoldDraft?>(
      valueListenable: ActiveHoldStore.instance.notifier,
      builder: (context, draft, _) {
        if (draft == null || _remainingSeconds <= 0 || _isHiddenByDismiss) {
          return const SizedBox.shrink();
        }

        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0A142B).withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE6C17A).withValues(alpha: 0.45)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6C17A).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.timer_outlined, color: Color(0xFFE6C17A), size: 17),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                draft.seatCount > 0 ? 'Đang giữ ${draft.seatCount} ghế' : 'Đang giữ chỗ',
                                style: const TextStyle(
                                  color: Color(0xFF6EE7B7),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatCountdown(_remainingSeconds),
                              style: const TextStyle(
                                color: Color(0xFFE6C17A),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          draft.eventTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      setState(() => _isHiddenByDismiss = true);
                      ActiveHoldStore.instance.dismiss();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, color: Colors.white54, size: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isCancelling ? null : () => _handleCancelHold(draft),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE2E8F0),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _isCancelling ? 'Đang hủy...' : 'Hủy giữ chỗ',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isResuming ? null : () => _handleResume(draft),
                    icon: _isResuming
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF070D1E)),
                          )
                        : const Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF070D1E)),
                    label: Text(
                      _isResuming ? 'Đang mở...' : 'Tiếp tục đặt vé',
                      style: const TextStyle(
                        color: Color(0xFF070D1E),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE6C17A),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
