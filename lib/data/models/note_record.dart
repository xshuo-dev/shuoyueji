class NoteRecord {
  const NoteRecord({
    required this.id,
    required this.coupleSpaceId,
    required this.authorProfileId,
    required this.body,
    required this.authoredAt,
    required this.authorLocalDate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.imagePaths = const [],
  });

  final String id;
  final String coupleSpaceId;
  final String authorProfileId;
  final String body;
  final DateTime authoredAt;
  final String authorLocalDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final List<String> imagePaths;

  factory NoteRecord.fromJson(Map<String, dynamic> json) {
    return NoteRecord(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      authorProfileId: json['author_profile_id'] as String,
      body: json['body'] as String,
      authoredAt: DateTime.parse(json['authored_at'] as String),
      authorLocalDate: json['author_local_date'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
      imagePaths:
          (json['image_paths'] as List?)?.whereType<String>().toList() ??
          const [],
    );
  }

  /// Round-trips through [NoteRecord.fromJson]; used by the device-local
  /// snapshot cache only.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'couple_space_id': coupleSpaceId,
      'author_profile_id': authorProfileId,
      'body': body,
      'authored_at': authoredAt.toIso8601String(),
      'author_local_date': authorLocalDate,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'image_paths': imagePaths,
    };
  }
}
