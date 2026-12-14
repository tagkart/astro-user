import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import 'chat_presence.dart';
import 'constants.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// Background handler — MUST be top-level function
// ═══════════════════════════════════════════════════════════════════════════════
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Auth gate — if user not logged in, drop silently
  const storage = FlutterSecureStorage();
  final token = await storage.read(key: AppConstants.keyToken);
  if (token == null) return;

  final type = message.data['type'] as String?;

  switch (type) {
    case 'new_message':
    case 'chat_accepted':
    case 'call_request':
    case 'call_accepted':
    case 'call_ended':
    case 'appointment_confirmed':
    case 'appointment_cancelled':
    case 'wallet_credited':
    case 'availability_changed':
      // Background data messages — Flutter local notification will be shown
      // by the foreground listener once app comes back; for background we rely
      // on FCM server-sent notification payload to show the system notification.
      break;
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// FCM Service — user-side notification handling
// ═══════════════════════════════════════════════════════════════════════════════
class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging          = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  // ── Notification channels ─────────────────────────────────────────────────
  static const _chatChannel = AndroidNotificationChannel(
    'chat_messages',
    'Chat Messages',
    description: 'New messages from Astro Bhushan',
    importance:  Importance.high,
    playSound:   true,
  );

  static const _callChannel = AndroidNotificationChannel(
    'call_requests',
    'Call Notifications',
    description: 'Incoming call and call status notifications',
    importance:  Importance.max,
    playSound:   true,
  );

  static const _appointmentChannel = AndroidNotificationChannel(
    'appointments',
    'Appointments',
    description: 'Appointment confirmation and reminders',
    importance:  Importance.high,
    playSound:   true,
  );

  static const _generalChannel = AndroidNotificationChannel(
    'general',
    'General',
    description: 'General notifications from Astro Bhushan',
    importance:  Importance.defaultImportance,
    playSound:   true,
  );

  // ── Init ──────────────────────────────────────────────────────────────────
  Future<void> init(WidgetRef ref) async {
    // 1. Request permission
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    // 2. Suppress FCM-generated foreground notification (we show our own)
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );

    // 3. Create notification channels (Android 8+)
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    for (final ch in [_chatChannel, _callChannel, _appointmentChannel, _generalChannel]) {
      await androidPlugin?.createNotificationChannel(ch);
    }

    // 4. Init local notifications plugin
    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_om'),
      ),
    );

    // 5. Background handler
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground message handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification tap (background → foreground)
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. Terminated state launch — message that opened the app
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial, ref);

    // 9. Token refresh
    _messaging.onTokenRefresh.listen(
        (t) => ref.read(authProvider.notifier).onFcmTokenRefresh(t));
  }

  // ── Message dispatch ───────────────────────────────────────────────────────
  void _handle(RemoteMessage message, WidgetRef ref) {
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) return;

    final type  = message.data['type'] as String?;
    final title = message.notification?.title ?? message.data['title'] as String?;
    final body  = message.notification?.body  ?? message.data['body']  as String?;

    switch (type) {

      // ── New message in chat ─────────────────────────────────────────────
      case 'new_message':
        // Refresh chat messages in background
        try {
          ref.read(chatProvider.notifier).init();
        } catch (_) {}
        // Reading the chat right now: no notification
        if (ChatPresence.viewing) break;
        // 1st and 2nd message: their own notification; from the 3rd on one
        // notification is updated ('+3 new messages', '+4 ...')
        final seq = int.tryParse(message.data['unread_count']?.toString() ?? '') ?? 1;
        _showNotification(
          id:        seq <= 2 ? 1000 + seq : 1003,
          title:     title ?? 'New Message',
          body:      body  ?? 'Astro Bhushan sent you a message',
          channelId: _chatChannel.id,
          channelName: _chatChannel.name,
        );

      // ── Chat accepted by admin ──────────────────────────────────────────
      case 'chat_accepted':
        try {
          ref.read(chatProvider.notifier).init();
        } catch (_) {}
        _showNotification(
          id:        11,
          title:     title ?? '✅ Chat Started',
          body:      body  ?? 'Astro Bhushan accepted your chat request.',
          channelId: _chatChannel.id,
          channelName: _chatChannel.name,
        );

      // ── Incoming call from admin ────────────────────────────────────────
      case 'call_request':
        _showNotification(
          id:        20,
          title:     title ?? '📞 Incoming Call',
          body:      body  ?? 'Astro Bhushan is calling you.',
          channelId: _callChannel.id,
          channelName: _callChannel.name,
        );

      // ── Call accepted / connected ───────────────────────────────────────
      case 'call_accepted':
        _showNotification(
          id:        21,
          title:     title ?? '✅ Call Connected',
          body:      body  ?? 'Your call with Astro Bhushan is connected.',
          channelId: _callChannel.id,
          channelName: _callChannel.name,
        );

      // ── Call ended ──────────────────────────────────────────────────────
      case 'call_ended':
        _cancelNotification(20);
        _showNotification(
          id:        22,
          title:     title ?? 'Call Ended',
          body:      body  ?? 'Your consultation call has ended.',
          channelId: _callChannel.id,
          channelName: _callChannel.name,
        );

      // ── Appointment confirmed ───────────────────────────────────────────
      case 'appointment_confirmed':
        _showNotification(
          id:        30,
          title:     title ?? '🎉 Appointment Confirmed',
          body:      body  ?? 'Your appointment has been confirmed. Check your email for the Google Meet link.',
          channelId: _appointmentChannel.id,
          channelName: _appointmentChannel.name,
        );

      // ── Appointment cancelled ───────────────────────────────────────────
      case 'appointment_cancelled':
        _showNotification(
          id:        31,
          title:     title ?? 'Appointment Cancelled',
          body:      body  ?? 'Your appointment has been cancelled.',
          channelId: _appointmentChannel.id,
          channelName: _appointmentChannel.name,
        );

      // ── Wallet credited (recharge confirmed) ───────────────────────────
      case 'wallet_credited':
        _showNotification(
          id:        40,
          title:     title ?? '💰 Wallet Recharged',
          body:      body  ?? 'Your wallet has been credited. You can now start a consultation.',
          channelId: _generalChannel.id,
          channelName: _generalChannel.name,
        );

      // ── Astrologer availability changed ────────────────────────────────
      case 'availability_changed':
        final online = message.data['online'] == 'true';
        if (!online) break; // no 'astrologer offline' notification
        _showNotification(
          id:        50,
          title:     title ?? (online ? '🟢 Astro Bhushan is Online' : '🔴 Astro Bhushan is Offline'),
          body:      body  ?? (online
              ? 'Available for consultations now!'
              : 'Astro Bhushan is currently offline.'),
          channelId: _generalChannel.id,
          channelName: _generalChannel.name,
        );

      default:
        // Generic notification — show if title/body present
        if (title != null) {
          _showNotification(
            id:        99,
            title:     title,
            body:      body ?? '',
            channelId: _generalChannel.id,
            channelName: _generalChannel.name,
          );
        }
    }
  }

  // ── Local notification helper ─────────────────────────────────────────────
  void _showNotification({
    required int    id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
  }) {
    _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.high,
          priority:   Priority.high,
          icon:       'ic_stat_om',
          color:      const Color(0xFF8B0D1A),
          largeIcon:  const DrawableResourceAndroidBitmap('ic_notif_large'),
        ),
      ),
    );
  }

  void _cancelNotification(int id) {
    _localNotifications.cancel(id);
  }
}
