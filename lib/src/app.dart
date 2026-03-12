import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import 'models/models.dart';
import 'components/chat_header.dart';
import 'components/chat_input.dart';
import 'components/chat_message.dart';
import 'components/aurora_background.dart';
import 'screens/settings_screen.dart';
import 'services/ai_channel_service.dart';
import 'services/database_service.dart';
import 'services/voice_service.dart';
import 'services/file_processor.dart';
import 'services/search_service.dart';
import 'services/app_service.dart';
import 'services/logger.dart';

class ChatApp extends StatefulWidget {
  const ChatApp({super.key});

  @override
  State<ChatApp> createState() => _ChatAppState();
}

class _ChatAppState extends State<ChatApp> {
  ChatState _chatState = ChatState.idle;
  bool _isModelLoading = true;
  double _fontSize = 14.0;
  bool _isDarkMode = true;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  List<Message> _messages = [];
  List<ChatSession> _sessions = [];
  String? _currentSessionId;

  @override
  void initState() {
    super.initState();
    _initModel();
    _loadSessions();
    _loadSettings();
  }

  // ─────────────────────────────────────────────
  // Initialization
  // ─────────────────────────────────────────────

  Future<void> _loadSettings() async {
    final s = await DatabaseService().getSettings();
    if (mounted) {
      setState(() {
        _fontSize = (s['fontSize'] as num?)?.toDouble() ?? 14.0;
        _isDarkMode = s['isDarkMode'] ?? true;
      });
    }
  }

  Future<void> _initModel() async {
    try {
      await AiChannelService().initialize();
      await AiChannelService().warmUp();
    } catch (e) {
      LogService.error('Model init failed: $e');
    } finally {
      if (mounted) setState(() => _isModelLoading = false);
    }
  }

  Future<void> _loadSessions() async {
    await DatabaseService().init();
    final sessions = await DatabaseService().getSessions();
    setState(() => _sessions = sessions);

    if (_currentSessionId == null && sessions.isNotEmpty) {
      _loadSession(sessions.first.id);
    } else if (sessions.isEmpty) {
      _startNewChat();
    }
  }

  // ─────────────────────────────────────────────
  // Session management
  // ─────────────────────────────────────────────

