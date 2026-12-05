import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TicketVenueModel {
  final String? id;
  final String? name;
  final String? addressLine;
  final String? ward;
  final String? district;
  final String? city;

  TicketVenueModel({
    this.id,
    this.name,
    this.addressLine,
    this.ward,
    this.district,
    this.city,
  });

  factory TicketVenueModel.fromJson(Map<String, dynamic> json) {
    return TicketVenueModel(
      id: json['id']?.toString(),
      name: json['name']?.toString() ?? json['venue_name']?.toString(),
      addressLine: json['address_line']?.toString() ?? json['address']?.toString(),
      ward: json['ward']?.toString(),
      district: json['district']?.toString(),
      city: json['city']?.toString() ?? json['province']?.toString(),
    );
  }

  static String cleanAndFormatVenueParts({
    String? name,
    String? addressLine,
    String? ward,
    String? district,
    String? city,
  }) {
    final parts = <String>[];
    void addUnique(String? value) {
      final cleaned = value?.trim() ?? '';
      if (cleaned.isEmpty) return;
      final lower = cleaned.toLowerCase();
      if (!parts.any((p) => p.toLowerCase().contains(lower))) {
        parts.add(cleaned);
      }
    }

    final n = name?.trim() ?? '';
    final addr = addressLine?.trim() ?? '';
    if (n.isNotEmpty) parts.add(n);
    if (addr.isNotEmpty && !parts.any((p) => p.toLowerCase().contains(addr.toLowerCase()))) {
      parts.add(addr);
    }
    addUnique(ward);
    addUnique(district);
    addUnique(city);

    return parts.join(', ');
  }

  String get summary {
    final formatted = cleanAndFormatVenueParts(
      name: name,
      addressLine: addressLine,
      ward: ward,
      district: district,
      city: city,
    );
    return formatted.isNotEmpty ? formatted : 'TP. Hồ Chí Minh';
  }

  String get fullAddress {
    return cleanAndFormatVenueParts(
      addressLine: addressLine,
      ward: ward,
      district: district,
      city: city,
    );
  }
}

class TicketModel {
  final String ticketId;
  final String ticketCode;
  final String qrCode;
  final String eventId;
  final String eventName;
  final String? eventBanner;
  final String? ticketTypeId;
  final String? ticketType;
  final String? seatName;
  final String? sessionId;
  final String? sessionName;
  final String? sessionTime;
  final String? sessionEndTime;
  final String? sessionStatus;
  final Map<String, dynamic>? rescheduleResponse;
  final List<dynamic> rescheduleHistory;
  final bool hasPendingRescheduleResponse;
  final String? checkinStartTime;
  final String status;
  final String? checkInStatus;
  final String? attendeeName;
  final String? attendeeEmail;
  final String? attendeePhone;
  final String? rawAttendeeName;
  final String? rawAttendeeEmail;
  final String? buyerName;
  final String? buyerEmail;
  final String? buyerPhone;
  final String? orderId;
  final String? orderCode;
  final String? orderStatus;
  final String? orderCreatedAt;
  final double? orderSubtotal;
  final double? orderDiscountAmount;
  final double? orderTotalAmount;
  final String? paymentStatus;
  final String? paidAt;
  final String? createdAt;
  final String? ticketSource;
  final String? eventStatus;
  final double? price;
  final double? originalPrice;
  final double? discountAllocated;
  final String? checkInTime;
  final String? checkinMethod;
  final String? checkedInByName;
  final String? checkedInByEmail;
  final TicketVenueModel? venue;
  final Map<String, dynamic>? refundPolicy;

  TicketModel({
    required this.ticketId,
    required this.ticketCode,
    this.qrCode = '',
    this.eventId = '',
    required this.eventName,
    this.eventBanner,
    this.ticketTypeId,
    this.ticketType,
    this.seatName,
    this.sessionId,
    this.sessionName,
    this.sessionTime,
    this.sessionEndTime,
    this.sessionStatus,
    this.rescheduleResponse,
    this.rescheduleHistory = const [],
    this.hasPendingRescheduleResponse = false,
    this.checkinStartTime,
    required this.status,
    this.checkInStatus,
    String? attendeeName,
    String? attendeeEmail,
    String? customerName,
    String? customerEmail,
    this.attendeePhone,
    this.rawAttendeeName,
    this.rawAttendeeEmail,
    this.buyerName,
    this.buyerEmail,
    this.buyerPhone,
    this.orderId,
    this.orderCode,
    this.orderStatus,
    this.orderCreatedAt,
    this.orderSubtotal,
    this.orderDiscountAmount,
    this.orderTotalAmount,
    this.paymentStatus,
    this.paidAt,
    this.createdAt,
    this.ticketSource,
    this.eventStatus,
    this.price,
    this.originalPrice,
    this.discountAllocated,
    this.checkInTime,
    this.checkinMethod,
    this.checkedInByName,
    this.checkedInByEmail,
    this.venue,
    this.refundPolicy,
  })  : attendeeName = attendeeName ?? customerName,
        attendeeEmail = attendeeEmail ?? customerEmail;

