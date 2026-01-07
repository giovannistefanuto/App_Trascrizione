class TranscriptionNote {
  final String id;
  final String title;
  final String content;
  final DateTime date;
  final List<String> tags;

  TranscriptionNote({
    required this.id,
    required this.title,
    required this.content,
    required this.date,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'date': date.toIso8601String(),
      'tags': tags,
    };
  }

  factory TranscriptionNote.fromJson(Map<String, dynamic> json) {
    return TranscriptionNote(
      id: json['id'],
      title: json['title'],
      content: json['content'],
      date: DateTime.parse(json['date']),
      tags: (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}
