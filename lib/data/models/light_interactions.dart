/// Value types for the v0.1.7 light interactions.
///
/// The server decides what a member may see (private moods, locked answers),
/// so these models only describe what the RPC actually returned; parsing never
/// synthesises a partner value that the server withheld.
library;

enum CoupleMoodVisibility { private, shared }

enum CoupleMoodKey {
  happy,
  calm,
  tired,
  sad,
  missing,
  excited,
  grateful,
  quiet;

  static CoupleMoodKey? fromWire(String? value) {
    if (value == null) return null;
    for (final key in CoupleMoodKey.values) {
      if (key.name == value) return key;
    }
    return null;
  }
}

class CoupleMood {
  const CoupleMood({
    required this.id,
    required this.coupleSpaceId,
    required this.authorProfileId,
    required this.moodDate,
    required this.moodKey,
    required this.visibility,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String coupleSpaceId;
  final String authorProfileId;
  final DateTime moodDate;
  final CoupleMoodKey moodKey;
  final CoupleMoodVisibility visibility;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPrivate => visibility == CoupleMoodVisibility.private;

  factory CoupleMood.fromJson(Map<String, dynamic> json) {
    return CoupleMood(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      authorProfileId: json['author_profile_id'] as String,
      moodDate: DateTime.parse(json['mood_date'] as String),
      moodKey:
          CoupleMoodKey.fromWire(json['mood_key'] as String?) ??
          CoupleMoodKey.calm,
      visibility: json['visibility'] == 'private'
          ? CoupleMoodVisibility.private
          : CoupleMoodVisibility.shared,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class CoupleMiss {
  const CoupleMiss({
    required this.id,
    required this.coupleSpaceId,
    required this.senderProfileId,
    required this.recipientProfileId,
    this.note,
    required this.createdAt,
    this.seenAt,
  });

  final String id;
  final String coupleSpaceId;
  final String senderProfileId;
  final String recipientProfileId;
  final String? note;
  final DateTime createdAt;
  final DateTime? seenAt;

  bool get isSeen => seenAt != null;

  factory CoupleMiss.fromJson(Map<String, dynamic> json) {
    return CoupleMiss(
      id: json['id'] as String,
      coupleSpaceId: json['couple_space_id'] as String,
      senderProfileId: json['sender_profile_id'] as String,
      recipientProfileId: json['recipient_profile_id'] as String,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      seenAt: json['seen_at'] != null
          ? DateTime.parse(json['seen_at'] as String)
          : null,
    );
  }
}

class DailyQuestion {
  const DailyQuestion({
    required this.questionDate,
    required this.questionId,
    required this.prompt,
    this.myAnswer,
    this.partnerAnswer,
    required this.unlocked,
    required this.answeredCount,
    this.serverToday,
    this.isToday,
    this.canAnswer,
    this.canEdit,
    this.spaceReady,
    this.hasQuestion = true,
    this.commentCount = 0,
    this.hasComments = false,
  });

  final DateTime questionDate;
  final String questionId;
  final String prompt;
  final String? myAnswer;
  final String? partnerAnswer;
  final bool unlocked;
  final int answeredCount;

  /// The server's own "today" (Asia/Shanghai). The client must use this instead
  /// of the device clock, otherwise a device in another timezone reads and
  /// writes different days than the ones the database resolved.
  final DateTime? serverToday;

  /// True when [questionDate] equals [serverToday].
  final bool? isToday;

  /// Server-computed: the day is still open for answering. Today and yesterday
  /// stay open as before; older days open only when the partner already wrote
  /// and I have not (late answer / 补写).
  final bool? canAnswer;

  /// Server-computed: I already answered this day, so I may edit my own answer
  /// (including after the couple unlocked). This never grants access to the
  /// partner's answer.
  final bool? canEdit;

  /// Server-computed: the couple space currently has exactly two active
  /// members, so answers can unlock. False for 3+ members or a departed partner.
  final bool? spaceReady;

  /// False for a historical date that never had an original question row.
  /// No question is generated for such dates; the UI must show an empty state.
  final bool hasQuestion;

  final int commentCount;
  final bool hasComments;

  bool get hasAnswered => myAnswer != null;

  /// True when the partner has already written but I have not — derived from
  /// `answered_count` so the server never exposes an un-unlocked answer body.
  bool get partnerAnswered => !hasAnswered && answeredCount > 0;

  /// `yyyy-MM-dd` key handed to date-based RPCs.
  String get dateKey => lightInteractionDateKey(questionDate);

  factory DailyQuestion.fromJson(Map<String, dynamic> json) {
    final hasQuestion = json['has_question'] != false;
    return DailyQuestion(
      questionDate: DateTime.parse(json['question_date'] as String),
      hasQuestion: hasQuestion,
      questionId: json['question_id'] as String? ?? '',
      prompt: json['prompt'] as String? ?? '',
      myAnswer: json['my_answer'] as String?,
      partnerAnswer: json['partner_answer'] as String?,
      unlocked: json['unlocked'] == true,
      answeredCount: (json['answered_count'] as num?)?.toInt() ?? 0,
      serverToday: _parseDate(json['server_today']),
      isToday: json['is_today'] is bool ? json['is_today'] as bool : null,
      canAnswer:
          json['can_answer'] is bool ? json['can_answer'] as bool : null,
      canEdit: json['can_edit'] is bool ? json['can_edit'] as bool : null,
      spaceReady:
          json['space_ready'] is bool ? json['space_ready'] as bool : null,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      hasComments: json['has_comments'] == true,
    );
  }

  /// A history row has no `unlocked/answered_count` counters; derive them from
  /// the server-filtered answers instead of inventing a partner answer.
  factory DailyQuestion.fromHistoryJson(Map<String, dynamic> json) {
    final myAnswer = json['my_answer'] as String?;
    final partnerAnswer = json['partner_answer'] as String?;
    return DailyQuestion(
      questionDate: DateTime.parse(json['question_date'] as String),
      questionId:
          json['question_id'] is String ? json['question_id'] as String : '',
      prompt: json['prompt'] is String ? json['prompt'] as String : '',
      myAnswer: myAnswer,
      partnerAnswer: partnerAnswer,
      unlocked:
          json['unlocked'] is bool ? json['unlocked'] as bool : partnerAnswer != null,
      answeredCount:
          (json['answered_count'] as num?)?.toInt() ??
              (myAnswer != null ? 1 : 0) + (partnerAnswer != null ? 1 : 0),
      isToday: json['is_today'] is bool ? json['is_today'] as bool : null,
      canAnswer:
          json['can_answer'] is bool ? json['can_answer'] as bool : null,
      canEdit: json['can_edit'] is bool ? json['can_edit'] as bool : null,
      spaceReady:
          json['space_ready'] is bool ? json['space_ready'] as bool : null,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      hasComments: json['has_comments'] == true,
    );
  }
}

class DailyAnswerResult {
  const DailyAnswerResult({
    required this.questionDate,
    required this.answeredCount,
    required this.unlocked,
    this.edited = false,
    this.serverToday,
    this.dateStale = false,
  });

  final DateTime questionDate;
  final int answeredCount;
  final bool unlocked;

  /// True when this submit replaced an existing answer of mine (edit), false
  /// for a first answer on that date.
  final bool edited;

  /// Authoritative "today" from the database at the moment of the write.
  final DateTime? serverToday;

  /// True when the day that was written is no longer the server's today, i.e.
  /// the write crossed midnight in Asia/Shanghai and the UI should refresh.
  final bool dateStale;

  factory DailyAnswerResult.fromJson(Map<String, dynamic> json) {
    return DailyAnswerResult(
      questionDate: DateTime.parse(json['question_date'] as String),
      answeredCount: (json['answered_count'] as num?)?.toInt() ?? 0,
      unlocked: json['unlocked'] == true,
      edited: json['edited'] == true,
      serverToday: _parseDate(json['server_today']),
      dateStale: json['date_stale'] == true,
    );
  }
}

/// Everything the home page's "今日彼此" card needs in one round-trip.
class TodayTogether {
  const TodayTogether({
    required this.date,
    required this.unreadMisses,
    required this.missesSentLastDay,
    this.myMood,
    this.partnerMood,
    this.dailyQuestion,
    this.serverToday,
    this.dailyQaPendingCount = 0,
    this.dailyQaPendingPartnerAnsweredCount = 0,
    this.spaceReady = true,
  });

  final DateTime date;
  final int unreadMisses;
  final int missesSentLastDay;
  final CoupleMood? myMood;
  final CoupleMood? partnerMood;
  final DailyQuestion? dailyQuestion;

  /// Number of stored past question days where I have not answered yet.
  final int dailyQaPendingCount;

  /// Subset of [dailyQaPendingCount] where the partner already answered.
  final int dailyQaPendingPartnerAnsweredCount;

  /// False when the shared space no longer has exactly two active members.
  final bool spaceReady;

  /// Authoritative "today" from the server; [date] is kept for compatibility.
  final DateTime? serverToday;

  bool get hasUnreadMiss => unreadMisses > 0;
  bool get hasAnsweredToday => dailyQuestion?.hasAnswered ?? false;
  bool get hasDailyQaPending => dailyQaPendingCount > 0;

  TodayTogether copyWith({
    DateTime? date,
    DailyQuestion? dailyQuestion,
    DateTime? serverToday,
    int? dailyQaPendingCount,
    int? dailyQaPendingPartnerAnsweredCount,
    bool? spaceReady,
  }) {
    return TodayTogether(
      date: date ?? this.date,
      unreadMisses: unreadMisses,
      missesSentLastDay: missesSentLastDay,
      myMood: myMood,
      partnerMood: partnerMood,
      dailyQuestion: dailyQuestion ?? this.dailyQuestion,
      serverToday: serverToday ?? this.serverToday,
      dailyQaPendingCount:
          dailyQaPendingCount ?? this.dailyQaPendingCount,
      dailyQaPendingPartnerAnsweredCount:
          dailyQaPendingPartnerAnsweredCount ??
              this.dailyQaPendingPartnerAnsweredCount,
      spaceReady: spaceReady ?? this.spaceReady,
    );
  }

  factory TodayTogether.fromJson(Map<String, dynamic> json) {
    final myMood = json['my_mood'];
    final partnerMood = json['partner_mood'];
    final question = json['daily_question'];
    final pending = json['daily_qa_pending'];
    final pendingJson = pending is Map<String, dynamic> ? pending : null;
    return TodayTogether(
      date: DateTime.parse(json['date'] as String),
      unreadMisses: (json['unread_misses'] as num?)?.toInt() ?? 0,
      missesSentLastDay: (json['misses_sent_last_day'] as num?)?.toInt() ?? 0,
      myMood: myMood is Map<String, dynamic>
          ? CoupleMood.fromJson(myMood)
          : null,
      partnerMood: partnerMood is Map<String, dynamic>
          ? CoupleMood.fromJson(partnerMood)
          : null,
      dailyQuestion: question is Map<String, dynamic>
          ? DailyQuestion.fromJson(question)
          : null,
      serverToday: _parseDate(json['server_today']),
      dailyQaPendingCount:
          (pendingJson?['count'] as num?)?.toInt() ?? 0,
      dailyQaPendingPartnerAnsweredCount:
          (pendingJson?['partner_answered_count'] as num?)?.toInt() ?? 0,
      spaceReady: json['space_ready'] != false,
    );
  }
}

/// One page of past questions. `hasMore`/`nextCursor` come from the server so
/// the client never has to guess page boundaries.
class DailyQaHistoryPage {
  const DailyQaHistoryPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
    this.pageSize = 20,
    this.serverToday,
    this.pendingCount = 0,
    this.spaceReady = true,
  });

  final List<DailyQuestion> items;
  final bool hasMore;
  final DateTime? nextCursor;
  final int pageSize;
  final DateTime? serverToday;

  /// Complete number of past stored question days where I have not answered
  /// (not just this page), computed by the server.
  final int pendingCount;
  final bool spaceReady;

  factory DailyQaHistoryPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map<String, dynamic>>()
            .map(DailyQuestion.fromHistoryJson)
            .toList(growable: false)
        : const <DailyQuestion>[];
    return DailyQaHistoryPage(
      items: items,
      hasMore: json['has_more'] == true,
      nextCursor: _parseDate(json['next_cursor']),
      pageSize: (json['page_size'] as num?)?.toInt() ?? 20,
      serverToday: _parseDate(json['server_today']),
      pendingCount: (json['pending_count'] as num?)?.toInt() ?? 0,
      spaceReady: json['space_ready'] != false,
    );
  }
}

/// Detail for a single past day, including whether comments are available.
class DailyQaDay {
  const DailyQaDay({
    required this.questionDate,
    this.question,
    this.hasQuestion = false,
    this.isToday = false,
    this.canAnswer = false,
    this.canEdit = false,
    this.spaceReady = true,
    this.commentCount = 0,
    this.hasComments = false,
    this.serverToday,
  });

  final DateTime questionDate;
  final DailyQuestion? question;
  final bool hasQuestion;
  final bool isToday;
  final bool canAnswer;
  final bool canEdit;
  final bool spaceReady;
  final int commentCount;
  final bool hasComments;
  final DateTime? serverToday;

  bool get unlocked => question?.unlocked ?? false;

  factory DailyQaDay.fromJson(Map<String, dynamic> json) {
    final questionDate =
        DateTime.parse(json['question_date'] as String);
    final hasQuestion = json['has_question'] == true;
    return DailyQaDay(
      questionDate: questionDate,
      question: hasQuestion
          ? DailyQuestion(
              questionDate: questionDate,
              questionId: json['question_id'] is String
                  ? json['question_id'] as String
                  : '',
              prompt: json['prompt'] is String
                  ? json['prompt'] as String
                  : '',
              myAnswer: json['my_answer'] as String?,
              partnerAnswer: json['partner_answer'] as String?,
              unlocked: json['unlocked'] == true,
              answeredCount:
                  (json['answered_count'] as num?)?.toInt() ?? 0,
              serverToday: _parseDate(json['server_today']),
              isToday: json['is_today'] == true,
              canAnswer: json['can_answer'] == true,
              canEdit: json['can_edit'] == true,
              spaceReady: json['space_ready'] != false,
              commentCount:
                  (json['comment_count'] as num?)?.toInt() ?? 0,
              hasComments: json['has_comments'] == true,
            )
          : null,
      hasQuestion: hasQuestion,
      isToday: json['is_today'] == true,
      canAnswer: json['can_answer'] == true,
      canEdit: json['can_edit'] == true,
      spaceReady: json['space_ready'] != false,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      hasComments: json['has_comments'] == true,
      serverToday: _parseDate(json['server_today']),
    );
  }
}

/// One day inside a month overview.
class DailyQaMonthDay {
  const DailyQaMonthDay({
    required this.date,
    required this.answeredCount,
    required this.unlocked,
    required this.myAnswered,
    this.canAnswer = false,
    this.canEdit = false,
    this.partnerAnswered = false,
    this.commentCount = 0,
    this.hasComments = false,
  });

  final DateTime date;
  final int answeredCount;
  final bool unlocked;
  final bool myAnswered;
  final bool canAnswer;
  final bool canEdit;
  final bool partnerAnswered;
  final int commentCount;
  final bool hasComments;

  bool get hasActivity => answeredCount > 0 || commentCount > 0;

  factory DailyQaMonthDay.fromJson(Map<String, dynamic> json) {
    return DailyQaMonthDay(
      date: DateTime.parse(json['question_date'] as String),
      answeredCount: (json['answered_count'] as num?)?.toInt() ?? 0,
      unlocked: json['unlocked'] == true,
      myAnswered: json['my_answered'] == true,
      canAnswer: json['can_answer'] == true,
      canEdit: json['can_edit'] == true,
      partnerAnswered: json['partner_answered'] == true,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      hasComments: json['has_comments'] == true,
    );
  }
}

/// Month overview used by the date browser.
class DailyQaMonth {
  const DailyQaMonth({
    required this.monthStart,
    required this.monthEnd,
    required this.days,
    this.serverToday,
    this.pendingCount = 0,
    this.spaceReady = true,
  });

  final DateTime monthStart;
  final DateTime monthEnd;
  final List<DailyQaMonthDay> days;
  final DateTime? serverToday;
  final int pendingCount;
  final bool spaceReady;

  factory DailyQaMonth.fromJson(Map<String, dynamic> json) {
    final rawDays = json['days'];
    return DailyQaMonth(
      monthStart: DateTime.parse(json['month_start'] as String),
      monthEnd: DateTime.parse(json['month_end'] as String),
      days: rawDays is List
          ? rawDays
              .whereType<Map<String, dynamic>>()
              .map(DailyQaMonthDay.fromJson)
              .toList(growable: false)
          : const <DailyQaMonthDay>[],
      serverToday: _parseDate(json['server_today']),
      pendingCount: (json['pending_count'] as num?)?.toInt() ?? 0,
      spaceReady: json['space_ready'] != false,
    );
  }
}

DateTime? _parseDate(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

/// `yyyy-MM-dd` for the local calendar day, matching Postgres `date` columns.
String lightInteractionDateKey(DateTime local) {
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}
