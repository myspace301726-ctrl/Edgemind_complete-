import 'package:flutter/foundation.dart';

class LogService {
  static void debug(String msg) {
    if (kDebugMode) debugPrint('[DBG] $msg');
  }

  static void info(String msg) {
    if (kDebugMode) debugPrint('[INF] $msg');
  }

  static void error(String msg) {
    debugPrint('[ERR] $msg');
  }
}
