/// Who created a chat message in the AI assistant.
enum MessageAuthor { user, assistant, system }

class AssistantMessage {
  AssistantMessage({
    required this.author,
    required this.text,
    DateTime? createdAt,
    this.isError = false,
    this.isSpoken = false,
  }) : createdAt = createdAt ?? DateTime.now();

  final MessageAuthor author;
  final String text;
  final DateTime createdAt;
  final bool isError;
  final bool isSpoken;

  AssistantMessage copyWith({bool? isSpoken}) => AssistantMessage(
        author: author,
        text: text,
        createdAt: createdAt,
        isError: isError,
        isSpoken: isSpoken ?? this.isSpoken,
      );
}
