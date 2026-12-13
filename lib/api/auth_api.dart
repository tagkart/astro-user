import '../models/user.dart';
import 'api_client.dart';

class LoginResult {
  final String token;
  final UserModel user;
  const LoginResult({required this.token, required this.user});
}

class AuthApi {
  AuthApi._();
  static final AuthApi instance = AuthApi._();

  /// Email + Password login
  Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    final res = await ApiClient.instance.post('/login.php', data: {
      'email': email,
      'password': password,
    });
    final data = res.data as Map<String, dynamic>;
    return LoginResult(
      token: data['token'] as String,
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  /// Register new user — OTP sent to email
  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    await ApiClient.instance.post('/register.php', data: {
      'name': name,
      'email': email,
      'password': password,
      'phone': phone,
    });
  }

  /// Verify OTP sent to email after registration
  Future<LoginResult> verifyOtp({
    required String email,
    required String otp,
  }) async {
    final res = await ApiClient.instance.post('/verify_otp.php', data: {
      'email': email,
      'otp': otp,
    });
    final data = res.data as Map<String, dynamic>;
    return LoginResult(
      token: data['token'] as String,
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  /// Resend OTP — full registration data needed (stored in OTP payload)
  Future<void> resendOtp({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    await ApiClient.instance.post('/resend_otp.php', data: {
      'name':     name,
      'email':    email,
      'password': password,
      'phone':    phone,
    });
  }

  /// Forgot password step 1: email a 6-digit reset code
  Future<void> forgotPassword({required String email}) async {
    await ApiClient.instance.post('/forgot_password.php', data: {'email': email});
  }

  /// Forgot password step 2: reset code + new password
  Future<void> resetPassword({
    required String email,
    required String otp,
    required String password,
  }) async {
    await ApiClient.instance.post('/reset_password.php', data: {
      'email': email,
      'otp': otp,
      'password': password,
    });
  }

  /// Register FCM device token for push notifications
  Future<void> registerDevice(String fcmToken) async {
    await ApiClient.instance.post('/register_device.php', data: {
      'fcm_token': fcmToken,
      'platform': 'android',
    });
  }

  /// Unregister FCM device token on logout
  Future<void> unregisterDevice(String fcmToken) async {
    await ApiClient.instance.post('/unregister_device.php', data: {
      'fcm_token': fcmToken,
    });
  }
}
