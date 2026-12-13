import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../api/auth_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';

/// Forgot Password — same 2 steps as the website (forgot.php):
///  1. Email  → server emails a 6-digit reset code
///  2. Code + new password → password changed → back to Sign In
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _codeSent = false; // step 2
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _notice;

  int _resendSeconds = 0;
  Timer? _timer;

  static final _emailRe = RegExp(r'^[\w\.\-+]+@([\w\-]+\.)+[a-zA-Z]{2,}$');

  @override
  void dispose() {
    _timer?.cancel();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendSeconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  String get _email => _emailCtrl.text.trim().toLowerCase();

  // ── Step 1: send code ─────────────────────────────────────────────────────
  Future<void> _sendCode({bool resend = false}) async {
    if (!resend && !_emailForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthApi.instance.forgotPassword(email: _email);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _notice = resend
            ? 'A new code has been sent to $_email.'
            : 'If $_email is registered, a 6-digit code has been sent. Check your inbox (and spam).';
      });
      _startTimer();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Step 2: code + new password ───────────────────────────────────────────
  Future<void> _reset() async {
    if (!_resetForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthApi.instance.resetPassword(
        email: _email,
        otp: _codeCtrl.text.trim(),
        password: _passCtrl.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Password changed. Please sign in with your new password.'),
        backgroundColor: AppColors.success,
      ));
      context.go('/login');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardBg,
      appBar: AppBar(
        title: const Text('Forgot Password'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_codeSent && !_busy) {
              // Back to step 1 (e.g. wrong email typed)
              setState(() {
                _codeSent = false;
                _error = null;
                _notice = null;
              });
            } else {
              context.go('/login');
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: _codeSent ? _resetView() : _emailView(),
        ),
      ),
    );
  }

  Widget _header(IconData icon, String title, String subtitle) => Column(
        children: [
          const SizedBox(height: 32),
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryLight,
            ),
            child: Icon(icon, size: 36, color: AppColors.primary),
          ),
          const SizedBox(height: 20),
          Text(title,
              textAlign: TextAlign.center, style: AppTextStyles.titleLarge),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(height: 1.6)),
          const SizedBox(height: 24),
        ],
      );

  Widget _messageBox(String text, Color color) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text, style: AppTextStyles.bodySmall.copyWith(color: color)),
      );

  Widget _button(String label, VoidCallback onTap) => ElevatedButton(
        onPressed: _busy ? null : onTap,
        child: _busy
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Text(label),
      );

  // Step 1
  Widget _emailView() {
    return Form(
      key: _emailForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(Icons.lock_reset_outlined, 'Reset Your Password',
              'Enter your registered email.\nWe\'ll send you a 6-digit reset code.'),
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _sendCode(),
            decoration: const InputDecoration(
              labelText: 'Email Address',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Email is required';
              if (!_emailRe.hasMatch(v.trim())) return 'Enter a valid email';
              return null;
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _messageBox(_error!, AppColors.danger),
          ],
          const SizedBox(height: 20),
          _button('Send Reset Code', () => _sendCode()),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Remember it?  ', style: AppTextStyles.bodySmall),
              GestureDetector(
                onTap: () => context.go('/login'),
                child: Text('Sign In', style: AppTextStyles.labelLarge),
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // Step 2
  Widget _resetView() {
    return Form(
      key: _resetForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(Icons.mark_email_read_outlined, 'Enter Reset Code',
              'Enter the code sent to\n$_email\nand choose a new password.'),
          if (_notice != null) ...[
            _messageBox(_notice!, AppColors.success),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _codeCtrl,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 10,
              color: AppColors.primary,
            ),
            decoration: const InputDecoration(
              counterText: '',
              labelText: '6-digit code',
              hintText: '······',
            ),
            validator: (v) => (v == null || v.trim().length != 6)
                ? 'Enter the 6-digit code from your email'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'New Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: (v) => (v == null || v.length < 6)
                ? 'At least 6 characters'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirmCtrl,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _reset(),
            decoration: const InputDecoration(
              labelText: 'Confirm New Password',
              prefixIcon: Icon(Icons.lock_outline),
            ),
            validator: (v) =>
                v != _passCtrl.text ? 'Passwords do not match' : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _messageBox(_error!, AppColors.danger),
          ],
          const SizedBox(height: 20),
          _button('Reset Password', _reset),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text("Didn't get the code?  ", style: AppTextStyles.bodySmall),
              if (_resendSeconds > 0)
                Text('Resend in ${_resendSeconds}s',
                    style: AppTextStyles.bodySmall)
              else
                GestureDetector(
                  onTap: _busy ? null : () => _sendCode(resend: true),
                  child: Text('Resend Code', style: AppTextStyles.labelLarge),
                ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
