import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../api/auth_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/pending_registration.dart';
import '../../providers/auth_provider.dart';

class VerifyOtpScreen extends ConsumerStatefulWidget {
  final String email;
  const VerifyOtpScreen({super.key, required this.email});

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  final _otpCtrl = TextEditingController();
  bool _isVerifying = false;
  bool _isResending = false;
  String? _error;
  int _resendSeconds = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendSeconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendSeconds <= 0) {
        t.cancel();
      } else {
        if (mounted) setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _verify() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _error = 'Please enter the 6-digit OTP');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() { _isVerifying = true; _error = null; });
    try {
      final result = await AuthApi.instance
          .verifyOtp(email: widget.email, otp: otp);
      await ref.read(authProvider.notifier).onRegistered(result.token, result.user);
      PendingRegistration.clear(); // don't keep the password in memory
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account verified! Welcome 🎉'),
            backgroundColor: AppColors.success,
          ),
        );
        context.go('/home');
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resend() async {
    setState(() { _isResending = true; _error = null; });
    try {
      await AuthApi.instance.resendOtp(
        name: PendingRegistration.name,
        email: widget.email,
        password: PendingRegistration.password,
        phone: PendingRegistration.phone,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP resent to your email.'),
            backgroundColor: AppColors.success,
          ),
        );
        _startTimer();
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardBg,
      appBar: AppBar(
        title: const Text('Verify Email'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/signup'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              // Icon
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primaryLight,
                  ),
                  child: const Center(
                    child: Icon(Icons.mark_email_read_outlined,
                        size: 36, color: AppColors.primary),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Check Your Email',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.titleLarge),
              const SizedBox(height: 6),
              Text(
                'We sent a 6-digit OTP to\n${widget.email}',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall.copyWith(height: 1.6),
              ),
              const SizedBox(height: 28),

              // OTP input
              TextFormField(
                controller: _otpCtrl,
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
                  hintText: '······',
                  hintStyle: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 22,
                    letterSpacing: 10,
                    color: AppColors.border,
                  ),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_error!,
                      style: AppTextStyles.bodySmall
                          .copyWith(color: AppColors.danger)),
                ),
              ],

              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isVerifying ? null : _verify,
                child: _isVerifying
                    ? const SizedBox(
                        height: 20, width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Verify & Continue'),
              ),
              const SizedBox(height: 18),

              // Resend
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text("Didn't receive it?  ",
                      style: AppTextStyles.bodySmall),
                  if (_resendSeconds > 0)
                    Text('Resend in ${_resendSeconds}s',
                        style: AppTextStyles.bodySmall)
                  else
                    GestureDetector(
                      onTap: _isResending ? null : _resend,
                      child: _isResending
                          ? const SizedBox(
                              height: 14,
                              width: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppColors.primary),
                            )
                          : Text('Resend OTP',
                              style: AppTextStyles.labelLarge),
                    ),
                ],
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
