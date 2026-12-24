import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/chat_api.dart';
import '../core/constants.dart';
import '../models/chat_session.dart';
import '../models/message.dart';

// ── State ─────────────────────────────────────────────────────────────────────
class ChatState {
  final ChatSession session;
  final List<Message> messages;
  final bool isLoadingSession;
  final bool isSending;
  final bool isStarting;   // startChat in progress
  final bool isStopping;  // stopChat in progress
  final String? error;

  const ChatState({
    this.session = const ChatSession(),
    this.messages = const [],
    this.isLoadingSession = false,
    this.isSending = false,
    this.isStarting = false,
    this.isStopping = false,
    this.error,
  });

  ChatState copyWith({
    ChatSession? session,
    List<Message>? messages,
    bool? isLoadingSession,
    bool? isSending,
    bool? isStarting,
    bool? isStopping,
    String? error,
    bool clearError = false,
  }) =>
      ChatState(
        session: session ?? this.session,
        messages: messages ?? this.messages,
        isLoadingSession: isLoadingSession ?? this.isLoadingSession,
        isSending: isSending ?? this.isSending,
        isStarting: isStarting ?? this.isStarting,
        isStopping: isStopping ?? this.isStopping,
        error: clearError ? null : (error ?? this.error),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────
class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier() : super(const ChatState());

  /// Birth details were just saved: no need to ask again
  void markBirthSaved() {
    state = state.copyWith(session: state.session.withBirthDetails());
  }

  /// Clear chat (user side only). Returns true when cleared.
  Future<bool> clearChat() async {
    try {
      await ChatApi.instance.clearChat();
      state = state.copyWith(messages: const []);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  Timer? _sessionTimer;  // polls session state (waiting→active, billing)
  Timer? _msgTimer;      // polls new messages
  int _lastMessageId = 0;

  /// Call when chat screen opens.
  /// Session (rates, wallet, online) and messages load separately, so a
  /// problem with one never hides the other.
  Future<void> init() async {
    // The full-screen spinner is only for the very first load. Re-opening the
    // chat keeps what is already on screen and refreshes it quietly.
    state = state.copyWith(
        isLoadingSession: state.messages.isEmpty, clearError: true);
    String? err;
    try {
      final session = await ChatApi.instance.fetchSession();
      if (session != state.session) state = state.copyWith(session: session);
    } catch (e) {
      err = e.toString();
    }
    try {
      final messages = await ChatApi.instance.fetchMessages();
      _lastMessageId = messages.isNotEmpty ? messages.last.id : 0;
      if (!_sameMessages(state.messages, messages)) {
        state = state.copyWith(messages: messages);
      }
    } catch (e) {
      err ??= e.toString();
    }
    state = state.copyWith(isLoadingSession: false, error: err);
    _startPolling();
  }

  /// Same list as before? Then the screen does not need to rebuild.
  static bool _sameMessages(List<Message> a, List<Message> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].isRead != b[i].isRead ||
          (a[i].recordingUrl != null) != (b[i].recordingUrl != null)) {
        return false;
      }
    }
    return true;
  }

  /// Refresh now (e.g. back from a call: new wallet balance + call log line)
  Future<void> refresh() async {
    await _pollSession();
    await _pollMessages();
  }

  /// Session every 4 s: online status, rates, wallet, waiting → active and
  /// (while a chat is live) the billing heartbeat.
  /// Messages every 4 s: astrologer replies, read ticks, system log lines.
  void _startPolling() {
    _stopPolling();
    _sessionTimer = Timer.periodic(
      AppConstants.messagePollInterval,
      (_) => _pollSession(),
    );
    _msgTimer = Timer.periodic(
      AppConstants.messagePollInterval,
      (_) => _pollMessages(),
    );
  }

  void _stopPolling() {
    _sessionTimer?.cancel();
    _msgTimer?.cancel();
    _sessionTimer = null;
    _msgTimer = null;
  }

