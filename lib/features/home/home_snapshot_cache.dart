import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// The partner-visible "next date" preview, cached so the card can paint
/// before the network answers. The day count is deliberately **not** stored:
/// it is recomputed from [date] on every read, so a cached card never shows a
/// stale countdown.
class HomeAnniversarySnapshot {
  const HomeAnniversarySnapshot({required this.title, required this.date});

  final String title;
  final DateTime date;

  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    'date': date.toIso8601String(),
  };

  static HomeAnniversarySnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    final date = DateTime.tryParse('${raw['date'] ?? ''}');
    if (title is! String || title.isEmpty || date == null) return null;
    return HomeAnniversarySnapshot(title: title, date: date);
  }

  @override
  bool operator ==(Object other) =>
      other is HomeAnniversarySnapshot &&
      other.title == title &&
      other.date == date;

  @override
  int get hashCode => Object.hash(title, date);
}

/// A recent note/plan preview: exactly the two strings the row renders.
class HomeRecentSnapshot {
  const HomeRecentSnapshot({required this.title, required this.dateLabel});

  final String title;
  final String dateLabel;

  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    'date_label': dateLabel,
  };

  static HomeRecentSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    final dateLabel = raw['date_label'];
    if (title is! String || title.isEmpty) return null;
    return HomeRecentSnapshot(
      title: title,
      dateLabel: dateLabel is String ? dateLabel : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is HomeRecentSnapshot &&
      other.title == title &&
      other.dateLabel == dateLabel;

  @override
  int get hashCode => Object.hash(title, dateLabel);
}

/// One space's cached home card values.
class HomeSnapshot {
  const HomeSnapshot({
    this.relationshipStartDate,
    this.nextAnniversary,
    this.recentNote,
    this.recentPlan,
  });

  final DateTime? relationshipStartDate;
  final HomeAnniversarySnapshot? nextAnniversary;
  final HomeRecentSnapshot? recentNote;
  final HomeRecentSnapshot? recentPlan;

  bool get isEmpty =>
      relationshipStartDate == null &&
      nextAnniversary == null &&
      recentNote == null &&
      recentPlan == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'relationship_start_date': relationshipStartDate?.toIso8601String(),
    'next_anniversary': nextAnniversary?.toJson(),
    'recent_note': recentNote?.toJson(),
    'recent_plan': recentPlan?.toJson(),
  };

  static HomeSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return HomeSnapshot(
      relationshipStartDate: DateTime.tryParse(
        '${raw['relationship_start_date'] ?? ''}',
      ),
      nextAnniversary: HomeAnniversarySnapshot.fromJson(raw['next_anniversary']),
      recentNote: HomeRecentSnapshot.fromJson(raw['recent_note']),
      recentPlan: HomeRecentSnapshot.fromJson(raw['recent_plan']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is HomeSnapshot &&
      other.relationshipStartDate == relationshipStartDate &&
      other.nextAnniversary == nextAnniversary &&
      other.recentNote == recentNote &&
      other.recentPlan == recentPlan;

  @override
  int get hashCode =>
      Object.hash(relationshipStartDate, nextAnniversary, recentNote, recentPlan);
}

/// Device-local cache for the home cards, scoped per user **and** space so a
/// partner switch, sign-out or space change never leaks the previous couple's
/// dates or titles. Same storage class as the existing local snapshot cache:
/// an unencrypted preferences file inside the app sandbox.
class HomeSnapshotCache {
  HomeSnapshotCache({SharedPreferences? prefsOverride}) : _prefs = prefsOverride;

  static HomeSnapshotCache? _shared;

  /// Process-wide instance, so sign-out can drop the cached cards for that
  /// account without the widget tree being alive.
  static HomeSnapshotCache get shared => _shared ??= HomeSnapshotCache();

  @visibleForTesting
  static void overrideShared(HomeSnapshotCache? cache) => _shared = cache;

  static const String keyPrefix = 'home_snapshot.v1.';

  final SharedPreferences? _prefs;

  String keyFor({required String userId, required String spaceId}) =>
      '$keyPrefix$userId.$spaceId';

  Future<SharedPreferences> _instance() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<HomeSnapshot?> read({
    required String userId,
    required String spaceId,
  }) async {
    try {
      final prefs = await _instance();
      final raw = prefs.getString(keyFor(userId: userId, spaceId: spaceId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return HomeSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> write({
    required String userId,
    required String spaceId,
    required HomeSnapshot snapshot,
  }) async {
    try {
      if (snapshot.isEmpty) return;
      final prefs = await _instance();
      await prefs.setString(
        keyFor(userId: userId, spaceId: spaceId),
        jsonEncode(snapshot.toJson()),
      );
    } catch (_) {
      // A cache write must never break the screen.
    }
  }

  Future<void> clearSpace({
    required String userId,
    required String spaceId,
  }) async {
    try {
      final prefs = await _instance();
      await prefs.remove(keyFor(userId: userId, spaceId: spaceId));
    } catch (_) {}
  }

  /// Drops every cached space for [userId]. Called on sign-out so the next
  /// account cannot read the previous couple's cards.
  Future<void> clearUser(String userId) async {
    try {
      final prefs = await _instance();
      final prefix = '$keyPrefix$userId.';
      for (final key in prefs.getKeys().toList()) {
        if (key.startsWith(prefix)) await prefs.remove(key);
      }
    } catch (_) {}
  }
}
