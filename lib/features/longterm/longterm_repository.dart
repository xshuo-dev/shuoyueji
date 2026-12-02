import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/longterm_models.dart';
import '../memories/memories_repository.dart';

abstract class LongTermRepository {
  Future<AnnualReportData> fetchAnnualReport(String coupleSpaceId, {int? year});

  Future<List<CoupleFestival>> fetchUpcomingFestivals(
    String coupleSpaceId, {
    int days = 60,
  });

  Future<MemoryExportBundle> exportMemoryBundle(String coupleSpaceId);
}

class SupabaseLongTermRepository implements LongTermRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<AnnualReportData> fetchAnnualReport(
    String coupleSpaceId, {
    int? year,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_annual_report',
        params: {'p_couple_space_id': coupleSpaceId, 'p_year': ?year},
      );
      return AnnualReportData.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<List<CoupleFestival>> fetchUpcomingFestivals(
    String coupleSpaceId, {
    int days = 60,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_upcoming_festivals',
        params: {'p_couple_space_id': coupleSpaceId, 'p_days': days},
      );
      if (data is! List) return const <CoupleFestival>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(CoupleFestival.fromJson)
          .toList(growable: false);
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<MemoryExportBundle> exportMemoryBundle(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'export_memory_bundle',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return MemoryExportBundle.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }
}

/// Writes the server-signed bundle into the app documents folder. The checksum
/// travels with the file so it can be verified later; the directory loader is
/// injectable to keep widget tests off platform channels.
class MemoryExportWriter {
  MemoryExportWriter({
    Future<Directory> Function()? directoryLoader,
    DateTime Function()? clock,
  }) : _directoryLoader = directoryLoader ?? getApplicationDocumentsDirectory,
       _clock = clock ?? DateTime.now;

  final Future<Directory> Function() _directoryLoader;
  final DateTime Function() _clock;

  Future<String> write(MemoryExportBundle bundle) async {
    final directory = await _directoryLoader();
    final stamp = _clock()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '')
        .split('.')
        .first;
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'shuoyueji_memories_$stamp.json',
    );
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(bundle.toFileJson()),
      flush: true,
    );
    return file.path;
  }
}

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  throw const FormatException('expected a JSON object from the RPC');
}
