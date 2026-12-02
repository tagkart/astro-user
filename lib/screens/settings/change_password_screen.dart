import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../providers/profile_provider.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(profileProvider.notifier)
        .changePassword(_currentCtrl.text, _newCtrl.text);
    if (ok && mounted) {
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password changed successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
    }
  }

  InputDecoration _deco(
    String label,
    IconData icon,
    bool obscure,
    VoidCallback toggle,
  ) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: IconButton(
          icon: Icon(
            obscure
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            color: AppColors.textSecondary,
            size: 20,
          ),
          onPressed: toggle,
        ),
      );

  @override
  Widget build(BuildContext context) {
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
      appBar: AppBar(title: const Text('Change Password')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Info card ────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.primary.withOpacity(0.18)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Use a strong password with at least 6 characters. You\'ll stay logged in on this device.',
                        style: AppTextStyles.caption
                            .copyWith(height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Current password ─────────────────────────────────────
              TextFormField(
                controller: _currentCtrl,
                obscureText: _obscureCurrent,
                decoration: _deco(
                  'Current Password',
                  Icons.lock_outline,
                  _obscureCurrent,
                  () => setState(
                      () => _obscureCurrent = !_obscureCurrent),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty)
                    return 'Please enter your current password';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── New password ─────────────────────────────────────────
              TextFormField(
                controller: _newCtrl,
                obscureText: _obscureNew,
                decoration: _deco(
                  'New Password',
                  Icons.lock_reset_outlined,
                  _obscureNew,
                  () => setState(() => _obscureNew = !_obscureNew),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty)
                    return 'Please enter a new password';
                  if (v.length < 6)
                    return 'Password must be at least 6 characters';
                  if (v == _currentCtrl.text)
                    return 'New password must be different from current';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // ── Confirm new password ──────────────────────────────────
              TextFormField(
                controller: _confirmCtrl,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: _deco(
                  'Confirm New Password',
                  Icons.lock_reset_outlined,
                  _obscureConfirm,
                  () => setState(
                      () => _obscureConfirm = !_obscureConfirm),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty)
                    return 'Please confirm your new password';
                  if (v != _newCtrl.text)
                    return 'Passwords do not match';
                  return null;
                },
              ),
              const SizedBox(height: 28),

              // ── Save ─────────────────────────────────────────────────
              ElevatedButton.icon(
                onPressed: profileState.isSaving ? null : _save,
                icon: profileState.isSaving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.key_rounded),
                label: const Text('Change Password'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
