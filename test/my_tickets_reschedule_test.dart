import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eventhub_mobile/core/api/api_client.dart';
import 'package:eventhub_mobile/core/api/auth_service.dart';
import 'package:eventhub_mobile/core/models/ticket_model.dart';
import 'package:eventhub_mobile/features/tickets/presentation/pages/my_tickets_page.dart';
import 'package:eventhub_mobile/features/tickets/presentation/pages/ticket_detail_page.dart';

http.Response _jsonResp(Map<String, dynamic> body, [int statusCode = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Map<String, dynamic> _buildRescheduleTicketJson({
  String id = 't-resch-1',
  String ticketCode = 'EH-RESCH-1',
  String status = 'VALID',
  String? responseStatus = 'PENDING',
  bool seatChangeRequired = false,
  String? sessionStatus = 'POSTPONED',
  String ticketSource = 'STANDARD',
  String orderStatus = 'PAID',
  String createdAt = '2026-12-01T10:00:00.000Z',
}) {
  return {
    'id': id,
    'ticket_code': ticketCode,
    'status': status,
    'ticket_source': ticketSource,
    'original_price': 150000.0,
    'payable_price': 150000.0,
    'created_at': createdAt,
    'event': {
      'id': 'evt-1',
      'title': 'Van Gogh Timeless',
      'status': 'PUBLISHED',
      'refund_policy': {'allow_refund': true},
    },
    'session': {
      'id': 'sess-1',
      'name': 'Suất tối',
      'status': sessionStatus,
      'start_time': '2026-12-28T02:00:00.000Z',
      'end_time': '2026-12-28T15:00:00.000Z',
    },
    'venue': {
      'name': 'UDIC Westlake Building',
      'address_line': 'Đối diện ngõ 689 Lạc Long Quân, Đường Võ Chí Công, Phường Phú Thượng, Hà Nội, Việt Nam',
      'ward': 'Phường Phú Thượng',
      'city': 'Hà Nội',
    },
    'ticket_type': {'id': 'tt-1', 'name': 'Standard', 'price': 150000.0},
    'order': {
      'id': 'ord-1',
      'order_code': 'ORD-RESCH-1',
      'status': orderStatus,
      'subtotal': 150000.0,
      'discount_amount': 0,
      'total_amount': 150000.0,
      'created_at': createdAt,
    },
    if (responseStatus != null)
      'reschedule_response': {
        'id': 'resp-$id',
        'response_status': responseStatus,
        'response_deadline': '2026-12-10T12:00:00.000Z',
        'seat_change_required': seatChangeRequired,
        'old_start_time': '2026-12-20T02:00:00.000Z',
        'new_start_time': '2026-12-28T02:00:00.000Z',
        'old_venue_name': 'Sân khấu cũ',
        'new_venue_name': 'Sân khấu mới',
      },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient().resetForTesting();
  });

  group('TicketModel venue deduplication, local timezone & reschedule helpers', () {
    test('deduplicates repeated ward/city in venue summary and formats session time in local timezone', () {
      final ticket = TicketModel.fromJson(_buildRescheduleTicketJson());

      final summary = ticket.venue!.summary;
      expect(summary, contains('UDIC Westlake Building'));
      expect(RegExp(r'Phường Phú Thượng').allMatches(summary).length, 1);
      expect(RegExp(r'Hà Nội').allMatches(summary).length, 1);

      final expectedHour = DateTime.parse('2026-12-28T02:00:00.000Z').toLocal().hour.toString().padLeft(2, '0');
      expect(ticket.formattedSessionTime, startsWith('$expectedHour:00 • 28/12/2026'));

      expect(ticket.isReschedulePending, isTrue);
      expect(ticket.shouldShowRescheduleNotice, isTrue);
    });

    test('hides reschedule notice card for ACCEPTED and REFUND_REQUESTED matching Web', () {
      final accepted = TicketModel.fromJson(_buildRescheduleTicketJson(responseStatus: 'ACCEPTED'));
      final refundRequested = TicketModel.fromJson(_buildRescheduleTicketJson(responseStatus: 'REFUND_REQUESTED'));
      final expired = TicketModel.fromJson(_buildRescheduleTicketJson(responseStatus: 'EXPIRED'));

      expect(accepted.shouldShowRescheduleNotice, isFalse);
      expect(refundRequested.shouldShowRescheduleNotice, isFalse);
      expect(expired.shouldShowRescheduleNotice, isTrue);
    });
  });

  group('MyTicketsPage & TicketDetailPage Web synchronization', () {
    testWidgets('MyTicketsPage shows Web-aligned reschedule status badges', (tester) async {
      ApiClient().setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/auth/login')) {
            return _jsonResp({
              'success': true,
              'data': {
                'accessToken': 'tok-test',
                'user': {'id': 'u-1', 'email': 'u@test.com', 'full_name': 'Test User', 'role': 'CUSTOMER'},
              },
            });
          }
          if (request.url.path.endsWith('/tickets/me')) {
            return _jsonResp({
              'success': true,
              'data': [
                _buildRescheduleTicketJson(
                  id: 't1',
                  ticketCode: 'EH-1',
                  responseStatus: 'PENDING',
                  createdAt: '2026-12-04T10:00:00.000Z',
                ),
                _buildRescheduleTicketJson(
                  id: 't2',
                  ticketCode: 'EH-2',
                  responseStatus: 'ACCEPTED',
                  createdAt: '2026-12-03T10:00:00.000Z',
                ),
                _buildRescheduleTicketJson(
                  id: 't3',
                  ticketCode: 'EH-3',
                  responseStatus: 'REFUND_REQUESTED',
                  createdAt: '2026-12-02T10:00:00.000Z',
                ),
                _buildRescheduleTicketJson(
                  id: 't4',
                  ticketCode: 'EH-4',
                  responseStatus: 'EXPIRED',
                  createdAt: '2026-12-01T10:00:00.000Z',
                ),
              ],
            });
          }
          return _jsonResp({'success': true, 'data': []});
        }),
      );

      await AuthService().login(email: 'u@test.com', password: 'Password123!');

      await tester.pumpWidget(
        const MaterialApp(
          home: MyTicketsPage(),
        ),
      );
      await tester.pumpAndSettle();

      final listScrollable = find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(Scrollable),
      );
      expect(find.text('Dời lịch · Chờ xác nhận'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Đã dời lịch · Đã xác nhận'), 200, scrollable: listScrollable);
      expect(find.text('Đã dời lịch · Đã xác nhận'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Dời lịch · Yêu cầu hoàn tiền'), 200, scrollable: listScrollable);
      expect(find.text('Dời lịch · Yêu cầu hoàn tiền'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Đã dời lịch · Đã bảo lưu vé'), 200, scrollable: listScrollable);
      expect(find.text('Đã dời lịch · Đã bảo lưu vé'), findsOneWidget);
    });

    testWidgets(
      'TicketDetailPage renders PENDING reschedule notice, hides regular refund CTA, and opens Accept/Refund sheets',
      (tester) async {
        Map<String, dynamic>? acceptPayload;
        Map<String, dynamic>? refundPayload;

        ApiClient().setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.endsWith('/refunds/my-requests')) {
              return _jsonResp({'success': true, 'data': []});
            }
            if (request.url.path.contains('/events/sessions/') && request.url.path.endsWith('/seats')) {
              return _jsonResp({
                'success': true,
                'data': {
                  'seats': [
                    {'id': 'seat-a1', 'label': 'A1', 'section_name': 'VIP', 'status': 'AVAILABLE'},
                    {'id': 'seat-a2', 'label': 'A2', 'section_name': 'VIP', 'status': 'BOOKED'},
                  ],
                },
              });
            }
            if (request.url.path.contains('/refunds/preview')) {
              return _jsonResp({
                'success': true,
                'data': {
                  'eligible': true,
                  'paid_amount': 150000,
                  'refund_amount': 150000,
                  'requires_bank_info': false,
                  'original_bank_info': {
                    'bank_name': 'Vietcombank',
                    'account_number': '012***789',
                    'account_holder': 'TEST USER',
                  },
                },
              });
            }
            if (request.url.path.contains('/reschedules/responses/') && request.url.path.endsWith('/accept')) {
              acceptPayload = jsonDecode(request.body) as Map<String, dynamic>;
              return _jsonResp({'success': true, 'message': 'Đã xác nhận lịch mới.'});
            }
            if (request.url.path.contains('/reschedules/responses/') && request.url.path.endsWith('/refund')) {
              refundPayload = jsonDecode(request.body) as Map<String, dynamic>;
              return _jsonResp({'success': true, 'message': 'Đã gửi yêu cầu hoàn tiền.'});
            }
            return _jsonResp({'success': true, 'data': {}});
          }),
        );

        final ticket = TicketModel.fromJson(
          _buildRescheduleTicketJson(responseStatus: 'PENDING', seatChangeRequired: true),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(ticketId: ticket.ticketId, initialTicket: ticket),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Thông báo dời lịch phiên sự kiện'), findsOneWidget);
        expect(find.text('Chờ bạn lựa chọn'), findsOneWidget);
        expect(find.text('Lịch cũ'), findsOneWidget);
        expect(find.text('Lịch mới'), findsOneWidget);
        expect(find.text('Yêu cầu hoàn tiền'), findsOneWidget);
        expect(find.text('Đồng ý giữ vé theo lịch mới'), findsOneWidget);
        // Regular refund button & policy notice hidden while reschedule choice is pending
        expect(find.text('Yêu Cầu Hoàn Vé'), findsNothing);

        // Open Accept New Schedule sheet -> submit
        await Scrollable.ensureVisible(tester.element(find.text('Đồng ý giữ vé theo lịch mới')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Đồng ý giữ vé theo lịch mới'));
        await tester.pumpAndSettle();

        expect(find.text('Xác nhận tham gia theo lịch mới'), findsOneWidget);
        expect(find.text('Sơ đồ ghế đã thay đổi — chọn vị trí ghế mới tương đương (tùy chọn)'), findsOneWidget);

        await tester.tap(find.text('Xác nhận giữ vé'));
        await tester.pumpAndSettle();
        expect(acceptPayload, isNotNull);

        // Open Reschedule Refund sheet -> displays Thông tin tài khoản lúc mua vé & submits
        await Scrollable.ensureVisible(tester.element(find.text('Yêu cầu hoàn tiền')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Yêu cầu hoàn tiền'));
        await tester.pumpAndSettle();

        expect(find.text('Yêu cầu hoàn tiền do dời lịch'), findsOneWidget);
        expect(find.text('Thông tin tài khoản lúc mua vé'), findsOneWidget);
        expect(find.text('012***789'), findsOneWidget);

        await tester.tap(find.text('Gửi yêu cầu hoàn tiền'));
        await tester.pumpAndSettle();
        expect(refundPayload, isNotNull);
      },
    );

    testWidgets(
      'TicketDetailPage hides QR and shows status notice for REFUNDED ticket, and hides notice card when ACCEPTED',
      (tester) async {
        ApiClient().setHttpClientForTesting(
          MockClient((request) async => _jsonResp({'success': true, 'data': {}})),
        );

        final refundedTicket = TicketModel.fromJson(
          _buildRescheduleTicketJson(status: 'REFUNDED', responseStatus: 'ACCEPTED', orderStatus: 'REFUNDED'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: TicketDetailPage(ticketId: refundedTicket.ticketId, initialTicket: refundedTicket),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Vé này đã được hoàn tiền thành công và không còn hiệu lực'), findsOneWidget);
        expect(find.text('Thông báo dời lịch phiên sự kiện'), findsNothing);
      },
    );
  });
}
