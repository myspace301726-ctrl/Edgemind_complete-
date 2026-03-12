import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../services/database_service.dart';
import '../services/file_processor.dart';
import '../services/ai_channel_service.dart';
import 'auth/set_pin_screen.dart';
import 'auth/model_download_screen.dart';
import 'rag_manager_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _db = DatabaseService();
  double _temperature = 0.7;
  double _fontSize = 14.0;
  String _documentFolder = '';
  final List<Map<String, String>> _models = [];
  List<String> _indexedFiles = [];
  bool _loadingFiles = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadModels();
    _loadIndexedFiles();
  }

  Future<void> _loadSettings() async {
    final t = await _db.getTemperature();
    final f = await _db.getFontSize();
    final d = await _db.getDocumentFolder();
    setState(() {
      _temperature = t;
      _fontSize = f;
      _documentFolder = d;
    });
  }

  Future<void> _loadModels() async {
    _models.clear();
    try {
      final ext = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
      final dir = Directory('${ext.path}/em_models');
      if (await dir.exists()) {
        for (final entry in dir.listSync()) {
          final lowerPath = entry.path.toLowerCase();
          if (lowerPath.endsWith('.tflite') || lowerPath.endsWith('.litertlm') || lowerPath.endsWith('.task')) {
            try {
              final file = File(entry.path);
              final sizeBytes = file.lengthSync();
              final sizeMB = (sizeBytes / 1024 / 1024).toStringAsFixed(0);
              final name = entry.uri.pathSegments.last;
              _models.add({
                'name': name,
                'path': entry.path,
                'sizeMB': sizeMB,
              });
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _loadIndexedFiles() async {
    setState(() => _loadingFiles = true);
    try {
      final files = await AiChannelService().getIndexedFiles();
      setState(() {
        _indexedFiles = files;
        _loadingFiles = false;
      });
    } catch (e) {
      setState(() => _loadingFiles = false);
    }
  }

  Future<void> _addGlobalDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'txt'],
      allowMultiple: true,
    );
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adding documents to Global Knowledge Base...')));
      for (final file in result.files) {
        if (file.path != null) {
          await FileProcessor().processFile(file.path!, 'document', targetSessionId: '_global_rag_folder_', indexIntoVectorDb: true);
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added ${result.files.length} documents!')));
        _loadIndexedFiles(); // Refresh the list
      }
    }
  }

  Future<void> _clearGlobalKnowledge() async {
    // Confirm before clearing
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142535),
        title: const Text('Clear Knowledge Base', style: TextStyle(color: Colors.white)),
        content: const Text('This will delete all indexed documents permanently. Are you sure?', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await AiChannelService().clearSessionDocuments('_global_rag_folder_');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Global Knowledge Base cleared.')));
        _loadIndexedFiles(); // Refresh
      }
    }
  }

  Future<void> _deleteModel(String path, String name, String sizeMB) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142535),
        title: const Text('Delete Model', style: TextStyle(color: Colors.white)),
        content: Text('Delete "$name" ($sizeMB MB)? This will free up storage space.', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await File(path).delete();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted $name — freed $sizeMB MB')));
          _loadModels();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
        }
      }
    }
  }

  void _showKeepOrDeleteDialog() {
    // Show after returning from model download, if multiple models exist
    if (_models.length <= 1) return;
    
    // Find non-active models (all except first)
    final oldModels = _models.sublist(1);
    final totalOldSizeMB = oldModels.fold<int>(0, (sum, m) => sum + (int.tryParse(m['sizeMB'] ?? '0') ?? 0));
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF142535),
        title: const Text('Multiple Models Found', style: TextStyle(color: Colors.white)),
        content: Text(
          'You have ${oldModels.length} old model(s) taking up ~$totalOldSizeMB MB.\n\nWould you like to keep them or delete to free space?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep All'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              for (final m in oldModels) {
                try {
                  await File(m['path']!).delete();
                } catch (_) {}
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Deleted ${oldModels.length} old model(s) — freed ~$totalOldSizeMB MB')),
                );
                _loadModels();
              }
            },
            child: const Text('Delete Old Models', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _changePin() async {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetPinScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1825),
      appBar: AppBar(
        title: Text('Settings', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSectionHeader('AI Parameters'),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Temperature: ${_temperature.toStringAsFixed(1)}', style: const TextStyle(color: Colors.white)),
                Slider(
                  value: _temperature,
                  min: 0.0,
                  max: 1.5,
                  divisions: 15,
                  activeColor: const Color(0xFF468F82),
                  onChanged: (val) {
                    setState(() => _temperature = val);
                    _db.saveTemperature(val);
                  },
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('Higher values make the AI more creative, lower values more deterministic.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          
          _buildSectionHeader('Appearance'),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Chat Font Size: ${_fontSize.round()}', style: const TextStyle(color: Colors.white)),
                Slider(
                  value: _fontSize,
                  min: 11,
                  max: 20,
                  divisions: 9,
                  activeColor: const Color(0xFF468F82),
                  onChanged: (val) {
                    setState(() => _fontSize = val);
                    _db.saveFontSize(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          _buildSectionHeader('Global Knowledge Base (RAG Mode)'),
          _buildCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_special, color: Color(0xFF468F82)),
              title: const Text('Manage Knowledge Base', style: TextStyle(color: Colors.white)),
              subtitle: const Text('Add, view, and delete RAG documents', style: TextStyle(color: Colors.white54, fontSize: 12)),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
              onTap: () {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RagManagerScreen()));
              },
            ),
          ),
          const SizedBox(height: 24),

          _buildSectionHeader('Model Management'),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Local Models', style: TextStyle(color: Colors.white)),
                const SizedBox(height: 8),
                if (_models.isEmpty) const Text('No models found.', style: TextStyle(color: Colors.white54, fontSize: 13)),
                ..._models.asMap().entries.map((entry) {
                  final i = entry.key;
                  final m = entry.value;
                  final isFirst = i == 0;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.memory,
                      color: isFirst ? const Color(0xFF468F82) : Colors.white38,
                    ),
                    title: Text(
                      m['name'] ?? '',
                      style: TextStyle(
                        color: isFirst ? Colors.white : Colors.white70,
                        fontWeight: isFirst ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(
                      '${m['sizeMB']} MB${isFirst ? ' • Active' : ''}',
                      style: TextStyle(
                        color: isFirst ? const Color(0xFF468F82) : Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                    trailing: !isFirst ? IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.white38, size: 20),
                      onPressed: () => _deleteModel(m['path']!, m['name']!, m['sizeMB']!),
                    ) : null,
                  );
                }),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ModelDownloadScreen(isFromSettings: true)),
                    ).then((_) {
                      _loadModels();
                      // Fix 11: If new model added and old ones exist, prompt to keep/delete
                      if (_models.length > 1) {
                        _showKeepOrDeleteDialog();
                      }
                    });
                  },
                  icon: const Icon(Icons.cloud_download, color: Colors.white),
                  label: const Text('Add Model via URL', style: TextStyle(color: Colors.white)),
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white24)),
                )
              ],
            ),
          ),
          const SizedBox(height: 24),

          _buildSectionHeader('Security'),
          _buildCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.lock_reset, color: Colors.white),
              title: const Text('Change PIN', style: TextStyle(color: Colors.white)),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
              onTap: _changePin,
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  IconData _getFileIcon(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf;
    if (lower.endsWith('.docx') || lower.endsWith('.doc')) return Icons.description;
    if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) return Icons.table_chart;
    if (lower.endsWith('.txt')) return Icons.text_snippet;
    return Icons.insert_drive_file;
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 4),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.inter(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: child,
    );
  }
}
