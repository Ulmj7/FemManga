import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_failure.dart';
import '../domain/account_profile.dart';

Future<AvatarFile> avatarFileFromPath(String path) async {
  final Uint8List bytes;
  if (path.startsWith('data:')) {
    bytes = UriData.fromUri(Uri.parse(path)).contentAsBytes();
  } else {
    bytes = await XFile(path).readAsBytes();
  }
  String mime, extension;
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    mime = 'image/jpeg';
    extension = 'jpg';
  } else if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    mime = 'image/png';
    extension = 'png';
  } else if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
    mime = 'image/webp';
    extension = 'webp';
  } else if (bytes.length >= 6 &&
      String.fromCharCodes(bytes.take(3)) == 'GIF') {
    mime = 'image/gif';
    extension = 'gif';
  } else {
    throw const ApiFailure('JPEG, PNG, WEBP эсвэл GIF зураг сонгоно уу.');
  }
  return AvatarFile(
    bytes: bytes,
    fileName: 'avatar.$extension',
    mimeType: mime,
    previewPath: path,
  );
}
