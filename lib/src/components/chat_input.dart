import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:ui';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'voice_recording_modal.dart';
import '../models/models.dart';
import '../services/voice_service.dart';
import '../services/image_processor.dart';
import '../services/ai_channel_service.dart';

class ChatInput extends StatefulWidget {
  final Function(String, List<Attachment>, AppMode, bool) onSendMessage;
  final VoidCallback? onCancel;
  final ChatState chatState;

  const ChatInput({
    super.key,
    required this.onSendMessage,
    this.onCancel,
    this.chatState = ChatState.idle,
  });

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final TextEditingController _controller = TextEditingController();
  final List<Attachment> _attachments = [];
  final ImagePicker _imagePicker = ImagePicker();
  bool _isCompressing = false;
  AppMode _appMode = AppMode.chat;

  bool get _isIdle => widget.chatState == ChatState.idle;

  void _handleSend([String? voiceText]) {
    if (!_isIdle) return;
    final text = voiceText ?? _controller.text;
    if ((text.trim().isNotEmpty || _attachments.isNotEmpty) && !_isCompressing) {
      widget.onSendMessage(
          text, List.from(_attachments), _appMode, voiceText != null);
      _controller.clear();
      setState(() => _attachments.clear());
    }
  }

  void _showVoiceModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => VoiceRecordingModal(
        textStream: VoiceService().textStream,
        onStop: () {
          VoiceService().stopListening();
          Navigator.pop(context);
          if (_controller.text.isNotEmpty) _handleSend(_controller.text);
        },
        onCancel: () {
          VoiceService().stopListening();
          Navigator.pop(context);
          _controller.clear();
        },
      ),
    );
    VoiceService().startListening(onResult: (text) {
      if (mounted) setState(() => _controller.text = text);
    });
  }

  Future<void> _pickFiles() async {
    if (!_isIdle) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'xlsx', 'txt'],
        allowMultiple: false,
      );
      if (result != null) {
        final file = result.files.first;
        if (file.path != null) {
          final f = File(file.path!);
          if (await f.length() > 50 * 1024 * 1024) {
             ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document exceeds 50MB limit.')));
             return;
          }
          setState(() {
            _attachments.removeWhere((a) => a.type == 'document');
            _attachments.add(Attachment(
              id: '${DateTime.now().millisecondsSinceEpoch}${file.name}',
              name: file.name,
              type: 'document',
              url: file.path,
            ));
          });
        }
      }
    } catch (e) {
      debugPrint('File picker error: $e');
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (!_isIdle) return;
    
    try {
      final XFile? rawImage = await _imagePicker.pickImage(source: source);
      if (rawImage == null) return;

      setState(() => _isCompressing = true);

      final file = File(rawImage.path);
      
      // Check size limit before processing
      if (!await ImageProcessor.isWithinSizeLimit(file)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${rawImage.name} exceeds 5MB limit.')),
          );
        }
        return;
      }

      final compressedFile = await ImageProcessor.compressImage(file);
      if (compressedFile != null && mounted) {
        setState(() {
          _attachments.removeWhere((a) => a.type == 'image');
          _attachments.add(Attachment(
            id: '${DateTime.now().millisecondsSinceEpoch}',
            name: rawImage.name,
            type: 'image',
            url: compressedFile.path,
          ));
        });
      }
    } catch (e) {
      debugPrint('Image picker error: $e');
    } finally {
      if (mounted) setState(() => _isCompressing = false);
    }
  }

  void _showAttachmentMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Colors.white),
              title: const Text('Camera', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.image_rounded, color: Colors.white),
              title: const Text('Photo Gallery', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.description_rounded, color: Colors.white),
              title: const Text('Document', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                _pickFiles();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _removeAttachment(String id) {
    setState(() => _attachments.removeWhere((a) => a.id == id));
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF468F82);
    final canSend = (_controller.text.trim().isNotEmpty ||
            _attachments.isNotEmpty) && _isIdle && !_isCompressing;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.6),
            border:
                Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildModeSelector(),
              const SizedBox(height: 12),
              if (_attachments.isNotEmpty) _buildAttachmentList(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Unified Attachment Menu Button (Hidden in Search Mode)
                  if (_appMode != AppMode.search && _appMode != AppMode.tool)
                    IconButton(
                      onPressed: _isIdle ? _showAttachmentMenu : null,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.add_circle_outline,
                          color: Colors.white60, size: 24),
                    )
                  else
                    const SizedBox(width: 8), // Padding equivalent for search mode
                  
                  if (_appMode != AppMode.search && _appMode != AppMode.tool)
                    const SizedBox(width: 8),
                    
                  _buildTextField(primaryColor),
                    const SizedBox(width: 8),
                    _buildSendOrStopButton(canSend, primaryColor),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeTab('Chat', AppMode.chat, Icons.chat_bubble_outline),
          _buildModeTab('Search', AppMode.search, Icons.public_rounded),
          _buildModeTab('RAG', AppMode.rag, Icons.folder_shared_outlined),
          _buildModeTab('Tool', AppMode.tool, Icons.build_circle_outlined),
        ],
      ),
    );
  }

  Widget _buildModeTab(String title, AppMode mode, IconData icon) {
    final isSelected = _appMode == mode;
    return GestureDetector(
      onTap: () {
        if (!_isIdle) return;
        setState(() => _appMode = mode);
        // O6: Auto-request permissions when entering Tool mode
        if (mode == AppMode.tool) {
          AiChannelService().requestToolPermissions();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF468F82).withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF468F82).withOpacity(0.5) : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: isSelected ? const Color(0xFF468F82) : Colors.white38),
            const SizedBox(width: 6),
            Text(
              title,
              style: GoogleFonts.inter(
                color: isSelected ? const Color(0xFF468F82) : Colors.white38,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentList() {
    return Container(
      height: 90,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _attachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final a = _attachments[i];
          return Container(
            width: 80,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: Stack(
              children: [
                if (a.type == 'image' && a.url != null)
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(File(a.url!), fit: BoxFit.cover),
                    ),
                  )
                else
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.description_rounded,
                          color: Colors.blueAccent,
                          size: 32,
                        ),
                        const SizedBox(height: 4),
                        Text(a.name,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 10),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                if (_isIdle)
                  Positioned(
                  top: 2,
                  right: 2,
                  child: GestureDetector(
                    onTap: () => _removeAttachment(a.id),
                    child: Container(
                      decoration: const BoxDecoration(
                          color: Colors.black54, shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded,
                          size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTextField(Color primaryColor) {
    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center, // Align icons vertically center
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                enabled: _isIdle,
                maxLines: 5,
                minLines: 1,
                style: GoogleFonts.inter(color: Colors.white, fontSize: 15),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) { if (_isIdle) _handleSend(); },
                decoration: InputDecoration(
                  hintText: _isCompressing ? 'Compressing...' : 
                             (_appMode == AppMode.search ? 'Search online...' : 
                             _appMode == AppMode.rag ? 'Query knowledge base...' :
                             _appMode == AppMode.tool ? 'Set alarm, send SMS...' : 'Ask EdgeMind...'),
                  hintStyle: GoogleFonts.inter(color: Colors.white30, fontSize: 14),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSendOrStopButton(bool canSend, Color primaryColor) {
    if (!_isIdle) {
      // Show Stop button
      return GestureDetector(
        onTap: () {
          if (widget.onCancel != null) widget.onCancel!();
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 0),
          width: 38,
          height: 38,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.redAccent,
          ),
          child: const Icon(Icons.stop_rounded, color: Colors.white, size: 20),
        ),
      );
    }

    return GestureDetector(
      onTap: canSend ? _handleSend : _showVoiceModal,
      child: Container(
        margin: const EdgeInsets.only(bottom: 0),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: canSend
              ? const LinearGradient(
                  colors: [Color(0xFF468F82), Color(0xFF2E7063)])
              : null,
          color: canSend ? null : Colors.white.withValues(alpha: 0.1),
        ),
        child: _isCompressing 
          ? const Padding(padding: EdgeInsets.all(10.0), child: CircularProgressIndicator(color: Colors.white, strokeWidth: 1.5))
          : Icon(
              canSend ? Icons.arrow_upward_rounded : Icons.mic_rounded,
              color: Colors.white,
              size: 18,
            ),
      ),
    );
  }
}
