import 'api_client.dart';
import 'api_config.dart';

class RefundRequestModel {
  final String id;
  final String? orderId;
  final int? orderTicketCount;
  final String? ticketId;
  final String? ticketCode;
  final String? eventTitle;
  final double amount;
  final double refundFee;
  final double refundAmount;
  final String status;
  final String? reason;
  final String? rejectReason;
  final String? refundMethod;
  final String? bankName;
  final String? bankAccountNumber;
  final String? bankAccountName;
  final String? organizerNote;
  final String? proofUrl;
  final String? transactionRef;
  final String? createdAt;
  final String? reviewedAt;
  final String? refundedAt;
  final String? customerConfirmedBankAt;
  final String? customerConfirmedReceivedAt;
  final String? autoClosedAt;
  final bool disputed;
  final String? disputeReason;
  final bool isEventCancelled;

  RefundRequestModel({
    required this.id,
    this.orderId,
    this.orderTicketCount,
    this.ticketId,
    this.ticketCode,
    this.eventTitle,
    this.amount = 0,
    this.refundFee = 0,
    this.refundAmount = 0,
    required this.status,
    this.reason,
    this.rejectReason,
    this.refundMethod,
    this.bankName,
    this.bankAccountNumber,
    this.bankAccountName,
    this.organizerNote,
    this.proofUrl,
    this.transactionRef,
    this.createdAt,
    this.reviewedAt,
    this.refundedAt,
    this.customerConfirmedBankAt,
    this.customerConfirmedReceivedAt,
    this.autoClosedAt,
    this.disputed = false,
    this.disputeReason,
    this.isEventCancelled = false,
  });

  bool get needsPayoutInfo {
    final s = status.toUpperCase();
    return (bankAccountNumber == null || bankAccountNumber!.trim().isEmpty) &&
        s != 'REFUNDED' &&
        s != 'COMPLETED' &&
        s != 'REJECTED';
  }

  bool get isBankConfirmed => customerConfirmedBankAt != null && customerConfirmedBankAt!.trim().isNotEmpty;

  bool get canEditPayout {
    final s = status.toUpperCase();
    return bankAccountNumber != null &&
        bankAccountNumber!.trim().isNotEmpty &&
        s != 'REFUNDED' &&
        s != 'COMPLETED' &&
        s != 'REJECTED' &&
        s != 'SUBMITTED';
  }

  String get formattedReason => formatRefundReason(reason);

  factory RefundRequestModel.fromJson(Map<String, dynamic> json) {
    final ticketMap = json['ticket'] is Map ? Map<String, dynamic>.from(json['ticket'] as Map) : null;
    final eventMap = json['event'] is Map ? Map<String, dynamic>.from(json['event'] as Map) : null;
    final orderMap = json['order'] is Map ? Map<String, dynamic>.from(json['order'] as Map) : null;

    return RefundRequestModel(
      id: json['id']?.toString() ?? '',
      orderId: json['order_id']?.toString() ?? orderMap?['id']?.toString(),
      orderTicketCount: json['order_ticket_count'] != null ? int.tryParse(json['order_ticket_count'].toString()) : null,
      ticketId: json['ticket_id']?.toString() ?? ticketMap?['id']?.toString(),
      ticketCode: json['ticket_code']?.toString() ?? ticketMap?['ticket_code']?.toString(),
      eventTitle: json['event_title']?.toString() ?? eventMap?['title']?.toString(),
      amount: json['amount'] != null
          ? double.tryParse(json['amount'].toString()) ?? 0
          : (ticketMap?['unit_price'] != null ? double.tryParse(ticketMap!['unit_price'].toString()) ?? 0 : 0),
      refundFee: json['refund_fee'] != null ? double.tryParse(json['refund_fee'].toString()) ?? 0 : 0,
      refundAmount: json['refund_amount'] != null ? double.tryParse(json['refund_amount'].toString()) ?? 0 : 0,
      status: json['status']?.toString().toUpperCase() ?? 'PENDING',
      reason: json['reason']?.toString(),
      rejectReason: json['reject_reason']?.toString(),
      refundMethod: json['refund_method']?.toString(),
      bankName: json['bank_name']?.toString(),
      bankAccountNumber: json['bank_account_number']?.toString(),
      bankAccountName: json['bank_account_name']?.toString(),
      organizerNote: json['organizer_note']?.toString(),
      proofUrl: json['proof_url']?.toString() ?? json['organizer_proof_url']?.toString(),
      transactionRef: json['transaction_ref']?.toString(),
      createdAt: json['created_at']?.toString() ?? json['requested_at']?.toString(),
      reviewedAt: json['reviewed_at']?.toString(),
      refundedAt: json['refunded_at']?.toString(),
      customerConfirmedBankAt: json['customer_confirmed_bank_at']?.toString(),
      customerConfirmedReceivedAt: json['customer_confirmed_received_at']?.toString(),
      autoClosedAt: json['auto_closed_at']?.toString(),
      disputed: json['disputed'] == true,
      disputeReason: json['dispute_reason']?.toString(),
      isEventCancelled: json['is_event_cancelled'] == true || eventMap?['status']?.toString().toUpperCase() == 'CANCELLED',
    );
  }

