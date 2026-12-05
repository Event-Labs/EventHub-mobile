import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../../core/api/events_service.dart';
import '../../../../core/api/refunds_service.dart';
import '../../../../core/api/tickets_service.dart';
import '../../../../core/constants/banks.dart';
import '../../../../core/models/ticket_model.dart';
import '../../../refunds/presentation/widgets/refund_detail_sheet.dart';

String _formatScheduleDateTime(dynamic raw) {
  final text = raw?.toString() ?? '';
  if (text.isEmpty) return 'Chưa cập nhật';
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return text;
  return DateFormat('HH:mm • dd/MM/yyyy').format(parsed.toLocal());
}

Future<void> showAcceptRescheduleSheet(
  BuildContext context, {
  required TicketModel ticket,
  required VoidCallback onSuccess,
}) async {
  final resp = ticket.rescheduleResponse;
  if (resp == null) return;
  final responseId = resp['id']?.toString() ?? '';
  if (responseId.isEmpty) return;

  final noteController = TextEditingController();
  final bool needsSeatChoice = resp['seat_change_required'] == true;
  final String? sessionId = ticket.sessionId ?? resp['event_session_id']?.toString();

  bool seatsLoading = needsSeatChoice && sessionId != null && sessionId.isNotEmpty;
  bool seatsFetched = false;
  List<Map<String, dynamic>> availableSeats = [];
  String? selectedSeatId;
  bool isSubmitting = false;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (modalCtx, setModalState) {
        if (needsSeatChoice && !seatsFetched && sessionId != null && sessionId.isNotEmpty) {
          seatsFetched = true;
          EventsService().getSessionSeats(sessionId).then((data) {
            final rawSeats = data['seats'] is List ? data['seats'] as List : const [];
            final filtered = rawSeats
                .whereType<Map>()
                .map((s) => Map<String, dynamic>.from(s))
                .where((s) => (s['status']?.toString().toUpperCase() ?? '') == 'AVAILABLE')
                .take(120)
                .toList();
            if (modalCtx.mounted) {
              setModalState(() {
                availableSeats = filtered;
                seatsLoading = false;
              });
            }
          }).catchError((_) {
            if (modalCtx.mounted) {
              setModalState(() => seatsLoading = false);
            }
          });
        }

        final newVenueName = resp['new_venue_name']?.toString();

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          decoration: const BoxDecoration(
            color: Color(0xFF0D172E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Xác nhận tham gia theo lịch mới',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white10, height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF080F23),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ticket.eventName,
                              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            if (ticket.sessionName != null && ticket.sessionName!.isNotEmpty) ...[
                              Text(
                                'Phiên: ${ticket.sessionName}',
                                style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              'Mã vé: ${ticket.ticketCode}',
                              style: const TextStyle(
                                color: Color(0xFFE6C17A),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Thời gian mới: ${_formatScheduleDateTime(resp['new_start_time'])}',
                              style: const TextStyle(color: Color(0xFF34D399), fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            if (newVenueName != null && newVenueName.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Địa điểm: $newVenueName',
                                style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (needsSeatChoice) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.event_seat_outlined, color: Color(0xFFFDE68A), size: 16),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Sơ đồ ghế đã thay đổi — chọn vị trí ghế mới tương đương (tùy chọn)',
                                      style: TextStyle(color: Color(0xFFFDE68A), fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (seatsLoading)
                                const Text(
                                  'Đang tải danh sách ghế trống...',
                                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                                )
                              else if (availableSeats.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF080F23),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String?>(
                                      value: selectedSeatId,
                                      isExpanded: true,
                                      dropdownColor: const Color(0xFF0D172E),
                                      style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                      items: [
                                        const DropdownMenuItem<String?>(
                                          value: null,
                                          child: Text('-- Giữ bố trí tương đương từ Ban tổ chức --'),
                                        ),
                                        ...availableSeats.map((s) {
                                          final seatId = s['id']?.toString();
                                          final label = s['label']?.toString() ??
                                              '${s['row_label'] ?? ''}${s['seat_number'] ?? ''}';
                                          final sec = s['section_name']?.toString();
                                          return DropdownMenuItem<String?>(
                                            value: seatId,
                                            child: Text(sec != null && sec.isNotEmpty ? '$label ($sec)' : label),
                                          );
                                        }),
                                      ],
                                      onChanged: (val) => setModalState(() => selectedSeatId = val),
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  resp['seat_change_reason']?.toString() ??
                                      'Không có ghế trống để tự chọn thêm; bạn có thể xác nhận giữ vé hoặc chọn hoàn tiền.',
                                  style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      const Text(
                        'Ghi chú (không bắt buộc)',
                        style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF080F23),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: TextField(
                          controller: noteController,
                          maxLines: 2,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: const InputDecoration(
                            hintText: 'Ghi chú thêm cho Ban tổ chức...',
                            hintStyle: TextStyle(color: Color(0xFF8B9CB5), fontSize: 12),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0xFF0A1124),
                  border: Border(top: BorderSide(color: Colors.white10)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: const Text('Đóng', style: TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                setModalState(() => isSubmitting = true);
                                final messenger = ScaffoldMessenger.of(context);
                                final res = await TicketsService().acceptReschedule(
                                  responseId,
                                  chosenSessionSeatId: selectedSeatId,
                                  note: noteController.text,
                                );
                                if (!modalCtx.mounted) return;
                                setModalState(() => isSubmitting = false);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(res['message']?.toString() ?? 'Đã cập nhật.'),
                                    backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
                                  ),
                                );
                                if (res['success'] == true) {
                                  Navigator.pop(ctx);
                                  onSuccess();
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE6C17A),
                          disabledBackgroundColor: Colors.white12,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: Text(
                          isSubmitting ? 'Đang xác nhận...' : 'Xác nhận giữ vé',
                          style: const TextStyle(color: Color(0xFF0B1329), fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> showRescheduleRefundSheet(
  BuildContext context, {
  required TicketModel ticket,
  required VoidCallback onSuccess,
}) async {
  final resp = ticket.rescheduleResponse;
  if (resp == null) return;
  final responseId = resp['id']?.toString() ?? '';
  if (responseId.isEmpty) return;

  final accountController = TextEditingController();
  final accountNameController = TextEditingController();
  BankItem? selectedBank;
  bool useCustomBank = false;
  bool previewLoading = true;
  bool previewFetched = false;
  Map<String, dynamic>? previewData;
  bool isSubmitting = false;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (modalCtx, setModalState) {
        if (!previewFetched) {
          previewFetched = true;
          RefundsService().getRefundPreview(ticketId: ticket.ticketId).then((res) {
            if (modalCtx.mounted) {
              setModalState(() {
                previewLoading = false;
                if (res['success'] == true && res['data'] is Map) {
                  previewData = Map<String, dynamic>.from(res['data'] as Map);
                }
              });
            }
          }).catchError((_) {
            if (modalCtx.mounted) {
              setModalState(() => previewLoading = false);
            }
          });
        }

        final paidAmount = double.tryParse(previewData?['paid_amount']?.toString() ?? '');
        final isFreeTicket = previewData != null && (paidAmount ?? 0) <= 0;
        final originalBankInfo = previewData?['original_bank_info'] is Map
            ? Map<String, dynamic>.from(previewData!['original_bank_info'] as Map)
            : null;
        final hasOriginalBankInfo = originalBankInfo != null &&
            ((originalBankInfo['bank_name']?.toString().trim().isNotEmpty ?? false) ||
                (originalBankInfo['account_number']?.toString().trim().isNotEmpty ?? false) ||
                (originalBankInfo['account_holder']?.toString().trim().isNotEmpty ?? false));
        final requiresManualBankInput = (previewData?['requires_bank_info'] == true) ||
            (previewData?['paid_via_intermediary'] == true) ||
            RefundsService.isIntermediaryBankInfo(originalBankInfo);
        final showBankForm = !isFreeTicket &&
            (useCustomBank ||
                requiresManualBankInput ||
                (!previewLoading && !hasOriginalBankInfo));

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          decoration: const BoxDecoration(
            color: Color(0xFF0D172E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Yêu cầu hoàn tiền do dời lịch',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white10, height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chỉ vé này được gửi yêu cầu hoàn tiền theo quy trình hoàn tiền của EventHub. Các vé khác trong cùng đơn (nếu thuộc phiên không bị ảnh hưởng) vẫn giữ nguyên hiệu lực.',
                        style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF080F23),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mã vé: ${ticket.ticketCode}${ticket.ticketType != null ? ' • ${ticket.ticketType}' : ''}',
                              style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            if (ticket.sessionName != null && ticket.sessionName!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Phiên: ${ticket.sessionName}',
                                style: const TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (previewLoading)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF080F23),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: const Text(
                            'Đang tải thông tin tài khoản thanh toán lúc mua vé...',
                            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                          ),
                        )
                      else if (isFreeTicket)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF080F23),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: const Text(
                            'Vé miễn phí — không phát sinh chuyển khoản hoàn tiền.',
                            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                          ),
                        )
                      else if (!showBankForm)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF080F23),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Thông tin tài khoản lúc mua vé',
                                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => setModalState(() => useCustomBank = true),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.white24),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                    ),
                                    child: const Text(
                                      'Chỉnh sửa / Đổi tài khoản',
                                      style: TextStyle(color: Color(0xFFE6C17A), fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _buildBankSummaryRow('Ngân hàng:', originalBankInfo?['bank_name']?.toString() ?? 'N/A'),
                              const SizedBox(height: 6),
                              _buildBankSummaryRow('Số tài khoản:', originalBankInfo?['account_number']?.toString() ?? 'N/A', monospace: true),
                              const SizedBox(height: 6),
                              _buildBankSummaryRow('Tên chủ tài khoản:', originalBankInfo?['account_holder']?.toString() ?? 'N/A', uppercase: true),
                              const SizedBox(height: 10),
                              const Text(
                                'Vui lòng kiểm tra thông tin nhận hoàn tiền. Nếu muốn nhận qua tài khoản khác, bạn có thể chỉnh sửa lại.',
                                style: TextStyle(color: Color(0xFF8B9CB5), fontSize: 11.5),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF080F23),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Thông tin tài khoản ngân hàng nhận tiền',
                                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  if (hasOriginalBankInfo && !requiresManualBankInput)
                                    OutlinedButton(
                                      onPressed: () {
                                        setModalState(() {
                                          useCustomBank = false;
                                          selectedBank = null;
                                          accountController.clear();
                                          accountNameController.clear();
                                        });
                                      },
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(color: Colors.white24),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                      ),
                                      child: const Text(
                                        'Dùng tài khoản lúc mua vé',
                                        style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                ],
                              ),
                              if (requiresManualBankInput) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  'Phương thức thanh toán ban đầu qua ví trung gian không hỗ trợ hoàn tự động. Vui lòng nhập tài khoản ngân hàng nhận tiền.',
                                  style: TextStyle(color: Color(0xFFFCD34D), fontSize: 11.5, height: 1.35),
                                ),
                              ],
                              const SizedBox(height: 12),
                              const Row(
                                children: [
                                  Text('Ngân hàng nhận tiền ', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600)),
                                  Text('*', style: TextStyle(color: Color(0xFFF43F5E), fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () {
                                  showBankPickerSheet(context, (bank) {
                                    setModalState(() => selectedBank = bank);
                                  });
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0D172E),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          selectedBank != null ? selectedBank!.displayName : '-- Chọn ngân hàng --',
                                          style: TextStyle(
                                            color: selectedBank != null ? Colors.white : const Color(0xFF8B9CB5),
                                            fontSize: 12.5,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.keyboard_arrow_down, color: Color(0xFFE6C17A), size: 18),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Row(
                                children: [
                                  Text('Số tài khoản ', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600)),
                                  Text('*', style: TextStyle(color: Color(0xFFF43F5E), fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D172E),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: TextField(
                                  controller: accountController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                  decoration: const InputDecoration(
                                    hintText: 'VD: 0123456789',
                                    hintStyle: TextStyle(color: Color(0xFF8B9CB5), fontSize: 12),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Row(
                                children: [
                                  Text('Tên chủ tài khoản ', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600)),
                                  Text('*', style: TextStyle(color: Color(0xFFF43F5E), fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D172E),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: TextField(
                                  controller: accountNameController,
                                  textCapitalization: TextCapitalization.characters,
                                  inputFormatters: [
                                    TextInputFormatter.withFunction((oldValue, newValue) {
                                      return newValue.copyWith(
                                        text: newValue.text.toUpperCase(),
                                        selection: newValue.selection,
                                      );
                                    }),
                                  ],
                                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                  decoration: const InputDecoration(
                                    hintText: 'VD: NGUYEN VAN A',
                                    hintStyle: TextStyle(color: Color(0xFF8B9CB5), fontSize: 12),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0xFF0A1124),
                  border: Border(top: BorderSide(color: Colors.white10)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: const Text('Đóng', style: TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: (isSubmitting || previewLoading)
                            ? null
                            : () async {
                                final acc = accountController.text.trim();
                                final holder = accountNameController.text.trim().toUpperCase();
                                if (showBankForm && (selectedBank == null || acc.isEmpty || holder.isEmpty)) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Vui lòng nhập đầy đủ ngân hàng, số tài khoản và tên chủ tài khoản.'),
                                      backgroundColor: Color(0xFFEF4444),
                                    ),
                                  );
                                  return;
                                }
                                setModalState(() => isSubmitting = true);
                                final messenger = ScaffoldMessenger.of(context);
                                final res = await TicketsService().requestRescheduleRefund(
                                  responseId,
                                  bankName: showBankForm ? selectedBank?.shortName : null,
                                  bankAccountNumber: showBankForm ? acc : null,
                                  bankAccountName: showBankForm ? holder : null,
                                );
                                if (!modalCtx.mounted) return;
                                setModalState(() => isSubmitting = false);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(res['message']?.toString() ?? 'Đã cập nhật.'),
                                    backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
                                  ),
                                );
                                if (res['success'] == true) {
                                  Navigator.pop(ctx);
                                  onSuccess();
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE6C17A),
                          disabledBackgroundColor: Colors.white12,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: Text(
                          isSubmitting ? 'Đang gửi...' : 'Gửi yêu cầu hoàn tiền',
                          style: const TextStyle(color: Color(0xFF0B1329), fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Widget _buildBankSummaryRow(
  String label,
  String value, {
  bool monospace = false,
  bool uppercase = false,
}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: const TextStyle(color: Color(0xFF8B9CB5), fontSize: 12)),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          uppercase ? value.toUpperCase() : value,
          textAlign: TextAlign.right,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFamily: monospace ? 'monospace' : null,
          ),
        ),
      ),
    ],
  );
}
