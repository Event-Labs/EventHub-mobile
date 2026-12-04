import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eventhub_mobile/core/api/api_client.dart';
import 'package:eventhub_mobile/features/home/presentation/pages/payment_page.dart';
import 'package:eventhub_mobile/features/home/presentation/pages/payment_success_page.dart';

void main() {
  group('PayOS QR and Expiry Logic Tests', () {
    test('paymentQrImageSrc handles empty/null qrCode correctly', () {
      expect(PaymentPage.paymentQrImageSrc(null), '');
      expect(PaymentPage.paymentQrImageSrc(''), '');
      expect(PaymentPage.paymentQrImageSrc('   '), '');
    });

    test('paymentQrImageSrc returns direct URL if already http/https or data:image', () {
      const httpUrl = 'https://res.cloudinary.com/eventhub/qr_code.png';
      expect(PaymentPage.paymentQrImageSrc(httpUrl), httpUrl);

      const dataUri = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAA...';
      expect(PaymentPage.paymentQrImageSrc(dataUri), dataUri);
    });

    test('paymentQrImageSrc transforms raw VietQR string to QR server image URL with encoding', () {
      const vietQrPayload = '00020101021238570010A000000727012700069704220113VQRQAMYOU44120208QRIBFTTA530370454062500005802VN62270823EH ORD1792544006093B1746304151E';
      final generatedUrl = PaymentPage.paymentQrImageSrc(vietQrPayload);

      expect(generatedUrl.startsWith('https://api.qrserver.com/v1/create-qr-code/'), isTrue);
      expect(generatedUrl.contains('data='), isTrue);
      expect(generatedUrl.contains(Uri.encodeComponent(vietQrPayload)), isTrue);
    });

    test('Vietnamese Phone regex validation complies with backend Zod schema', () {
      final phoneRegex = RegExp(r'^(0|\+84)(3|5|7|8|9)[0-9]{8}$');

      // Valid Vietnamese numbers
      expect(phoneRegex.hasMatch('0912345678'), isTrue);
      expect(phoneRegex.hasMatch('0388889999'), isTrue);
      expect(phoneRegex.hasMatch('0771234567'), isTrue);
      expect(phoneRegex.hasMatch('0866554433'), isTrue);
      expect(phoneRegex.hasMatch('0521234567'), isTrue);
      expect(phoneRegex.hasMatch('+84912345678'), isTrue);
      expect(phoneRegex.hasMatch('+84388889999'), isTrue);

      // Invalid numbers
      expect(phoneRegex.hasMatch('123456'), isFalse);
      expect(phoneRegex.hasMatch('0123456789'), isFalse); // Prefix 01 no longer valid VN mobile
      expect(phoneRegex.hasMatch('09123456789'), isFalse); // 11 digits with 09
      expect(phoneRegex.hasMatch('091234567'), isFalse); // 9 digits
      expect(phoneRegex.hasMatch('091234567a'), isFalse);
    });

    test('ExpiredAt date difference calculation computes positive seconds for future dates and 0 for past', () {
      final futureDate = DateTime.now().toUtc().add(const Duration(minutes: 10)).toIso8601String();
      final expiryFuture = DateTime.parse(futureDate).toUtc();
      final diffFuture = expiryFuture.difference(DateTime.now().toUtc()).inSeconds;
      expect(diffFuture, greaterThan(550));
      expect(diffFuture, lessThanOrEqualTo(600));

      final pastDate = DateTime.now().toUtc().subtract(const Duration(minutes: 5)).toIso8601String();
      final expiryPast = DateTime.parse(pastDate).toUtc();
      final diffPast = expiryPast.difference(DateTime.now().toUtc()).inSeconds;
      final secondsLeft = diffPast > 0 ? diffPast : 0;
      expect(secondsLeft, equals(0));
    });
  });

  group('PaymentPage UI Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ApiClient().resetForTesting();
      ApiClient().setHttpClientForTesting(
        MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'order': {
                  'id': 'ord-test-1',
                  'order_code': 'ORD-TEST-1',
                  'status': 'PENDING',
                  'total_amount': 135000,
                  'event': {'title': 'Van Gogh Timeless'},
                },
                'payment': {
                  'status': 'PENDING',
                  'qr_code': '',
                  'checkout_url': 'https://pay.payos.vn/web/test',
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    });

    testWidgets(
      'omits PayOS checkout header and bottom status/cancel buttons, and uses vivid red for Hủy Đơn dialog button',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: PaymentPage(
              orderId: 'ord-test-1',
              initialSecondsLeft: 600,
              initialData: {
                'order': {
                  'id': 'ord-test-1',
                  'order_code': 'ORD-TEST-1',
                  'status': 'PENDING',
                  'total_amount': 135000,
                  'event': {'title': 'Van Gogh Timeless'},
                },
                'payment': {
                  'status': 'PENDING',
                  'qr_code': '',
                  'checkout_url': 'https://pay.payos.vn/web/test',
                },
              },
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('PAYOS CHECKOUT'), findsNothing);
        expect(find.text('Kiểm tra trạng thái'), findsNothing);
        expect(find.text('Hủy đơn hàng'), findsNothing);
        expect(find.text('Thời gian giữ vé còn lại:'), findsOneWidget);
        expect(find.text('PENDING'), findsNothing);
        expect(find.text('Chờ thanh toán'), findsNWidgets(2));

        // Open cancel confirmation dialog via close button
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Hủy Đơn Hàng'), findsOneWidget);
        final cancelBtnFinder = find.widgetWithText(ElevatedButton, 'Hủy Đơn');
        expect(cancelBtnFinder, findsOneWidget);
        final cancelBtn = tester.widget<ElevatedButton>(cancelBtnFinder);
        expect(
          cancelBtn.style?.backgroundColor?.resolve(<WidgetState>{}),
          equals(const Color(0xFFEF4444)),
        );
      },
    );

    testWidgets(
      'PaymentSuccessPage omits festival icon before event title and omits blue QR notice box',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: PaymentSuccessPage(
              orderId: 'ord-success-1',
              orderData: {
                'order': {
                  'order_code': 'ORD-SUCCESS-1',
                  'total_amount': 100000,
                  'event': {'title': 'Van Gogh Timeless'},
                },
              },
              totalQuantity: 1,
              finalPrice: 100000,
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('THANH TOÁN THÀNH CÔNG!'), findsOneWidget);
        expect(find.text('Van Gogh Timeless'), findsOneWidget);
        expect(find.byIcon(Icons.festival_rounded), findsNothing);
        expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
        expect(
          find.textContaining('Mã QR soát vé đã được lưu vào mục "Vé của tôi"'),
          findsNothing,
        );
      },
    );
  });
}
