import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/appointment_api.dart';
import '../models/appointment.dart';

// ── State ─────────────────────────────────────────────────────────────────────
class AppointmentState {
  // Step 1: services
  final List<AppointmentService> services;
  final AppointmentService? selectedService;

  // Step 2: dates + slots
  final Map<String, bool> availableDates;  // 'YYYY-MM-DD' → true
  final String? selectedDate;
  final List<TimeSlot> slots;
  final TimeSlot? selectedSlot;         // first slot of the consecutive block
  final List<TimeSlot> selectedSlots;   // all consecutive slots (length = slotsCount)
  final int slotsCount;  // consecutive slots user wants

  // Step 3: booking result
  final BookingOrderResult? orderResult;

  // Step 4: completed booking
  final Appointment? completedBooking;

  // History
  final List<Appointment> myBookings;

  final bool isLoadingServices;
  final bool isLoadingDates;
  final bool isLoadingSlots;
  final bool isBooking;
  final bool isLoadingHistory;
  final String? error;
  final String? successMessage;

  const AppointmentState({
    this.services = const [],
    this.selectedService,
    this.availableDates = const {},
    this.selectedDate,
    this.slots = const [],
    this.selectedSlot,
    this.selectedSlots = const [],
    this.slotsCount = 1,
    this.orderResult,
    this.completedBooking,
    this.myBookings = const [],
    this.isLoadingServices = false,
    this.isLoadingDates = false,
    this.isLoadingSlots = false,
    this.isBooking = false,
    this.isLoadingHistory = false,
    this.error,
    this.successMessage,
  });

