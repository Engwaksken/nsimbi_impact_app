import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'photo_source.dart';

/// Take or choose one photo, with a preview. Used for payment slips and
/// credit documents.
class PhotoField extends StatelessWidget {
  const PhotoField({
    super.key,
    required this.label,
    required this.photo,
    required this.onChanged,
    this.hint,
    this.errorText,
    this.enabled = true,
    this.keyPrefix = '',
    this.frontCamera = false,
    this.maxSize = 2000,
  });

  /// Open the selfie camera (registration selfie).
  final bool frontCamera;

  /// Longest side of the photo, in pixels.
  final int maxSize;

  final String label;
  final String? hint;
  final PickedPhoto? photo;
  final ValueChanged<PickedPhoto?> onChanged;
  final String? errorText;
  final bool enabled;

  /// Put before the widget keys, when one screen has several photo fields.
  final String keyPrefix;

  Future<void> _pick(BuildContext context, bool camera) async {
    final source = ServicesScope.of(context).photos;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final p = await source.pick(camera: camera, front: frontCamera, maxSize: maxSize);
      if (p != null) onChanged(p);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            camera
                ? t(
                    'The camera could not be opened. Allow camera access for Nsimbi Impact in your phone settings, or choose a photo instead.',
                  )
                : t('Your photos could not be opened. Allow photo access for Nsimbi Impact in your phone settings.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = photo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(hint!, style: const TextStyle(color: Brand.muted)),
          ),
        const SizedBox(height: 8),
        if (p != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              p.bytes,
              key: Key('${keyPrefix}photo-preview'),
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              // Some formats cannot be previewed; the photo is still sent.
              errorBuilder: (_, _, _) => Container(
                height: 72,
                color: Brand.surface,
                alignment: Alignment.center,
                child: Text(t('Photo added: {name}', {'name': p.name})),
              ),
            ),
          ),
          TextButton.icon(onPressed: enabled ? () => onChanged(null) : null, icon: const Icon(Icons.close), label: Text(t('Remove photo'))),
        ] else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: Key('${keyPrefix}photo-camera'),
                  onPressed: enabled ? () => _pick(context, true) : null,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t('Take photo')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: Key('${keyPrefix}photo-gallery'),
                  onPressed: enabled ? () => _pick(context, false) : null,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(t('Choose photo')),
                ),
              ),
            ],
          ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(errorText!, style: const TextStyle(color: Brand.error, fontSize: 13)),
          ),
      ],
    );
  }
}
