import '../models/user.dart';
import 'api_client.dart';

class ProfileApi {
  ProfileApi._();
  static final ProfileApi instance = ProfileApi._();

  /// Update profile — name, gender, dob, birth location
  /// (email/phone locked server-side)
  Future<UserModel> updateProfile({
    required String name,
    String? gender,
    DateTime? dob,
    String? birthLocation,
  }) async {
    final res = await ApiClient.instance.put('/update_profile.php', data: {
      'name': name,
      if (gender != null) 'gender': gender,
      if (dob != null)
        'dob':
            '${dob.year}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}',
      if (birthLocation != null && birthLocation.trim().isNotEmpty)
        'birth_location': birthLocation.trim(),
    });
    return UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
  }

  /// Change password — requires current password
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await ApiClient.instance.post('/change_password.php', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
  }

  /// Fetch a policy/content page (privacy, terms, refund, about)
  Future<String> fetchPageContent(String slug) async {
    final res = await ApiClient.instance.get('/page.php', queryParameters: {
      'slug': slug,
    });
    return res.data['content'] as String? ?? '';
  }
}
