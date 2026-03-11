import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../services/ai_channel_service.dart';
import '../services/file_processor.dart';

class RagManagerScreen extends StatefulWidget {
  const RagManagerScreen({super.key});

  @override
  State<RagManagerScreen> createState() => _RagManagerScreenState();
}

class _RagManagerScreenState extends State<RagManagerScreen> {
  List<String> _indexedFiles = [];
  bool _isLoading = true;
  bool _isIndexing = false;
  int _indexingProgress = 0;
  int _indexingTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    debugPrint('[RagManager] _loadFiles() called. Fetching indexed files from DB...');
    setState(() => _isLoading = true);
    try {
      final files = await AiChannelService().getIndexedFiles();
      debugPrint('[RagManager] _loadFiles() received ${files.length} files from DB.');
      if (mounted) {
        setState(() {
          _indexedFiles = files;
          _isLoading = false;
        });
      }
    } catch (e, stack) {
      debugPrint('[RagManager] _loadFiles() failed: $e\n$stack');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addDocuments() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'txt'],
      allowMultiple: true,
    );

    if (result == null || result.files.isEmpty) return;

    setState(() {
      _isIndexing = true;
      _indexingProgress = 0;
      _indexingTotal = result.files.length;
    });

    for (int i = 0; i < result.files.length; i++) {
      final file = result.files[i];
      if (file.path != null) {
        setState(() => _indexingProgress = i + 1);
        try {
          await FileProcessor().processFile(
            file.path!,
            'document',
            targetSessionId: '_global_rag_folder_',
            indexIntoVectorDb: true,
          );
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to index ${file.name}: $e')),
            );
          }
        }
      }
    }

    setState(() => _isIndexing = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Indexed ${result.files.length} document(s) successfully!'),
          backgroundColor: const Color(0xFF468F82),
        ),
      );
      _loadFiles(); // Refresh
    }
  }

  Future<void> _deleteFile(String fileName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142535),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Document', style: TextStyle(color: Colors.white)),
        content: Text(
          'Remove "$fileName" from the knowledge base?\n\nThis will delete all indexed chunks from this file.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await AiChannelService().deleteIndexedFile(fileName);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Removed "$fileName" from knowledge base.')),
          );
          _loadFiles();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error removing file: $e')),
          );
        }
      }
    }
  }

  Future<void> _clearAll() async {
    if (_indexedFiles.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142535),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear All Documents', style: TextStyle(color: Colors.white)),
        content: Text(
          'This will permanently delete all ${_indexedFiles.length} documents from the knowledge base.\n\nAre you sure?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      debugPrint('[RagManager] Initiating clearAllDocuments() from UI...');
      try {
        await AiChannelService().clearDocuments();
        debugPrint('[RagManager] clearAllDocuments() successfully returned to UI.');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Knowledge base cleared.')),
          );
          await _loadFiles();
        }
      } catch (e, stack) {
        debugPrint('[RagManager] clearAllDocuments() failed: $e\n$stack');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error clearing knowledge base: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  IconData _getFileIcon(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf;
    if (lower.endsWith('.docx') || lower.endsWith('.doc')) return Icons.description;
    if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) return Icons.table_chart;
    if (lower.endsWith('.txt')) return Icons.text_snippet;
    return Icons.insert_drive_file;
  }

  Color _getFileColor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return Colors.redAccent;
    if (lower.endsWith('.docx') || lower.endsWith('.doc')) return Colors.blueAccent;
    if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) return Colors.green;
    if (lower.endsWith('.txt')) return Colors.orangeAccent;
    return Colors.white54;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1825),
      appBar: AppBar(
        title: Text('Knowledge Base', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_indexedFiles.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Colors.redAccent),
              tooltip: 'Clear All',
              onPressed: _clearAll,
            ),
        ],
      ),
      body: Column(
        children: [
          // Header stats
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A3A4A), Color(0xFF0F2535)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF468F82).withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF468F82).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.folder_special, color: Color(0xFF468F82), size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RAG Knowledge Base',
                        style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isLoading
                            ? 'Loading...'
                            : '${_indexedFiles.length} document${_indexedFiles.length == 1 ? '' : 's'} indexed',
                        style: GoogleFonts.inter(color: Colors.white54, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Indexing progress
          if (_isIndexing)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF468F82).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF468F82).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(color: Color(0xFF468F82), strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Indexing $_indexingProgress of $_indexingTotal...',
                    style: GoogleFonts.inter(color: const Color(0xFF468F82), fontSize: 13),
                  ),
                ],
              ),
            ),

          // File list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF468F82)))
                : _indexedFiles.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _indexedFiles.length,
                        itemBuilder: (ctx, i) => _buildFileCard(_indexedFiles[i]),
                      ),
          ),

          // Add documents button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isIndexing ? null : _addDocuments,
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  label: Text(
                    'Add Documents',
                    style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF468F82),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    disabledBackgroundColor: const Color(0xFF468F82).withValues(alpha: 0.3),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open, size: 64, color: Colors.white.withValues(alpha: 0.15)),
            const SizedBox(height: 16),
            Text(
              'No Documents Yet',
              style: GoogleFonts.inter(color: Colors.white54, fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Add PDFs, DOCX, XLSX, or TXT files to build your\noffline knowledge base for RAG mode.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: Colors.white30, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 24),
            Text(
              'Supports: PDF • DOCX • XLSX • TXT\nMax size: 50 MB per file',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: Colors.white24, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileCard(String fileName) {
    final icon = _getFileIcon(fileName);
    final color = _getFileColor(fileName);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          fileName,
          style: GoogleFonts.inter(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          _getFileType(fileName),
          style: GoogleFonts.inter(color: Colors.white38, fontSize: 12),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
          tooltip: 'Remove',
          onPressed: () => _deleteFile(fileName),
        ),
      ),
    );
  }

  String _getFileType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return 'PDF Document';
    if (lower.endsWith('.docx')) return 'Word Document';
    if (lower.endsWith('.xlsx')) return 'Excel Spreadsheet';
    if (lower.endsWith('.txt')) return 'Text File';
    return 'Document';
  }
}
