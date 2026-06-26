import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import 'dart:math' as math;
import 'dart:async';

class ChatWidget extends StatefulWidget {
  final String username;
  final List<String> playerNames;
  final String roomCode;
  final String currentUsername;
  final Color? accentColor;
  final double fabBottomOffset;
  final void Function(bool micActive, bool speakerActive)? onVoiceStateChanged;

  const ChatWidget({
    super.key,
    required this.username,
    required this.playerNames,
    required this.roomCode,
    required this.currentUsername,
    this.onVoiceStateChanged,
    this.accentColor,
    this.fabBottomOffset = 100,
  });

  @override
  State<ChatWidget> createState() => ChatWidgetState();
}

class ChatWidgetState extends State<ChatWidget> with TickerProviderStateMixin {
  static const _navy = Color(0xFF201658);
  static const _red = Color(0xFFFF0000);

  bool _chatOpen = false;
  bool _voiceActive = false;
  bool _speakerActive = false;
  int _unreadCount = 0;
  StreamSubscription<ChatMessage>? _incomingSub;

  // Notif bubble
  String? _notifSender;
  String? _notifText;
  late AnimationController _notifCtrl;
  late Animation<double> _notifScale;
  late Animation<double> _notifFade;

  // Chat panel
  late AnimationController _panelCtrl;
  late Animation<double> _panelScale;
  late Animation<double> _panelFade;

  late AnimationController _floatCtrl;
  late Animation<double> _floatAnim;

  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  StreamSubscription<List<ChatMessage>>? _chatSub;
  List<ChatMessage> _messages = [];

  final List<String> _quickTemplates = [
    'Halo semua!',
    'Siap!',
    'Tunggu sebentar',
    'Gas!',
    'GG!',
  ];

