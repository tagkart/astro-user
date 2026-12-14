import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() =>
      _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _birthLocCtrl;
  late final TextEditingController _dobDisplayCtrl;
  String? _gender;
  DateTime? _dob;
  bool _isSaving = false;

  static const _genderOptions = {
    'male': 'Male',
    'female': 'Female',
    'other': 'Other',
  };

  @override
  void initState() {
    super.initState();
    final u = ref.read(authProvider).user;
    _nameCtrl = TextEditingController(text: u?.name ?? '');
    _birthLocCtrl =
        TextEditingController(text: u?.birthLocation ?? '');
    _dobDisplayCtrl = TextEditingController();
    _dob = u?.dob;
    if (_dob != null) {
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      _dobDisplayCtrl.text =
          '${_dob!.day} ${months[_dob!.month - 1]} ${_dob!.year}';
    }
    _gender = (u?.gender != null &&
            _genderOptions.containsKey(u!.gender))
        ? u!.gender
        : null;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _birthLocCtrl.dispose();
    _dobDisplayCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25),
      firstDate: DateTime(1930),
      lastDate: now,
      helpText: 'Select Date of Birth',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _dob = picked);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      _dobDisplayCtrl.text =
          '${picked.day} ${months[picked.month - 1]} ${picked.year}';
    }
  }

  // DOB is stored in _dob; display controller updated in _pickDob

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);

    final current = ref.read(authProvider).user!;
    final updated = UserModel(
      id: current.id,
      name: _nameCtrl.text.trim(),
      email: current.email,           // locked
      phone: current.phone,           // locked
      gender: _gender,
      dob: _dob,
      birthLocation: _birthLocCtrl.text.trim(),
    );

    final ok =
        await ref.read(profileProvider.notifier).updateProfile(updated);
    if (mounted) setState(() => _isSaving = false);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final profileState = ref.watch(profileProvider);

    // Error snackbar
    ref.listen<ProfileState>(profileProvider, (_, next) {
      if (next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(profileProvider.notifier).clearMessages();
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Avatar preview (live initial) ─────────────────────────
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary,
                  ),
                  child: Center(
                    child: Text(
                      _nameCtrl.text.isNotEmpty
                          ? _nameCtrl.text[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'User ID: ${(user != null && user.userCode.isNotEmpty) ? user.userCode : '-'}',
                  style: AppTextStyles.bodySmall
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 20),

              // ── Full Name (editable) ─────────────────────────────────
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon:
                      Icon(Icons.person_outline, color: AppColors.primary),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  if (v == null || v.trim().isEmpty)
                    return 'Please enter your name';
                  if (v.trim().length < 3)
                    return 'Name must be at least 3 characters';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── Gender (editable) ─────────────────────────────────────
              DropdownButtonFormField<String>(
                value: _gender,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Gender',
                  prefixIcon:
                      Icon(Icons.wc_outlined, color: AppColors.primary),
                ),
                items: _genderOptions.entries
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _gender = v),
                validator: (v) {
                  if (v == null) return 'Please select your gender';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── Date of Birth (editable) ──────────────────────────────
              GestureDetector(
                onTap: _pickDob,
                child: AbsorbPointer(
                  child: TextFormField(
                    controller: _dobDisplayCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Date of Birth',
                      prefixIcon: Icon(Icons.cake_outlined),
                      suffixIcon: Icon(Icons.calendar_month_outlined,
                          color: AppColors.textSecondary, size: 20),
                    ),
                    validator: (v) {
                      if (_dob == null)
                        return 'Please select your date of birth';
                      return null;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ── Birth Location (editable) ─────────────────────────────
              TextFormField(
                controller: _birthLocCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Birth Location',
                  hintText: 'e.g. Delhi, India',
                  prefixIcon: Icon(Icons.location_on_outlined,
                      color: AppColors.primary),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty)
                    return 'Please enter your birth location';
                  return null;
                },
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  'Used for accurate kundali (birth chart) readings.',
                  style: AppTextStyles.bodySmall,
                ),
              ),
              const SizedBox(height: 20),

              // ── Email (locked) ────────────────────────────────────────
              TextFormField(
                initialValue: user?.email ?? '',
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: const Icon(Icons.email_outlined,
                      color: AppColors.textSecondary),
                  suffixIcon: const Icon(Icons.lock,
                      size: 18, color: AppColors.textSecondary),
                  fillColor: AppColors.background,
                ),
                style: AppTextStyles.bodyMedium
                    .copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  'Email address cannot be changed.',
                  style: AppTextStyles.bodySmall,
                ),
              ),
              const SizedBox(height: 12),

              // ── Phone (locked) ────────────────────────────────────────
              TextFormField(
                initialValue:
                    user?.phone != null ? '+91 ${user!.phone}' : '',
                readOnly: true,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: const Icon(Icons.phone_outlined,
                      color: AppColors.textSecondary),
                  suffixIcon: const Icon(Icons.lock,
                      size: 18, color: AppColors.textSecondary),
                  fillColor: AppColors.background,
                ),
                style: AppTextStyles.bodyMedium
                    .copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  'Phone number cannot be changed. Contact support to update.',
                  style: AppTextStyles.bodySmall,
                ),
              ),
              const SizedBox(height: 28),

              // ── Save button ───────────────────────────────────────────
              ElevatedButton.icon(
                onPressed:
                    _isSaving || profileState.isSaving ? null : _save,
                icon: _isSaving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded),
                label: const Text('Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
