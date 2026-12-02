/// Value types for v0.2.0 shared memories: time letters, the 100-things list
/// and the aggregated timeline. The server decides locked/unlocked state, so
/// these models only describe what the RPCs actually returned.
library;

class TimeLetter {
  const TimeLetter({
    required this.id,
    required this.authorProfileId,
    required this.recipientProfileId,
    required this.deliverAt,
    required this.isMine,
    required this.sealed,
    required this.revision,
    this.title,
    this.body,
    this.openedAt,
  });

  final String id;
  final String authorProfileId;
  final String recipientProfileId;
  final String? title;
  final String? body;
  final DateTime deliverAt;
  final DateTime? openedAt;
  final bool isMine;
  final bool sealed;
  final int revision;

  bool get isOpened => openedAt != null;
  bool get canOpen => !sealed && !isOpened;

  factory TimeLetter.fromJson(Map<String, dynamic> json) {
    return TimeLetter(
      id: json['id'] as String,
      authorProfileId: json['author_profile_id'] as String,
      recipientProfileId: json['recipient_profile_id'] as String,
      title: json['title'] as String?,
      body: json['body'] as String?,
      deliverAt: DateTime.parse(json['deliver_at'] as String),
      openedAt: json['opened_at'] != null
          ? DateTime.parse(json['opened_at'] as String)
          : null,
      isMine: json['is_mine'] == true,
      sealed: json['sealed'] == true,
      revision: (json['revision'] as num?)?.toInt() ?? 1,
    );
  }
}

class TimeLetterSummary {
  const TimeLetterSummary({
    required this.sealedIncoming,
    required this.readyIncoming,
    required this.opened,
    required this.sealedMine,
  });

  final int sealedIncoming;
  final int readyIncoming;
  final int opened;
  final int sealedMine;

  int get total => sealedIncoming + readyIncoming + opened + sealedMine;

  factory TimeLetterSummary.fromJson(Map<String, dynamic> json) {
    int read(String key) => (json[key] as num?)?.toInt() ?? 0;
    return TimeLetterSummary(
      sealedIncoming: read('sealed_incoming'),
      readyIncoming: read('ready_incoming'),
      opened: read('opened'),
      sealedMine: read('sealed_mine'),
    );
  }
}

class BucketItem {
  const BucketItem({
    required this.id,
    required this.title,
    required this.createdBy,
    required this.sortIndex,
    required this.revision,
    this.note,
    this.completedAt,
    this.completedBy,
    this.photoPath,
  });

  final String id;
  final String title;
  final String? note;
  final DateTime? completedAt;
  final String? completedBy;
  final String? photoPath;
  final String createdBy;
  final int sortIndex;
  final int revision;

  bool get isCompleted => completedAt != null;

  factory BucketItem.fromJson(Map<String, dynamic> json) {
    return BucketItem(
      id: json['id'] as String,
      title: json['title'] as String,
      note: json['note'] as String?,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      completedBy: json['completed_by'] as String?,
      photoPath: json['photo_path'] as String?,
      createdBy: json['created_by'] as String,
      sortIndex: (json['sort_index'] as num?)?.toInt() ?? 0,
      revision: (json['revision'] as num?)?.toInt() ?? 1,
    );
  }
}

class BucketProgress {
  const BucketProgress({required this.total, required this.completed});

  final int total;
  final int completed;

  double get ratio => total == 0 ? 0 : completed / total;

  factory BucketProgress.fromJson(Map<String, dynamic> json) {
    return BucketProgress(
      total: (json['total'] as num?)?.toInt() ?? 0,
      completed: (json['completed'] as num?)?.toInt() ?? 0,
    );
  }
}

enum TimelineKind { note, event, anniversary, photo, wishCompleted, unknown }

TimelineKind timelineKindFromWire(String? value) {
  return switch (value) {
    'note' => TimelineKind.note,
    'event' => TimelineKind.event,
    'anniversary' => TimelineKind.anniversary,
    'photo' => TimelineKind.photo,
    'wish_completed' => TimelineKind.wishCompleted,
    _ => TimelineKind.unknown,
  };
}

class TimelineEntry {
  const TimelineEntry({
    required this.id,
    required this.kind,
    required this.occurredOn,
    required this.imageCount,
    required this.imagePaths,
    required this.refTable,
    this.title,
    this.subtitle,
    this.detail,
  });

  final String id;
  final TimelineKind kind;
  final DateTime occurredOn;
  final String? title;
  final String? subtitle;
  final String? detail;
  final int imageCount;
  final List<String> imagePaths;
  final String refTable;

  factory TimelineEntry.fromJson(Map<String, dynamic> json) {
    final rawPaths = json['image_paths'];
    return TimelineEntry(
      id: json['id'] as String,
      kind: timelineKindFromWire(json['kind'] as String?),
      occurredOn: DateTime.parse(json['occurred_on'] as String),
      title: json['title'] as String?,
      subtitle: json['subtitle'] as String?,
      detail: json['detail'] as String?,
      imageCount: (json['image_count'] as num?)?.toInt() ?? 0,
      imagePaths: rawPaths is List
          ? rawPaths.whereType<String>().toList(growable: false)
          : const <String>[],
      refTable: (json['ref_table'] as String?) ?? '',
    );
  }
}
