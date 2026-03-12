import 'dart:async';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'logger.dart';

class VoiceService {
  static final VoiceService _instance = VoiceService._internal();
  factory VoiceService() => _instance;

  final _stt = stt.SpeechToText();
  final _tts = FlutterTts();
  final _textStreamController = StreamController<String>.broadcast();
  bool _isSpeechAvailable = false;

  bool _ttsInitialized = false;

  VoiceService._internal();

  Stream<String> get textStream => _textStreamController.stream;

  Future<void> init() async {
    try {
      _isSpeechAvailable = await _stt.initialize(
        onError: (val) => LogService.error('[Voice] STT Error: $val'),
        onStatus: (val) => LogService.info('[Voice] STT Status: $val'),
      );
      
      await _tts.setLanguage("en-US");
      await _tts.setPitch(1.0);
      _ttsInitialized = true;
      LogService.info("[Voice] Voice Service Initialized");
    } catch (e) {
      LogService.error("[Voice] Voice Service Init Error: $e");
    }
  }

  Future<void> _ensureTtsReady() async {
    if (!_ttsInitialized) {
      await _tts.setLanguage("en-US");
      await _tts.setPitch(1.0);
      _ttsInitialized = true;
    }
  }

  Future<void> startListening({required Function(String) onResult}) async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      LogService.error('[Voice] Microphone permission denied');
      if (status.isPermanentlyDenied) {
        await openAppSettings();
      }
      return;
    }

    if (!_isSpeechAvailable) {
      LogService.info("[Voice] Speech recognition not available, initializing...");
      await init(); 
      if (!_isSpeechAvailable) {
        LogService.error('[Voice] STT failed to initialize');
        return;
      }
    }

    _stt.listen(
      onResult: (result) {
        final text = result.recognizedWords;
        _textStreamController.add(text);
        onResult(text);
      },
      listenFor: const Duration(seconds: 30),
      cancelOnError: true,
      partialResults: true,
    );
  }

  Future<void> stopListening() async {
    await _stt.stop();
  }

  /// Speak [text] using flutter_tts
  Future<void> speak(String text) async {
    if (text.isEmpty) return;
    try {
      await _ensureTtsReady();
      await _tts.speak(text);
    } catch (e) {
      LogService.error("[Voice] TTS Error: $e");
    }
  }

  Future<void> stop() async {
    if (_ttsInitialized) {
      await _tts.stop();
    }
  }
}

