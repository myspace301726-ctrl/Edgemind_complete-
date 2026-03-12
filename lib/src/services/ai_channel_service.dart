import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import '../models/models.dart';
import 'logger.dart';

class AiChannelService {
  static final AiChannelService _instance = AiChannelService._internal();
  factory AiChannelService() => _instance;
  AiChannelService._internal();

  static const _method = MethodChannel('com.finaledgemind/ai');
  static const _event = EventChannel('com.finaledgemind/ai_stream');

  bool _initialized = false;
  Map<String, dynamic> _promptConfig = {};

  final _sttController = StreamController<String>.broadcast();
  
  Map<String, dynamic> get promptConfig => _promptConfig;
  StreamSubscription? _eventSubscription;

  Stream<String> get sttStream => _sttController.stream;

  // 1. Standard Initialization
  Future<void> initialize() async {
    if (_initialized || !Platform.isAndroid) return;
    try {
      // O11: Load external prompts for engineering
      String promptConfigStr = '{}';
      try {
        promptConfigStr = await rootBundle.loadString('assets/prompts.json');
        _promptConfig = jsonDecode(promptConfigStr) as Map<String, dynamic>;
        LogService.info('[AiChannel] Loaded external prompts from assets.');
      } catch (e) {
        LogService.info('[AiChannel] Could not load assets/prompts.json, using defaults: $e');
      }

      await _method.invokeMethod('initialize', {'promptConfig': promptConfigStr});
      _initialized = true;
      LogService.info('[AiChannel] Pipeline initialized.');
      _startEventChannelListener();
    } on PlatformException catch (e) {
      LogService.error('[AiChannel] initialize failed: $e');
    }
  }

  void _startEventChannelListener() {
    _eventSubscription?.cancel();
    _eventSubscription = _event.receiveBroadcastStream().listen((event) {
      if (event is String) {
        if (event.startsWith('__STT__')) {
          _sttController.add(event.substring(7));
        }
      }
    }, onError: (e) {
      LogService.error('[AiChannel] EventChannel error: $e');
    });
  }

  // 2. RESTORED: Native VLM Initialization
  Future<bool> initNativeVLM({
    required String modelPath,
    required String projectorPath,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final bool success = await _method.invokeMethod<bool>('initNativeVLM', {
        'modelPath': modelPath,
        'projectorPath': projectorPath,
      }) ?? false;
      _initialized = success;
      return success;
    } catch (e) {
      LogService.error('[AiChannel] initNativeVLM error: $e');
      return false;
    }
  }

