class Message {
  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final List<Attachment>? attachments;
  final DateTime timestamp;

  Message({
    required this.id,
    required this.role,
    required this.content,
    this.attachments,
    required this.timestamp,
  });

  Message copyWith({String? content}) {
    return Message(
      id: id,
      role: role,
      content: content ?? this.content,
      attachments: attachments,
      timestamp: timestamp,
    );
  }
}

enum ChatState {
  idle,
  retrieving,
  visionProcessing,
  usingTool,
  generating,
  speaking,
}

enum AppMode {
  chat,
  search,
  rag,
  tool
}

class Attachment {
  final String id;
  final String name;
  final String type; // 'image' | 'document'
  final String? url; // local file path

  Attachment({
    required this.id,
    required this.name,
    required this.type,
    this.url,
  });
}

class ChatSession {
  final String id;
  final String title;
  final DateTime createdAt;

  ChatSession({
    required this.id,
    required this.title,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
        id: json['id'],
        title: json['title'],
        createdAt: DateTime.parse(json['createdAt']),
      );
}
