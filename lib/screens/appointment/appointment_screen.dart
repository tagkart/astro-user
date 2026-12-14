import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_back.dart';
import '../../core/app_colors.dart';
import '../../core/minutes_format.dart';
import '../../core/app_text_styles.dart';
import '../../models/appointment.dart';
import '../../providers/appointment_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wallet_provider.dart';
import '../payment/payment_webview_screen.dart';

class AppointmentScreen extends ConsumerStatefulWidget {
  const AppointmentScreen({super.key});

  @override
  ConsumerState<AppointmentScreen> createState() =>
      _AppointmentScreenState();
}

class _AppointmentScreenState extends ConsumerState<AppointmentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    AppBack.add(_onBack);
    if (ref.read(isAuthenticatedProvider)) {
      Future.microtask(() {
        ref.read(appointmentProvider.notifier).loadServices();
        ref.read(appointmentProvider.notifier).fetchMyBookings();
      });
    }
  }

  /// Phone back: History tab -> Book tab; then one booking step back
  /// (Pay -> Details -> Slots -> Services). On Services: false (-> Home).
  bool _onBack() {
    if (!mounted) return false;
    if (_tabCtrl.index == 1) {
      _tabCtrl.animateTo(0);
      return true;
    }
    final a = ref.read(appointmentProvider);
    final n = ref.read(appointmentProvider.notifier);
    if (a.completedBooking != null) {
      n.reset();
      return true;
    }
    if (a.orderResult != null) {
      if (!a.isBooking) n.backToDetails(); // never while a payment is checked
      return true;
    }
    if (a.selectedSlot != null) {
      n.clearSlot();
      return true;
    }
    if (a.selectedService != null) {
      n.clearService();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    AppBack.remove(_onBack);
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final appt = ref.watch(appointmentProvider);

    // Error snackbar
    ref.listen<AppointmentState>(appointmentProvider, (_, next) {
      if (next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(appointmentProvider.notifier).clearMessages();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment'),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(
              fontFamily: 'Poppins', fontSize: 13, fontWeight: FontWeight.w600),
          unselectedLabelStyle:
              const TextStyle(fontFamily: 'Poppins', fontSize: 13),
          tabs: const [
            Tab(icon: Icon(Icons.event_available_rounded, size: 18),
                text: 'Book 1-to-1'),
            Tab(icon: Icon(Icons.history_rounded, size: 18), text: 'History'),
          ],
        ),
      ),
      body: !isAuthenticated
          ? _LoginRequired(onLogin: () => context.go('/login'))
          : TabBarView(
              controller: _tabCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _BookingFlow(tabCtrl: _tabCtrl),
                _HistoryTab(),
              ],
            ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// BOOKING FLOW — 5 steps
// ═══════════════════════════════════════════════════════════════════════════════
class _BookingFlow extends ConsumerWidget {
  final TabController tabCtrl;
  const _BookingFlow({required this.tabCtrl});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appt = ref.watch(appointmentProvider);

    // Step 5: Success
    if (appt.completedBooking != null) {
      return _StepSuccess(
        booking: appt.completedBooking!,
        onDone: () {
          ref.read(appointmentProvider.notifier).reset();
          tabCtrl.animateTo(1);
        },
      );
    }

    // Step 4: Confirm + Pay
    if (appt.orderResult != null) {
      return _StepPay(order: appt.orderResult!, isBooking: appt.isBooking);
    }

    // Step 3: Guest details form
    if (appt.selectedSlot != null) {
      return _StepDetails();
    }

    // Step 2: Date + slots
    if (appt.selectedService != null) {
      return _StepDateSlots();
    }

    // Step 1: Services
    return _StepServices();
  }
}

// ── Step 1: Services ──────────────────────────────────────────────────────────
class _StepServices extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appt = ref.watch(appointmentProvider);

    if (appt.isLoadingServices) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (appt.services.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.event_busy_rounded,
                  size: 52, color: AppColors.textSecondary),
              const SizedBox(height: 14),
              Text('No services available', style: AppTextStyles.titleMedium),
              const SizedBox(height: 6),
              Text('Please check back soon.',
                  style: AppTextStyles.bodySmall),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => ref
                    .read(appointmentProvider.notifier)
                    .loadServices(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => ref.read(appointmentProvider.notifier).loadServices(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('1. Choose a Service', style: AppTextStyles.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Select the type of consultation.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 14),
          ...appt.services.map((svc) => RepaintBoundary(
                child: _ServiceCard(service: svc),
              )),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final AppointmentService service;
  const _ServiceCard({required this.service});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        final ref = ProviderScope.containerOf(context);
        ref.read(appointmentProvider.notifier).selectService(service);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(service.name, style: AppTextStyles.titleSmall),
                  if (service.description != null &&
                      service.description!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(service.description!,
                        style: AppTextStyles.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        '₹${service.price.toStringAsFixed(0)}/slot',
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('· ${service.durationMin} min/slot',
                          style: AppTextStyles.caption),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.primary, size: 20),
          ],
        ),
      ),
    );
  }
}