  AppointmentState copyWith({
    List<AppointmentService>? services,
    AppointmentService? selectedService,
    bool clearService = false,
    Map<String, bool>? availableDates,
    String? selectedDate,
    bool clearDate = false,
    List<TimeSlot>? slots,
    TimeSlot? selectedSlot,
    bool clearSlot = false,
    List<TimeSlot>? selectedSlots,
    int? slotsCount,
    BookingOrderResult? orderResult,
    bool clearOrder = false,
    Appointment? completedBooking,
    bool clearCompleted = false,
    List<Appointment>? myBookings,
    bool? isLoadingServices,
    bool? isLoadingDates,
    bool? isLoadingSlots,
    bool? isBooking,
    bool? isLoadingHistory,
    String? error,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) =>
      AppointmentState(
        services: services ?? this.services,
        selectedService: clearService ? null : (selectedService ?? this.selectedService),
        availableDates: availableDates ?? this.availableDates,
        selectedDate: clearDate ? null : (selectedDate ?? this.selectedDate),
        slots: slots ?? this.slots,
        selectedSlot: clearSlot ? null : (selectedSlot ?? this.selectedSlot),
        selectedSlots: clearSlot ? [] : (selectedSlots ?? this.selectedSlots),
        slotsCount: slotsCount ?? this.slotsCount,
        orderResult: clearOrder ? null : (orderResult ?? this.orderResult),
        completedBooking: clearCompleted ? null : (completedBooking ?? this.completedBooking),
        myBookings: myBookings ?? this.myBookings,
        isLoadingServices: isLoadingServices ?? this.isLoadingServices,
        isLoadingDates: isLoadingDates ?? this.isLoadingDates,
        isLoadingSlots: isLoadingSlots ?? this.isLoadingSlots,
        isBooking: isBooking ?? this.isBooking,
        isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
        error: clearError ? null : (error ?? this.error),
        successMessage: clearSuccess ? null : (successMessage ?? this.successMessage),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────
class AppointmentNotifier extends StateNotifier<AppointmentState> {
  AppointmentNotifier() : super(const AppointmentState());

  Future<void> loadServices() async {
    state = state.copyWith(isLoadingServices: true, clearError: true);
    try {
      final svcs = await AppointmentApi.instance.fetchServices();
      state = state.copyWith(services: svcs, isLoadingServices: false);
    } catch (e) {
      state = state.copyWith(isLoadingServices: false, error: e.toString());
    }
  }

  void selectService(AppointmentService svc) {
    state = state.copyWith(
      selectedService: svc,
      clearDate: true,
      clearSlot: true,
      slots: [],
      clearOrder: true,
    );
    _loadDates();
  }

  /// Go back to service selection (clears everything below service)
  void clearService() {
    state = state.copyWith(
      clearService: true,
      clearDate: true,
      clearSlot: true,
      slots: [],
      availableDates: {},
      clearOrder: true,
    );
  }

  /// From Step 4 (Pay) back to Step 3 (details). Keeps service, date, slot.
  void backToDetails() {
    state = state.copyWith(clearOrder: true, clearError: true);
  }

  /// Go back to date/slot selection (clears slot and order only)
  void clearSlot() {
    state = state.copyWith(
      clearSlot: true,
      clearOrder: true,
    );
  }

  Future<void> _loadDates() async {
    state = state.copyWith(isLoadingDates: true);
    try {
      final dates = await AppointmentApi.instance.fetchAvailableDates();
      state = state.copyWith(availableDates: dates, isLoadingDates: false);
    } catch (e) {
      state = state.copyWith(isLoadingDates: false, error: e.toString());
    }
  }

  Future<void> selectDate(String date) async {
    state = state.copyWith(
      selectedDate: date,
      clearSlot: true,
      slots: [],
      isLoadingSlots: true,
    );
    try {
      final slots = await AppointmentApi.instance
          .fetchSlots(date, slots: state.slotsCount);
      state = state.copyWith(slots: slots, isLoadingSlots: false);
    } catch (e) {
      state = state.copyWith(isLoadingSlots: false, error: e.toString());
    }
  }

  void selectSlot(TimeSlot slot) {
    // Build the consecutive block: starting from `slot`, take slotsCount
    // adjacent entries from the fetched slots list.
    final allSlots = state.slots;
    final startIdx = allSlots.indexWhere((s) => s.start == slot.start);
    final block = startIdx >= 0
        ? allSlots
            .skip(startIdx)
            .take(state.slotsCount)
            .toList()
        : [slot];
    state = state.copyWith(
      selectedSlot: slot,
      selectedSlots: block,
    );
  }

  void setSlotsCount(int n) {
    if (n == state.slotsCount) return;
    state = state.copyWith(slotsCount: n, clearSlot: true);
    if (state.selectedDate != null) selectDate(state.selectedDate!);
  }

  Future<BookingOrderResult?> createOrder({
    required String guestName,
    required String guestDob,
    required String guestBirthTime,
    required String guestCountry,
    required String guestState,
    required String guestCity,
    required String guestGender,
  }) async {
    final svc  = state.selectedService;
    final date = state.selectedDate;
    final slot = state.selectedSlot;
    if (svc == null || date == null || slot == null) return null;

    state = state.copyWith(isBooking: true, clearError: true, clearOrder: true);
    try {
      final result = await AppointmentApi.instance.createOrder(
        serviceId:      svc.id,
        date:           date,
        slotStart:      slot.start,
        slots:          state.slotsCount,
        guestName:      guestName,
        guestDob:       guestDob,
        guestBirthTime: guestBirthTime,
        guestCountry:   guestCountry,
        guestState:     guestState,
        guestCity:      guestCity,
        guestGender:    guestGender,
      );
      state = state.copyWith(orderResult: result, isBooking: false);
      return result;
    } catch (e) {
      state = state.copyWith(isBooking: false, error: e.toString());
      return null;
    }
  }

  /// After the in-app Razorpay screen closes. The server already verified
  /// the payment (razorpay_return.php) and confirmed the booking, so ask the
  /// server for this booking. Returns true when it is paid → Step 5.
  Future<bool> checkOnlinePayment() async {
    final order = state.orderResult;
    if (order == null) return false;
    state = state.copyWith(isBooking: true, clearError: true);
    // Razorpay callback can land a moment after the page closes: retry briefly
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final bookings = await AppointmentApi.instance.fetchMyBookings();
        final match = bookings.where((b) => b.id == order.bookingId).toList();
        if (match.isNotEmpty && match.first.paymentStatus == 'paid') {
          state = state.copyWith(
            myBookings: bookings,
            completedBooking: match.first,
            isBooking: false,
            successMessage: 'Payment successful! Appointment confirmed.',
          );
          return true;
        }
        state = state.copyWith(myBookings: bookings);
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    state = state.copyWith(isBooking: false);
    return false;
  }

  Future<Appointment?> payWallet() async {
    final order = state.orderResult;
    if (order == null) return null;
    state = state.copyWith(isBooking: true, clearError: true);
    try {
      final booking = await AppointmentApi.instance.payWallet(order.bookingId);
      state = state.copyWith(
        completedBooking: booking,
        isBooking: false,
        successMessage: 'Appointment booked! Confirmation sent to your email.',
      );
      await fetchMyBookings();
      return booking;
    } catch (e) {
      state = state.copyWith(isBooking: false, error: e.toString());
      return null;
    }
  }

  Future<void> fetchMyBookings() async {
    state = state.copyWith(isLoadingHistory: true, clearError: true);
    try {
      final bookings = await AppointmentApi.instance.fetchMyBookings();
      state = state.copyWith(myBookings: bookings, isLoadingHistory: false);
    } catch (e) {
      state = state.copyWith(isLoadingHistory: false, error: e.toString());
    }
  }

  void reset() {
    state = const AppointmentState();
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────
final appointmentProvider =
    StateNotifierProvider<AppointmentNotifier, AppointmentState>(
  (_) => AppointmentNotifier(),
);
