/// Holds the pending registration data between Signup → OTP screens.
/// The OTP payload on the server stores this data; resend needs it again.
class PendingRegistration {
  static String name     = '';
  static String email    = '';
  static String password = '';
  static String phone    = '';

  static void set({
    required String name,
    required String email,
    required String password,
    required String phone,
  }) {
    PendingRegistration.name     = name;
    PendingRegistration.email    = email;
    PendingRegistration.password = password;
    PendingRegistration.phone    = phone;
  }

  static void clear() {
    name = email = password = phone = '';
  }
}