// ── Step 2: Date + Slots ──────────────────────────────────────────────────────
class _StepDateSlots extends ConsumerStatefulWidget {
  @override
  ConsumerState<_StepDateSlots> createState() => _StepDateSlotsState();
}

class _StepDateSlotsState extends ConsumerState<_StepDateSlots> {
  int _displayedYear = 0;
  int _displayedMonth = 0;
  TimeSlot? _previewSlot; // locally highlighted slot (not yet committed)

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _displayedYear = now.year;
    _displayedMonth = now.month;
  }

  void _prevMonth() {
    setState(() {
      if (_displayedMonth == 1) {
        _displayedMonth = 12;
        _displayedYear--;
      } else {
        _displayedMonth--;
      }
    });
  }

  void _nextMonth() {
    setState(() {
      if (_displayedMonth == 12) {
        _displayedMonth = 1;
        _displayedYear++;
      } else {
        _displayedMonth++;
      }
    });
  }

  void _onSelectDate(String d) {
    setState(() => _previewSlot = null); // clear preview on date change
    ref.read(appointmentProvider.notifier).selectDate(d);
  }

  void _onSlotsCountChange(int n) {
    setState(() => _previewSlot = null); // clear preview on count change
    ref.read(appointmentProvider.notifier).setSlotsCount(n);
  }

  @override
  Widget build(BuildContext context) {
    final appt = ref.watch(appointmentProvider);
    final svc = appt.selectedService!;

    return Column(
      children: [
        // Back link
        ListTile(
          dense: true,
          leading: const Icon(Icons.arrow_back_ios_rounded,
              size: 16, color: AppColors.primary),
          title: Text('Change service (${svc.name})',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.primary, fontWeight: FontWeight.w600)),
          onTap: () =>
              ref.read(appointmentProvider.notifier).clearService(),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              // ── Slots count ────────────────────────────────────────────
              Text('2. Number of consecutive slots',
                  style: AppTextStyles.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Each slot = ${svc.durationMin} min. Book more for a longer session.',
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _CountBtn(
                    icon: Icons.remove_rounded,
                    onTap: () => _onSlotsCountChange(
                        (appt.slotsCount - 1).clamp(1, 8)),
                  ),
                  const SizedBox(width: 12),
                  Text(appt.slotsCount.toString(),
                      style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 20,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  _CountBtn(
                    icon: Icons.add_rounded,
                    onTap: () => _onSlotsCountChange(
                        (appt.slotsCount + 1).clamp(1, 8)),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${svc.durationMin * appt.slotsCount} min · ₹${(svc.price * appt.slotsCount).toStringAsFixed(0)}',
                    style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Calendar ───────────────────────────────────────────────
              Text('3. Pick a date', style: AppTextStyles.titleMedium),
              const SizedBox(height: 10),
              appt.isLoadingDates
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(
                            color: AppColors.primary),
                      ))
                  : _Calendar(
                      year: _displayedYear,
                      month: _displayedMonth,
                      availableDates: appt.availableDates,
                      selectedDate: appt.selectedDate,
                      onPrev: _prevMonth,
                      onNext: _nextMonth,
                      onSelectDate: _onSelectDate,
                    ),
              const SizedBox(height: 20),

              // ── Slot chips ─────────────────────────────────────────────
              if (appt.selectedDate != null) ...[
                Text('4. Choose a time slot',
                    style: AppTextStyles.titleMedium),
                const SizedBox(height: 4),
                Text(
                  _fmtDate(appt.selectedDate!),
                  style: AppTextStyles.bodySmall,
                ),
                const SizedBox(height: 10),
                if (appt.isLoadingSlots)
                  const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.primary))
                else if (appt.slots.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('No slots available on this day.',
                        style: AppTextStyles.bodySmall),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: appt.slots
                        .map((slot) => _SlotChip(
                              slot: slot,
                              selected: _previewSlot?.start == slot.start,
                              onTap: slot.available
                                  ? () => setState(() => _previewSlot = slot)
                                  : null,
                            ))
                        .toList(),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            border: Border.all(color: AppColors.primary),
                            borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 5),
                    Text('Available', style: AppTextStyles.bodySmall),
                    const SizedBox(width: 14),
                    Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: AppColors.border,
                            borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 5),
                    Text('Booked', style: AppTextStyles.bodySmall),
                  ],
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _previewSlot == null
                      ? null
                      : () => ref
                          .read(appointmentProvider.notifier)
                          .selectSlot(_previewSlot!),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Continue'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _fmtDate(String d) {
    final dt = DateTime.tryParse(d);
    if (dt == null) return d;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }
}

