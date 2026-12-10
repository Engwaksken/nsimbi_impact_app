import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// A photo the client took or chose, ready to upload.
class PickedPhoto {
  const PickedPhoto(this.bytes, this.name);
  final Uint8List bytes;
  final String name;
}

/// Where photos come from. The app uses the camera or gallery; tests use a fake.
abstract class PhotoSource {
  /// Null when the person cancels. [front] asks for the selfie camera;
  /// [maxSize] is the longest side in pixels.
  Future<PickedPhoto?> pick({required bool camera, bool front = false, int maxSize = 2000});
}

/// image_picker, scaled down so slips and documents stay well under the
/// server's limits (5 MB for slips, 10 MB for documents) and upload quickly.
/// Text on a slip stays readable at 2000 px.
class DevicePhotoSource implements PhotoSource {
  final _picker = ImagePicker();

  @override
  Future<PickedPhoto?> pick({required bool camera, bool front = false, int maxSize = 2000}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: front ? CameraDevice.front : CameraDevice.rear,
      maxWidth: maxSize.toDouble(),
      maxHeight: maxSize.toDouble(),
      imageQuality: 80,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final name = file.name.isNotEmpty ? file.name : 'photo.jpg';
    return PickedPhoto(bytes, name);
  }
}
