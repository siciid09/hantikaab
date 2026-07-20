import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// ============================================================================
// 🎨 THEME & COLORS (Hantikaab Ecosystem)
// ============================================================================
class HKChatColors {
  static const Color primary = Color(0xFF0052FF);
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Colors.white;
  static const Color textMain = Color(0xFF020617);
  static const Color textSub = Color(0xFF64748B);
  static const Color chatBubbleMe = Color(0xFF0052FF);
  static const Color chatBubbleThem = Colors.white;
  static const Color success = Color(0xFF10B981);
  static const Color border = Color(0xFFE2E8F0);
  static const Color urgentRed = Color(0xFFEF4444); // Added urgentRed
}

// ============================================================================
// 📦 STATE ACCESS (Required if used independently)
// ============================================================================
// Assuming you have HKState globally available as defined in previous steps.
// If using Provider/Riverpod, access it accordingly.
// For this standalone file, we will fetch Auth state directly inside the widget.

// ============================================================================
// 🚀 MAIN CHAT VIEW (Real Firebase Implementation)
// ============================================================================
class ChatCenter extends StatefulWidget {
  const ChatCenter({super.key});

  @override
  State<ChatCenter> createState() => _ChatCenterState();
}

class _ChatCenterState extends State<ChatCenter> {
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? _currentUser;
  bool _isTyping = false; // Used to simulate agent typing locally if needed

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
  }

  // --- 🔴 LOGIC: SEND MESSAGE TO FIRESTORE ---
  Future<void> _sendMessage() async {
    if (_msgController.text.trim().isEmpty || _currentUser == null) return;

    String msgText = _msgController.text.trim();
    _msgController.clear();

    HapticFeedback.lightImpact();

    try {
      // Create a document in the global 'eshop_support' collection
      await _db.collection('eshop_support').add({
        'userId': _currentUser!.uid,
        'userName': _currentUser!.displayName ?? 'Customer',
        'message': msgText,
        'isFromUser': true,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'sent' // Can be updated by admin panel to 'seen'
      });

      _scrollToBottom();
    } catch (e) {
      debugPrint("Error sending message: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text("Failed to send message. Please check your connection.")),
      );
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0, // Because ListView is reversed
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 🛡️ GUARD: Ensure user is logged in (even anonymously via Lazy Login)
    if (_currentUser == null) {
      return Scaffold(
        backgroundColor: HKChatColors.background,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline,
                  size: 64, color: HKChatColors.textSub.withOpacity(0.5)),
              const SizedBox(height: 16),
              const Text(
                "Sign in to use Support",
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: HKChatColors.textMain),
              ),
              const SizedBox(height: 8),
              const Text("Please create an account in the Profile tab.",
                  style: TextStyle(color: HKChatColors.textSub)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: HKChatColors.background,
      appBar: _buildCustomAppBar(),
      body: Column(
        children: [
          Expanded(
            child: _buildFirebaseMessageStream(),
          ),
          _buildGlassmorphicInputBar(),
        ],
      ),
    );
  }

  // ==========================================================================
  // 🧩 UI COMPONENTS
  // ==========================================================================

  PreferredSizeWidget _buildCustomAppBar() {
    return AppBar(
      backgroundColor: HKChatColors.surface,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new,
            color: HKChatColors.textMain, size: 20),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          Stack(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                    color: HKChatColors.primary, shape: BoxShape.circle),
                child: const Icon(Icons.support_agent,
                    color: Colors.white, size: 24),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      color: HKChatColors.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2)),
                ),
              )
            ],
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text("Hantikaab Concierge",
                  style: TextStyle(
                      color: HKChatColors.textMain,
                      fontSize: 16,
                      fontWeight: FontWeight.w900)),
              Text("Online • Typically replies in minutes",
                  style: TextStyle(
                      color: HKChatColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.bold)),
            ],
          )
        ],
      ),
      actions: [
        IconButton(
            icon: const Icon(Icons.more_vert, color: HKChatColors.textMain),
            onPressed: () {}),
      ],
    );
  }

  // --- 🔴 REAL FIREBASE CHAT STREAM ---
  Widget _buildFirebaseMessageStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('eshop_support')
          .where('userId', isEqualTo: _currentUser!.uid)
          .orderBy('timestamp',
              descending: true) // Important: descending for reversed list
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
              child: Text("Error: ${snapshot.error}",
                  style: TextStyle(color: HKChatColors.urgentRed)));
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: HKChatColors.primary));
        }

        var docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                        color: HKChatColors.primary.withOpacity(0.05),
                        shape: BoxShape.circle),
                    child: const Icon(Icons.waving_hand,
                        size: 40, color: HKChatColors.primary)),
                const SizedBox(height: 16),
                const Text("Start a conversation",
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const Text("Ask us about orders, products, or selling.",
                    style: TextStyle(color: HKChatColors.textSub)),
              ],
            ),
          );
        }

        return ListView.builder(
          controller: _scrollController,
          reverse: true, // Newest messages at the bottom
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            var data = docs[index].data() as Map<String, dynamic>;
            bool isMe = data['isFromUser'] ?? true;
            String text = data['message'] ?? '';
            Timestamp? ts = data['timestamp'];
            String status = data['status'] ?? 'sent';

            return _buildMessageBubble(text, isMe, ts?.toDate(), status);
          },
        );
      },
    );
  }

  Widget _buildMessageBubble(
      String text, bool isMe, DateTime? time, String status) {
    String timeStr = time != null
        ? "${time.hour}:${time.minute.toString().padLeft(2, '0')}"
        : "Just now";

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment:
                isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMe) ...[
                const CircleAvatar(
                    radius: 14,
                    backgroundColor: HKChatColors.primary,
                    child: Icon(Icons.support_agent,
                        size: 16, color: Colors.white)),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: BoxDecoration(
                    color: isMe
                        ? HKChatColors.chatBubbleMe
                        : HKChatColors.chatBubbleThem,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(24),
                      topRight: const Radius.circular(24),
                      bottomLeft: Radius.circular(isMe ? 24 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 24),
                    ),
                    boxShadow: [
                      if (!isMe)
                        BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                    ],
                  ),
                  child: Text(text,
                      style: TextStyle(
                          color: isMe ? Colors.white : HKChatColors.textMain,
                          fontSize: 15,
                          height: 1.4)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(timeStr,
                  style: const TextStyle(
                      fontSize: 10,
                      color: HKChatColors.textSub,
                      fontWeight: FontWeight.bold)),
              if (isMe) ...[
                const SizedBox(width: 4),
                _buildStatusTick(status),
              ]
            ],
          )
        ],
      ),
    );
  }

  Widget _buildStatusTick(String status) {
    IconData icon;
    Color color;
    switch (status) {
      case 'seen':
        icon = Icons.done_all;
        color = Colors.blue;
        break;
      case 'delivered':
        icon = Icons.done_all;
        color = HKChatColors.textSub;
        break;
      default:
        icon = Icons.check;
        color = HKChatColors.textSub;
    }
    return Icon(icon, size: 14, color: color);
  }

  Widget _buildGlassmorphicInputBar() {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          // 🔥 FIX: Reduced bottom padding from 110 to 85 to move the bar down
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 85),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.8),
            border:
                Border(top: BorderSide(color: Colors.black.withOpacity(0.05))),
          ),
          child: Row(
            children: [
              IconButton(
                  icon: const Icon(Icons.add_photo_alternate_outlined,
                      color: HKChatColors.textSub, size: 28),
                  onPressed: () {}),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                      color: HKChatColors.background,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: HKChatColors.border)),
                  child: TextField(
                    controller: _msgController,
                    decoration: const InputDecoration(
                        hintText: "Type your message...",
                        border: InputBorder.none,
                        hintStyle: TextStyle(color: HKChatColors.textSub)),
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _sendMessage,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                      color: HKChatColors.primary, shape: BoxShape.circle),
                  child: const Icon(Icons.send_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
