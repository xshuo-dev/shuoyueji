/// Value types for v0.3.0 long-term experience: the annual report, upcoming
/// festivals and the user-initiated memory export bundle.
library;

class ReportAnniversary {
  const ReportAnniversary({
    required this.type,
    required this.title,
    required this.date,
  });

  final String type;
  final String title;
  final DateTime date;

  factory ReportAnniversary.fromJson(Map<String, dynamic> json) {
    return ReportAnniversary(
      type: (json['type'] as String?) ?? 'custom',
      title: (json['title'] as String?) ?? '',
      date: DateTime.parse(json['date'] as String),
    );
  }
}

/// Every number here comes from the database aggregation; the UI must not add
/// invented statistics on top.
class AnnualReportData {
  const AnnualReportData({
    required this.year,
    required this.notesCount,
    required this.notesCharacters,
    required this.photosCount,
    required this.eventsCount,
    required this.datePlansCount,
    required this.completedWishesCount,
    required this.openWishesCount,
    required this.lettersWrittenCount,
    required this.openedLettersCount,
    required this.anniversaries,
    required this.months,
    required this.recentCompletedWishes,
    this.latestNote,
    this.firstRecordDate,
    this.daysTogether,
  });

  final int year;
  final int notesCount;
  final int notesCharacters;
  final int photosCount;
  final int eventsCount;
  final int datePlansCount;
  final int completedWishesCount;
  final int openWishesCount;
  final int lettersWrittenCount;
  final int openedLettersCount;
  final List<ReportAnniversary> anniversaries;
  final Map<int, int> months;
  final List<String> recentCompletedWishes;
  final String? latestNote;
  final DateTime? firstRecordDate;
  final int? daysTogether;

  int get totalMemories =>
      notesCount + photosCount + eventsCount + completedWishesCount;

  int get mostActiveMonth {
    if (months.isEmpty) return 0;
    var bestMonth = months.keys.first;
    var bestCount = months[bestMonth] ?? 0;
    for (final entry in months.entries) {
      if (entry.value > bestCount) {
        bestMonth = entry.key;
        bestCount = entry.value;
      }
    }
    return bestMonth;
  }

  factory AnnualReportData.fromJson(Map<String, dynamic> json) {
    int readInt(String key) => (json[key] as num?)?.toInt() ?? 0;
    final rawMonths = json['months'];
    final months = <int, int>{};
    if (rawMonths is Map) {
      rawMonths.forEach((key, value) {
        final month = int.tryParse('$key');
        if (month != null && value is num) months[month] = value.toInt();
      });
    }
    final rawAnniversaries = json['anniversaries'];
    final rawWishes = json['recent_completed_wishes'];
    return AnnualReportData(
      year: readInt('year'),
      notesCount: readInt('notes_count'),
      notesCharacters: readInt('notes_characters'),
      photosCount: readInt('photos_count'),
      eventsCount: readInt('events_count'),
      datePlansCount: readInt('date_plans_count'),
      completedWishesCount: readInt('completed_wishes_count'),
      openWishesCount: readInt('open_wishes_count'),
      lettersWrittenCount: readInt('letters_written_count'),
      openedLettersCount: readInt('opened_letters_count'),
      anniversaries: rawAnniversaries is List
          ? rawAnniversaries
                .whereType<Map<String, dynamic>>()
                .map(ReportAnniversary.fromJson)
                .toList(growable: false)
          : const <ReportAnniversary>[],
      months: months,
      recentCompletedWishes: rawWishes is List
          ? rawWishes.whereType<String>().toList(growable: false)
          : const <String>[],
      latestNote: json['latest_note'] as String?,
      firstRecordDate: json['first_record_date'] != null
          ? DateTime.parse(json['first_record_date'] as String)
          : null,
      daysTogether: (json['days_together'] as num?)?.toInt(),
    );
  }
}

enum FestivalSource { anniversary, birthday, festival, unknown }

FestivalSource festivalSourceFromWire(String? value) {
  return switch (value) {
    'anniversary' => FestivalSource.anniversary,
    'birthday' => FestivalSource.birthday,
    'festival' => FestivalSource.festival,
    _ => FestivalSource.unknown,
  };
}

class CoupleFestival {
  const CoupleFestival({
    required this.title,
    required this.date,
    required this.source,
    required this.daysUntil,
    this.refId,
  });

  final String title;
  final DateTime date;
  final FestivalSource source;
  final int daysUntil;
  final String? refId;

  factory CoupleFestival.fromJson(Map<String, dynamic> json) {
    return CoupleFestival(
      title: (json['title'] as String?) ?? '',
      date: DateTime.parse(json['date'] as String),
      source: festivalSourceFromWire(json['source'] as String?),
      daysUntil: (json['days_until'] as num?)?.toInt() ?? 0,
      refId: json['ref_id'] as String?,
    );
  }
}

/// The server-rendered export manifest. `payload` is kept as a raw map so the
/// file writer can include exactly what the server signed with its checksum.
class MemoryExportBundle {
  const MemoryExportBundle({
    required this.schemaVersion,
    required this.generatedAt,
    required this.checksumSha256,
    required this.payload,
  });

  final String schemaVersion;
  final DateTime generatedAt;
  final String checksumSha256;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toFileJson() => {
    'schema_version': schemaVersion,
    'generated_at': generatedAt.toIso8601String(),
    'checksum_sha256': checksumSha256,
    'payload': payload,
  };

  factory MemoryExportBundle.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return MemoryExportBundle(
      schemaVersion: (json['schema_version'] as String?) ?? 'unknown',
      generatedAt: DateTime.parse(json['generated_at'] as String),
      checksumSha256: (json['checksum_sha256'] as String?) ?? '',
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const <String, dynamic>{},
    );
  }
}