  Future<void> _pollSession() async {
    try {
      final session = await ChatApi.instance.fetchSession();
      final wasLive = state.session.isActive || state.session.isWaiting;
      // Only rebuild the screen when something really changed
      if (session != state.session) state = state.copyWith(session: session);
      // Waiting → active, or the chat just ended: pull the
      // "Chat session started / ended" line right away
      // (The message timer already polls every 4 s: no second poll while active.)
      if (wasLive != (session.isActive || session.isWaiting)) {
        await _pollMessages();
      }
    } catch (_) {}
  }

  bool _fetchingMsgs = false;

  Future<void> _pollMessages() async {
    if (_fetchingMsgs) return;
    _fetchingMsgs = true;
    try {
      final fresh = await ChatApi.instance
          .fetchMessages(lastId: _lastMessageId);
      final byId = {for (final m in state.messages) m.id: m};
      final add = <Message>[];
      final upgraded = <int, Message>{};
      for (final m in fresh) {
        final old = byId[m.id];
        if (old == null) {
          add.add(m);
        } else if (old.recordingUrl == null && m.recordingUrl != null) {
          // The call recording arrived after the call line was shown: update it
          upgraded[m.id] = m;
        }
      }
      if (add.isNotEmpty || upgraded.isNotEmpty) {
        if (add.isNotEmpty) {
          _lastMessageId = add.map((m) => m.id).reduce((a, b) => a > b ? a : b);
        }
        final merged = [
          for (final m in state.messages) upgraded[m.id] ?? m,
          ...add,
        ];
        state = state.copyWith(messages: merged);
      }
    } catch (_) {
    } finally {
      _fetchingMsgs = false;
    }
  }

  /// Start chat — normal or urgent
  Future<String?> startChat({bool urgent = false}) async {
    state = state.copyWith(isStarting: true, clearError: true);
    final err = await ChatApi.instance.startChat(urgent: urgent);
    if (err != null) {
      state = state.copyWith(isStarting: false, error: err);
      return err;
    }
    // Refresh now: waiting (admin ringing) or active
    try {
      final session = await ChatApi.instance.fetchSession();
      state = state.copyWith(session: session);
    } catch (_) {}
    state = state.copyWith(isStarting: false);
    await _pollMessages();
    _startPolling();
    return null;
  }

  /// Cancel a pending chat request (user is waiting, admin hasn't accepted
  /// yet). The server stops the ring on the admin phone.
  Future<void> cancelRequest() async {
    state = state.copyWith(isStopping: true);
    try {
      await ChatApi.instance.cancelRequest();
    } catch (_) {}
    await _afterStop();
  }

  /// Stop chat (charges the last seconds on the server)
  Future<void> stopChat() async {
    state = state.copyWith(isStopping: true);
    try {
      await ChatApi.instance.stopChat();
    } catch (_) {}
    await _afterStop();
  }

  /// Keep polling after a stop: online status / wallet stay up to date and
  /// the "Chat session ended" line appears.
  Future<void> _afterStop() async {
    try {
      final session = await ChatApi.instance.fetchSession();
      state = state.copyWith(session: session);
    } catch (_) {}
    state = state.copyWith(isStopping: false);
    await _pollMessages();
    if (_sessionTimer == null) _startPolling();
  }

  /// Send text
  Future<bool> sendText(String text) async {
    if (text.trim().isEmpty) return false;
    state = state.copyWith(isSending: true);
    try {
      await ChatApi.instance.sendText(text.trim());
      await _pollMessages();
      state = state.copyWith(isSending: false);
      return true;
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      return false;
    }
  }

  /// Send image
  Future<void> sendImage(File file) async {
    state = state.copyWith(isSending: true);
    try {
      await ChatApi.instance.sendImage(file);
      await _pollMessages();
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      state = state.copyWith(isSending: false);
    }
  }

  /// Send file/pdf
  Future<void> sendFile(File file) async {
    state = state.copyWith(isSending: true);
    try {
      await ChatApi.instance.sendFile(file);
      await _pollMessages();
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      state = state.copyWith(isSending: false);
    }
  }

  void clearError() => state = state.copyWith(clearError: true);

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

final chatProvider =
    StateNotifierProvider<ChatNotifier, ChatState>((_) => ChatNotifier());
