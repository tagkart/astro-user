import '../models/appointment.dart';
import 'api_client.dart';

class AppointmentApi {
  AppointmentApi._();
  static final AppointmentApi instance = AppointmentApi._();

  static const _base = '/appointment_api.php';

  Future<List<AppointmentService>> fetchServices() async {
    final res = await ApiClient.instance.get('$_base?action=services');
    // Server returns { ok: true, services: [...] }
    final body = res.data as Map<String, dynamic>;
    final list = (body['services'] ?? body['data'] ?? body) as List<dynamic>;
    return list
        .map((e) => AppointmentService.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, bool>> fetchAvailableDates() async {
    final res = await ApiClient.instance
        .get('$_base?action=available_dates');
    // Server returns { ok: true, dates: { "YYYY-MM-DD": true, ... } }
    final body = res.data as Map<String, dynamic>;
    final dates = body['dates'] as Map<String, dynamic>? ?? {};
    return dates.map((k, v) => MapEntry(k, v == true || v == 1));
  }

  Future<List<TimeSlot>> fetchSlots(String date, {int slots = 1}) async {
    final res = await ApiClient.instance.get(
        '$_base?action=available_slots&date=$date&slots=$slots');
    // Server returns { ok: true, slots: [...] }
    final body = res.data as Map<String, dynamic>;
    final list = body['slots'] as List<dynamic>? ?? [];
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
    // Server returns { ok: true, booking_id, amount, wallet_balance, ... }
    return BookingOrderResult.fromJson(res.data as Map<String, dynamic>);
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
    // Server returns { ok: true, bookings: [...] }  OR  { ok: true, data: [...] }
    final body = res.data as Map<String, dynamic>;
    final list = (body['bookings'] ?? body['data'] ?? body) as List<dynamic>;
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
