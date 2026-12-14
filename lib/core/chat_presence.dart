/// Is the chat on the user's screen right now? Sent with the message polls
/// (viewing=1) so the server sends no push for messages the user is reading.
class ChatPresence {
  ChatPresence._();
  static bool screenOpen = false; // ChatScreen mounted
  static bool appResumed = true;  // app in the foreground
  static bool get viewing => screenOpen && appResumed;
}