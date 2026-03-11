import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'logger.dart';

class DownloadException implements Exception {
  final String reason;
  const DownloadException(this.reason);
  @override
  String toString() => 'DownloadException: $reason';
}

typedef ProgressCallback = void Function(
    double progress, int receivedBytes, int? totalBytes);

class NetworkDownloadService {
  static final NetworkDownloadService _instance =
      NetworkDownloadService._internal();
  factory NetworkDownloadService() => _instance;
  NetworkDownloadService._internal();

  static const String _llmUrl =
      'https://huggingface.co/google/gemma-3n-E4B-it-litert-lm/resolve/main/gemma-3n-E4B-it-int4.litertlm';

  // CRITICAL: These are the exact names the Android LiteRT engine searches for
  static const String _llmLocalName = 'model.litertlm';

  static const String _defaultModelName = 'Gemma 3n E4B (VLM)';
  static const String _defaultModelDisplaySize = '~4.9 GB';
  static const String _modelsDir = 'em_models';
  static const String _prefKey = 'em_models_downloaded';

  String get defaultModelName => _defaultModelName;
  String get defaultModelDisplaySize => _defaultModelDisplaySize;

  Future<bool> isDefaultModelReady() async {
    try {
      final dir = await _getModelsDir();
      if (!await dir.exists()) return false;
      final files = dir.listSync();

      bool hasLlm = files.any((f) => f.path.endsWith(_llmLocalName));

      return hasLlm;
    } catch (_) {
      return false;
    }
  }

  Future<bool> wasDownloadCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey) ?? false;
  }

  Future<void> downloadDefaultModels({
    required ProgressCallback onProgress,
    VoidCallback? onDone,
  }) async {
    final dir = await _getModelsDir();
    await dir.create(recursive: true);

    try {
      await _downloadFile(
        url: _llmUrl,
        dir: dir,
        saveName: _llmLocalName,
        onProgress: (p, r, t) => onProgress(p, r, t),
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, true);
      onDone?.call();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> _downloadFile({
    required String url,
    required Directory dir,
    required String saveName,
    required ProgressCallback onProgress,
  }) async {
    final uri = Uri.parse(url);
    final file = File('${dir.path}/$saveName');

    int startByte = 0;
    if (await file.exists()) {
      startByte = await file.length();
    }

    final request = http.Request('GET', uri);
    if (startByte > 0) {
      request.headers['Range'] = 'bytes=$startByte-';
    }

    final response = await http.Client().send(request).timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw DownloadException('Connection timed out'),
    );

    if (response.statusCode != 200 && response.statusCode != 206) {
      throw DownloadException('Server error ${response.statusCode}');
    }

    final contentLength = response.contentLength;
    final totalBytes = contentLength != null ? contentLength + startByte : null;

    int received = startByte;
    final sink = file.openWrite(mode: FileMode.append);

    await for (final chunk in response.stream) {
      sink.add(chunk);
      received += chunk.length;
      final progress = totalBytes != null ? (received / totalBytes).clamp(0.0, 1.0) : -1.0;
      onProgress(progress, received, totalBytes);
    }

    await sink.flush();
    await sink.close();
  }

  /// AGGRESSIVE UPDATE: Wipes the directory before importing to remove old "wrong" files.
  Future<void> importLocalModels(List<File> sourceFiles) async {
    final dir = await _getModelsDir();
    
    // Step 1: Force a clean state by deleting the existing directory entirely
    if (await dir.exists()) {
      await dir.delete(recursive: true);
      LogService.info('[Import] Cleared existing em_models directory.');
    }
    await dir.create(recursive: true);

    for (var sourceFile in sourceFiles) {
      final fileName = sourceFile.uri.pathSegments.last.toLowerCase();
      final size = await sourceFile.length();
      
      String targetName = _llmLocalName;

      final destinationPath = '${dir.path}/$targetName';
      await sourceFile.copy(destinationPath);
      LogService.info('[Import] Copied and renamed $fileName to $targetName');
    }

    // Final verification of the internal folder state
    final finalCheck = dir.listSync();
    LogService.info('[Import] Final folder contents: ${finalCheck.map((f) => f.path.split('/').last).toList()}');

    if (await isDefaultModelReady()) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, true);
      LogService.info('[Import] Setup complete with correct filenames.');
    } else {
      LogService.info('[Import] Error: Directory still incomplete after copy.');
    }
  }

  Future<Directory> _getModelsDir() async {
    final base = await getApplicationDocumentsDirectory();
    return Directory('${base.path}/$_modelsDir');
  }
}