  // 3. RESTORED: warmUp
  Future<void> warmUp() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('warmUp');
    } catch (e) {
      LogService.error('[AiChannel] warmUp error: $e');
    }
  }

  Stream<String> getSttStream() => _sttController.stream;

  // 4. Core Response Streaming
  Stream<String> generateResponse({
    required List<Message> history,
    String? imagePath,
    List<String>? retrievedContext,
    String systemPrompt = 'You are EdgeMind, a helpful offline AI assistant.',
    double temperature = 0.7,
    String? sessionId,
  }) async* {
    if (!Platform.isAndroid) {
      yield 'Platform not supported for local inference.';
      return;
    }

    try {
      final messages = history.map((m) => {
        'role': m.role,
        'content': m.content,
      }).toList();

      // Ensure naming matches Kotlin's 'generateResponse'
      _method.invokeMethod('generateResponse', {
        'messages': messages,
        'imagePath': imagePath,
        'retrievedContext': retrievedContext ?? [],
        'systemPrompt': systemPrompt,
        'temperature': temperature,
        if (sessionId != null) 'sessionId': sessionId,
      });

      await for (final event in _event.receiveBroadcastStream()) {
        final token = event as String;
        if (token == '[DONE]') return;
        if (token.startsWith('__STT__')) continue; // Skip STT events in generation stream
        yield token;
      }
    } on PlatformException catch (e) {
      yield '\n[Error: ${e.message}]';
    }
  }

  // 5. RESTORED: queryDocuments
  Future<List<String>> queryDocuments(String query, {int topK = 5, String? targetSessionId}) async {
    if (!Platform.isAndroid) return [];
    try {
      final result = await _method.invokeMethod<List>('queryDocuments', {
        'query': query,
        'topK': topK,
        if (targetSessionId != null) 'targetSessionId': targetSessionId,
      });
      return result?.cast<String>() ?? [];
    } catch (e) {
      LogService.error('[AiChannel] queryDocuments error: $e');
      return [];
    }
  }

  // 6. RESTORED: launchApp
  Future<bool> launchApp(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('launchApp', {'packageName': packageName}) ?? false;
    } catch (e) {
      return false;
    }
  }

  // Additional Native Bridges
  Future<String> indexDocument(String path, String mimeType, {String? targetSessionId}) async {
    if (!Platform.isAndroid) return 'ERROR: Platform not supported';
    return await _method.invokeMethod<String>('indexDocument', {
      'path': path, 
      'mimeType': mimeType,
      if (targetSessionId != null) 'targetSessionId': targetSessionId,
    }) ?? 'ERROR: Unknown';
  }

  Future<String> extractDocumentText(String path, String mimeType) async {
    if (!Platform.isAndroid) return '';
    try {
      final text = await _method.invokeMethod<String>('extractDocumentText', {
        'path': path,
        'mimeType': mimeType,
      });
      return text ?? '';
    } catch (e) {
      LogService.error('extractDocumentText error: $e');
      return '';
    }
  }

  Future<void> resetContextCache() async {
    if (!Platform.isAndroid) return;
    await _method.invokeMethod('resetCache');
  }

  Future<void> clearDocuments() async {
    if (!Platform.isAndroid) return;
    await _method.invokeMethod('clearDocuments');
  }

  Future<void> clearSessionDocuments(String sessionId) async {
    if (!Platform.isAndroid) return;
    await _method.invokeMethod('clearSessionDocuments', {'sessionId': sessionId});
  }

  Future<List<String>> getIndexedFiles({String sessionId = '_global_rag_folder_'}) async {
    if (!Platform.isAndroid) return [];
    try {
      final result = await _method.invokeMethod<List>('getIndexedFiles', {'sessionId': sessionId});
      return result?.cast<String>() ?? [];
    } catch (e) {
      LogService.error('[AiChannel] getIndexedFiles error: $e');
      return [];
    }
  }

  Future<bool> deleteIndexedFile(String fileName, {String sessionId = '_global_rag_folder_'}) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _method.invokeMethod<bool>('deleteIndexedFile', {
        'sessionId': sessionId,
        'fileName': fileName,
      });
      return result ?? false;
    } catch (e) {
      LogService.error('[AiChannel] deleteIndexedFile error: $e');
      return false;
    }
  }

  // O6: Request runtime permissions for Agent tools
  Future<bool> requestToolPermissions() async {
    if (!Platform.isAndroid) return true;
    try {
      final result = await _method.invokeMethod<bool>('requestToolPermissions');
      return result ?? false;
    } catch (e) {
      LogService.error('[AiChannel] requestToolPermissions error: $e');
      return false;
    }
  }

  Future<String> searchWeb(String query) async {
    if (!Platform.isAndroid) return '';
    return await _method.invokeMethod<String>('searchWeb', {'query': query}) ?? '';
  }

  Future<void> startStt() async => await _method.invokeMethod('startStt');
  Future<void> stopStt() async => await _method.invokeMethod('stopStt');
  Future<void> stopTts() async => await _method.invokeMethod('stopTts');
  Future<void> speak(String text) async => await _method.invokeMethod('speak', {'text': text});
  Future<void> cancelGeneration() async => await _method.invokeMethod('cancelGeneration');
}