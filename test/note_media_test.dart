import 'package:between_us/features/timeline/note_media.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('canPublishNote', () {
    test('rejects blank body when there is no image', () {
      expect(canPublishNote(body: '   ', imageCount: 0), isFalse);
    });

    test('accepts an image-only note', () {
      expect(canPublishNote(body: '', imageCount: 1), isTrue);
    });

    test('accepts a text-only note', () {
      expect(canPublishNote(body: '晚安', imageCount: 0), isTrue);
    });

    test('accepts a note with text and images', () {
      expect(canPublishNote(body: '今天的晚霞', imageCount: 3), isTrue);
    });
  });

  group('noteImageGridColumns', () {
    test('shows a single image on one column', () {
      expect(noteImageGridColumns(1), 1);
    });

    test('shows two to four images on two columns', () {
      expect(noteImageGridColumns(2), 2);
      expect(noteImageGridColumns(4), 2);
    });

    test('shows five to nine images on three columns', () {
      expect(noteImageGridColumns(5), 3);
      expect(noteImageGridColumns(9), 3);
    });
  });

  group('isSupportedNoteImagePath', () {
    test('accepts common gallery formats regardless of case', () {
      expect(isSupportedNoteImagePath('/tmp/a.jpg'), isTrue);
      expect(isSupportedNoteImagePath('/tmp/a.JPEG'), isTrue);
      expect(isSupportedNoteImagePath('/tmp/a.png'), isTrue);
      expect(isSupportedNoteImagePath('/tmp/a.webp'), isTrue);
    });

    test('rejects formats the app cannot display', () {
      expect(isSupportedNoteImagePath('/tmp/a.heic'), isFalse);
      expect(isSupportedNoteImagePath('/tmp/a.gif'), isFalse);
      expect(isSupportedNoteImagePath('/tmp/a'), isFalse);
    });
  });

  group('noteImageObjectPath', () {
    test('lays out space, author, note and index', () {
      expect(
        noteImageObjectPath(
          coupleSpaceId: 'space-1',
          userId: 'user-1',
          noteId: 'note-1',
          index: 0,
          extension: 'jpg',
        ),
        'space-1/user-1/note-1/0.jpg',
      );
    });

    test('normalizes a leading dot in the extension', () {
      expect(
        noteImageObjectPath(
          coupleSpaceId: 'space-1',
          userId: 'user-1',
          noteId: 'note-1',
          index: 7,
          extension: '.PNG',
        ),
        'space-1/user-1/note-1/7.png',
      );
    });

    test('falls back to jpg for unsupported extensions', () {
      expect(
        noteImageObjectPath(
          coupleSpaceId: 'space-1',
          userId: 'user-1',
          noteId: 'note-1',
          index: 2,
          extension: 'heic',
        ),
        'space-1/user-1/note-1/2.jpg',
      );
    });
  });
}