  String? get customerName => attendeeName;
  String? get customerEmail => attendeeEmail;

  /// Whether ticket attendee differs from order buyer (matches Web normalizeTicket)
  bool get isDifferentAttendee {
    final raw = rawAttendeeName?.trim().toLowerCase() ?? '';
    final buyer = buyerName?.trim().toLowerCase() ?? '';
    return raw.isNotEmpty && buyer.isNotEmpty && raw != buyer;
  }

  String get displayPrimaryName {
    final a = attendeeName?.trim() ?? '';
    if (a.isNotEmpty && a != 'Khách hàng') return a;
    final b = buyerName?.trim() ?? '';
    if (b.isNotEmpty) return b;
    return a.isNotEmpty ? a : 'Khách hàng';
  }

  static String? _nonEmptyString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  factory TicketModel.fromJson(Map<String, dynamic> json) {
    // Nested event
    Map<String, dynamic>? evt;
    if (json['event'] is Map) {
      evt = Map<String, dynamic>.from(json['event'] as Map);
    }

    // Nested session
    Map<String, dynamic>? sess;
    if (json['session'] is Map) {
      sess = Map<String, dynamic>.from(json['session'] as Map);
    }

    final Map<String, dynamic>? buyer =
        json['buyer'] is Map ? Map<String, dynamic>.from(json['buyer'] as Map) : null;
    final Map<String, dynamic>? order =
        json['order'] is Map ? Map<String, dynamic>.from(json['order'] as Map) : null;
    final Map<String, dynamic>? payment =
        json['payment'] is Map ? Map<String, dynamic>.from(json['payment'] as Map) : null;
    final Map<String, dynamic>? checkedInBy =
        json['checked_in_by'] is Map ? Map<String, dynamic>.from(json['checked_in_by'] as Map) : null;

    // Nested venue
    TicketVenueModel? venueModel;
    if (json['venue'] is Map) {
      venueModel = TicketVenueModel.fromJson(Map<String, dynamic>.from(json['venue'] as Map));
    } else if (json['venue_name'] != null || json['venue_address'] != null) {
      venueModel = TicketVenueModel.fromJson(json);
    }

    // Nested ticket_type
    String? typeName;
    String? typeId;
    double? rawPrice;
    if (json['ticket_type'] is Map) {
      typeName = _nonEmptyString(json['ticket_type']['name']);
      typeId = _nonEmptyString(json['ticket_type']['id']);
      rawPrice = json['ticket_type']['price'] != null ? double.tryParse(json['ticket_type']['price'].toString()) : null;
    }

    // Seat label
    String? seatLabel;
    if (json['seat'] is Map) {
      seatLabel = _nonEmptyString(json['seat']['label']) ??
          _nonEmptyString('${json['seat']['row_label'] ?? ''}${json['seat']['seat_number'] ?? ''}');
    } else if (json['row_label'] != null || json['seat_number'] != null) {
      seatLabel = _nonEmptyString('${json['row_label'] ?? ''}${json['seat_number'] ?? ''}');
    }
    seatLabel ??= _nonEmptyString(json['seat_name']) ?? 'Khu vực tự do (GA)';

    // Actual price vs unit price (align with backend buildTicketPayload + Web TicketDetailPage)
    double? actualPrice;
    if (json['payable_price'] != null) {
      actualPrice = double.tryParse(json['payable_price'].toString());
    }
    if (json['original_price'] != null) {
      rawPrice ??= double.tryParse(json['original_price'].toString());
    }
    if (json['order_item'] is Map) {
      if (actualPrice == null && json['order_item']['actual_price'] != null) {
        actualPrice = double.tryParse(json['order_item']['actual_price'].toString());
      }
      if (actualPrice == null && json['order_item']['final_price'] != null) {
        actualPrice = double.tryParse(json['order_item']['final_price'].toString());
      }
      if (json['order_item']['unit_price'] != null) {
        rawPrice ??= double.tryParse(json['order_item']['unit_price'].toString());
      }
    }
    actualPrice ??= rawPrice ?? (json['price'] != null ? double.tryParse(json['price'].toString()) : 0.0);
    rawPrice ??= actualPrice;
    final double? discountAlloc = json['discount_allocated'] != null
        ? double.tryParse(json['discount_allocated'].toString())
        : (json['order_item'] is Map && json['order_item']['discount_amount'] != null
            ? double.tryParse(json['order_item']['discount_amount'].toString())
            : null);

    final code = _nonEmptyString(json['ticket_code']) ??
        _nonEmptyString(json['ticketCode']) ??
        _nonEmptyString(json['code']) ??
        'TICK-0000';
    final qr = _nonEmptyString(json['qr_code']) ?? _nonEmptyString(json['qrCode']) ?? code;

    // Order fields
    final orderIdStr = _nonEmptyString(order?['id']) ?? _nonEmptyString(json['order_id']);
    final orderCodeStr = _nonEmptyString(json['order_code']) ?? _nonEmptyString(order?['order_code']);
    final orderStatusStr = _nonEmptyString(order?['status'])?.toUpperCase() ?? _nonEmptyString(json['order_status'])?.toUpperCase();
    final orderCreatedAtStr = _nonEmptyString(order?['created_at']) ?? _nonEmptyString(json['order_created_at']);
    final createdAtStr = _nonEmptyString(json['created_at']) ?? _nonEmptyString(json['createdAt']);
    final orderSubtotalVal = order?['subtotal'] != null ? double.tryParse(order!['subtotal'].toString()) : null;
    final orderDiscountVal = order?['discount_amount'] != null ? double.tryParse(order!['discount_amount'].toString()) : null;
    final orderTotalVal = order?['total_amount'] != null ? double.tryParse(order!['total_amount'].toString()) : null;

    // Refund policy snapshot takes priority over event policy (matching Web)
    Map<String, dynamic>? parsedRefundPolicy;
    final rawPolicy = json['refund_policy_snapshot'] ?? evt?['refund_policy'];
    if (rawPolicy is Map) {
      parsedRefundPolicy = Map<String, dynamic>.from(rawPolicy);
    } else if (rawPolicy is String && rawPolicy.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPolicy);
        if (decoded is Map) parsedRefundPolicy = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }

