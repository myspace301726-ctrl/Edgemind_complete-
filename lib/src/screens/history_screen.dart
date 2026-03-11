import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../services/database_service.dart';

class HistoryScreen extends StatefulWidget {
  final String? currentSessionId;
  final Function(String) onLoadSession;
  final VoidCallback onNewChat;

  const HistoryScreen({
    super.key,
    this.currentSessionId,
    required this.onLoadSession,
    required this.onNewChat,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<ChatSession> _sessions = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessions = await DatabaseService().getSessions();
    if (mounted) setState(() => _sessions = sessions);
  }

  Future<void> _delete(String id) async {
    await DatabaseService().deleteSession(id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1825),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0f1f2e),
        foregroundColor: Colors.white,
        title: Text('Chat History',
            style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: Color(0xFF468F82)),
            onPressed: () {
              Navigator.pop(context);
              widget.onNewChat();
            },
          ),
        ],
      ),
      body: _sessions.isEmpty
          ? Center(
              child: Text('No chat sessions yet',
                  style: GoogleFonts.inter(
                      color: Colors.white38, fontSize: 15)),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _sessions.length,
              itemBuilder: (_, i) {
                final s = _sessions[i];
                final isSelected = s.id == widget.currentSessionId;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF468F82).withOpacity(0.15)
                        : Colors.white.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFF468F82).withOpacity(0.4)
                          : Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 4),
                    title: Text(
                      s.title,
                      style: GoogleFonts.inter(
                        color: isSelected
                            ? Colors.white
                            : Colors.white70,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      _formatDate(s.createdAt),
                      style: GoogleFonts.inter(
                          color: Colors.white30, fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: Colors.white24, size: 18),
                      onPressed: () => _delete(s.id),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      widget.onLoadSession(s.id);
                    },
                  ),
                );
              },
            ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}  ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