  @override
  void initState() {
    super.initState();

    _notifCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _notifScale = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _notifCtrl, curve: Curves.easeOutBack));
    _notifFade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _notifCtrl, curve: Curves.easeOut));

    _panelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _panelScale = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _panelCtrl, curve: Curves.easeOutBack));
    _panelFade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _panelCtrl, curve: Curves.easeOut));
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _floatAnim = Tween<double>(
      begin: 0,
      end: -6,
    ).animate(CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut));

    _messages = List.from(ChatService.instance.messages);
    _chatSub = ChatService.instance.stream.listen((msgs) {
      if (!mounted) return;
      setState(() => _messages = msgs);
      if (_chatOpen) _scrollToBottom();
    });
    _incomingSub = ChatService.instance.incomingStream.listen((msg) {
      if (!mounted) return;
      if (!_chatOpen) {
        setState(() {
          _unreadCount++;
          _notifSender = msg.sender;
          _notifText = msg.text;
        });
        _notifCtrl.forward(from: 0);
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) {
            _notifCtrl.reverse().then((_) {
              if (mounted) setState(() => _notifText = null);
            });
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _notifCtrl.dispose();
    _panelCtrl.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _floatCtrl.dispose();
    super.dispose();
    _chatSub?.cancel();
    _incomingSub?.cancel();
  }

  void receiveMessage(String sender, String text) {
    ChatService.instance.addIncomingMessage(
      ChatMessage(
        sender: sender,
        text: text,
        isMe: false,
        time: DateTime.now(),
      ),
    );
  }

  void _openChat() {
    setState(() {
      _chatOpen = true;
      _unreadCount = 0;
      _notifText = null;
    });
    _notifCtrl.reverse();
    _panelCtrl.forward();
    Future.delayed(const Duration(milliseconds: 350), _scrollToBottom);
  }

  void _closeChat() {
    _panelCtrl.reverse().then((_) {
      if (mounted) setState(() => _chatOpen = false);
    });
  }

  Future<void> _sendMessage([String? template]) async {
    final text = template ?? _inputCtrl.text.trim();
    if (text.isEmpty) return;

    // Push ke service (bukan langsung ke _messages)
    ChatService.instance.addMessage(
      ChatMessage(
        sender: widget.username,
        text: text,
        isMe: true,
        time: DateTime.now(),
      ),
    );

    setState(() => _inputCtrl.clear());
    _scrollToBottom();

    try {
      await ApiService.sendChatMessage(
        roomCode: widget.roomCode,
        username: widget.username,
        message: text,
      );
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // ── Chat panel ──
        if (_chatOpen)
          Positioned(
            bottom: widget.fabBottomOffset + 50,
            right: 40,
            child: ScaleTransition(
              scale: _panelScale,
              alignment: Alignment
                  .bottomRight, // ← muncul dari pojok kanan bawah = arah FAB
              child: FadeTransition(
                opacity: _panelFade,
                child: _buildChatPanel(),
              ),
            ),
          ),

        // ── Notif bubble ──
        if (_notifText != null && !_chatOpen)
          AnimatedBuilder(
            animation: _floatAnim,
            builder: (_, child) => Positioned(
              bottom:
                  (widget.fabBottomOffset - 5) + _floatAnim.value.abs() + 62,
              right: 50,
              child: child!,
            ),
            child: ScaleTransition(
              scale: _notifScale,
              alignment: Alignment.bottomRight, // muncul dari arah FAB
              child: FadeTransition(
                opacity: _notifFade,
                child: _buildNotifBubble(),
              ),
            ),
          ),

        // ── FAB ──
        AnimatedBuilder(
          animation: _floatAnim,
          builder: (_, child) => Positioned(
            bottom: widget.fabBottomOffset + _floatAnim.value.abs(),
            right: 16,
            child: child!,
          ),
          child: GestureDetector(
            onTap: _chatOpen ? _closeChat : _openChat,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: _chatOpen ? _navy : (widget.accentColor ?? _red),
                shape: BoxShape.circle,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      _chatOpen
                          ? Icons.close_rounded
                          : Icons.chat_bubble_rounded,
                      key: ValueKey(_chatOpen),
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  if (!_chatOpen && _unreadCount > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: widget.accentColor != null ? _red : _navy,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          '$_unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNotifBubble() {
    return GestureDetector(
      onTap: _openChat,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: _navy,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(12),
            topRight: Radius.circular(12),
            bottomLeft: Radius.circular(12),
            bottomRight: Radius.circular(3), // ← ekor ke arah FAB
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _notifSender ?? '',
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _notifText ?? '',
              style: const TextStyle(color: Colors.white, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatPanel() {
    final screenH = MediaQuery.of(context).size.height;
    final panelH = screenH * 0.55;

    return Container(
      width: 300,
      height: panelH,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            _buildChatHeader(),
            Expanded(child: _buildMessageList()),
            _buildQuickTemplates(),
            _buildInputRow(),
          ],
        ),
      ),
    );
  }

  Widget _buildChatHeader() {
    return Container(
      color: _navy,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          // Avatar stack
          SizedBox(
            width: (widget.playerNames.length.clamp(1, 4) * 18 + 10).toDouble(),
            height: 28,
            child: Stack(
              children: widget.playerNames
                  .take(4)
                  .toList()
                  .asMap()
                  .entries
                  .map(
                    (e) => Positioned(
                      left: e.key * 18.0,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: [
                            _red,
                            Colors.purple,
                            const Color(0xFF1D9E75),
                            Colors.orange,
                          ][e.key % 4],
                          shape: BoxShape.circle,
                          border: Border.all(color: _navy, width: 1.5),
                        ),
                        child: Center(
                          child: Text(
                            e.value.substring(0, 1).toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF4ADE80),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${widget.playerNames.length} pemain online',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      itemCount: _messages.length,
      itemBuilder: (_, i) {
        final msg = _messages[i];
        if (msg.isSystem) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Center(
              child: Text(
                msg.text,
                style: const TextStyle(color: Colors.grey, fontSize: 10),
              ),
            ),
          );
        }
        return _buildMessageBubble(msg);
      },
    );
  }

  Widget _buildMessageBubble(ChatMessage msg) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: msg.isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!msg.isMe)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Text(
                msg.sender,
                style: const TextStyle(color: Colors.grey, fontSize: 10),
              ),
            ),
          Container(
            constraints: const BoxConstraints(maxWidth: 200),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: msg.isMe ? _navy : const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(12),
                topRight: const Radius.circular(12),
                bottomLeft: Radius.circular(msg.isMe ? 12 : 3),
                bottomRight: Radius.circular(msg.isMe ? 3 : 12),
              ),
            ),
            child: Text(
              msg.text,
              style: TextStyle(
                color: msg.isMe ? Colors.white : Colors.black87,
                fontSize: 12,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
            child: Text(
              _formatTime(msg.time),
              style: const TextStyle(color: Colors.grey, fontSize: 9),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickTemplates() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pesan cepat',
            style: TextStyle(color: Colors.grey, fontSize: 10),
          ),
          const SizedBox(height: 5),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickTemplates
                  .map(
                    (t) => GestureDetector(
                      onTap: () => _sendMessage(t),
                      child: Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _navy, width: 0.8),
                        ),
                        child: Text(
                          t,
                          style: const TextStyle(color: _navy, fontSize: 11),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputRow() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputCtrl,
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Tulis pesan...',
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                filled: true,
                fillColor: const Color(0xFFF5F5F5),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(17),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          const SizedBox(width: 7),
          GestureDetector(
            onTap: () => _sendMessage(),
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: _red,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.send_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


