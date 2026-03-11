import 'package:flutter/material.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../../services/network_download_service.dart';
import '../../services/logger.dart';

class ModelDownloadScreen extends StatefulWidget {
  const ModelDownloadScreen({super.key});

  @override
  State<ModelDownloadScreen> createState() => _ModelDownloadScreenState();
}

class _ModelDownloadScreenState extends State<ModelDownloadScreen> {
  final _downloadService = NetworkDownloadService();
  double _progress = 0.0;
  bool _isDownloading = false;
  String _status = "AI Core Components Missing";

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _status = "Downloading AI Components...";
    });

    try {
      await _downloadService.downloadDefaultModels(
        onProgress: (progress, received, total) {
          setState(() {
            _progress = progress;
            if (total != null) {
              _status = "Downloaded ${(received / 1024 / 1024).toStringAsFixed(1)}MB of ${(total / 1024 / 1024).toStringAsFixed(1)}MB";
            }
          });
        },
        onDone: () {
          setState(() => _isDownloading = false);
          Navigator.of(context).pushReplacementNamed('/registration');
        },
      );
    } catch (e) {
      setState(() {
        _isDownloading = false;
        _status = "Download Failed. Check connection and tap Resume.";
      });
      LogService.error("Download Error: $e");
    }
  }

  Future<void> _handleLocalImport() async {
    // Pick multiple files (the LLM and the Projector)
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );

    if (result != null) {
      List<File> files = result.paths.map((path) => File(path!)).toList();
      setState(() => _status = "Importing local files...");
      
      await _downloadService.importLocalModels(files);
      
      if (await _downloadService.isDefaultModelReady()) {
        Navigator.of(context).pushReplacementNamed('/registration');
      } else {
        setState(() => _status = "Import failed. Ensure you picked both Qwen files.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1825),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_download, size: 80, color: Color(0xFF468F82)),
              const SizedBox(height: 24),
              Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 24),
              if (_isDownloading)
                LinearProgressIndicator(value: _progress, color: const Color(0xFF468F82))
              else ...[
                ElevatedButton(
                  onPressed: _startDownload,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF468F82)),
                  child: const Text("Download AI Core (2.7GB)"),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _handleLocalImport,
                  child: const Text("Import Files Manually", style: TextStyle(color: Colors.white)),
                ),
              ]
            ],
          ),
        ),
      ),
    );
  }
}