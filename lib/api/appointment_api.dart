import '../models/appointment.dart';
import 'api_client.dart';

class AppointmentApi {
  AppointmentApi._();
  static final AppointmentApi instance = AppointmentApi._();

  static const _base = '/appointment_api.php';

  Future<List<AppointmentService>> fetchServices() async {
    final res = await ApiClient.instance.get('$_base?action=services');
    // Server may return a plain List [...] OR a wrapped { services: [...] }
    final raw = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['services'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => AppointmentService.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, bool>> fetchAvailableDates() async {
    final res = await ApiClient.instance
        .get('$_base?action=available_dates');
    // Server may return { dates: {...} } OR { "YYYY-MM-DD": true, ... } directly
    final raw = res.data;
    Map<String, dynamic> dates;
    if (raw is Map<String, dynamic>) {
      dates = (raw['dates'] as Map<String, dynamic>?) ?? raw;
    } else {
      dates = {};
    }
    return dates.map((k, v) => MapEntry(k, v == true || v == 1));
  }

  Future<List<TimeSlot>> fetchSlots(String date, {int slots = 1}) async {
    final res = await ApiClient.instance.get(
        '$_base?action=available_slots&date=$date&slots=$slots');
    // Server may return plain List OR { slots: [...] }
    final raw = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['slots'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => TimeSlot.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<BookingOrderResult> createOrder({
    required int serviceId,
    required String date,
    required String slotStart,
    required int slots,
    required String guestName,
    required String guestDob,
    required String guestBirthTime,
    required String guestCountry,
    required String guestState,
    required String guestCity,
    required String guestGender,
  }) async {
    final res = await ApiClient.instance.post(
      '$_base?action=create_order',
      data: {
        'service_id':       serviceId,
        'date':             date,
        'slot_start':       slotStart,
        'slots':            slots,
        'guest_name':       guestName,
        'guest_dob':        guestDob,
        'guest_birth_time': guestBirthTime,
        'guest_country':    guestCountry,
        'guest_state':      guestState,
        'guest_city':       guestCity,
        'guest_gender':     guestGender,
      },
    );
    // Server returns flat map: { booking_id, amount, wallet_balance, ... }
    final raw = res.data;
    final data = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    return BookingOrderResult.fromJson(data);
  }

  Future<Appointment> payWallet(int bookingId) async {
    final res = await ApiClient.instance.post(
      '$_base?action=pay_wallet',
      data: {'booking_id': bookingId},
    );
    // Server returns { ok: true, booking: {...} }
    final data = res.data as Map<String, dynamic>;
    return Appointment.fromJson(data['booking'] as Map<String, dynamic>);
  }

  Future<List<Appointment>> fetchMyBookings() async {
    final res = await ApiClient.instance
        .get('$_base?action=my_bookings');
    // Server may return plain List OR { bookings: [...] }
    final raw = res.data;
    late List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map<String, dynamic>) {
      list = (raw['bookings'] ?? raw['data'] ?? []) as List<dynamic>;
    } else {
      list = [];
    }
    return list
        .map((e) => Appointment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> cancel(int bookingId) async {
    await ApiClient.instance.post(
      '$_base?action=cancel',
      data: {'booking_id': bookingId},
    );
  }

  /// Verify Razorpay payment for appointment — called after in-app checkout
  /// succeeds. Returns the confirmed booking with updated status.
  Future<Appointment> verifyAppointmentPayment({
    required int bookingId,
    required String rzpOrderId,
    required String rzpPaymentId,
    required String rzpSignature,
  }) async {
    final res = await ApiClient.instance.post(
      '/razorpay_verify.php',
      data: {
        'type':                  'appointment',
        'booking_id':            bookingId,
        'razorpay_order_id':     rzpOrderId,
        'razorpay_payment_id':   rzpPaymentId,
        'razorpay_signature':    rzpSignature,
      },
    );
    final data = res.data as Map<String, dynamic>;
    return Appointment.fromJson(data['booking'] as Map<String, dynamic>);
  }
}
