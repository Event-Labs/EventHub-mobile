import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eventhub_mobile/core/api/api_client.dart';
import 'package:eventhub_mobile/core/api/refunds_service.dart';
import 'package:eventhub_mobile/core/api/tickets_service.dart';
import 'package:eventhub_mobile/core/models/ticket_model.dart';
import 'package:eventhub_mobile/features/tickets/presentation/pages/ticket_detail_page.dart';

Map<String, dynamic> _buildTicketJson({
  bool allowRefund = true,
  String orderStatus = 'PAID',
  String ticketSource = 'STANDARD',
  double price = 150000,
  String? startTime,
}) {
  return {
    'id': '11111111-1111-1111-1111-111111111111',
    'ticket_code': 'EH-TEST-001',
    'status': 'VALID',
    'ticket_source': ticketSource,
    'original_price': price,
    'payable_price': price,
    'event': {
      'id': '22222222-2222-2222-2222-222222222222',
      'title': 'Van Gogh Exhibition',
      'status': 'PUBLISHED',
      'refund_policy': {
        'allow_refund': allowRefund,
        'refund_rules': [
          {'days_before': 3, 'refund_rate': 100},
        ],
      },
    },
    'session': {
      'id': '33333333-3333-3333-3333-333333333333',
      'start_time': startTime ?? '2026-12-20T09:00:00.000Z',
    },
    'ticket_type': {
      'id': '44444444-4444-4444-4444-444444444444',
      'name': 'Tiêu chuẩn',
      'price': price,
    },
    'order': {
      'id': '55555555-5555-5555-5555-555555555555',
      'order_code': 'ORD001',
      'status': orderStatus,
      'subtotal': price,
      'discount_amount': 0,
      'total_amount': price,
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient().resetForTesting();
  });

  tearDown(() {
    ApiClient().resetForTesting();
  });

  group('Refund eligibility & Web synchronization tests', () {
    test('TicketModel.canRequestRefund & canCancelFreeTicket match Web rules', () {
      final paidRefundable = TicketModel.fromJson(_buildTicketJson(allowRefund: true));
      expect(paidRefundable.canRequestRefund, isTrue);
      expect(paidRefundable.canCancelFreeTicket, isFalse);

      final paidNonRefundable = TicketModel.fromJson(_buildTicketJson(allowRefund: false));
      expect(paidNonRefundable.canRequestRefund, isFalse);

      final futureSession = DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String();
      final freeTicket = TicketModel.fromJson(_buildTicketJson(
        allowRefund: true,
        orderStatus: 'CONFIRMED',
        ticketSource: 'FREE',
        price: 0,
        startTime: futureSession,
      ));
      expect(freeTicket.canRequestRefund, isFalse);
      expect(freeTicket.canCancelFreeTicket, isTrue);
    });

    test('RefundRequestModel formats reason codes and detects payout requirements', () {
      expect(RefundRequestModel.formatRefundReason('EVENT_CANCELLED'), 'Sự kiện bị hủy');
      expect(RefundRequestModel.formatRefundReason('CUSTOMER_CANCEL'), 'Khách hàng yêu cầu hoàn vé');

      final req = RefundRequestModel.fromJson({
        'id': 'req-1',
        'status': 'CUSTOMER_INPUT',
        'reason': 'EVENT_CANCELLED',
        'refund_amount': 150000,
      });
      expect(req.needsPayoutInfo, isTrue);
      expect(req.statusText, 'Cần cung cấp STK nhận tiền');
      expect(req.formattedReason, 'Sự kiện bị hủy');
    });

    testWidgets(
      'shows non-refundable notice instead of refund button when event policy disallows refunds',
      (tester) async {
        ApiClient().setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.contains('/refunds/my-requests')) {
              return http.Response(jsonEncode({'success': true, 'data': []}), 200);
            }
            return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
          }),
        );

        final ticket = TicketModel.fromJson(_buildTicketJson(allowRefund: false));

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(
              ticketId: ticket.ticketId,
              initialTicket: ticket,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Yêu Cầu Hoàn Vé'), findsNothing);
        expect(find.text('Vé không hỗ trợ hoàn hủy theo chính sách của sự kiện.'), findsOneWidget);
      },
    );

    testWidgets(
      'allows submitting refund without bank details when preview requires_bank_info is false',
      (tester) async {
        Map<String, dynamic>? submittedBody;

        ApiClient().setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.contains('/refunds/my-requests')) {
              return http.Response(jsonEncode({'success': true, 'data': []}), 200);
            }
            if (request.url.path.contains('/refunds/preview')) {
              return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'eligible': true,
                    'days_before_event': 10,
                    'refund_rate': 100,
                    'paid_amount': 150000,
                    'refund_amount': 150000,
                    'requires_bank_info': false,
                    'original_bank_info': {
                      'bank_name': 'Vietcombank',
                      'account_number': '012***789',
                    },
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.url.path.endsWith('/refunds') && request.method == 'POST') {
              submittedBody = jsonDecode(request.body) as Map<String, dynamic>;
              return http.Response(
                jsonEncode({'success': true, 'message': 'Gửi yêu cầu hoàn tiền thành công', 'data': {}}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.url.path.contains('/tickets/')) {
              return http.Response(
                jsonEncode({'success': true, 'data': _buildTicketJson(allowRefund: true)}),
                200,
              );
            }
            return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
          }),
        );

        final ticket = TicketModel.fromJson(_buildTicketJson(allowRefund: true));

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(
              ticketId: ticket.ticketId,
              initialTicket: ticket,
            ),
          ),
        );
        await tester.pump();

        await Scrollable.ensureVisible(tester.element(find.text('Yêu Cầu Hoàn Vé')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Yêu Cầu Hoàn Vé'));
        await tester.pumpAndSettle();

        expect(find.text('Tài khoản ngân hàng nhận tiền hoàn (Tùy chọn)'), findsOneWidget);
        expect(
          find.textContaining('Nếu để trống, hệ thống sẽ tự động hoàn về tài khoản đã thanh toán'),
          findsNothing,
        );

        // Submit immediately without typing any bank details
        await tester.tap(find.text('Gửi yêu cầu'));
        await tester.pumpAndSettle();

        expect(submittedBody, isNotNull);
        expect(submittedBody!['bank_info'], isNull);
        expect(submittedBody!['order_id'], ticket.orderId);
      },
    );

    testWidgets(
      'requires bank details when preview requires_bank_info is true (e-wallet payment)',
      (tester) async {
        bool postCalled = false;

        ApiClient().setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.contains('/refunds/my-requests')) {
              return http.Response(jsonEncode({'success': true, 'data': []}), 200);
            }
            if (request.url.path.contains('/refunds/preview')) {
              return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'eligible': true,
                    'days_before_event': 10,
                    'refund_rate': 100,
                    'paid_amount': 150000,
                    'refund_amount': 150000,
                    'requires_bank_info': true,
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.url.path.endsWith('/refunds') && request.method == 'POST') {
              postCalled = true;
              return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
            }
            return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
          }),
        );

        final ticket = TicketModel.fromJson(_buildTicketJson(allowRefund: true));

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(
              ticketId: ticket.ticketId,
              initialTicket: ticket,
            ),
          ),
        );
        await tester.pump();

        await Scrollable.ensureVisible(tester.element(find.text('Yêu Cầu Hoàn Vé')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Yêu Cầu Hoàn Vé'));
        await tester.pumpAndSettle();

        expect(find.text('Tài khoản ngân hàng cá nhân nhận tiền hoàn'), findsOneWidget);
        expect(find.textContaining('ZaloPay'), findsOneWidget);

        await tester.tap(find.text('Gửi yêu cầu'));
        await tester.pump();

        expect(postCalled, isFalse);
      },
    );

    testWidgets(
      'forces personal bank input if original_bank_info indicates intermediary e-wallet like MoMo',
      (tester) async {
        ApiClient().setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.contains('/refunds/my-requests')) {
              return http.Response(jsonEncode({'success': true, 'data': []}), 200);
            }
            if (request.url.path.contains('/refunds/preview')) {
              return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'eligible': true,
                    'days_before_event': 5,
                    'refund_rate': 50,
                    'paid_amount': 150000,
                    'refund_amount': 75000,
                    'requires_bank_info': false,
                    'original_bank_info': {
                      'bank_name': 'MB Bank',
                      'account_number': '123***456',
                      'account_holder': 'VI DIEN TU MOMO',
                    },
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(jsonEncode({'success': true, 'data': {}}), 200);
          }),
        );

        final ticket = TicketModel.fromJson(_buildTicketJson(allowRefund: true));

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(
              ticketId: ticket.ticketId,
              initialTicket: ticket,
            ),
          ),
        );
        await tester.pump();

        await Scrollable.ensureVisible(tester.element(find.text('Yêu Cầu Hoàn Vé')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Yêu Cầu Hoàn Vé'));
        await tester.pumpAndSettle();

        expect(find.text('Tài khoản ngân hàng cá nhân nhận tiền hoàn'), findsOneWidget);
        expect(find.textContaining('ZaloPay'), findsOneWidget);
      },
    );

    test('TicketsService.sortTickets places newest purchased tickets first within each status group', () {
      final olderTicket = TicketModel.fromJson({
        'id': 't-old',
        'ticket_code': 'EH-OLD',
        'status': 'VALID',
        'created_at': '2026-11-01T10:00:00.000Z',
        'event': {'title': 'Old Event'},
        'session': {'start_time': '2026-12-05T11:00:00.000Z'},
        'order': {
          'id': 'ord-old',
          'status': 'PAID',
          'created_at': '2026-11-01T10:00:00.000Z',
        },
      });

      final newestTicket = TicketModel.fromJson({
        'id': 't-new',
        'ticket_code': 'EH-NEW',
        'status': 'VALID',
        'created_at': '2026-12-04T08:00:00.000Z',
        'event': {'title': 'Van Gogh Timeless'},
        'session': {'start_time': '2026-12-14T02:00:00.000Z'},
        'order': {
          'id': 'ord-new',
          'status': 'PAID',
          'created_at': '2026-12-04T08:00:00.000Z',
        },
      });

      final usedTicket = TicketModel.fromJson({
        'id': 't-used',
        'ticket_code': 'EH-USED',
        'status': 'USED',
        'created_at': '2026-12-04T09:00:00.000Z',
        'event': {'title': 'Used Event'},
        'order': {'id': 'ord-used', 'status': 'PAID', 'created_at': '2026-12-04T09:00:00.000Z'},
      });

      final list = [usedTicket, olderTicket, newestTicket];
      TicketsService.sortTickets(list);

      expect(list.map((t) => t.ticketCode).toList(), ['EH-NEW', 'EH-OLD', 'EH-USED']);
    });
  });
}
