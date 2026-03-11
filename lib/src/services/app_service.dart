import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ai_channel_service.dart';
import 'network_download_service.dart';
import 'logger.dart';

/// Central service for app-level logic, including AI engine orchestration.
class AppService {
  static final AppService _instance = AppService._internal();
  factory AppService() => _instance;
  AppService._internal();

  final _aiChannel = AiChannelService();
  final _downloadService = NetworkDownloadService();

  /// Orchestrates the initialization of the Native VLM engine.
  /// Finds the files and triggers the JNI bridge to the C++ llama.cpp code.
  Future<void> initializeAiEngine() async {
    try {
      // 1. Verify if models are present using the same service that downloaded them
      final isReady = await _downloadService.isDefaultModelReady();
      if (!isReady) {
        LogService.error('[AppService] Cannot init: Models are missing or incomplete in em_models/');
        return;
      }

      // 2. Resolve the dynamic path to the application documents directory
      final baseDir = await getApplicationDocumentsDirectory();
      final String modelsDir = '${baseDir.path}/em_models';
      
      // FIXED: These filenames now match the shortened names required by the C++ engine.
      // If these strings were left as the long versions, the engine would report LLM: false.
      final modelPath = "$modelsDir/model.gguf"; 
      final projectorPath = "$modelsDir/mmproj.gguf";

      LogService.info('[AppService] Initiating JNI Load sequence...');
      LogService.info('[AppService] Target LLM: $modelPath');

      // 3. This call travels through:
      // Flutter (here) -> Kotlin (MainActivity.kt) -> C++ (lib-vlm.cpp)
      final success = await _aiChannel.initNativeVLM(
        modelPath: modelPath,
        projectorPath: projectorPath,
      );

      if (success) {
        LogService.info('[AppService] SUCCESS: C++ VLM engine reported successful load.');
      } else {
        // If this fails, check adb logcat for "Failed to load LLM at [path]"
        LogService.error('[AppService] FAILURE: C++ engine could not initialize with provided paths.');
      }
    } catch (e) {
      LogService.error('[AppService] Exception during AI Engine setup: $e');
    }
  }

  /// Handles launching external Android applications.
  Future<bool> launchApp(String packageName) async {
    if (Platform.isAndroid) {
      return _aiChannel.launchApp(packageName);
    }
    return false;
  }

  /// Handles web searches via external browser.
  Future<void> searchWeb(String query) async {
    final uri = Uri.parse(
        'https://duckduckgo.com/?q=${Uri.encodeComponent(query)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      LogService.error('[AppService] Cannot launch browser');
    }
  }
}