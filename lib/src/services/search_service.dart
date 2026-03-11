import 'dart:io';
import 'ai_channel_service.dart';
import 'logger.dart';

/// Online search – ONLY used when user explicitly triggers search mode.
/// All network calls are guarded at the Android NetworkGuard level as well.
class SearchService {
  static final SearchService _instance = SearchService._internal();
  factory SearchService() => _instance;
  SearchService._internal();

  Future<String> searchWeb(String query) async {
    LogService.info('[Search] Online search triggered: $query');

    if (Platform.isAndroid) {
      // Delegate to native OnlineSearchHandler
      final result = await AiChannelService().searchWeb(query);
      LogService.info('[Search] Result received, length=${result.length}');
      return result;
    }

    // Desktop fallback (for dev): plain text response
    return '[Online search only available on Android device. Query: "$query"]';
  }
}
