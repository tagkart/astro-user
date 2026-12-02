/// An appointment service (Vedic Astrology, Tarot, etc.)
class AppointmentService {
  final int id;
  final String name;
  final String? description;
  final int durationMin;
  final double price;

  const AppointmentService({
    required this.id,
    required this.name,
    this.description,
    required this.durationMin,
    required this.price,
  });

  factory AppointmentService.fromJson(Map<String, dynamic> j) =>
      AppointmentService(
        id: j['id'] as int,
        name: j['name'] as String,
        description: j['description'] as String?,
        durationMin: j['duration_min'] as int? ?? 30,
        price: (j['price'] as num).toDouble(),
      );
}

/// One time slot returned by the API.
/// [label] = "10:00 AM – 10:30 AM" (display)
/// [start] / [end] = "HH:MM" 24h (for submitting)
class TimeSlot {
  final String start;
  final String end;
  final String label;
  final bool available;

  const TimeSlot({
    required this.start,
    required this.end,
    required this.label,
    required this.available,
  });

  factory TimeSlot.fromJson(Map<String, dynamic> j) => TimeSlot(
        start: j['start'] as String,
        end: j['end'] as String,
        label: j['label'] as String,
        available: j['available'] as bool? ?? false,
      );
}

/// A booked appointment (from my_bookings / history)
class Appointment {
  final int id;
  final String? serviceName;
  final int serviceId;
  final DateTime appointmentDate;
  final String slotStart;
  final String slotEnd;
  final String slotLabel;   // "10:00 AM – 10:30 AM"
  final int slotsBooked;
  final int totalMinutes;
  final double amountPaid;
  final String guestName;
  final String? guestDob;
  final String? guestBirthTime;
  final String? guestCity;
  final String? guestState;
  final String? guestCountry;
  final String? guestGender;
  final String paymentStatus; // pending | paid | refunded | cancelled
  final String status;        // pending | confirmed | cancelled | completed
  final String? meetLink;
  final String? createdAt;

  const Appointment({
    required this.id,
    this.serviceName,
    required this.serviceId,
    required this.appointmentDate,
    required this.slotStart,
    required this.slotEnd,
    required this.slotLabel,
    required this.slotsBooked,
    required this.totalMinutes,
    required this.amountPaid,
    required this.guestName,
    this.guestDob,
    this.guestBirthTime,
    this.guestCity,
    this.guestState,
    this.guestCountry,
    this.guestGender,
    required this.paymentStatus,
    required this.status,
    this.meetLink,
    this.createdAt,
  });

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: j['id'] as int,
        serviceName: j['service_name'] as String?,
        serviceId: j['service_id'] as int? ?? 0,
        appointmentDate: DateTime.parse(j['appt_date'] as String),
        slotStart: j['slot_start'] as String? ?? '',
        slotEnd: j['slot_end'] as String? ?? '',
        slotLabel: j['slot_label'] as String? ?? '',
        slotsBooked: j['slots_booked'] as int? ?? 1,
        totalMinutes: j['total_minutes'] as int? ?? 0,
        amountPaid: (j['amount_paid'] as num?)?.toDouble() ?? 0,
        guestName: j['guest_name'] as String? ?? '',
        guestDob: j['guest_dob'] as String?,
        guestBirthTime: j['guest_birth_time'] as String?,
        guestCity: j['guest_city'] as String?,
        guestState: j['guest_state'] as String?,
        guestCountry: j['guest_country'] as String?,
        guestGender: j['guest_gender'] as String?,
        paymentStatus: j['payment_status'] as String? ?? 'pending',
        status: j['status'] as String? ?? 'pending',
        meetLink: j['meet_link'] as String?,
        createdAt: j['created_at'] as String?,
      );

  bool get isUpcoming =>
      (status == 'pending' || status == 'confirmed') &&
      paymentStatus == 'paid';

  bool get isPendingPayment => paymentStatus == 'pending';

  String get statusLabel {
    if (paymentStatus == 'pending') return 'Pending Payment';
    switch (status) {
      case 'confirmed':  return 'Confirmed';
      case 'pending':    return 'Pending';
      case 'cancelled':  return 'Cancelled';
      case 'completed':  return 'Completed';
      default:           return status;
    }
  }
}

/// Result returned by create_order
class BookingOrderResult {
  final int bookingId;
  final double amount;
  final double walletBalance;
  final bool canPayWallet;
  final String slotLabel;
  final String dateLabel;
  final String service;
  final int durationMin;
  final Map<String, dynamic>? razorpay; // null if Razorpay not configured

  const BookingOrderResult({
    required this.bookingId,
    required this.amount,
    required this.walletBalance,
    required this.canPayWallet,
    required this.slotLabel,
    required this.dateLabel,
    required this.service,
    required this.durationMin,
    this.razorpay,
  });

  /// Whether Razorpay gateway is available
  bool get hasRazorpay =>
      razorpay != null &&
      (razorpay!['rzp_order_id'] as String? ?? '').isNotEmpty;

  factory BookingOrderResult.fromJson(Map<String, dynamic> j) =>
      BookingOrderResult(
        bookingId: j['booking_id'] as int,
        amount: (j['amount'] as num).toDouble(),
        walletBalance: (j['wallet_balance'] as num).toDouble(),
        canPayWallet: j['can_pay_wallet'] as bool? ?? false,
        slotLabel: j['slot_label'] as String? ?? '',
        dateLabel: j['date_label'] as String? ?? '',
        service: j['service'] as String? ?? '',
        durationMin: j['duration_min'] as int? ?? 0,
        razorpay: j['razorpay'] as Map<String, dynamic>?,
      );
}
