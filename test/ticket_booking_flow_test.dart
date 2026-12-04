import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eventhub_mobile/core/api/api_client.dart';
import 'package:eventhub_mobile/core/models/event_model.dart';
import 'package:eventhub_mobile/features/home/presentation/pages/event_detail_page.dart';
import 'package:eventhub_mobile/features/home/presentation/pages/ticket_booking_page.dart';

Map<String, dynamic> _buildTestEventJson({required bool requireAttendeeInfo}) {
  return {
    'id': 'evt-booking-flow-1',
    'title': 'Van Gogh Exhibition',
    'require_attendee_info': requireAttendeeInfo,
    'sessions': [
      {
        'id': 'sess-1',
        'start_time': '2026-12-14T02:00:00.000Z',
        'end_time': '2026-12-14T15:00:00.000Z',
        'ticket_types': [
          {
            'id': 'tt-standard',
            'name': 'QUANG PHỔ (STANDARD)',
            'price': 150000,
            'quantity': 300,
            'available_quantity': 247,
          },
          {
            'id': 'tt-vip',
            'name': 'MẶT TRỜI (VIP)',
            'price': 359000,
            'quantity': 200,
            'available_quantity': 200,
          },
        ],
      },
      {
        'id': 'sess-2',
        'start_time': '2026-12-15T02:00:00.000Z',
        'end_time': '2026-12-15T15:00:00.000Z',
        'ticket_types': [
          {
            'id': 'tt-standard-2',
            'name': 'QUANG PHỔ (STANDARD)',
            'price': 150000,
            'quantity': 300,
            'available_quantity': 240,
          },
        ],
      },
    ],
  };
}

