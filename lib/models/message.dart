class Message {
  final int id;
  final String text;
  final String sender;         // 'user' | 'astrologer' | 'system'
  final DateTime createdAt;
  final String? type;          // text | image | file | call
  final String? fileUrl;
  final String? fileName; // original name of a shared file / PDF
  final String? recordingUrl;    // R2 audio URL for voice calls
  final int recordingDuration;   // seconds
  final int recordingExpiresIn;  // days remaining (0 = expired/unavailable)
  final String recordingTime;    // when the call was recorded, e.g. "24 Dec, 02:41 AM – 02:42 AM"
  final bool isRead;           // user's message read by the astrologer

  const Message({
    required this.id,
    required this.text,
    required this.sender,
    required this.createdAt,
    this.type = 'text',
    this.fileUrl,
    this.fileName,
    this.recordingUrl,
    this.recordingDuration = 0,
    this.recordingExpiresIn = 0,
    this.recordingTime = '',
    this.isRead = false,
  });

  bool get isFromAstrologer => sender == 'astrologer';

  /// Server log lines ("Chat session started", "Audio call ended · 2 min ·
  /// ₹10", birth details) — shown centered, not as a chat bubble.
  bool get isSystem => sender == 'system';

  /// The server sends is_read as true/false; older rows may send 1/0.
  static bool _flag(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return false;
  }

  /// Files saved on the server come back as "/uploads/chat/x.jpg" (no host);
  /// Cloudflare R2 files are already full URLs.
  static String? _absUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return 'https://astrobhushan.com${url.startsWith('/') ? '' : '/'}$url';
  }

  factory Message.fromJson(Map<String, dynamic> json) => Message(
        id: int.tryParse(json['id'].toString()) ?? 0,
        text: json['message']?.toString() ?? '',
        sender: json['sender']?.toString() ?? 'user',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now(),
        type: json['type']?.toString(),
        fileUrl: _absUrl(json['file_url']?.toString()),
        fileName: json['attachment_name']?.toString(),
        recordingUrl: _absUrl(json['recording_url']?.toString()),
        recordingDuration: (json['recording_duration'] as num?)?.toInt() ?? 0,
        recordingExpiresIn: (json['recording_expires'] as num?)?.toInt() ?? 0,
        recordingTime: json['recording_time']?.toString() ?? '',
        isRead: _flag(json['is_read']),
      );
}
