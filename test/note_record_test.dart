import 'package:between_us/data/models/note_record.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> noteJson({Object? imagePaths = const <String>[]}) {
    return {
      'id': 'note-1',
      'couple_space_id': 'space-1',
      'author_profile_id': 'user-1',
      'body': '今天的晚霞',
      'authored_at': '2026-10-21T08:30:00.000Z',
      'author_local_date': '2026-10-21',
      'created_at': '2026-10-21T08:30:01.000Z',
      'updated_at': '2026-10-21T08:30:01.000Z',
      'deleted_at': null,
      'image_paths': imagePaths,
    };
  }

  test('parses image paths into imagePaths', () {
    final note = NoteRecord.fromJson(
      noteJson(
        imagePaths: [
          'space-1/user-1/note-1/0.jpg',
          'space-1/user-1/note-1/1.png',
        ],
      ),
    );

    expect(note.imagePaths, [
      'space-1/user-1/note-1/0.jpg',
      'space-1/user-1/note-1/1.png',
    ]);
  });

  test('treats a missing image_paths column as no images', () {
    final json = noteJson()..remove('image_paths');

    expect(NoteRecord.fromJson(json).imagePaths, isEmpty);
  });

  test('treats a null image_paths column as no images', () {
    expect(NoteRecord.fromJson(noteJson(imagePaths: null)).imagePaths, isEmpty);
  });
}