  /// Maps raw refund reason codes to user-friendly Vietnamese text (matching Web formatRefundReason)
  static String formatRefundReason(String? reason) {
    if (reason == null || reason.trim().isEmpty) return '';
    const reasonMap = {
      'EVENT_CANCELLED': 'Sự kiện bị hủy',
      'EVENT_POSTPONED': 'Sự kiện bị hoãn / đổi lịch',
      'FORCE_MAJEURE': 'Trường hợp bất khả kháng',
      'ORGANIZER_REASON': 'Lý do từ Ban tổ chức',
      'ORG_VOLUNTARY': 'Ban tổ chức chủ động hủy',
      'ADMIN_FORCED': 'Quản trị viên hủy sự kiện',
      'CUSTOMER_CANCEL': 'Khách hàng yêu cầu hoàn vé',
      'ORG_REQUEST': 'Hủy theo yêu cầu của Ban tổ chức',
    };
    final trimmed = reason.trim();
    final upper = trimmed.toUpperCase();
    if (reasonMap.containsKey(upper)) return reasonMap[upper]!;
    for (final entry in reasonMap.entries) {
      if (upper.startsWith(entry.key)) {
        return trimmed.replaceFirst(RegExp('^${entry.key}[:\\s-]*', caseSensitive: false), '${entry.value}: ').trim();
      }
    }
    return reason;
  }

  String get statusText {
    if (needsPayoutInfo) return 'Cần cung cấp STK nhận tiền';
    switch (status.toUpperCase()) {
      case 'PENDING':
      case 'REFUND_REQUESTED':
      case 'REFUND_PENDING':
        return 'Đang chờ duyệt';
      case 'CUSTOMER_INPUT':
        return 'Cần cung cấp STK nhận tiền';
      case 'APPROVED':
        return 'Đã duyệt (Chờ BTC chuyển tiền)';
      case 'PROCESSING':
      case 'REFUND_PROCESSING':
        return disputed ? 'Đang khiếu nại (Chờ kiểm tra)' : 'Đang xử lý hoàn tiền';
      case 'REFUNDED':
      case 'COMPLETED':
        return 'Đã hoàn tiền thành công';
      case 'REJECTED':
        return 'Từ chối hoàn tiền';
      case 'FAILED':
        return 'Hoàn tiền thất bại (Chờ BTC xử lý lại)';
      default:
        return status;
    }
  }
}

class RefundsService {
  static final RefundsService _instance = RefundsService._internal();
  factory RefundsService() => _instance;
  RefundsService._internal();

  static bool isIntermediaryBankInfo(Map<String, dynamic>? bankInfo) {
    if (bankInfo == null) return false;
    final acc = bankInfo['account_number']?.toString().replaceAll(RegExp(r'\s+'), '') ?? '';
    final bank = bankInfo['bank_name']?.toString() ?? '';
    final holder = bankInfo['account_holder']?.toString() ?? '';
    if (acc == '0721100912006') return true;
    final combined = '$bank $holder'.trim();
    if (combined.isEmpty) return false;
    final pattern = RegExp(
      r'ZALO\s*PAY|\bZION\b|\bMOMO\b|M[_\s-]?SERVICE|DICH\s*VU\s*DI\s*DONG\s*TRUC\s*TUYEN|\bVNPAY\b|SHOPEE\s*PAY|\bAIRPAY\b|\bPAYOO\b|\bVIETTEL\s*(?:MONEY|PAY)\b|\bVNPT\s*(?:MONEY|PAY)\b|\bNGAN\s*LUONG\b|\bONEPAY\b|\bFOXPAY\b',
      caseSensitive: false,
    );
    return pattern.hasMatch(combined);
  }