    final rawAttName = _nonEmptyString(json['raw_attendee_name']);
    final rawAttEmail = _nonEmptyString(json['raw_attendee_email']);
    final bName = _nonEmptyString(json['buyer_name']) ??
        _nonEmptyString(buyer?['name']) ??
        _nonEmptyString(order?['buyer_name']) ??
        _nonEmptyString(json['buyerName']);
    final bEmail = _nonEmptyString(json['buyer_email']) ??
        _nonEmptyString(buyer?['email']) ??
        _nonEmptyString(order?['buyer_email']) ??
        _nonEmptyString(json['buyerEmail']);
    final bPhone = _nonEmptyString(json['buyer_phone']) ??
        _nonEmptyString(buyer?['phone']) ??
        _nonEmptyString(order?['buyer_phone']) ??
        _nonEmptyString(json['buyerPhone']);

    final effAttName = rawAttName ??
        _nonEmptyString(json['attendee_name']) ??
        _nonEmptyString(json['attendeeName']) ??
        _nonEmptyString(json['customer_name']) ??
        bName ??
        'Khách hàng';
    final effAttEmail = rawAttEmail ??
        _nonEmptyString(json['attendee_email']) ??
        _nonEmptyString(json['attendeeEmail']) ??
        _nonEmptyString(json['customer_email']) ??
        bEmail;
    final effPhone = _nonEmptyString(json['attendee_phone']) ??
        _nonEmptyString(json['customer_phone']) ??
        bPhone;

