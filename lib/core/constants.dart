class AppConstants {
  /// How the astrologer is named on chat / call screens and the call banner.
  static const String astrologerShortName = 'Astro Bhushan Ji';

  /// Astrologer photo shipped with the app. Used when the admin has not set a
  /// profile photo. Put the image at assets/images/astrologer.jpg.
  static const String astrologerAsset = 'assets/images/astrologer.jpg';

  AppConstants._();

  // ── API ───────────────────────────────────────────────────────────────────
  static const String baseUrl = 'https://astrobhushan.com/api/user';

  // Page the hidden WebView loads to run the ZEGO web call engine
  static const String webCallPageUrl =
      'https://astrobhushan.com/app_call.html';

  // ── Polling intervals ─────────────────────────────────────────────────────
  static const Duration chatListPollInterval  = Duration(seconds: 10);
  static const Duration messagePollInterval   = Duration(seconds: 4);
  static const Duration incomingCallPollInterval = Duration(seconds: 4);

  // ── Secure storage keys ───────────────────────────────────────────────────
  static const String keyToken     = 'jwt_token';
  static const String keyUserId    = 'user_id';
  static const String keyUserName  = 'user_name';
  static const String keyUserEmail = 'user_email';
  static const String keyUserPhone = 'user_phone';
  static const String keyUserGender = 'user_gender';
  static const String keyUserDob = 'user_dob';
  static const String keyUserBirthLoc = 'user_birth_location';
  static const String keyUserCode = 'user_code';
  static const String keyFcmToken  = 'fcm_device_token';

  // ── FCM ───────────────────────────────────────────────────────────────────
  static const String fcmPlatform = 'android';

  // ── ZEGOCLOUD ─────────────────────────────────────────────────────────────
  static const int    zegoAppId   = 1296784952;
  static const String zegoAppSign =
      '7f7f13b197eb765a6ab68e2e9c984535c17f68f0550ae796dcc578b1338852a6';
  static const String zegoServerSecret =
      '5fe544a06761a089ef2491dfa2581e45';
}
