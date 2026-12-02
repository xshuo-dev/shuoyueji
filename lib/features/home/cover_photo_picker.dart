import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../shared/widgets/cached_storage_image.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/app_theme.dart';
import '../../app/app_strings.dart';
import 'cover_crop.dart';

/// Uses the system photo picker. No selected bytes are sent to a server.
Future<Uint8List?> pickAndCropCover(BuildContext context) async {
  final selected = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1920,
    maxHeight: 1920,
    imageQuality: 90,
    requestFullMetadata: false,
  );
  if (selected == null || !context.mounted) return null;
  final bytes = await selected.readAsBytes();
  if (bytes.lengthInBytes > 20 * 1024 * 1024) {
    throw StateError('照片超过 20 MB，请换一张试试');
  }
  if (!context.mounted) return null;
  final result = await Navigator.of(context).push<(Offset, double)>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CoverCropScreen(bytes: bytes),
    ),
  );
  if (result == null) return null;
  return cropCoverBytes(bytes, result.$1, scale: result.$2);
}

/// Multi-select companion to [pickAndCropCover]: every pick is centre-cropped
/// to the cover ratio on-device, so the album can take a batch in one go.
Future<List<Uint8List>> pickAndCropCovers(
  BuildContext context, {
  required int limit,
}) async {
  if (limit <= 0) return const [];
  final selected = await ImagePicker().pickMultiImage(
    maxWidth: 1920,
    maxHeight: 1920,
    imageQuality: 90,
    requestFullMetadata: false,
    limit: limit,
  );
  if (selected.isEmpty) return const [];
  final crops = <Uint8List>[];
  for (final file in selected) {
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 20 * 1024 * 1024) {
      throw StateError('照片超过 20 MB，请换一张试试');
    }
    crops.add(await cropCoverBytes(bytes, Offset.zero));
  }
  return crops;
}

class _CoverCropScreen extends StatefulWidget {  const _CoverCropScreen({required this.bytes});

  final Uint8List bytes;

  @override
  State<_CoverCropScreen> createState() => _CoverCropScreenState();
}

class _CoverCropScreenState extends State<_CoverCropScreen> {
  Offset _focus = Offset.zero;
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    final foreground = isDark ? AppTheme.warmWhite90 : AppTheme.ink;
    return Scaffold(
      appBar: AppBar(title: Text(strings.coverCropTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                strings.coverCropHint,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: foreground),
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    onPanUpdate: (details) {
                      setState(() {
                        _focus = Offset(
                          (_focus.dx -
                                  details.delta.dx * 2 * _scale / width)
                              .clamp(-1.0, 1.0),
                          (_focus.dy -
                                  details.delta.dy *
                                      2 *
                                      _scale /
                                      (width * 0.75))
                              .clamp(-1.0, 1.0),
                        );
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
                      decoration: BoxDecoration(
                        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: AspectRatio(
                        aspectRatio: 4 / 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Transform.scale(
                            scale: _scale,
                            child: Image.memory(
                              widget.bytes,
                              fit: BoxFit.cover,
                              cacheWidth: decodePixels(
                                context,
                                MediaQuery.sizeOf(context).width,
                              ),
                              alignment: Alignment(_focus.dx, _focus.dy),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    strings.coverZoomLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Expanded(
                    child: Slider(
                      value: _scale,
                      min: 1,
                      max: 2.5,
                      divisions: 15,
                      onChanged: (value) => setState(() => _scale = value),
                    ),
                  ),
                  Text(
                    '${_scale.toStringAsFixed(1)}×',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                strings.coverPrivacyHint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop((_focus, _scale)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(strings.coverUsePreview),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
