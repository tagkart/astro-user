class Message {
  final int id;
  final String text;
  final bool isFromAstrologer; // true = received (astrologer sent)
  final DateTime createdAt;
  final String? type; // text | image | file | system
  final String? fileUrl;
  final bool isRead; // true = admin/astrologer has read it

  const Message({
    required this.id,
    required this.text,
    required this.isFromAstrologer,
    required this.createdAt,
    this.type = 'text',
    this.fileUrl,
    this.isRead = false,
  });

  bool get isSystem => type == 'system';

  factory Message.fromJson(Map<String, dynamic> json) => Message(
        id: json['id'] as int,
        text: json['message'] as String? ?? '',
        isFromAstrologer: (json['sender'] as String? ?? 'user') == 'astrologer',
        createdAt: DateTime.parse(
            json['created_at'] as String? ?? DateTime.now().toIso8601String()),
        type: json['type'] as String?,
        fileUrl: json['file_url'] as String?,
        isRead: (json['is_read'] as int?) == 1 ||
            json['is_read'] == true,
      );

  Map<String, dynamic> toJson() => {
        'message': text,
        'sender': 'user',
        if (type != null) 'type': type,
      };
}
