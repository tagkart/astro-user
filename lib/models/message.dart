class Message {
  final int id;
  final String text;
  final bool isFromAstrologer; // true = received
  final DateTime createdAt;
  final String? type; // text | image | file
  final String? fileUrl;

  const Message({
    required this.id,
    required this.text,
    required this.isFromAstrologer,
    required this.createdAt,
    this.type = 'text',
    this.fileUrl,
  });

  factory Message.fromJson(Map<String, dynamic> json) => Message(
        id: json['id'] as int,
        text: json['message'] as String? ?? '',
        isFromAstrologer: (json['sender'] as String? ?? 'astrologer') ==
            'astrologer',
        createdAt: DateTime.parse(
            json['created_at'] as String? ?? DateTime.now().toIso8601String()),
        type: json['type'] as String?,
        fileUrl: json['file_url'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'message': text,
        'sender': 'user',
        if (type != null) 'type': type,
      };
}