    return TicketModel(
      ticketId: _nonEmptyString(json['id']) ?? _nonEmptyString(json['ticketId']) ?? _nonEmptyString(json['ticket_id']) ?? '',
      ticketCode: code,
      qrCode: qr,
      eventId: _nonEmptyString(evt?['id']) ?? _nonEmptyString(json['event_id']) ?? '',
      eventName: _nonEmptyString(evt?['title']) ??
          _nonEmptyString(json['event_title']) ??
          _nonEmptyString(json['eventName']) ??
          'Sự kiện EventHub',
      eventBanner: _nonEmptyString(evt?['banner_url']) ??
          _nonEmptyString(evt?['thumbnail_url']) ??
          _nonEmptyString(json['cover_image_url']) ??
          _nonEmptyString(json['banner_url']),
      ticketTypeId: typeId ?? _nonEmptyString(json['ticket_type_id']),
      ticketType: typeName ??
          _nonEmptyString(json['ticket_type_name']) ??
          _nonEmptyString(json['ticketType']) ??
          'Vé tham dự',
      seatName: seatLabel,
      sessionId: _nonEmptyString(sess?['id']) ?? _nonEmptyString(json['event_session_id']),
      sessionName: _nonEmptyString(sess?['name']) ?? _nonEmptyString(sess?['session_name']) ?? _nonEmptyString(json['session_name']),
      sessionTime: _nonEmptyString(sess?['start_time']) ?? _nonEmptyString(json['session_start_time']) ?? _nonEmptyString(json['sessionTime']),
      sessionEndTime: _nonEmptyString(sess?['end_time']) ?? _nonEmptyString(json['session_end_time']),
      sessionStatus: _nonEmptyString(sess?['status']) ?? _nonEmptyString(json['session_status']),
      rescheduleResponse: json['reschedule_response'] is Map
          ? Map<String, dynamic>.from(json['reschedule_response'] as Map)
          : null,
      rescheduleHistory: json['reschedule_history'] is List
          ? List<dynamic>.from(json['reschedule_history'] as List)
          : const [],
      hasPendingRescheduleResponse: json['has_pending_reschedule_response'] == true ||
          ((json['reschedule_response'] is Map) &&
              (json['reschedule_response']['response_status']?.toString().toUpperCase() == 'PENDING')),
      checkinStartTime: _nonEmptyString(sess?['checkin_start_time']) ?? _nonEmptyString(json['checkin_start_time']),
      status: _nonEmptyString(json['status'])?.toUpperCase() ?? 'VALID',
      checkInStatus: _nonEmptyString(json['check_in_status'])?.toUpperCase(),
      attendeeName: effAttName,
      attendeeEmail: effAttEmail,
      attendeePhone: effPhone,
      rawAttendeeName: rawAttName ?? _nonEmptyString(json['attendee_name']),
      rawAttendeeEmail: rawAttEmail ?? _nonEmptyString(json['attendee_email']),
      buyerName: bName,
      buyerEmail: bEmail,
      buyerPhone: bPhone,
      orderId: orderIdStr,
      orderCode: orderCodeStr,
      orderStatus: orderStatusStr,
      orderCreatedAt: orderCreatedAtStr,
      orderSubtotal: orderSubtotalVal,
      orderDiscountAmount: orderDiscountVal,
      orderTotalAmount: orderTotalVal,
      paymentStatus: _nonEmptyString(payment?['status'])?.toUpperCase(),
      paidAt: _nonEmptyString(payment?['paid_at']),
      createdAt: createdAtStr,
      ticketSource: _nonEmptyString(json['ticket_source'])?.toUpperCase(),
      eventStatus: _nonEmptyString(evt?['status'])?.toUpperCase(),
      price: actualPrice,
      originalPrice: rawPrice,
      discountAllocated: discountAlloc,
      checkInTime: _nonEmptyString(json['checked_in_at']) ?? _nonEmptyString(json['check_in_time']),
      checkinMethod: _nonEmptyString(json['checkin_method']),
      checkedInByName: _nonEmptyString(checkedInBy?['name']) ?? _nonEmptyString(checkedInBy?['full_name']) ?? _nonEmptyString(json['checked_in_by_name']),
      checkedInByEmail: _nonEmptyString(checkedInBy?['email']) ?? _nonEmptyString(json['checked_in_by_email']),
      venue: venueModel,
      refundPolicy: parsedRefundPolicy,
    );
  }

  // Status checks aligning with backend & Web
  bool get isUsed => status == 'USED' || checkInStatus == 'CHECKED_IN' || (checkInTime != null && checkInTime!.trim().isNotEmpty);
  bool get isExpired => status == 'EXPIRED';
  bool get isRefunded => status == 'REFUNDED' || orderStatus == 'REFUNDED';
  bool get isCancelled => status == 'CANCELLED';
  bool get isRefundPending =>
      !isRefunded &&
      !isCancelled &&
      (status == 'REFUND_PENDING' ||
          status == 'REFUND_REQUESTED' ||
          status == 'REFUND_PROCESSING' ||
          eventStatus == 'CANCELLED');
  bool get isRefundRequested => isRefundPending;
  String get rescheduleResponseStatus =>
      rescheduleResponse?['response_status']?.toString().trim().toUpperCase() ?? '';

  bool get isReschedulePending => rescheduleResponseStatus == 'PENDING';

  bool get shouldShowRescheduleNotice =>
      rescheduleResponse != null &&
      rescheduleResponseStatus != 'ACCEPTED' &&
      rescheduleResponseStatus != 'REFUND_REQUESTED';

  bool get isSessionEnded {
    final raw = sessionEndTime ?? sessionTime;
    if (raw == null || raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return false;
    return !parsed.toLocal().isAfter(DateTime.now());
  }

  bool get canReviewEvent =>
      (isUsed || isSessionEnded || eventStatus == 'COMPLETED') &&
      !isCancelled &&
      !isRefunded &&
      !isRefundPending;

  bool get isSessionPostponed => (sessionStatus ?? '').toUpperCase() == 'POSTPONED';
  bool get hasPendingRescheduleChoice =>
      hasPendingRescheduleResponse ||
      ((rescheduleResponse?['response_status']?.toString().toUpperCase()) == 'PENDING');
  bool get canCheckInByReschedule => !(isSessionPostponed && hasPendingRescheduleChoice);
  bool get isValid =>
      (status == 'VALID' || status == 'AVAILABLE' || status == 'ACTIVE') &&
      !isUsed &&
      !isExpired &&
      !isRefundPending &&
      !isRefunded &&
      !isCancelled;

  // Web-aligned refund & free-ticket eligibility
  bool get isZeroAmountOrFree =>
      orderStatus == 'CONFIRMED' ||
      (orderTotalAmount != null && orderTotalAmount == 0) ||
      ticketSource == 'FREE' ||
      ticketSource == 'FULLY_DISCOUNTED' ||
      ticketSource == 'COMPLIMENTARY' ||
      (price != null && price == 0);

  bool get isFreeOrDiscounted =>
      orderStatus == 'CONFIRMED' &&
      (ticketSource == 'FREE' || ticketSource == 'FULLY_DISCOUNTED');

  bool get isOrderPaid =>
      orderStatus == 'PAID' ||
      orderStatus == 'CONFIRMED' ||
      orderStatus == 'REFUND_REQUESTED' ||
      (paidAt != null && paidAt!.isNotEmpty) ||
      paymentStatus == 'PAID' ||
      (orderStatus == null && !isZeroAmountOrFree);

  bool get isRefundAllowedByPolicy =>
      refundPolicy != null &&
      (refundPolicy!['allow_refund'] == true || refundPolicy!['allow_refunds'] == true);

  bool get isMoreThan2HoursBeforeSession {
    if (sessionTime == null) return false;
    final start = DateTime.tryParse(sessionTime!);
    if (start == null) return false;
    return start.difference(DateTime.now()) > const Duration(hours: 2);
  }

  bool get canCancelFreeTicket => isFreeOrDiscounted && isValid && !isUsed && isMoreThan2HoursBeforeSession;

  bool get canRequestRefund => !isZeroAmountOrFree && isOrderPaid && isValid && !isUsed && isRefundAllowedByPolicy;

  int get statusRank {
    if (isValid) return 1;
    if (isRefundPending) return 2;
    if (isUsed) return 3;
    if (isExpired) return 4;
    if (isCancelled) return 5;
    if (isRefunded) return 6;
    return 99;
  }

  String get formattedStatus {
    if (isRefundPending) return 'Chờ hoàn tiền';
    if (isRefunded) return 'Đã hoàn';
    if (isCancelled) return 'Đã hủy';
    if (isExpired) return 'Hết hạn';
    if (isUsed) return 'Đã dùng';
    return 'Hợp lệ';
  }

  Color get statusColor {
    if (isValid) return const Color(0xFF22C55E); // Emerald green
    if (isUsed) return const Color(0xFFF59E0B); // Amber warning (align with web)
    if (isRefundPending) return const Color(0xFFF59E0B); // Amber
    if (isRefunded) return const Color(0xFFA855F7); // Purple
    if (isExpired) return const Color(0xFFF43F5E); // Rose
    if (isCancelled) return const Color(0xFF94A3B8); // Slate
    return const Color(0xFF22C55E);
  }

  String get formattedPrice {
    if (price == null || price == 0) return 'Miễn phí';
    final formatter = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
    return formatter.format(price);
  }

  String get formattedOriginalPrice {
    if (originalPrice == null || originalPrice == 0) return '';
    final formatter = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
    return formatter.format(originalPrice);
  }

  String get formattedSessionTime {
    if (sessionTime == null) return 'Sắp diễn ra';
    try {
      final date = DateTime.parse(sessionTime!).toLocal();
      return DateFormat('HH:mm • dd/MM/yyyy').format(date);
    } catch (_) {
      return sessionTime!;
    }
  }

  String get formattedCheckInTime {
    if (checkInTime == null) return '';
    try {
      final date = DateTime.parse(checkInTime!).toLocal();
      return DateFormat('HH:mm • dd/MM/yyyy').format(date);
    } catch (_) {
      return checkInTime!;
    }
  }

  /// Compact QR payload matching Web (TicketDetailPage / StaffDirectBookingPage / tickets.service.js)
  static String buildQrPayload({
    required String ticketCode,
    String? qrCode,
    String? ticketId,
  }) {
    final ref = ticketCode.trim().isNotEmpty
        ? ticketCode.trim()
        : ((qrCode ?? '').trim().isNotEmpty ? qrCode!.trim() : (ticketId ?? '').trim());
    return jsonEncode({
      'type': 'EVENTHUB_TICKET',
      'ticket_code': ref,
    });
  }

  String get qrPayload => buildQrPayload(
        ticketCode: ticketCode,
        qrCode: qrCode,
        ticketId: ticketId,
      );

  TicketModel copyWith({
    String? status,
    String? checkInStatus,
    String? checkInTime,
    String? checkinMethod,
    String? checkedInByName,
    String? checkedInByEmail,
    String? attendeeName,
    String? attendeeEmail,
    String? attendeePhone,
    String? seatName,
  }) {
    return TicketModel(
      ticketId: ticketId,
      ticketCode: ticketCode,
      qrCode: qrCode,
      eventId: eventId,
      eventName: eventName,
      eventBanner: eventBanner,
      ticketTypeId: ticketTypeId,
      ticketType: ticketType,
      seatName: seatName ?? this.seatName,
      sessionId: sessionId,
      sessionName: sessionName,
      sessionTime: sessionTime,
      sessionEndTime: sessionEndTime,
      sessionStatus: sessionStatus,
      rescheduleResponse: rescheduleResponse,
      rescheduleHistory: rescheduleHistory,
      hasPendingRescheduleResponse: hasPendingRescheduleResponse,
      checkinStartTime: checkinStartTime,
      status: status ?? this.status,
      checkInStatus: checkInStatus ?? this.checkInStatus,
      attendeeName: attendeeName ?? this.attendeeName,
      attendeeEmail: attendeeEmail ?? this.attendeeEmail,
      attendeePhone: attendeePhone ?? this.attendeePhone,
      rawAttendeeName: rawAttendeeName,
      rawAttendeeEmail: rawAttendeeEmail,
      buyerName: buyerName,
      buyerEmail: buyerEmail,
      buyerPhone: buyerPhone,
      orderId: orderId,
      orderCode: orderCode,
      orderStatus: orderStatus,
      orderCreatedAt: orderCreatedAt,
      orderSubtotal: orderSubtotal,
      orderDiscountAmount: orderDiscountAmount,
      orderTotalAmount: orderTotalAmount,
      paymentStatus: paymentStatus,
      paidAt: paidAt,
      createdAt: createdAt,
      ticketSource: ticketSource,
      eventStatus: eventStatus,
      price: price,
      originalPrice: originalPrice,
      discountAllocated: discountAllocated,
      checkInTime: checkInTime ?? this.checkInTime,
      checkinMethod: checkinMethod ?? this.checkinMethod,
      checkedInByName: checkedInByName ?? this.checkedInByName,
      checkedInByEmail: checkedInByEmail ?? this.checkedInByEmail,
      venue: venue,
      refundPolicy: refundPolicy,
    );
  }
}
