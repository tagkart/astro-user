import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Set by History ("Call again" / "Chat again"). The Chat screen reads it once
/// it has loaded and opens the start-call or start-chat sheet straight away.
/// Values: 'call' | 'chat' | null.
final chatQuickActionProvider = StateProvider<String?>((_) => null);
