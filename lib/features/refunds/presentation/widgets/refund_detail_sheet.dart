import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/api/refunds_service.dart';
import '../../../../core/constants/banks.dart';
import '../../../../core/theme/app_colors.dart';

/// Shared bank selector modal used across refund request & payout info forms.
void showBankPickerSheet(BuildContext context, ValueChanged<BankItem> onSelected) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      String search = '';
      return StatefulBuilder(
        builder: (context, setPickerState) {
          final filtered = vietnameseBanks.where((b) {
            final q = search.toLowerCase().trim();
            if (q.isEmpty) return true;
            return b.shortName.toLowerCase().contains(q) ||
                b.code.toLowerCase().contains(q) ||
                b.fullName.toLowerCase().contains(q);
          }).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.75,
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: Colors.white12)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Chọn ngân hàng thụ hưởng',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF16254F),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: TextField(
                      autofocus: false,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'Tìm kiếm ngân hàng (VCB, MB, Techcombank...)',
                        hintStyle: TextStyle(color: Color(0xFF8B9CB5), fontSize: 12),
                        prefixIcon: Icon(Icons.search, color: Color(0xFF8B9CB5), size: 18),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onChanged: (val) => setPickerState(() => search = val),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
                    itemBuilder: (context, index) {
                      final bank = filtered[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        title: Text(
                          bank.shortName,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        subtitle: Text(
                          '${bank.code} - ${bank.fullName}',
                          style: const TextStyle(color: Color(0xFF8B9CB5), fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white24, size: 13),
                        onTap: () {
                          onSelected(bank);
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Opens a Web-synced Refund Detail & Payout Action bottom sheet.
void showRefundDetailSheet(
  BuildContext context, {
  required RefundRequestModel refund,
  String? fallbackBuyerName,
  String? fallbackOrderCode,
  VoidCallback? onUpdated,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _RefundDetailSheetBody(
      initialRefund: refund,
      fallbackBuyerName: fallbackBuyerName,
      fallbackOrderCode: fallbackOrderCode,
      onUpdated: onUpdated,
    ),
  );
}

class _RefundDetailSheetBody extends StatefulWidget {
  final RefundRequestModel initialRefund;
  final String? fallbackBuyerName;
  final String? fallbackOrderCode;
  final VoidCallback? onUpdated;

  const _RefundDetailSheetBody({
    required this.initialRefund,
    this.fallbackBuyerName,
    this.fallbackOrderCode,
    this.onUpdated,
  });

  @override
  State<_RefundDetailSheetBody> createState() => _RefundDetailSheetBodyState();
}

class _RefundDetailSheetBodyState extends State<_RefundDetailSheetBody> {
  late RefundRequestModel _item;
  late TextEditingController _accountNumberController;
  late TextEditingController _accountHolderController;
  final _disputeReasonController = TextEditingController();

  BankItem? _selectedBank;
  String? _manualBankName;
  bool _isEditingPayout = false;
  bool _submittingPayout = false;
  bool _confirmingBank = false;
  bool _confirmingReceived = false;
  bool _showDisputeForm = false;
  bool _submittingDispute = false;
  bool _confirmedReceived = false;

  @override
  void initState() {
    super.initState();
    _item = widget.initialRefund;
    _confirmedReceived = _item.customerConfirmedReceivedAt != null && _item.customerConfirmedReceivedAt!.isNotEmpty;
    _accountNumberController = TextEditingController(
      text: (_item.bankAccountNumber != null && !_item.bankAccountNumber!.startsWith('enc.'))
          ? _item.bankAccountNumber
          : '',
    );
    _accountHolderController = TextEditingController(
      text: _item.bankAccountName ?? widget.fallbackBuyerName ?? '',
    );
    _selectedBank = _matchBank(_item.bankName);
    _manualBankName = _item.bankName;
  }

  @override
  void dispose() {
    _accountNumberController.dispose();
    _accountHolderController.dispose();
    _disputeReasonController.dispose();
    super.dispose();
  }

  BankItem? _matchBank(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final lower = raw.trim().toLowerCase();
    for (final b in vietnameseBanks) {
      if (b.shortName.toLowerCase() == lower ||
          b.code.toLowerCase() == lower ||
          b.displayName.toLowerCase() == lower ||
          lower.contains(b.shortName.toLowerCase())) {
        return b;
      }
    }
    return null;
  }

  String _maskAccount(String? number) {
    if (number == null || number.trim().isEmpty) return '---';
    if (number.startsWith('enc.')) return '••••••••';
    return number;
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '---';
    final dt = DateTime.tryParse(dateStr)?.toLocal();
    if (dt == null) return dateStr;
    return DateFormat('dd/MM/yyyy - HH:mm').format(dt);
  }

  Color _getStatusColor(RefundRequestModel item) {
    if (item.needsPayoutInfo) return const Color(0xFFF97316);
    switch (item.status.toUpperCase()) {
      case 'REFUNDED':
      case 'COMPLETED':
        return const Color(0xFF10B981);
      case 'APPROVED':
        return const Color(0xFF34D399);
      case 'PROCESSING':
      case 'REFUND_PROCESSING':
        return item.disputed ? const Color(0xFFF43F5E) : const Color(0xFFF59E0B);
      case 'REJECTED':
      case 'FAILED':
        return const Color(0xFFEF4444);
      case 'CUSTOMER_INPUT':
        return const Color(0xFFF97316);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  Future<void> _handlePayoutSubmit() async {
    final bankName = _selectedBank?.shortName ?? _manualBankName ?? '';
    final accNumber = _accountNumberController.text.trim().replaceAll(RegExp(r'\s+'), '');
    final accHolder = _accountHolderController.text.trim().toUpperCase();

    if (bankName.isEmpty || accNumber.isEmpty || accHolder.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng điền đầy đủ thông tin tài khoản ngân hàng nhận tiền hoàn.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _submittingPayout = true);
    final res = await RefundsService().submitPayoutInfo(
      refundRequestId: _item.id,
      bankName: bankName,
      bankAccountNumber: accNumber,
      bankAccountName: accHolder,
    );
    if (!mounted) return;
    setState(() => _submittingPayout = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message'] ?? 'Đã lưu thông tin nhận tiền hoàn.'),
        backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : AppColors.error,
      ),
    );

    if (res['success'] == true) {
      final wasEditing = _isEditingPayout;
      setState(() {
        _item = RefundRequestModel(
          id: _item.id,
          orderId: _item.orderId,
          orderTicketCount: _item.orderTicketCount,
          ticketId: _item.ticketId,
          ticketCode: _item.ticketCode,
          eventTitle: _item.eventTitle,
          amount: _item.amount,
          refundFee: _item.refundFee,
          refundAmount: _item.refundAmount,
          status: _item.status == 'CUSTOMER_INPUT' ? 'PENDING' : _item.status,
          reason: _item.reason,
          rejectReason: _item.rejectReason,
          refundMethod: _item.refundMethod,
          bankName: bankName,
          bankAccountNumber: accNumber,
          bankAccountName: accHolder,
          organizerNote: _item.organizerNote,
          proofUrl: _item.proofUrl,
          transactionRef: _item.transactionRef,
          createdAt: _item.createdAt,
          reviewedAt: _item.reviewedAt,
          refundedAt: _item.refundedAt,
          customerConfirmedBankAt: DateTime.now().toIso8601String(),
          customerConfirmedReceivedAt: _item.customerConfirmedReceivedAt,
          autoClosedAt: _item.autoClosedAt,
          disputed: _item.disputed,
          disputeReason: _item.disputeReason,
          isEventCancelled: _item.isEventCancelled,
        );
        _isEditingPayout = false;
      });
      widget.onUpdated?.call();
      if (!wasEditing && mounted) {
        Navigator.pop(context);
      }
    }
  }

  Future<void> _handleConfirmBank() async {
    setState(() => _confirmingBank = true);
    final res = await RefundsService().confirmPayoutBank(_item.id);
    if (!mounted) return;
    setState(() => _confirmingBank = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message'] ?? 'Đã xác nhận thông tin tài khoản.'),
        backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : AppColors.error,
      ),
    );

    if (res['success'] == true) {
      setState(() {
        _item = RefundRequestModel(
          id: _item.id,
          orderId: _item.orderId,
          orderTicketCount: _item.orderTicketCount,
          ticketId: _item.ticketId,
          ticketCode: _item.ticketCode,
          eventTitle: _item.eventTitle,
          amount: _item.amount,
          refundFee: _item.refundFee,
          refundAmount: _item.refundAmount,
          status: _item.status,
          reason: _item.reason,
          rejectReason: _item.rejectReason,
          refundMethod: _item.refundMethod,
          bankName: _item.bankName,
          bankAccountNumber: _item.bankAccountNumber,
          bankAccountName: _item.bankAccountName,
          organizerNote: _item.organizerNote,
          proofUrl: _item.proofUrl,
          transactionRef: _item.transactionRef,
          createdAt: _item.createdAt,
          reviewedAt: _item.reviewedAt,
          refundedAt: _item.refundedAt,
          customerConfirmedBankAt: DateTime.now().toIso8601String(),
          customerConfirmedReceivedAt: _item.customerConfirmedReceivedAt,
          autoClosedAt: _item.autoClosedAt,
          disputed: _item.disputed,
          disputeReason: _item.disputeReason,
          isEventCancelled: _item.isEventCancelled,
        );
      });
      widget.onUpdated?.call();
    }
  }

  Future<void> _handleConfirmReceived() async {
    setState(() => _confirmingReceived = true);
    final res = await RefundsService().confirmReceivedRefund(_item.id);
    if (!mounted) return;
    setState(() => _confirmingReceived = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message'] ?? 'Cảm ơn bạn đã xác nhận đã nhận đủ tiền hoàn.'),
        backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : AppColors.error,
      ),
    );

    if (res['success'] == true) {
      setState(() => _confirmedReceived = true);
      widget.onUpdated?.call();
    }
  }

  Future<void> _handleDisputeSubmit() async {
    final reason = _disputeReasonController.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập lý do khiếu nại.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _submittingDispute = true);
    final res = await RefundsService().disputeRefund(_item.id, reason: reason);
    if (!mounted) return;
    setState(() => _submittingDispute = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message'] ?? 'Đã gửi khiếu nại chưa nhận được tiền.'),
        backgroundColor: res['success'] == true ? const Color(0xFF22C55E) : AppColors.error,
      ),
    );

    if (res['success'] == true) {
      widget.onUpdated?.call();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formatter = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
    final statusColor = _getStatusColor(_item);
    final statusUpper = _item.status.toUpperCase();
    final isRefunded = statusUpper == 'REFUNDED' || statusUpper == 'COMPLETED';
    final isRejected = statusUpper == 'REJECTED';

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Chi tiết hoàn tiền vé',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status & Amount banner (matching Web)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'TRẠNG THÁI HOÀN TIỀN',
                                style: TextStyle(color: Color(0xFF8B9CB5), fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                                ),
                                child: Text(
                                  _item.statusText,
                                  style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'SỐ TIỀN HOÀN',
                              style: TextStyle(color: Color(0xFF8B9CB5), fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatter.format(_item.refundAmount > 0 ? _item.refundAmount : _item.amount),
                              style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 18, fontWeight: FontWeight.w900),
                            ),
                            if ((_item.orderTicketCount ?? 0) > 1 || _item.ticketId == null)
                              Text(
                                '(Hoàn cho toàn bộ ${_item.orderTicketCount ?? ''} vé trong đơn)',
                                style: const TextStyle(color: Color(0xFFE6C17A), fontSize: 10),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Provide or Edit Payout Bank Info form (matching Web)
                  if (_item.needsPayoutInfo || _isEditingPayout) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: (_isEditingPayout ? const Color(0xFFF59E0B) : const Color(0xFFF97316)).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: (_isEditingPayout ? const Color(0xFFF59E0B) : const Color(0xFFF97316)).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  _isEditingPayout
                                      ? 'CHỈNH SỬA TÀI KHOẢN NHẬN TIỀN HOÀN'
                                      : 'CUNG CẤP TÀI KHOẢN NHẬN TIỀN HOÀN',
                                  style: TextStyle(
                                    color: _isEditingPayout ? const Color(0xFFFCD34D) : const Color(0xFFFDBA74),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (_isEditingPayout)
                                IconButton(
                                  icon: const Icon(Icons.close, color: Colors.white60, size: 18),
                                  onPressed: () => setState(() => _isEditingPayout = false),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isEditingPayout
                                ? 'Cập nhật lại thông tin tài khoản ngân hàng trước khi Ban tổ chức thực hiện lệnh chuyển khoản hoàn tiền.'
                                : 'Do sự kiện bị hủy hoặc thay đổi, Ban tổ chức cần thông tin tài khoản ngân hàng của bạn để chuyển khoản hoàn tiền 100%.',
                            style: const TextStyle(color: Color(0xFFFED7AA), fontSize: 11.5, height: 1.35),
                          ),
                          const SizedBox(height: 12),
                          InkWell(
                            onTap: () {
                              showBankPickerSheet(context, (bank) {
                                setState(() {
                                  _selectedBank = bank;
                                  _manualBankName = bank.shortName;
                                });
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF070D1E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.account_balance_outlined, color: Color(0xFFE6C17A), size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _selectedBank?.displayName ?? _manualBankName ?? '-- Chọn ngân hàng thụ hưởng --',
                                      style: TextStyle(
                                        color: (_selectedBank != null || (_manualBankName != null && _manualBankName!.isNotEmpty))
                                            ? Colors.white
                                            : const Color(0xFF8B9CB5),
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
                          _buildInputBox(
                            controller: _accountNumberController,
                            hint: 'Số tài khoản ngân hàng',
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 10),
                          _buildInputBox(
                            controller: _accountHolderController,
                            hint: 'Tên chủ tài khoản (VIẾT HOA KHÔNG DẤU)',
                            uppercase: true,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              if (_isEditingPayout) ...[
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _submittingPayout ? null : () => setState(() => _isEditingPayout = false),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.white24),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: const Text('Hủy', style: TextStyle(color: Colors.white70)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                flex: 2,
                                child: ElevatedButton(
                                  onPressed: _submittingPayout ? null : _handlePayoutSubmit,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isEditingPayout ? const Color(0xFFE6C17A) : const Color(0xFFEA580C),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: _submittingPayout
                                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                      : Text(
                                          _isEditingPayout ? 'Cập nhật' : 'Xác nhận thông tin nhận tiền',
                                          style: TextStyle(
                                            color: _isEditingPayout ? const Color(0xFF070D1E) : Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Submitted Bank Account Info Card with Confirm / Edit controls
                  if (!_item.needsPayoutInfo && !_isEditingPayout && _item.bankName != null && _item.bankName!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: (_item.isBankConfirmed ? const Color(0xFF3B82F6) : const Color(0xFFF59E0B)).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: (_item.isBankConfirmed ? const Color(0xFF3B82F6) : const Color(0xFFF59E0B)).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'TÀI KHOẢN NHẬN TIỀN HOÀN',
                                      style: TextStyle(
                                        color: _item.isBankConfirmed ? const Color(0xFF93C5FD) : const Color(0xFFFCD34D),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (_item.isBankConfirmed ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: (_item.isBankConfirmed ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Text(
                                        _item.isBankConfirmed ? '✓ Đã xác nhận' : 'Chờ bạn xác nhận',
                                        style: TextStyle(
                                          color: _item.isBankConfirmed ? const Color(0xFF6EE7B7) : const Color(0xFFFCD34D),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_item.canEditPayout && _item.isBankConfirmed)
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, color: Color(0xFF93C5FD), size: 18),
                                  onPressed: () => setState(() => _isEditingPayout = true),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow('Ngân hàng:', _item.bankName!),
                          const SizedBox(height: 6),
                          _buildDetailRow('Số TK:', _maskAccount(_item.bankAccountNumber), isHighlight: true),
                          const SizedBox(height: 6),
                          _buildDetailRow('Chủ TK:', _item.bankAccountName ?? 'N/A', isBold: true),
                          if (!_item.isBankConfirmed && !isRefunded && !isRejected) ...[
                            const Divider(color: Colors.white12, height: 18),
                            const Text(
                              'Vui lòng kiểm tra và xác nhận STK bên trên để Ban tổ chức có thể tiến hành chuyển khoản hoàn tiền.',
                              style: TextStyle(color: Color(0xFFFDE68A), fontSize: 11.5),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _confirmingBank ? null : _handleConfirmBank,
                                    icon: const Icon(Icons.check, size: 16, color: Color(0xFF070D1E)),
                                    label: Text(
                                      _confirmingBank ? 'Đang xác nhận...' : 'Xác nhận STK',
                                      style: const TextStyle(color: Color(0xFF070D1E), fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE6C17A),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  ),
                                ),
                                if (_item.canEditPayout) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () => setState(() => _isEditingPayout = true),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.white24),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: const Text('Chỉnh sửa STK', style: TextStyle(color: Colors.white, fontSize: 12)),
                                  ),
                                ],
                              ],
                            ),
                          ] else if (_item.isBankConfirmed) ...[
                            const Divider(color: Colors.white12, height: 16),
                            const Text(
                              'Đã xác nhận tài khoản. Ban tổ chức sẽ đối soát và thực hiện chuyển tiền hoàn cho bạn theo quy định.',
                              style: TextStyle(color: Color(0xFFBFDBFE), fontSize: 11),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Refund Details List
                  _buildDetailSection(
                    title: 'Thông tin chi tiết',
                    icon: Icons.receipt_long_outlined,
                    children: [
                      if (_item.id.isNotEmpty) ...[
                        _buildDetailRow('Mã yêu cầu:', 'REQ #${_item.id.length >= 8 ? _item.id.substring(0, 8) : _item.id}', isHighlight: true),
                        const SizedBox(height: 6),
                      ],
                      if (_item.eventTitle != null) ...[
                        _buildDetailRow('Sự kiện:', _item.eventTitle!),
                        const SizedBox(height: 6),
                      ],
                      if (_item.ticketCode != null) ...[
                        _buildDetailRow('Mã vé:', _item.ticketCode!, isHighlight: true),
                        const SizedBox(height: 6),
                      ],
                      if (widget.fallbackOrderCode != null && widget.fallbackOrderCode!.isNotEmpty) ...[
                        _buildDetailRow('Mã đơn hàng:', '#${widget.fallbackOrderCode}', isHighlight: true),
                        const SizedBox(height: 6),
                      ],
                      if (_item.createdAt != null) ...[
                        _buildDetailRow('Ngày giờ gửi yêu cầu:', _formatDate(_item.createdAt)),
                        const SizedBox(height: 6),
                      ],
                      if (_item.refundedAt != null) ...[
                        _buildDetailRow('Ngày giờ hoàn tiền:', _formatDate(_item.refundedAt), valueColor: const Color(0xFF34D399), isBold: true),
                        const SizedBox(height: 6),
                      ] else if (_item.reviewedAt != null) ...[
                        _buildDetailRow('Ngày giờ xét duyệt:', _formatDate(_item.reviewedAt)),
                        const SizedBox(height: 6),
                      ],
                      if (_item.amount > 0) ...[
                        _buildDetailRow('Giá vé:', formatter.format(_item.amount)),
                        const SizedBox(height: 6),
                      ],
                      if (_item.refundFee > 0) ...[
                        _buildDetailRow('Phí hoàn vé:', formatter.format(_item.refundFee)),
                        const SizedBox(height: 6),
                      ],
                      _buildDetailRow(
                        'Lý do hoàn tiền:',
                        _item.formattedReason.isNotEmpty ? _item.formattedReason : 'Theo chính sách hoàn vé sự kiện',
                      ),
                      if (_item.refundMethod != null && _item.refundMethod!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _buildDetailRow(
                          'Phương thức hoàn:',
                          _item.refundMethod == 'PAYOS' ? 'Tự động qua cổng PayOS' : 'Chuyển khoản ngân hàng',
                        ),
                      ],
                      if (_item.transactionRef != null && _item.transactionRef!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _buildDetailRow('Mã GD hoàn tiền:', _item.transactionRef!, valueColor: const Color(0xFF34D399), isHighlight: true),
                      ],
                    ],
                  ),

                  // Proof receipt link
                  if (_item.proofUrl != null && _item.proofUrl!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () async {
                        final uri = Uri.tryParse(_item.proofUrl!);
                        if (uri != null && await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF06B6D4).withValues(alpha: 0.35)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Biên lai chuyển khoản hoàn tiền', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
                            Row(
                              children: [
                                Text('Xem biên lai', style: TextStyle(color: Color(0xFF06B6D4), fontSize: 12, fontWeight: FontWeight.bold)),
                                SizedBox(width: 4),
                                Icon(Icons.open_in_new_rounded, size: 14, color: Color(0xFF06B6D4)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Reject reason
                  if (_item.rejectReason != null && _item.rejectReason!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Lý do từ chối từ Ban tổ chức:', style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(_item.rejectReason!, style: const TextStyle(color: Color(0xFFFECACA), fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],

                  // Organizer note
                  if (_item.organizerNote != null && _item.organizerNote!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Ghi chú từ Ban tổ chức:', style: TextStyle(color: Color(0xFF93C5FD), fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(_item.organizerNote!, style: const TextStyle(color: Color(0xFFDBEAFE), fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],

                  // Active dispute notice
                  if (_item.disputed && !isRefunded) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF43F5E).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Đã báo cáo chưa nhận được tiền', style: TextStyle(color: Color(0xFFFDA4AF), fontSize: 12, fontWeight: FontWeight.bold)),
                          if (_item.disputeReason != null && _item.disputeReason!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(_item.disputeReason!, style: const TextStyle(color: Color(0xFFFECDD3), fontSize: 12)),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // Confirm receipt or Dispute when REFUNDED (matching Web)
                  if (isRefunded) ...[
                    const SizedBox(height: 14),
                    if (_item.autoClosedAt != null && _item.autoClosedAt!.isNotEmpty)
                      _buildSuccessBanner('Yêu cầu hoàn tiền đã tự động hoàn tất sau 72 giờ không có khiếu nại (${_formatDate(_item.autoClosedAt)}).')
                    else if (_confirmedReceived)
                      _buildSuccessBanner('Bạn đã xác nhận nhận được tiền hoàn vào tài khoản.')
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Ban tổ chức đã đánh dấu hoàn tiền. Bạn đã nhận được tiền vào tài khoản ngân hàng chưa?',
                              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: _confirmingReceived ? null : _handleConfirmReceived,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: Text(
                                      _confirmingReceived ? 'Đang xử lý...' : 'Đã nhận được tiền',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => setState(() => _showDisputeForm = !_showDisputeForm),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: const Color(0xFFF43F5E).withValues(alpha: 0.5)),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: const Text(
                                      'Chưa nhận được',
                                      style: TextStyle(color: Color(0xFFFDA4AF), fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Nếu bạn không gửi khiếu nại, yêu cầu hoàn tiền sẽ tự động hoàn tất sau 72 giờ kể từ khi Ban tổ chức chuyển tiền.',
                              style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5),
                            ),
                            if (_showDisputeForm) ...[
                              const SizedBox(height: 12),
                              _buildInputBox(
                                controller: _disputeReasonController,
                                hint: 'Nhập chi tiết khiếu nại (ví dụ: Đã kiểm tra sao kê nhưng chưa nhận được)...',
                                maxLines: 2,
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _submittingDispute ? null : _handleDisputeSubmit,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFE11D48),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: Text(
                                    _submittingDispute ? 'Đang gửi...' : 'Gửi khiếu nại',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],

                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Đóng', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline, color: Color(0xFF34D399), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBox({
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    bool uppercase = false,
    int maxLines = 1,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF070D1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        textCapitalization: uppercase ? TextCapitalization.characters : TextCapitalization.none,
        inputFormatters: uppercase
            ? [
                TextInputFormatter.withFunction((oldValue, newValue) {
                  return newValue.copyWith(text: newValue.text.toUpperCase(), selection: newValue.selection);
                }),
              ]
            : null,
        style: const TextStyle(color: Colors.white, fontSize: 12.5),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFF8B9CB5), fontSize: 11.5),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _buildDetailSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1446),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFFE6C17A)),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(color: Color(0xFFE6C17A), fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    bool isHighlight = false,
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF8B9CB5), fontSize: 12)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? (isHighlight ? const Color(0xFFDAE2FF) : Colors.white),
              fontSize: 12,
              fontFamily: isHighlight ? 'monospace' : null,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
