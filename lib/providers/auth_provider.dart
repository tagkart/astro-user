import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/auth_api.dart';
import '../core/constants.dart';
import '../models/user.dart';

// ── Auth state ────────────────────────────────────────────────────────────────
class AuthState {
  final UserModel? user;
  final String? token;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.user,
    this.token,
    this.isLoading = false,
    this.error,
  });

  bool get isAuthenticated => token != null && user != null;

  AuthState copyWith({
    UserModel? user,
    String? token,
    bool? isLoading,
    String? error,
    bool clearError = false,
    bool clearAuth = false,
  }) =>
      AuthState(
        user: clearAuth ? null : (user ?? this.user),
        token: clearAuth ? null : (token ?? this.token),
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    _restoreSession();
  }

  final _storage = const FlutterSecureStorage();

  Future<void> _restoreSession() async {
    final token = await _storage.read(key: AppConstants.keyToken);
    if (token == null) return;

    final id    = await _storage.read(key: AppConstants.keyUserId);
    final name  = await _storage.read(key: AppConstants.keyUserName);
    final email = await _storage.read(key: AppConstants.keyUserEmail);
    final phone = await _storage.read(key: AppConstants.keyUserPhone);
    final gender = await _storage.read(key: AppConstants.keyUserGender);
    final dobStr = await _storage.read(key: AppConstants.keyUserDob);
    final birthLoc =
        await _storage.read(key: AppConstants.keyUserBirthLoc);

    if (id != null && name != null && email != null) {
      state = state.copyWith(
        token: token,
        user: UserModel(
          id: int.parse(id),
          userCode: await _storage.read(key: AppConstants.keyUserCode) ?? '',
          name: name,
          email: email,
          phone: phone,
          gender: gender,
          dob: dobStr != null ? DateTime.tryParse(dobStr) : null,
          birthLocation: birthLoc,
        ),
      );
    }
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await AuthApi.instance.login(
        email: email,
        password: password,
      );
      await _saveSession(result.token, result.user);
      state = state.copyWith(
        token: result.token,
        user: result.user,
        isLoading: false,
      );
      await _registerFcmToken();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<void> onRegistered(String token, UserModel user) async {
    await _saveSession(token, user);
    state = state.copyWith(
      token: token,
      user: user,
      isLoading: false,
    );
    await _registerFcmToken();
  }

  /// Update the cached user after profile edit
  Future<void> updateUser(UserModel user) async {
    await _storage.write(key: AppConstants.keyUserName, value: user.name);
    if (user.phone != null) {
      await _storage.write(
          key: AppConstants.keyUserPhone, value: user.phone!);
    }
    await _storage.write(
        key: AppConstants.keyUserGender, value: user.gender ?? '');
    await _storage.write(
        key: AppConstants.keyUserDob,
        value: user.dob?.toIso8601String() ?? '');
    await _storage.write(key: AppConstants.keyUserBirthLoc,
        value: user.birthLocation ?? '');
    state = state.copyWith(user: user);
  }

  Future<void> logout() async {
    await _unregisterFcmToken();
    await _storage.deleteAll();
    state = const AuthState();
  }

  Future<void> clearError() async {
    state = state.copyWith(clearError: true);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Future<void> _saveSession(String token, UserModel user) async {
    await _storage.write(key: AppConstants.keyToken, value: token);
    await _storage.write(key: AppConstants.keyUserId, value: user.id.toString());
    await _storage.write(key: AppConstants.keyUserCode, value: user.userCode);
    await _storage.write(key: AppConstants.keyUserName, value: user.name);
    await _storage.write(key: AppConstants.keyUserEmail, value: user.email);
    if (user.phone != null) {
      await _storage.write(
          key: AppConstants.keyUserPhone, value: user.phone!);
    }
    await _storage.write(
        key: AppConstants.keyUserGender, value: user.gender ?? '');
    await _storage.write(
        key: AppConstants.keyUserDob,
        value: user.dob?.toIso8601String() ?? '');
    await _storage.write(
        key: AppConstants.keyUserBirthLoc,
        value: user.birthLocation ?? '');
  }

  Future<void> _registerFcmToken() async {
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null) {
        await AuthApi.instance.registerDevice(fcmToken);
        await _storage.write(key: AppConstants.keyFcmToken, value: fcmToken);
      }
    } catch (_) {}
  }

  Future<void> _unregisterFcmToken() async {
    try {
      final fcmToken =
          await _storage.read(key: AppConstants.keyFcmToken) ??
              await FirebaseMessaging.instance.getToken();
      if (fcmToken != null) {
        await AuthApi.instance.unregisterDevice(fcmToken);
      }
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  Future<void> onFcmTokenRefresh(String newToken) async {
    if (!state.isAuthenticated) return;
    try {
      await AuthApi.instance.registerDevice(newToken);
      await _storage.write(key: AppConstants.keyFcmToken, value: newToken);
    } catch (_) {}
  }
}

// ── Providers ─────────────────────────────────────────────────────────────────
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (_) => AuthNotifier(),
);

final isAuthenticatedProvider = Provider<bool>(
  (ref) => ref.watch(authProvider).isAuthenticated,
);