  Future<void> _loadSession(String sessionId) async {
    if (_chatState != ChatState.idle) {
      _showCancelPrompt();
      return;
    }
    VoiceService().stop();
    await AiChannelService().resetContextCache();
    final messages = await DatabaseService().loadMessages(sessionId);
    setState(() {
      _currentSessionId = sessionId;
      _messages = messages;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _startNewChat() async {
    if (_chatState != ChatState.idle) {
      _showCancelPrompt();
      return;
    }
    VoiceService().stop();
    await AiChannelService().resetContextCache();
    setState(() {
      _currentSessionId = null;
      _messages = [
        Message(
          id: 'welcome',
          role: 'assistant',
          content: 'Hello! I\'m EdgeMind — your private, on-device AI. How can I help?',
          timestamp: DateTime.now(),
        )
      ];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _deleteSession(String sessionId) async {
    if (_chatState != ChatState.idle && sessionId == _currentSessionId) {
      _showCancelPrompt();
      return;
    }
    await AiChannelService().clearSessionDocuments(sessionId);
    await DatabaseService().deleteSession(sessionId);
    await _loadSessions();
    if (_currentSessionId == sessionId) _startNewChat();
  }

  void _showCancelPrompt() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Response in Progress', style: GoogleFonts.inter(color: Colors.white)),
        content: Text('Wait for the current response to finish, or cancel it?', style: GoogleFonts.inter(color: Colors.white70)),
        backgroundColor: const Color(0xFF0a0f12),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wait', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _handleCancel();
            },
            child: const Text('Cancel Response', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _handleCancel() {
    AiChannelService().cancelGeneration();
    VoiceService().stop();
    if (mounted) {
      setState(() => _chatState = ChatState.idle);
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      });
    }
  }

  // ─────────────────────────────────────────────
  // Message sending
  // ─────────────────────────────────────────────

  void _handleSendMessage(
    String text,
    List<Attachment> attachments,
    AppMode appMode,
    bool isVoiceInput,
  ) async {
    // 0. Handle explicit app launch commands
    if (text.trim().toLowerCase().startsWith('open ')) {
      final appName = text.trim().substring(5).trim();
      if (appName.isNotEmpty) {
        final success = await AppService().launchApp(appName);
        
        // Add feedback message
        final feedback = Message(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          role: 'user',
          content: text,
          timestamp: DateTime.now(),
        );
        final response = Message(
          id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
          role: 'assistant',
          content: success ? 'Opening $appName...' : 'Could not find app: $appName',
          timestamp: DateTime.now(),
        );
        
        setState(() {
          _messages.add(feedback);
          _messages.add(response);
          _chatState = ChatState.idle;
        });
        _scrollToBottom();
        
        if (_currentSessionId == null) {
          _currentSessionId = await DatabaseService().createSession('Open $appName');
          _loadSessions();
        }
        await DatabaseService().saveMessage(_currentSessionId!, feedback);
        await DatabaseService().saveMessage(_currentSessionId!, response);
        
        if (isVoiceInput && success) VoiceService().speak('Opening $appName');
        return;
      }
    }

    // Helper: check if extracted text is a status/error message (not actual document content)
    bool _isStatusMessage(String text) {
      return text.startsWith('[Document indexed') ||
             text.startsWith('[Document content updated') ||
             text.startsWith('[ℹ️') ||
             text.startsWith('[⚠️') ||
             text.startsWith('[ERROR') ||
             text.startsWith('[Index Status') ||
             text.startsWith('[Indexing failed');
    }

    // 1. Ensure session before processing attachments so we have an ID for RAG
    if (_currentSessionId == null) {
      _currentSessionId = await DatabaseService().createSession(
        text.length > 30 ? '${text.substring(0, 30)}...' : text,
      );
      _loadSessions();
    }

    String augmentedContent = text;
    String? imagePath;

    // Fix 16: Stop any ongoing TTS when user sends a new message
    VoiceService().stop();

    // Hard state machine: RETRIEVING first (for documents)
    setState(() => _chatState = ChatState.retrieving);

    for (final a in attachments) {
      if (a.type == 'document' && a.url != null) {
        // RAG mode: index permanently. Chat mode: extract text dynamically into the prompt.
        final extracted = await FileProcessor().processFile(
          a.url!, 
          a.type, 
          targetSessionId: _currentSessionId,
          indexIntoVectorDb: (appMode == AppMode.rag)
        );
        if (extracted == '[L_INDEXED]') {
          // Large file was auto-indexed into the session. 
          // We don't inject text directly to keep the prompt slim.
          LogService.info('[App] Large attachment detected for ${a.name}, will use session retrieval.');
        } else if (_isStatusMessage(extracted)) {
          // Status/error messages — show as SnackBar but don't inject into prompt
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(extracted.replaceAll(RegExp(r'[\[\]⚠️ℹ️]'), '').trim()),
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else {
          final structural = AiChannelService().promptConfig['structural_prompts'] ?? {};
          final prefix = structural['attachment_prefix'] ?? '\n\n<<<Attachment Content: ';
          final suffix = structural['attachment_suffix'] ?? '>>>';
          augmentedContent += '$prefix$extracted$suffix';
        }
      } else if (a.type == 'image' && a.url != null) {
        imagePath = a.url; // First image for vision encoder
      }
    }

    final userMessage = Message(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'user',
      content: augmentedContent,
      attachments: attachments.isNotEmpty ? attachments : null,
      timestamp: DateTime.now(),
    );

    setState(() {
      _messages.add(userMessage);
    });
    _scrollToBottom();

    // Save message
    await DatabaseService().saveMessage(_currentSessionId!, userMessage);

    try {
      if (appMode == AppMode.search) {
        // ── Online search path ──
        final result = await SearchService().searchWeb(text);
        if (!mounted) return;
        final aiMsg = Message(
          id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
          role: 'assistant',
          content: result,
          timestamp: DateTime.now(),
        );
        setState(() {
          _messages.add(aiMsg);
          _chatState = ChatState.idle;
        });
        _scrollToBottom();
        await DatabaseService().saveMessage(_currentSessionId!, aiMsg);
        if (isVoiceInput) VoiceService().speak(result);
      } else {
        // ── Offline AI path ──

        // 2b. Retrieve relevant document context based on mode
        List<String> retrievedContext = [];
        final hasDocAttachment = attachments.any((a) => a.type == 'document');
        
        if (appMode == AppMode.rag) {
          // Strict RAG Mode: Only search the global database
          retrievedContext = await FileProcessor().retrieveContext(text, targetSessionId: "_global_rag_folder_");
        } else if (_messages.length > 0 || hasDocAttachment) {
          // Chat Mode: Search if there were previously indexed documents in this chat 
          // OR if we just auto-indexed a large attachment in this turn.
          retrievedContext = await FileProcessor().retrieveContext(text, targetSessionId: _currentSessionId);
        }

        final settings = await DatabaseService().getSettings();
        
        // Define strict prompting based on mode
        final personalities = AiChannelService().promptConfig['personalities'] ?? {};
        String systemPrompt = settings['systemPrompt'] as String? ?? 
                             personalities['default'] ?? 
                             'You are EdgeMind, a helpful offline AI assistant.';

        if (appMode == AppMode.rag) {
          systemPrompt = personalities['rag'] ?? "You are a strict document assistant. Answer ONLY using the provided Retrieved Documents Context. Do NOT use your general knowledge. If the answer is not in the text, say 'I don't know based on the provided documents'.";
        } else if (appMode == AppMode.tool) {
          systemPrompt = personalities['tool'] ?? "You are EdgeMind Agent. You can perform device actions using tools. When the user asks you to perform an action like setting an alarm, sending a message, creating a calendar event, etc., output a JSON tool call. For general questions, answer normally without using tools. [TOOL_MODE]";
        }
        final temperature =
            (settings['temperature'] as num?)?.toDouble() ?? 0.7;

        final aiMsgId =
            (DateTime.now().millisecondsSinceEpoch + 1).toString();

        setState(() {
          _messages.add(Message(
            id: aiMsgId,
            role: 'assistant',
            content: '',
            timestamp: DateTime.now(),
          ));
          if (imagePath != null) {
            _chatState = ChatState.visionProcessing;
          } else {
            _chatState = ChatState.generating;
          }
        });

        final fullBuf = StringBuffer();

        await for (final token in AiChannelService().generateResponse(
          history: _messages,
          imagePath: imagePath,
          retrievedContext: retrievedContext,
          systemPrompt: systemPrompt,
          temperature: temperature,
          sessionId: _currentSessionId,
        )) {
          if (!mounted || _chatState == ChatState.idle) break; // Check cancel
          
          if (token.contains('\n⚙️ Executing action...\n')) {
            setState(() => _chatState = ChatState.usingTool);
            continue; // Don't print this system trace to the actual chat bubble
          }
          
          if (token.contains('✅ Observation from')) {
            setState(() => _chatState = ChatState.generating);
            continue;
          }

          if (token == '__CLEAR_TEXT__') {
            setState(() {
              final idx = _messages.indexWhere((m) => m.id == aiMsgId);
              if (idx != -1) {
                _messages[idx] = _messages[idx].copyWith(content: '');
              }
            });
            fullBuf.clear();
            continue;
          }

          if (_chatState == ChatState.visionProcessing || _chatState == ChatState.usingTool) {
            setState(() => _chatState = ChatState.generating);
          }

          fullBuf.write(token);
          setState(() {
            final idx = _messages.indexWhere((m) => m.id == aiMsgId);
            if (idx != -1) {
              _messages[idx] = _messages[idx].copyWith(
                content: _messages[idx].content + token,
              );
            }
          });
          _scrollToBottom();
        }

        if (_chatState == ChatState.idle) return; // Cancelled

        final finalMsg = _messages.firstWhere((m) => m.id == aiMsgId);
        await DatabaseService().saveMessage(_currentSessionId!, finalMsg);

        if (isVoiceInput || (settings['autoRead'] == true)) {
          setState(() => _chatState = ChatState.speaking);
          await VoiceService().speak(fullBuf.toString());
        }

        if (mounted && _chatState != ChatState.idle) {
          setState(() => _chatState = ChatState.idle);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chatState = ChatState.idle;
        _messages.add(Message(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          role: 'assistant',
          content: 'Error: $e',
          timestamp: DateTime.now(),
        ));
      });
    }
  }

  // ─────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.black,
      drawer: _buildDrawer(),
      body: Stack(
        children: [
          if (_isDarkMode) const AuroraBackground(),
          SafeArea(
            child: Column(
              children: [
                  // Glass App Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter:
                            ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          color: Colors.white.withOpacity(0.05),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.menu_rounded,
                                    color: Colors.white),
                                onPressed: () => _scaffoldKey.currentState
                                    ?.openDrawer(),
                              ),
                              Expanded(
                                child: ChatHeader(
                                    isLoading: _isModelLoading),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: _buildChatView()),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: const Color(0xFF0a0f12),
      child: Column(
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.white12)),
            ),
            child: Center(
              child: Text('Chat History',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontSize: 20)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add, color: Color(0xFF468F82)),
            title: Text('New Chat',
                style: GoogleFonts.inter(color: const Color(0xFF468F82))),
            onTap: () {
              Navigator.pop(context);
              _startNewChat();
            },
          ),
          const Divider(color: Colors.white10),
          Expanded(
            child: ListView.builder(
              itemCount: _sessions.length,
              itemBuilder: (_, i) {
                final s = _sessions[i];
                final isSel = s.id == _currentSessionId;
                return ListTile(
                  title: Text(s.title,
                      style: GoogleFonts.inter(
                        color: isSel ? Colors.white : Colors.white70,
                        fontWeight: isSel
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  selected: isSel,
                  selectedTileColor: Colors.white10,
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 18, color: Colors.white24),
                    onPressed: () => _deleteSession(s.id),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _loadSession(s.id);
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Colors.white12)),
            ),
            child: ListTile(
              leading: const Icon(Icons.settings_rounded,
                  color: Colors.white),
              title: Text('Settings',
                  style: GoogleFonts.inter(color: Colors.white)),
              onTap: () {
                if (_chatState != ChatState.idle) {
                  _showCancelPrompt();
                  return;
                }
                Navigator.pop(context); // close drawer
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ).then((_) => _loadSettings());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatView() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 20),
            itemCount: _messages.length,
            itemBuilder: (_, i) => ChatMessageWidget(
              message: _messages[i],
              fontSize: _fontSize,
            ),
          ),
        ),
        if (_chatState != ChatState.idle) _buildStateIndicator(),
        ChatInput(
          onSendMessage: _handleSendMessage,
          onCancel: _handleCancel,
          chatState: _chatState,
        ),
      ],
    );
  }

  Widget _buildStateIndicator() {
    String text = 'PROCESSING...';
    switch (_chatState) {
      case ChatState.retrieving: text = 'SEARCHING DOCUMENTS...'; break;
      case ChatState.visionProcessing: text = 'ANALYZING IMAGE...'; break;
      case ChatState.usingTool: text = 'USING TOOL...'; break;
      case ChatState.generating: text = 'GENERATING...'; break;
      case ChatState.speaking: text = 'SPEAKING...'; break;
      default: break;
    }

    return Container(
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF468F82).withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ...List.generate(9, (i) => Container(
                    width: 3,
                    height: 10 + (i % 3 * 5).toDouble(),
                    margin:
                        const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF468F82),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  )
                      .animate(
                          onPlay: (c) => c.repeat(reverse: true))
                      .scaleY(
                        begin: 0.5,
                        end: 1.5,
                        duration: 400.ms,
                        delay: (i * 100).ms,
                      )),
          const SizedBox(width: 12),
          Text(
            text,
            style: const TextStyle(
              color: Color(0xFF468F82),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }
}
