// lib/app/screens/notify.dart (REFACTORED)

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

// --- DATA MODEL for a Notification ---
class AppNotification {
  final String id;
  final String title;
  final String message;
  final String type;
  final bool isRead;
  final Timestamp createdAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return AppNotification(
      id: doc.id,
      title: data['title'] ?? 'No Title',
      message: data['message'] ?? 'No message content.',
      type: data['type'] ?? 'general',
      isRead: data['isRead'] ?? false,
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

// --- Notification Screen UI ---
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late Stream<List<AppNotification>> _notificationsStream;
  late String _storeId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _storeId = authProvider.storeId ?? '';
    _initializeStream();
  }

  void _initializeStream() {
    if (_storeId.isEmpty) {
      _notificationsStream = Stream.value([]);
    } else {
      _notificationsStream = FirebaseFirestore.instance
          .collection('notifications')
          .where('storeId', isEqualTo: _storeId)
          .orderBy('createdAt', descending: true)
          .limit(50) // Limit to the last 50 notifications for performance
          .snapshots()
          .map((snapshot) => snapshot.docs
              .map((doc) => AppNotification.fromFirestore(doc))
              .toList());
    }
  }

  Future<void> _markAsRead(String notificationId) async {
    if (_storeId.isEmpty) return;
    await FirebaseFirestore.instance
        .collection('notifications')
        .doc(notificationId)
        .update({'isRead': true});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Notifications', style: GoogleFonts.poppins()),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<AppNotification>>(
        stream: _notificationsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return _buildEmptyState();
          }

          final notifications = snapshot.data!;
          return ListView.builder(
            itemCount: notifications.length,
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return _NotificationCard(
                notification: notification,
                onTap: () {
                  if (!notification.isRead) {
                    _markAsRead(notification.id);
                  }
                  // TODO: Implement navigation based on notification.metadata if needed
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Ionicons.notifications_off_outline,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 20),
          Text(
            'No New Notifications',
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'You\'re all caught up!',
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }
}

// --- Reusable Notification Card Widget ---
class _NotificationCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotificationCard({required this.notification, required this.onTap});

  // Helper to get icon and color based on notification type
  Map<String, dynamic> _getAppearance(String type) {
    switch (type) {
      case 'sale_milestone':
        return {
          'icon': Ionicons.trophy_outline,
          'color': Colors.amber.shade700
        };
      case 'low_stock':
        return {
          'icon': Ionicons.warning_outline,
          'color': Colors.orange.shade800
        };
      case 'out_of_stock':
        return {
          'icon': Ionicons.alert_circle_outline,
          'color': Colors.red.shade800
        };
      case 'debt_reminder':
        return {'icon': Ionicons.document_text_outline, 'color': Colors.purple};
      case 'report_summary':
        return {'icon': Ionicons.stats_chart_outline, 'color': Colors.blue};
      case 'motivational':
        return {'icon': Ionicons.rocket_outline, 'color': Colors.green};
      default:
        return {
          'icon': Ionicons.information_circle_outline,
          'color': Colors.grey
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearance = _getAppearance(notification.type);
    final iconData = appearance['icon'] as IconData;
    final color = appearance['color'] as Color;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
        side: notification.isRead
            ? BorderSide.none
            : BorderSide(color: color, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: color.withOpacity(0.15),
                child: Icon(iconData, color: color, size: 24),
              ),
              const SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      notification.message,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      DateFormat('MMM dd, yyyy hh:mm a')
                          .format(notification.createdAt.toDate()),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
