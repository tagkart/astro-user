import 'package:flutter/material.dart';
import '../../api/chat_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';

const _states = [
  'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chhattisgarh',
  'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jharkhand', 'Karnataka',
  'Kerala', 'Madhya Pradesh', 'Maharashtra', 'Manipur', 'Meghalaya',
  'Mizoram', 'Nagaland', 'Odisha', 'Punjab', 'Rajasthan', 'Sikkim',
  'Tamil Nadu', 'Telangana', 'Tripura', 'Uttar Pradesh', 'Uttarakhand',
  'West Bengal', 'Andaman and Nicobar Islands', 'Chandigarh',
  'Dadra and Nagar Haveli and Daman and Diu', 'Delhi', 'Jammu and Kashmir',
  'Ladakh', 'Lakshadweep', 'Puducherry',
];

/// Asks name (from the account), date / time / place of birth. Shown once,
/// before the first chat or call. Returns true when saved.
Future<bool> showBirthDetailsSheet(BuildContext context, {String name = ''}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => BirthDetailsSheet(name: name),
  );
  return ok == true;
}

class BirthDetailsSheet extends StatefulWidget {
  final String name;
  const BirthDetailsSheet({super.key, this.name = ''});

  @override
  State<BirthDetailsSheet> createState() => _BirthDetailsSheetState();
}

class _BirthDetailsSheetState extends State<BirthDetailsSheet> {
  DateTime? _dob;
  TimeOfDay? _time;
  final _country = TextEditingController(text: 'India');
  TextEditingController? _stateCtrl; // the State field's own controller
  final _city = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _country.dispose();
    _city.dispose();
    super.dispose();
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  String get _dobText => _dob == null
      ? ''
      : '${_dob!.day.toString().padLeft(2, '0')} ${_months[_dob!.month - 1]} ${_dob!.year}';

  String get _timeText {
    final t = _time;
    if (t == null) return '';
    final h12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    return '${h12.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (d != null) setState(() => _dob = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 12, minute: 0),
      helpText: 'Time of birth',
    );
    if (t != null) setState(() => _time = t);
  }

  Future<void> _save() async {
    final country = _country.text.trim();
    final state = (_stateCtrl?.text ?? '').trim();
    final city = _city.text.trim();
    if (_dob == null || _time == null || country.isEmpty || state.isEmpty || city.isEmpty) {
      setState(() => _error = 'Please fill all birth details.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final d = _dob!;
    final t = _time!;
    try {
      await ChatApi.instance.saveBirthDetails(
        dob: '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        hour: t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod,
        minute: t.minute,
        ampm: t.period == DayPeriod.am ? 'AM' : 'PM',
        country: country,
        state: state,
        city: city,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  Widget _tapField(String label, String value, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: AppColors.primary, size: 20),
        ),
        child: Text(
          value.isEmpty ? 'Select' : value,
          style: AppTextStyles.bodyMedium.copyWith(
            color: value.isEmpty ? AppColors.textHint : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Your Birth Details', style: AppTextStyles.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Asked only once. These details are sent to the astrologer automatically with every chat and call.',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 14),
            if (widget.name.isNotEmpty) ...[
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline,
                      color: AppColors.primary, size: 20),
                ),
                child: Text(widget.name, style: AppTextStyles.bodyMedium),
              ),
              const SizedBox(height: 12),
            ],
            _tapField('Date of Birth', _dobText, Icons.cake_outlined, _pickDob),
            const SizedBox(height: 12),
            _tapField('Time of Birth', _timeText, Icons.access_time_rounded, _pickTime),
            const SizedBox(height: 12),
            TextField(
              controller: _country,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Country of Birth',
                prefixIcon: Icon(Icons.public, color: AppColors.primary, size: 20),
              ),
            ),
            const SizedBox(height: 12),
            Autocomplete<String>(
              optionsBuilder: (v) {
                final q = v.text.trim().toLowerCase();
                if (q.isEmpty) return const Iterable<String>.empty();
                return _states.where((s) => s.toLowerCase().contains(q));
              },
              onSelected: (s) {},
              fieldViewBuilder: (ctx, ctrl, focus, onSubmit) {
                _stateCtrl = ctrl;
                return TextField(
                  controller: ctrl,
                  focusNode: focus,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'State of Birth',
                    prefixIcon: Icon(Icons.map_outlined,
                        color: AppColors.primary, size: 20),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _city,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'City / Place of Birth',
                prefixIcon: Icon(Icons.location_city_outlined,
                    color: AppColors.primary, size: 20),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger)),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save & Continue'),
            ),
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