  Future<Map<String, dynamic>> getRefundPreview({String? ticketId, String? orderId}) async {
    final Map<String, String> queryParams = {};
    if (ticketId != null) queryParams['ticket_id'] = ticketId;
    if (orderId != null) queryParams['order_id'] = orderId;

    final response = await ApiClient().get(ApiConfig.refundPreview, queryParams: queryParams);
    if (response['success'] == true && response['data'] != null) {
      return {'success': true, 'data': response['data']};
    }
    return {'success': false, 'message': response['message'] ?? 'Không thể kiểm tra chính sách hoàn tiền'};
  }

  Future<Map<String, dynamic>> submitRefundRequest({
    required String ticketId,
    String? orderId,
    required String reason,
    String? customerNote,
    String? bankName,
    String? bankAccountNumber,
    String? bankAccountName,
  }) async {
    final uuidRegex = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    final cleanBank = bankName?.trim() ?? '';
    final cleanAccount = bankAccountNumber?.trim().replaceAll(RegExp(r'\s+'), '') ?? '';
    final cleanHolder = bankAccountName?.trim().toUpperCase() ?? '';
    final hasFullBank = cleanBank.isNotEmpty && cleanAccount.isNotEmpty && cleanHolder.isNotEmpty;

    final Map<String, dynamic> body = {
      if (ticketId.isNotEmpty && uuidRegex.hasMatch(ticketId)) 'ticket_id': ticketId,
      if (orderId != null && uuidRegex.hasMatch(orderId)) 'order_id': orderId,
      'reason': reason,
      if (customerNote != null && customerNote.trim().isNotEmpty) 'customer_note': customerNote.trim(),
      if (hasFullBank) ...{
        'bank_name': cleanBank,
        'bank_account_number': cleanAccount,
        'bank_account_name': cleanHolder,
        'bank_info': {
          'bank_name': cleanBank,
          'account_number': cleanAccount,
          'account_holder': cleanHolder,
        },
      } else
        'bank_info': null,
    };

    final response = await ApiClient().post(ApiConfig.refunds, body);

    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Gửi yêu cầu hoàn tiền thành công. Ban tổ chức sẽ xem xét trong vòng 48h.',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể gửi yêu cầu hoàn tiền. Vui lòng kiểm tra chính sách hoàn vé của sự kiện.',
    };
  }

  Future<Map<String, dynamic>> submitPayoutInfo({
    required String refundRequestId,
    required String bankName,
    required String bankAccountNumber,
    required String bankAccountName,
  }) async {
    final cleanAccount = bankAccountNumber.trim().replaceAll(RegExp(r'\s+'), '');
    final cleanHolder = bankAccountName.trim().toUpperCase();
    final response = await ApiClient().post(ApiConfig.refundPayoutInfo, {
      'refund_request_id': refundRequestId,
      'bank_name': bankName.trim(),
      'bank_account_number': cleanAccount,
      'bank_account_name': cleanHolder,
    });
    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Đã lưu thông tin nhận tiền hoàn.',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể lưu thông tin nhận tiền.',
    };
  }

  Future<Map<String, dynamic>> confirmPayoutBank(String refundRequestId) async {
    final response = await ApiClient().post(ApiConfig.refundConfirmBank(refundRequestId), {});
    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Đã xác nhận thông tin tài khoản nhận tiền hoàn.',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể xác nhận tài khoản ngân hàng.',
    };
  }

  Future<Map<String, dynamic>> confirmReceivedRefund(String refundRequestId) async {
    final response = await ApiClient().post(ApiConfig.refundConfirmReceived(refundRequestId), {});
    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Cảm ơn bạn đã xác nhận đã nhận đủ tiền hoàn.',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể xác nhận đã nhận tiền.',
    };
  }

  Future<Map<String, dynamic>> disputeRefund(String refundRequestId, {required String reason}) async {
    final response = await ApiClient().post(ApiConfig.refundDispute(refundRequestId), {
      'reason': reason.trim(),
    });
    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Đã gửi khiếu nại chưa nhận được tiền.',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể gửi khiếu nại.',
    };
  }

  Future<List<RefundRequestModel>> getMyRefundRequests() async {
    final response = await ApiClient().get(ApiConfig.myRefunds);
    if (response['success'] == true && response['data'] != null) {
      final List list = response['data'] is List ? response['data'] : [];
      return list.map((e) => RefundRequestModel.fromJson(e)).toList();
    }
    return [];
  }
}
