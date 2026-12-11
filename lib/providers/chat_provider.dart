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

  Timer? _sessionTimer;  // polls session state (waiting→active, billing)
  Timer? _msgTimer;      // polls new messages
  int _lastMessageId = 0;

  /// Call when chat screen opens
  Future<void> init() async {
    state = state.copyWith(isLoadingSession: true, clearError: true);
    try {
      final results = await Future.wait([
        ChatApi.instance.fetchSession(),
        ChatApi.instance.fetchMessages(),
      ]);
      final session = results[0] as ChatSession;
      final messages = results[1] as List<Message>;
      _lastMessageId = messages.isNotEmpty ? messages.last.id : 0;
      state = state.copyWith(
        session: session,
        messages: messages,
        isLoadingSession: false,
      );
      _startPolling(session);
    } catch (e) {
      state = state.copyWith(isLoadingSession: false, error: e.toString());
    }
  }

  void _startPolling(ChatSession session) {
    _stopPolling();
    // Always poll session for status updates
    _sessionTimer = Timer.periodic(
      AppConstants.messagePollInterval,
      (_) => _pollSession(),
    );
    // Poll messages only if session is active
    if (session.isActive) {
      _msgTimer = Timer.periodic(
        AppConstants.messagePollInterval,
        (_) => _pollMessages(),
      );
    }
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
      final wasWaiting = state.session.isWaiting;
      final wasActive = state.session.isActive;
      state = state.copyWith(session: session);

      // Waiting → Active: start message polling
      if ((wasWaiting || !wasActive) && session.isActive) {
        _msgTimer?.cancel();
        _msgTimer = Timer.periodic(
          AppConstants.messagePollInterval,
          (_) => _pollMessages(),
        );
      }
      // Active → ended
      if (wasActive && !session.isActive && !session.isWaiting) {
        _msgTimer?.cancel();
      }
    } catch (_) {}
  }

  Future<void> _pollMessages() async {
    try {
      final fresh = await ChatApi.instance
          .fetchMessages(lastId: _lastMessageId);
      if (fresh.isNotEmpty) {
        _lastMessageId = fresh.last.id;
        state =
            state.copyWith(messages: [...state.messages, ...fresh]);
      }
    } catch (_) {}
  }

  /// Start chat — normal or urgent
  Future<String?> startChat({bool urgent = false}) async {
    state = state.copyWith(isStarting: true, clearError: true);
    final err = await ChatApi.instance.startChat(urgent: urgent);
    if (err != null) {
      state = state.copyWith(isStarting: false, error: err);
      return err;
    }
    // Refresh session immediately
    final session = await ChatApi.instance.fetchSession();
    state = state.copyWith(session: session, isStarting: false);
    _startPolling(session);
    return null;
  }

  /// Cancel a pending chat request (user is waiting, admin hasn't accepted yet)
  Future<void> cancelRequest() async {
    state = state.copyWith(isStopping: true);
    try {
      await ChatApi.instance.cancelRequest();
    } catch (_) {}
    final session = await ChatApi.instance.fetchSession();
    state = state.copyWith(session: session, isStopping: false);
    _stopPolling();
  }

  /// Stop chat
  Future<void> stopChat() async {
    state = state.copyWith(isStopping: true);
    try {
      await ChatApi.instance.stopChat();
    } catch (_) {}
    final session = await ChatApi.instance.fetchSession();
    state = state.copyWith(session: session, isStopping: false);
    _stopPolling();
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