class _CountBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CountBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(10),
            color: AppColors.cardBg,
          ),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
      );
}

class _SlotChip extends StatelessWidget {
  final TimeSlot slot;
  final bool selected;
  final VoidCallback? onTap;
  const _SlotChip({required this.slot, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final avail = slot.available;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary
              : avail
                  ? AppColors.primaryLight
                  : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : avail
                    ? AppColors.primary.withOpacity(0.25)
                    : AppColors.border,
          ),
        ),
        child: Text(
          slot.label,
          style: AppTextStyles.labelSmall.copyWith(
            color: selected
                ? Colors.white
                : avail
                    ? AppColors.primary
                    : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ── Calendar widget ───────────────────────────────────────────────────────────
class _Calendar extends StatelessWidget {
  final int year;
  final int month;
  final Map<String, bool> availableDates;
  final String? selectedDate;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<String> onSelectDate;

  const _Calendar({
    required this.year,
    required this.month,
    required this.availableDates,
    this.selectedDate,
    required this.onPrev,
    required this.onNext,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    const months = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final startWeekday = firstDay.weekday % 7; // 0=Sun

    return Column(
      children: [
        // Header
        Row(
          children: [
            IconButton(
                onPressed: onPrev,
                icon: const Icon(Icons.chevron_left_rounded,
                    color: AppColors.primary)),
            Expanded(
              child: Text(
                '${months[month]} $year',
                textAlign: TextAlign.center,
                style: AppTextStyles.titleSmall,
              ),
            ),
            IconButton(
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.primary)),
          ],
        ),
        // Day labels
        Row(
          children: ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa']
              .map((d) => Expanded(
                    child: Center(
                      child: Text(d,
                          style: AppTextStyles.bodySmall
                              .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 4),
        // Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7, mainAxisSpacing: 4, crossAxisSpacing: 4),
          itemCount: startWeekday + daysInMonth,
          itemBuilder: (_, i) {
            if (i < startWeekday) return const SizedBox();
            final day = i - startWeekday + 1;
            final dateStr =
                '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
            final isAvail = availableDates[dateStr] == true;
            final isSel = dateStr == selectedDate;
            final isToday = dateStr == todayStr;
            final isPast = dateStr.compareTo(todayStr) < 0;

            return GestureDetector(
              onTap: (isAvail && !isPast) ? () => onSelectDate(dateStr) : null,
              child: Container(
                decoration: BoxDecoration(
                  color: isSel ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isToday && !isSel
                      ? Border.all(color: AppColors.primary, width: 1.5)
                      : null,
                ),
                child: Center(
                  child: Text(
                    day.toString(),
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12,
                      fontWeight:
                          isAvail ? FontWeight.w700 : FontWeight.w400,
                      color: isSel
                          ? Colors.white
                          : isPast
                              ? AppColors.textSecondary.withOpacity(0.4)
                              : isAvail
                                  ? AppColors.primary
                                  : AppColors.textSecondary
                                      .withOpacity(0.5),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ── Step 3: Guest Details ─────────────────────────────────────────────────────
class _StepDetails extends ConsumerStatefulWidget {
  @override
  ConsumerState<_StepDetails> createState() => _StepDetailsState();
}

class _StepDetailsState extends ConsumerState<_StepDetails> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _birthTimeCtrl;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _cityCtrl;
  String _gender = '';

  @override
  void initState() {
    super.initState();
    final u = ref.read(authProvider).user;
    _nameCtrl      = TextEditingController(text: u?.name ?? '');
    // dob is DateTime? → convert to YYYY-MM-DD string
    _dobCtrl       = TextEditingController(
        text: u?.dob != null
            ? '${u!.dob!.year}-${u.dob!.month.toString().padLeft(2, '0')}-${u.dob!.day.toString().padLeft(2, '0')}'
            : '');
    _birthTimeCtrl = TextEditingController(text: '');
    _countryCtrl   = TextEditingController(text: '');
    _stateCtrl     = TextEditingController(text: '');
    _cityCtrl      = TextEditingController(text: u?.birthLocation ?? '');
    _gender        = u?.gender ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _dobCtrl.dispose(); _birthTimeCtrl.dispose();
    _countryCtrl.dispose(); _stateCtrl.dispose(); _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dobCtrl.text.isNotEmpty
          ? (DateTime.tryParse(_dobCtrl.text) ?? DateTime(now.year - 25))
          : DateTime(now.year - 25),
      firstDate: DateTime(1930),
      lastDate: now,
      helpText: 'Date of Birth',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _dobCtrl.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      setState(() => _birthTimeCtrl.text = '$h:$m');
    }
  }

  Future<void> _proceed() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await ref.read(appointmentProvider.notifier).createOrder(
      guestName:      _nameCtrl.text.trim(),
      guestDob:       _dobCtrl.text.trim(),
      guestBirthTime: _birthTimeCtrl.text.trim(),
      guestCountry:   _countryCtrl.text.trim(),
      guestState:     _stateCtrl.text.trim(),
      guestCity:      _cityCtrl.text.trim(),
      guestGender:    _gender,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appt = ref.watch(appointmentProvider);
    final svc  = appt.selectedService!;
    final slot = appt.selectedSlot!;

    return Column(
      children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.arrow_back_ios_rounded,
              size: 16, color: AppColors.primary),
          title: Text('Change date/slot',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.primary, fontWeight: FontWeight.w600)),
          onTap: () => ref.read(appointmentProvider.notifier).clearSlot(),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Booking summary ────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.primary.withOpacity(0.18)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Booking Summary',
                            style: AppTextStyles.bodyMedium.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary)),
                        const SizedBox(height: 6),
                        _SumRow('Service', svc.name),
                        // ── Multi-slot display: one row per slot ──────────
                        if (appt.selectedSlots.length > 1) ...[
                          _SumRow('Date', _fmtDate(appt.selectedDate ?? '')),
                          ...appt.selectedSlots.asMap().entries.map(
                            (entry) => _SumRow(
                              'Slot ${entry.key + 1}',
                              entry.value.label,
                            ),
                          ),
                        ] else ...[
                          _SumRow('Date', _fmtDate(appt.selectedDate ?? '')),
                          _SumRow('Slot', slot.label),
                        ],
                        _SumRow('Duration',
                            '${svc.durationMin * appt.slotsCount} min'),
                        _SumRow('Amount',
                            '₹${(svc.price * appt.slotsCount).toStringAsFixed(0)}',
                            bold: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text('5. Your Details',
                      style: AppTextStyles.titleMedium),
                  const SizedBox(height: 14),

                  // ── Full Name ──────────────────────────────────────────
                  TextFormField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Name for this appointment',
                      prefixIcon: Icon(Icons.person_outline,
                          color: AppColors.primary),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Name is required.' : null,
                  ),
                  const SizedBox(height: 14),

                  // ── Date of Birth ──────────────────────────────────────
                  GestureDetector(
                    onTap: _pickDob,
                    child: AbsorbPointer(
                      child: TextFormField(
                        controller: TextEditingController(
                            text: _fmtDobDisplay(_dobCtrl.text)),
                        decoration: const InputDecoration(
                          labelText: 'Date of Birth',
                          prefixIcon: Icon(Icons.cake_outlined,
                              color: AppColors.primary),
                          suffixIcon: Icon(Icons.calendar_month_outlined,
                              color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── Time of Birth ──────────────────────────────────────
                  GestureDetector(
                    onTap: _pickTime,
                    child: AbsorbPointer(
                      child: TextFormField(
                        controller: _birthTimeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Birth Time (optional)',
                          prefixIcon: Icon(Icons.access_time_rounded,
                              color: AppColors.primary),
                          suffixIcon: Icon(Icons.schedule,
                              color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── Birth Place ───────────────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _countryCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Country',
                            prefixIcon: Icon(Icons.flag_outlined,
                                color: AppColors.primary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _stateCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'State',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _cityCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'City / Birth Place',
                            prefixIcon: Icon(Icons.location_on_outlined,
                                color: AppColors.primary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: ['male', 'female', 'other'].contains(_gender)
                              ? _gender
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Gender'),
                          items: const [
                            DropdownMenuItem(value: 'male', child: Text('Male')),
                            DropdownMenuItem(
                                value: 'female', child: Text('Female')),
                            DropdownMenuItem(
                                value: 'other', child: Text('Other')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _gender = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  ElevatedButton.icon(
                    onPressed: appt.isBooking ? null : _proceed,
                    icon: appt.isBooking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.payment_rounded),
                    label: const Text('Proceed to Payment'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _fmtDate(String d) {
    final dt = DateTime.tryParse(d);
    if (dt == null) return d;
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String _fmtDobDisplay(String iso) {
    if (iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    return _fmtDate(iso);
  }
}

class _SumRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _SumRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: AppTextStyles.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: bold
                  ? AppTextStyles.bodyMedium
                      .copyWith(fontWeight: FontWeight.w700, color: AppColors.primary)
                  : AppTextStyles.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Step 4: Confirm + Pay ─────────────────────────────────────────────────────
class _StepPay extends ConsumerStatefulWidget {
  final BookingOrderResult order;
  final bool isBooking;
  const _StepPay({required this.order, required this.isBooking});

  @override
  ConsumerState<_StepPay> createState() => _StepPayState();
}

class _StepPayState extends ConsumerState<_StepPay> {
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    // Minutes balance is shown next to the wallet amount
    Future.microtask(() {
      if (mounted) ref.read(walletProvider.notifier).fetch();
    });
  }

  /// Razorpay (UPI / Card / Net Banking) inside the app — no external
  /// browser. The server verifies the payment and confirms the booking;
  /// then we check the booking and go to Step 5.
  Future<void> _payOnline() async {
    final url = widget.order.razorpay?['payment_url']?.toString() ?? '';
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Online payment is not available right now. Please pay from wallet.'),
        backgroundColor: AppColors.danger,
      ));
      return;
    }
    setState(() => _paying = true);
    final result = await PaymentWebViewScreen.open(
      context,
      url: url,
      title: 'Pay ₹${widget.order.amount.toStringAsFixed(0)} · ${widget.order.service}',
    );
    if (!mounted) return;

    // Ask the server even if the user closed the screen early: the payment
    // may have gone through (e.g. paid in the UPI app).
    final paid =
        await ref.read(appointmentProvider.notifier).checkOnlinePayment();
    if (!mounted) return;
    setState(() => _paying = false);
    if (paid) return; // _BookingFlow shows Step 5 (Appointment Confirmed)

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(result?.success == false
          ? (result!.message.isNotEmpty
              ? result.message
              : 'Payment was not completed. Please try again.')
          : 'Payment not completed. If money was deducted, the booking will be confirmed shortly.'),
      backgroundColor:
          result?.success == false ? AppColors.danger : AppColors.primary,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final isBooking = widget.isBooking || _paying;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Summary
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.event_available_rounded, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text('Booking Summary', style: AppTextStyles.titleMedium),
              ]),
              const Divider(height: 20),
              _SumRow('Service', order.service),
              _SumRow('Date', order.dateLabel),
              _SumRow('Slot', order.slotLabel),
              _SumRow('Duration', '${order.durationMin} min'),
              _SumRow('Amount', '₹${order.amount.toStringAsFixed(2)}', bold: true),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Wallet Pay ──────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: order.canPayWallet
                  ? AppColors.success.withOpacity(0.4)
                  : AppColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(children: [
                    Icon(Icons.account_balance_wallet_rounded,
                        color: AppColors.primary, size: 18),
                    SizedBox(width: 6),
                    Text('Pay from Wallet',
                        style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ]),
                  Text(
                    'Balance: ₹${order.walletBalance.toStringAsFixed(2)}  ·  ${minutesText(ref.watch(walletProvider).freeSeconds)}',
                    style: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!order.canPayWallet) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3CD),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    order.hasRazorpay
                        ? 'Insufficient balance (need ₹${(order.amount - order.walletBalance).toStringAsFixed(2)} more). You can pay directly online below.'
                        : 'Insufficient balance. Need ₹${(order.amount - order.walletBalance).toStringAsFixed(2)} more. Please recharge from Settings.',
                    style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11.5,
                        color: Color(0xFF856404)),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: !order.canPayWallet || isBooking
                      ? null
                      : () => ref.read(appointmentProvider.notifier).payWallet(),
                  icon: isBooking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.account_balance_wallet_rounded),
                  label: Text(isBooking
                      ? 'Processing...'
                      : 'Pay ₹${order.amount.toStringAsFixed(0)} from Wallet'),
                ),
              ),
            ],
          ),
        ),

        // ── Razorpay in-app checkout (UPI / Card / Net Banking) ─────────
        if (order.hasRazorpay) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.credit_card_rounded,
                      color: Color(0xFF528FF0), size: 18),
                  SizedBox(width: 6),
                  Text('Pay Online',
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 4),
                Text('UPI · Credit/Debit Card · Net Banking',
                    style: AppTextStyles.bodySmall),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF528FF0),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isBooking ? null : _payOnline,
                    icon: _paying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.lock_rounded, size: 18),
                    label: Text(_paying
                        ? 'Checking payment...'
                        : 'Pay ₹${order.amount.toStringAsFixed(0)} with Razorpay'),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 10),

        TextButton(
          onPressed: isBooking
              ? null
              : () => ref.read(appointmentProvider.notifier).backToDetails(),
          child: const Text('← Change details',
              style: TextStyle(color: AppColors.primary)),
        ),
      ],
    );
  }
}

// ── Step 5: Success ───────────────────────────────────────────────────────────
class _StepSuccess extends StatelessWidget {
  final Appointment booking;
  final VoidCallback onDone;
  const _StepSuccess({required this.booking, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 20),
        const Center(child: Text('🎉', style: TextStyle(fontSize: 60))),
        const SizedBox(height: 16),
        Center(
          child: Text('Appointment Confirmed!',
              style: AppTextStyles.headlineMedium
                  .copyWith(color: AppColors.success)),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'A confirmation email has been sent to your registered email address.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall,
          ),
        ),
        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: AppColors.success.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SumRow('Service', booking.serviceName ?? ''),
              _SumRow('Date', _fmtDate(booking.appointmentDate)),
              _SumRow('Slot', booking.slotLabel),
              _SumRow('Duration', '${booking.totalMinutes} min'),
              _SumRow('For', booking.guestName),
              _SumRow('Paid', '₹${booking.amountPaid.toStringAsFixed(2)}',
                  bold: true),
            ],
          ),
        ),

        // Google Meet link
        if (booking.meetLink != null && booking.meetLink!.isNotEmpty) ...[
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () => launchUrl(Uri.parse(booking.meetLink!),
                mode: LaunchMode.externalApplication),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F4FD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBEE3F8)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.videocam_rounded,
                      color: Color(0xFF2B6CB0), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Join Google Meet',
                            style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2B6CB0))),
                        Text('Opens in your browser or Meet app',
                            style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 10,
                                color: Color(0xFF4A90D9))),
                      ],
                    ),
                  ),
                  const Icon(Icons.open_in_new_rounded,
                      size: 16, color: Color(0xFF2B6CB0)),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),

        ElevatedButton.icon(
          onPressed: onDone,
          icon: const Icon(Icons.history_rounded),
          label: const Text('View All Appointments'),
        ),
      ],
    );
  }

  String _fmtDate(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    const days = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

// ── History Tab ───────────────────────────────────────────────────────────────
class _HistoryTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appt = ref.watch(appointmentProvider);

    if (appt.isLoadingHistory) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (appt.myBookings.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.event_busy_rounded,
                size: 52, color: AppColors.textSecondary),
            const SizedBox(height: 14),
            Text('No Appointments Yet', style: AppTextStyles.titleMedium),
            const SizedBox(height: 6),
            Text('Book your first consultation from the Book tab.',
                style: AppTextStyles.bodySmall),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () =>
          ref.read(appointmentProvider.notifier).fetchMyBookings(),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: appt.myBookings.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _AppointmentCard(appt: appt.myBookings[i]),
      ),
    );
  }
}

