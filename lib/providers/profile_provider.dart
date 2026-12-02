import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/profile_api.dart';
import '../models/user.dart';
import 'auth_provider.dart';

class ProfileState {
  final bool isSaving;
  final String? error;
  final String? successMessage;

  const ProfileState({
    this.isSaving = false,
    this.error,
    this.successMessage,
  });

  ProfileState copyWith({
    bool? isSaving,
    String? error,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) =>
      ProfileState(
        isSaving: isSaving ?? this.isSaving,
        error: clearError ? null : (error ?? this.error),
        successMessage:
            clearSuccess ? null : (successMessage ?? this.successMessage),
      );
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier(this._ref) : super(const ProfileState());

  final Ref _ref;

  Future<bool> updateProfile(UserModel updated) async {
    state = state.copyWith(isSaving: true, clearError: true, clearSuccess: true);
    try {
      final saved = await ProfileApi.instance.updateProfile(
        name: updated.name,
        gender: updated.gender,
        dob: updated.dob,
        birthLocation: updated.birthLocation,
      );
      // Refresh auth state so profile shows everywhere
      _ref.read(authProvider.notifier).updateUser(saved);
      state = state.copyWith(
        isSaving: false,
        successMessage: 'Profile updated successfully!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, error: e.toString());
      return false;
    }
  }

  Future<bool> changePassword(
      String currentPassword, String newPassword) async {
    state = state.copyWith(isSaving: true, clearError: true, clearSuccess: true);
    try {
      await ProfileApi.instance.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      state = state.copyWith(
        isSaving: false,
        successMessage: 'Password changed successfully!',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, error: e.toString());
      return false;
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }
}

final profileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileState>(
  (ref) => ProfileNotifier(ref),
);
