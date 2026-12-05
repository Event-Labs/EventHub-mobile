import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/ticket_model.dart';
import 'api_client.dart';
import 'api_config.dart';

class TicketsService {
  static final TicketsService _instance = TicketsService._internal();
  factory TicketsService() => _instance;
  TicketsService._internal();

  Future<List<TicketModel>> getMyTickets({String? status}) async {
    final Map<String, String> queryParams = {};
    if (status != null && status != 'ALL' && status.isNotEmpty) {
      queryParams['status'] = status;
    }

    final response = await ApiClient().get(ApiConfig.myTickets, queryParams: queryParams);
    if (response['success'] == true && response['data'] != null) {
      final List list = response['data'] is List ? response['data'] : [];
      final tickets = list.map((e) => TicketModel.fromJson(e)).toList();
      sortTickets(tickets);
      return tickets;
    }
    return [];
  }

  static int _parseEpochMs(String? raw) {
    if (raw == null || raw.isEmpty) return 0;
    return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
  }

  /// Sorts tickets matching Web MyTicketsPage: statusRank ascending, then newest purchased first.
  static void sortTickets(List<TicketModel> tickets) {
    tickets.sort((a, b) {
      if (a.statusRank != b.statusRank) {
        return a.statusRank.compareTo(b.statusRank);
      }
      final timeA = _parseEpochMs(a.orderCreatedAt ?? a.createdAt);
      final timeB = _parseEpochMs(b.orderCreatedAt ?? b.createdAt);
      if (timeA != timeB) {
        return timeB.compareTo(timeA);
      }
      final ticketTimeA = _parseEpochMs(a.createdAt);
      final ticketTimeB = _parseEpochMs(b.createdAt);
      if (ticketTimeA != ticketTimeB) {
        return ticketTimeB.compareTo(ticketTimeA);
      }
      return b.ticketCode.compareTo(a.ticketCode);
    });
  }

  Future<TicketModel?> getTicketDetail(String ticketId) async {
    final response = await ApiClient().get(ApiConfig.ticketDetail(ticketId));
    if (response['success'] == true && response['data'] is Map) {
      return TicketModel.fromJson(Map<String, dynamic>.from(response['data'] as Map));
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getMyRescheduleResponses({String? status}) async {
    final Map<String, String> queryParams = {};
    if (status != null && status.isNotEmpty) {
      queryParams['status'] = status;
    }
    final response = await ApiClient().get(ApiConfig.myRescheduleResponses, queryParams: queryParams);
    if (response['success'] == true && response['data'] is List) {
      return (response['data'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> acceptReschedule(
    String responseId, {
    String? chosenSessionSeatId,
    String? note,
  }) async {
    final payload = <String, dynamic>{
      if (chosenSessionSeatId != null && chosenSessionSeatId.isNotEmpty) 'chosen_session_seat_id': chosenSessionSeatId,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    };
    final response = await ApiClient().post(ApiConfig.acceptReschedule(responseId), payload);
    return {
      'success': response['success'] == true,
      'message': response['message']?.toString() ?? (response['success'] == true ? 'Đã xác nhận lịch mới.' : 'Không thể xác nhận lịch mới.'),
      'data': response['data'],
    };
  }

  Future<Map<String, dynamic>> requestRescheduleRefund(
    String responseId, {
    String? bankName,
    String? bankAccountNumber,
    String? bankAccountName,
    String? note,
  }) async {
    final payload = <String, dynamic>{
      if (bankName != null && bankName.trim().isNotEmpty) 'bank_name': bankName.trim(),
      if (bankAccountNumber != null && bankAccountNumber.trim().isNotEmpty) 'bank_account_number': bankAccountNumber.trim(),
      if (bankAccountName != null && bankAccountName.trim().isNotEmpty) 'bank_account_name': bankAccountName.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    };
    final response = await ApiClient().post(ApiConfig.refundReschedule(responseId), payload);
    return {
      'success': response['success'] == true,
      'message': response['message']?.toString() ?? (response['success'] == true ? 'Đã gửi yêu cầu hoàn tiền.' : 'Không thể gửi yêu cầu hoàn tiền.'),
      'data': response['data'],
    };
  }

  Future<Map<String, dynamic>> cancelFreeTicket(String ticketId, {String? reason}) async {
    final response = await ApiClient().post(ApiConfig.cancelFreeTicket(ticketId), {
      'reason': (reason != null && reason.trim().isNotEmpty)
          ? reason.trim()
          : 'Khách hàng tự hủy vé miễn phí',
    });
    if (response['success'] == true) {
      return {
        'success': true,
        'message': response['message'] ?? 'Hủy vé miễn phí thành công',
        'data': response['data'],
      };
    }
    return {
      'success': false,
      'message': response['message'] ?? 'Không thể hủy vé. Vui lòng thử lại sau.',
    };
  }

  /// Downloads the official vector SVG ticket from backend API
  Future<Map<String, dynamic>> downloadTicketSvg(String ticketId) async {
    try {
      final token = ApiClient().authToken;
      final uri = Uri.parse('${ApiConfig.baseUrl}${ApiConfig.ticketDownload(ticketId)}');
      final headers = <String, String>{
        'Accept': 'image/svg+xml, application/json, text/plain, */*',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final response = await http.get(uri, headers: headers);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final svgContent = utf8.decode(response.bodyBytes);
        return {
          'success': true,
          'content': svgContent,
          'bytes': response.bodyBytes,
          'fileName': 'ticket_$ticketId.svg',
        };
      }

      return {
        'success': false,
        'message': 'Không thể tải vé từ máy chủ (${response.statusCode})',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Lỗi kết nối khi tải vé: $e',
      };
    }
  }
}
