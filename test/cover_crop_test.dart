import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:between_us/features/home/cover_crop.dart';

void main() {
  test('landscape crop moves across image without changing 4:3 frame', () {
    expect(
      coverCropRect(const Size(2000, 1000), const Offset(-1, 0)),
      const Rect.fromLTWH(0, 0, 1333.3333333333333, 1000),
    );
    expect(
      coverCropRect(const Size(2000, 1000), const Offset(1, 0)).right,
      closeTo(2000, 0.001),
    );
  });

  test('portrait crop moves vertically and stays inside source', () {
    expect(
      coverCropRect(const Size(1000, 2000), const Offset(0, -1)),
      const Rect.fromLTWH(0, 0, 1000, 750),
    );
    expect(
      coverCropRect(const Size(1000, 2000), const Offset(0, 1)),
      const Rect.fromLTWH(0, 1250, 1000, 750),
    );
  });

  test('zoom halves the 4:3 frame and keeps it centred', () {
    final rect = coverCropRect(const Size(2000, 1000), Offset.zero, scale: 2);
    expect(rect.left, closeTo(2000 / 3, 0.001));
    expect(rect.top, closeTo(250, 0.001));
    expect(rect.width, closeTo(2000 / 3, 0.001));
    expect(rect.height, closeTo(500, 0.001));
  });

  test('zoom beyond the supported range is clamped', () {
    final clamped = coverCropRect(const Size(2000, 1000), Offset.zero, scale: 9);
    final maxZoom = coverCropRect(const Size(2000, 1000), Offset.zero, scale: 4);
    expect(clamped, maxZoom);
  });
}