EventModel _buildTestEvent({required bool requireAttendeeInfo}) {
  return EventModel.fromJson(_buildTestEventJson(requireAttendeeInfo: requireAttendeeInfo));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient().resetForTesting();
    ApiClient().setHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path.contains('/seats')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'seats': [], 'seat_map': null},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.contains('/promotions/public/events/') &&
            request.url.path.endsWith('/available')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'promo-pub',
                  'code': 'PUBLIC50',
                  'discount_type': 'PERCENTAGE',
                  'discount_value': 50,
                  'max_discount': 100000,
                  'min_order_value': 10000,
                  'is_active': true,
                  'is_hidden': false,
                  'status': 'Active',
                  'start_time': '2025-01-01T00:00:00.000Z',
                  'end_time': '2027-12-31T23:59:59.000Z',
                },
                {
                  'id': 'promo-hidden',
                  'code': 'HIDDEN30',
                  'discount_type': 'FIXED',
                  'discount_value': 30000,
                  'min_order_value': 0,
                  'is_active': true,
                  'is_hidden': true,
                  'status': 'Active',
                  'start_time': '2025-01-01T00:00:00.000Z',
                  'end_time': '2027-12-31T23:59:59.000Z',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.contains('/promotions/public/events/') &&
            request.url.path.endsWith('/validate')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final code = body['code']?.toString().toUpperCase();
          if (code == 'HIDDEN30') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'id': 'promo-hidden',
                  'code': 'HIDDEN30',
                  'discount_type': 'FIXED',
                  'discount_value': 30000,
                  'min_order_value': 0,
                  'is_hidden': true,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'success': false,
              'message': 'Mã khuyến mãi không tồn tại hoặc không áp dụng cho sự kiện này.',
            }),
            404,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.contains('/events/evt-booking-flow-1')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': _buildTestEventJson(requireAttendeeInfo: false),
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'success': true, 'data': {}}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  tearDown(() {
    ApiClient().resetForTesting();
  });

  group('TicketBookingPage initial selection & require_attendee_info flow', () {
    testWidgets('does not auto-select any ticket on initial load', (tester) async {
      final event = _buildTestEvent(requireAttendeeInfo: false);

      await tester.pumpWidget(
        MaterialApp(
          home: TicketBookingPage(
            event: event,
            initialSessionId: 'sess-1',
            initialBuyerName: 'Nguyen Van A',
            initialBuyerEmail: 'buyer@example.com',
            initialBuyerPhone: '0912345678',
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Chọn vé'), findsOneWidget);
      expect(find.text('Tạm tính (0 vé)'), findsOneWidget);
      expect(find.text('Đã chọn: 0 / 10 vé'), findsOneWidget);
    });

    testWidgets(
      'skips attendee/buyer form step and goes straight to review when requireAttendeeInfo is false and buyer info is complete',
      (tester) async {
        final event = _buildTestEvent(requireAttendeeInfo: false);

        await tester.pumpWidget(
          MaterialApp(
            home: TicketBookingPage(
              event: event,
              initialSessionId: 'sess-1',
              initialBuyerName: 'Nguyen Van A',
              initialBuyerEmail: 'buyer@example.com',
              initialBuyerPhone: '0912345678',
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Tap "+" on first ticket type
        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pump();

        expect(find.text('Tạm tính (1 vé)'), findsOneWidget);

        // Tap "Tiếp tục"
        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Should jump straight to Step 3 ("Kiểm tra đơn hàng") and hide attendee list card
        expect(find.text('Kiểm tra đơn hàng'), findsOneWidget);
        expect(find.text('Thông tin người nhận'), findsNothing);
        expect(find.text('Thông tin người mua vé'), findsOneWidget);
        expect(find.text('Thông tin người tham gia (1)'), findsNothing);

        // Tapping Back returns to Step 1 ("Chọn vé") since Step 2 was bypassed
        await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
        await tester.pump();
        expect(find.text('Chọn vé'), findsOneWidget);
      },
    );

    testWidgets(
      'shows only buyer form (without attendee form) in Step 2 when requireAttendeeInfo is false and phone is missing',
      (tester) async {
        final event = _buildTestEvent(requireAttendeeInfo: false);

        await tester.pumpWidget(
          MaterialApp(
            home: TicketBookingPage(
              event: event,
              initialSessionId: 'sess-1',
              initialBuyerName: 'Nguyen Van A',
              initialBuyerEmail: 'buyer@example.com',
              initialBuyerPhone: '',
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pump();

        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Thông tin người nhận'), findsOneWidget);
        expect(find.text('Thông tin người mua vé'), findsOneWidget);
        expect(find.text('Thông tin người tham dự'), findsNothing);
      },
    );

    testWidgets(
      'shows attendee form after ticket selection when requireAttendeeInfo is true',
      (tester) async {
        final event = _buildTestEvent(requireAttendeeInfo: true);

        await tester.pumpWidget(
          MaterialApp(
            home: TicketBookingPage(
              event: event,
              initialSessionId: 'sess-1',
              initialBuyerName: 'Nguyen Van A',
              initialBuyerEmail: 'buyer@example.com',
              initialBuyerPhone: '0912345678',
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pump();

        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Thông tin người nhận'), findsOneWidget);
        expect(find.text('Thông tin người mua vé'), findsOneWidget);
        expect(find.text('Thông tin người tham dự'), findsOneWidget);

        // Advance from Step 2 to Step 3
        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Kiểm tra đơn hàng'), findsOneWidget);
        expect(find.text('Thông tin người tham gia (1)'), findsOneWidget);
      },
    );
  });

  group('EventDetailPage session selection', () {
    testWidgets(
      'does not auto-select any session on initial load and updates bottom button when user selects',
      (tester) async {
        final event = _buildTestEvent(requireAttendeeInfo: false);

        await tester.pumpWidget(
          MaterialApp(
            home: EventDetailPage(event: event),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // No session should be pre-selected or pre-expanded
        expect(find.text('✓ Đã chọn'), findsNothing);
        expect(find.text('CÁC HẠNG VÉ'), findsNothing);
        expect(find.text('Chọn'), findsNWidgets(2));
        expect(find.text('Chọn suất diễn'), findsOneWidget);
        expect(find.text('Đặt Vé Ngay'), findsNothing);

        // User selects the first session manually (align in viewport center away from floating top bar)
        await Scrollable.ensureVisible(
          tester.element(find.text('Chọn').first),
          alignment: 0.4,
        );
        await tester.pump();
        await tester.tap(find.text('Chọn').first);
        await tester.pump();

        expect(find.text('✓ Đã chọn'), findsOneWidget);
        expect(find.text('CÁC HẠNG VÉ'), findsOneWidget);
        expect(find.text('Đặt Vé Ngay'), findsOneWidget);
        expect(find.text('Chọn suất diễn'), findsNothing);

        // User deselects the session
        await tester.tap(find.text('✓ Đã chọn'));
        await tester.pump();

        expect(find.text('✓ Đã chọn'), findsNothing);
        expect(find.text('Chọn suất diễn'), findsOneWidget);
      },
    );
  });

  group('Step 3 Voucher & Terms UI synchronization', () {
    testWidgets(
      'displays gold terms icon, plain Chọn voucher trigger, filters only public promos, and validates hidden code via API',
      (tester) async {
        final event = _buildTestEvent(requireAttendeeInfo: false);

        await tester.pumpWidget(
          MaterialApp(
            home: TicketBookingPage(
              event: event,
              initialSessionId: 'sess-1',
              initialBuyerName: 'Nguyen Van A',
              initialBuyerEmail: 'buyer@example.com',
              initialBuyerPhone: '0912345678',
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Select 1 ticket and go straight to Step 3 (since requireAttendeeInfo == false)
        await tester.tap(find.byIcon(Icons.add_rounded).first);
        await tester.pump();
        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Kiểm tra đơn hàng'), findsOneWidget);

        // 1. Terms icon is gold (0xFFE6C17A)
        final termsIcon = tester.widget<Icon>(find.byIcon(Icons.verified_user_outlined));
        expect(termsIcon.color, equals(const Color(0xFFE6C17A)));

        // 2. "Chọn voucher (1)" counts ONLY the 1 public promo (excludes HIDDEN30) & has no ticket icon
        expect(find.text('Chọn voucher (1)'), findsOneWidget);
        expect(find.byIcon(Icons.confirmation_number_outlined), findsNothing);

        // 3. Open voucher sheet -> only PUBLIC50 is listed, HIDDEN30 is NOT shown
        await Scrollable.ensureVisible(tester.element(find.text('Chọn voucher (1)')), alignment: 0.4);
        await tester.pump();
        await tester.tap(find.text('Chọn voucher (1)'));
        await tester.pumpAndSettle();

        expect(find.text('PUBLIC50'), findsOneWidget);
        expect(find.text('HIDDEN30'), findsNothing);

        // Close modal
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();

        // 4. Manually enter invalid code -> shows backend error, does NOT apply
        await tester.enterText(find.byType(TextField).last, 'BADCODE');
        await tester.tap(find.text('Áp dụng'));
        await tester.pumpAndSettle();

        expect(find.text('Mã khuyến mãi không tồn tại hoặc không áp dụng cho sự kiện này.'), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsNothing);

        // 5. Manually enter lowercase hidden code 'hidden30' -> automatically uppercases to 'HIDDEN30' and applies 30.000 đ discount
        final promoField = find.byType(TextField).last;
        await tester.enterText(promoField, 'hidden30');
        await tester.pump();
        expect(tester.widget<TextField>(promoField).controller?.text, equals('HIDDEN30'));

        await tester.tap(find.text('Áp dụng'));
        await tester.pumpAndSettle();

        expect(find.text('HIDDEN30'), findsOneWidget);
        expect(find.text('Hủy áp dụng'), findsNothing);
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        expect(find.textContaining('30.000'), findsWidgets);

        // Tap X icon to remove applied promo
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('HIDDEN30'), findsNothing);
      },
    );

    testWidgets(
      'session switch bottom sheet scrolls cleanly with many sessions without overflow and disables expired sessions',
      (tester) async {
        final manySessions = <Map<String, dynamic>>[
          {
            'id': 'sess-expired',
            'start_time': '2020-01-01T02:00:00.000Z',
            'end_time': '2020-01-01T15:00:00.000Z',
            'ticket_types': [
              {
                'id': 'tt-exp',
                'name': 'EXPIRED',
                'price': 100000,
                'quantity': 100,
                'available_quantity': 100,
              },
            ],
          },
          for (int i = 1; i <= 24; i++)
            {
              'id': 'sess-$i',
              'start_time': '2027-01-${i.toString().padLeft(2, '0')}T02:00:00.000Z',
              'end_time': '2027-01-${i.toString().padLeft(2, '0')}T15:00:00.000Z',
              'ticket_types': [
                {
                  'id': 'tt-$i',
                  'name': 'VÉ NGÀY $i',
                  'price': 150000,
                  'quantity': 100,
                  'available_quantity': 100,
                },
              ],
            },
        ];

        final event = EventModel.fromJson({
          'id': 'evt-many-sessions',
          'title': 'Van Gogh Exhibition',
          'require_attendee_info': false,
          'sessions': manySessions,
        });

        await tester.pumpWidget(
          MaterialApp(
            home: TicketBookingPage(
              event: event,
              initialSessionId: 'sess-1',
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Open session switch modal
        await tester.tap(find.text('Đổi suất diễn'));
        await tester.pumpAndSettle();

        expect(find.text('Chọn suất diễn'), findsOneWidget);
        expect(find.text('Hết hạn'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tapping expired session does NOT close sheet or switch session
        await tester.tap(find.text('Hết hạn'));
        await tester.pumpAndSettle();
        expect(find.text('Chọn suất diễn'), findsOneWidget);

        // Tapping valid session sess-2 switches session cleanly
        await tester.tap(find.text('Thứ Bảy, 02/01/2027'));
        await tester.pumpAndSettle();
        expect(find.text('Chọn suất diễn'), findsNothing);
        expect(find.text('VÉ NGÀY 2'), findsOneWidget);
      },
    );
  });
}
