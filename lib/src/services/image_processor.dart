import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'logger.dart';

class ImageProcessor {
  /// Compresses the image to a maximum dimension of 1280x1280, 80% quality.
  /// Returns a new File pointing to the compressed image in the temp directory.
  static Future<File?> compressImage(File file) async {
    try {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        LogService.info('Desktop mode: bypassing image compression');
        return file;
      }

      final tempDir = await getTemporaryDirectory();
      final targetPath = '${tempDir.path}/${DateTime.now().millisecondsSinceEpoch}_compressed.jpg';
      final compressedFile = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        minWidth: 256,
        minHeight: 256,
        quality: 70,
        format: CompressFormat.jpeg,
      );

      if (compressedFile == null) return null;

      final originalSize = await file.length() / (1024 * 1024);
      final compressedSize = await compressedFile.length() / (1024 * 1024);
      LogService.info('Image compressed: ${originalSize.toStringAsFixed(2)}MB -> ${compressedSize.toStringAsFixed(2)}MB');

      return File(compressedFile.path);
    } catch (e) {
      LogService.error('Failed to compress image: $e');
      return null;
    }
  }

  /// Checks if the raw file size is above the allowed limit (5MB).
  static Future<bool> isWithinSizeLimit(File file, {int maxMb = 5}) async {
    final sizeInBytes = await file.length();
    return sizeInBytes <= (maxMb * 1024 * 1024);
  }
}
