import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

Rect coverCropRect(Size source, Offset focus, {double scale = 1}) {
  final width = source.width;
  final height = source.height;
  if (width <= 0 || height <= 0) return Rect.zero;
  const ratio = 4 / 3;
  final fitWidth = width / height > ratio ? height * ratio : width;
  final cropWidth = fitWidth / scale.clamp(1.0, 4.0);
  final cropHeight = cropWidth / ratio;
  final x = (width - cropWidth) * ((focus.dx.clamp(-1.0, 1.0) + 1) / 2);
  final y = (height - cropHeight) * ((focus.dy.clamp(-1.0, 1.0) + 1) / 2);
  return Rect.fromLTWH(x, y, cropWidth, cropHeight);
}

/// Crops on-device. The bytes stay in memory until the user leaves this session.
Future<Uint8List> cropCoverBytes(
  Uint8List bytes,
  Offset focus, {
  double scale = 1,
}) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1920);
  final frame = await codec.getNextFrame();
  final source = frame.image;
  try {
    final crop = coverCropRect(
      Size(source.width.toDouble(), source.height.toDouble()),
      focus,
      scale: scale,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      source,
      crop,
      const Rect.fromLTWH(0, 0, 1440, 1080),
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final output = await picture.toImage(1440, 1080);
    try {
      final data = await output.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('无法处理这张照片');
      return data.buffer.asUint8List();
    } finally {
      output.dispose();
      picture.dispose();
    }
  } finally {
    source.dispose();
    codec.dispose();
  }
}