// ── Appointment card (history) ─────────────────────────────────────────────────
class _AppointmentCard extends StatelessWidget {
  final Appointment appt;
  const _AppointmentCard({required this.appt});

  Color get _statusColor {
    if (appt.paymentStatus == 'pending') return AppColors.warning;
    switch (appt.status) {
      case 'confirmed':  return AppColors.success;
      case 'completed':  return AppColors.textSecondary;
      case 'cancelled':  return AppColors.danger;
      default:           return AppColors.warning;
    }
  }

  Color get _statusBg {
    if (appt.paymentStatus == 'pending')
      return AppColors.warning.withOpacity(0.12);
    switch (appt.status) {
      case 'confirmed':  return AppColors.success.withOpacity(0.1);
      case 'completed':  return AppColors.textSecondary.withOpacity(0.08);
      case 'cancelled':  return AppColors.danger.withOpacity(0.08);
      default:           return AppColors.warning.withOpacity(0.12);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(appt.serviceName ?? 'Appointment',
                    style: AppTextStyles.titleMedium),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: _statusBg,
                    borderRadius: BorderRadius.circular(20)),
                child: Text(appt.statusLabel,
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.calendar_today, size: 13, color: AppColors.textSecondary),
            const SizedBox(width: 4),
            Text(_fmtDate(appt.appointmentDate),
                style: AppTextStyles.bodySmall
                    .copyWith(color: AppColors.textPrimary)),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.access_time_rounded, size: 13, color: AppColors.textSecondary),
            const SizedBox(width: 4),
            Text(appt.slotLabel,
                style: AppTextStyles.bodySmall
                    .copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Text('· ${appt.totalMinutes} min',
                style: AppTextStyles.bodySmall),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.person_rounded, size: 13, color: AppColors.textSecondary),
            const SizedBox(width: 4),
            Text('For: ${appt.guestName}', style: AppTextStyles.bodySmall),
            const Spacer(),
            Text('₹${appt.amountPaid.toStringAsFixed(0)}',
                style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
          ]),

          // Google Meet link
          if (appt.meetLink != null &&
              appt.meetLink!.isNotEmpty &&
              appt.status != 'cancelled') ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => launchUrl(Uri.parse(appt.meetLink!),
                  mode: LaunchMode.externalApplication),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F4FD),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: const Color(0xFFBEE3F8)),
                ),
                child: Row(
                  children: const [
                    Icon(Icons.videocam_rounded,
                        size: 17, color: Color(0xFF2B6CB0)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Join Google Meet',
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2B6CB0))),
                    ),
                    Icon(Icons.open_in_new_rounded,
                        size: 13, color: Color(0xFF2B6CB0)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

// ── Login Required ────────────────────────────────────────────────────────────
class _LoginRequired extends StatelessWidget {
  final VoidCallback onLogin;
  const _LoginRequired({required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline_rounded,
                size: 56, color: AppColors.primary),
            const SizedBox(height: 16),
            Text('Login Required', style: AppTextStyles.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Please login to book and view your appointments.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium
                  .copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 180,
              child: ElevatedButton(
                  onPressed: onLogin, child: const Text('Login')),
            ),
          ],
        ),
      ),
    );
  }
}
