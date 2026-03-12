import 'dart:io';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'ai_channel_service.dart';
import 'logger.dart';

class FileProcessor {
  static final FileProcessor _instance = FileProcessor._internal();
  factory FileProcessor() => _instance;
  FileProcessor._internal();

  /// Process a file based on Chat/RAG mode.
  /// RAG Mode: Returns indexing status.
  /// Chat Mode: Returns extracted text (Small files) or [L_INDEXED] (Large files).
  Future<String> processFile(String filePath, String mime, {String? targetSessionId, bool indexIntoVectorDb = false}) async {
    try {
      if (indexIntoVectorDb) {
        // RAG Mode: permanent vector DB indexing
        final status = await AiChannelService().indexDocument(filePath, mime, targetSessionId: targetSessionId);
        LogService.info('[FileProcessor] Index status for $filePath: $status');
        
        if (status == 'INDEXED') return '[Document indexed successfully]';
        if (status == 'REPLACED') return '[Document content updated and re-indexed]';
        if (status == 'SKIPPED') return '[ℹ️ This document is already indexed. No re-indexing needed.]';
        if (status.startsWith('EMPTY')) return '[⚠️ ${status.replaceFirst('EMPTY: ', '')}]';
        if (status.startsWith('LIMIT')) return '[⚠️ ${status.replaceFirst('LIMIT: ', '')}]';
        if (status.startsWith('WARN_EMBED')) return '[⚠️ ${status.replaceFirst('WARN_EMBED: ', '')}]';
        if (status.startsWith('ERROR')) return '[Indexing failed: ${status.replaceFirst('ERROR: ', '')}]';
        
        return '[Index Status: $status]';
      } else {
        // Chat Mode: transient in-memory extraction with hybrid RAG fallback
        final text = await AiChannelService().extractDocumentText(filePath, mime);
        if (text.isEmpty) return '[Empty Document]';

        final config = AiChannelService().promptConfig['chat_settings'] ?? {};
        final threshold = config['hybrid_threshold_chars'] as int? ?? 5000;

        if (text.length > threshold) {
          LogService.info('[FileProcessor] Large file detected (${text.length} chars). Auto-indexing into session $targetSessionId');
          // Trigger native indexing into the session-specific VectorStore
          final status = await AiChannelService().indexDocument(filePath, mime, targetSessionId: targetSessionId);
          if (status.contains('INDEXED') || status.contains('REPLACED') || status.contains('SKIPPED')) {
            return '[L_INDEXED]'; // Marker for app.dart to use retrieval during generation
          } else {
            return '[Optimization Failed: $status]';
          }
        }
        
        // If file is small, return extracted text
        return text;
      }
    } catch (e) {
      LogService.error('[FileProcessor] Error: $e');
      
      // Desktop/iOS fallback (if native extraction fails or isn't available)
      if (mime == 'document' && filePath.toLowerCase().endsWith('.pdf')) {
        try {
          final bytes = await File(filePath).readAsBytes();
          final doc = PdfDocument(inputBytes: bytes);
          final extractor = PdfTextExtractor(doc);
          final text = extractor.extractText();
          doc.dispose();
          return text.length > 4000 ? text.substring(0, 4000) : text;
        } catch (e2) {
          LogService.error('[FileProcessor] PDF read error: $e2');
          return '[Could not read PDF]';
        }
      }

      if (mime == 'document') {
        try {
          return await File(filePath).readAsString();
        } catch (_) {
          return '[Could not read file]';
        }
      }
    }

    return ''; // Images are handled by vision encoder
  }

  /// Query the vector store for relevant chunks.
  Future<List<String>> retrieveContext(String query, {String? targetSessionId}) async {
    if (!Platform.isAndroid) return [];
    
    final config = AiChannelService().promptConfig['chat_settings'] ?? {};
    final topK = config['max_retrieved_chunks'] as int? ?? 5;
    
    return AiChannelService().queryDocuments(query, topK: topK, targetSessionId: targetSessionId);
  }

  String _mimeFromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    return 'text/plain';
  }
}
