import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../../components/aurora_background.dart';
import '../../components/glass_container.dart';
import '../../services/network_download_service.dart';
import '../../services/logger.dart';
import 'registration_screen.dart';

class ModelDownloadScreen extends StatefulWidget {
  final bool isFromSettings;
  const ModelDownloadScreen({super.key, this.isFromSettings = false});

  @override
  State<ModelDownloadScreen> createState() => _ModelDownloadScreenState();
}

class _ModelDownloadScreenState extends State<ModelDownloadScreen> {
  final _downloadService = NetworkDownloadService();
  bool _isDownloading = false;
  double _progress = 0.0;
  String _statusMessage = 'AI Components Required'; // Changed from "Preparing..."
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // REMOVED _startDownload() from here to prevent auto-start
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _statusMessage = 'Downloading components...';
    });

    try {
      // The service already handles resume via Range headers
      await _downloadService.downloadDefaultModels(
        onProgress: (progress, received, total) {
          if (mounted) {
            setState(() {
              _progress = progress;
              if (total != null) {
                _statusMessage = "Downloading: ${(received / 1024 / 1024).toStringAsFixed(1)} MB / ${(total / 1024 / 1024).toStringAsFixed(1)} MB";
              }
            });
          }
        },
        onDone: () {
          if (mounted) _finishSetup();
        },
      );
    } catch (e) {
      LogService.error('Download failed: $e');
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _errorMessage = 'Download interrupted. Tap "Resume" to continue.';
        });
      }
    }
  }

  Future<void> _importLocalModel() async {
    try {
      // IMPORTANT: allowMultiple must be true to get both GGUF and Projector
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: true, 
      );

      if (result != null && result.files.isNotEmpty) {
        setState(() {
          _isDownloading = true;
          _statusMessage = 'Verifying and Importing files...';
          _errorMessage = null;
        });

        final files = result.paths
            .where((path) => path != null)
            .map((path) => File(path!))
            .toList();
            
        await _downloadService.importLocalModels(files);
        
        // Final check to see if both components are now present
        if (await _downloadService.isDefaultModelReady()) {
          if (mounted) _finishSetup();
        } else {
          setState(() {
            _isDownloading = false;
            _errorMessage = 'Import failed. Please ensure you select a valid .litertlm or .tflite model file.';
          });
        }
      }
    } catch (e) {
      LogService.error('Import failed: $e');
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _errorMessage = 'Failed to import local file: $e';
        });
      }
    }
  }

  void _finishSetup() {
    if (widget.isFromSettings) {
      // Coming from Settings — just go back, don't trigger onboarding
      Navigator.pop(context);
      return;
    }
    // First-time onboarding flow
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const RegistrationScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuroraBackground(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: GlassContainer(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_download_outlined, size: 80, color: Color(0xFF468F82)),
                    const SizedBox(height: 24),
                    Text(
                      'AI Core Setup',
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    if (_errorMessage != null) ...[
                      const Icon(Icons.info_outline, color: Colors.orangeAccent, size: 32),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.orangeAccent),
                        textAlign: TextAlign.center,
                      ),
                    ] else ...[
                      Text(
                        _statusMessage,
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    ],

                    const SizedBox(height: 8),
                    Text(
                      'Required space: ${_downloadService.defaultModelDisplaySize}',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    const SizedBox(height: 24),

                    if (_isDownloading) ...[
                      LinearProgressIndicator(
                        value: _progress > 0 ? _progress : null,
                        backgroundColor: Colors.white12,
                        color: const Color(0xFF468F82),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${(_progress * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _startDownload,
                          icon: const Icon(Icons.download),
                          label: Text(_progress > 0 ? 'Resume Download' : 'Start Download'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF468F82),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),
                    const Divider(color: Colors.white24),
                    const SizedBox(height: 12),
                    
                    OutlinedButton.icon(
                      onPressed: _isDownloading ? null : _importLocalModel,
                      icon: const Icon(Icons.file_present, size: 18),
                      label: const Text('Import Model File Manually'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}