// lib/app/screens/notify.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'; // Ensure Product model is available

// --- Timestamp Helper ---
Timestamp _timestampFromJson(dynamic json) {
  if (json == null)
    return Timestamp.now(); // 🔥 Fix: Handles the "pre-sync" null state
  if (json is Timestamp) return json;
  if (json is String) {
    try {
      return Timestamp.fromDate(DateTime.parse(json));
    } catch (e) {
      return Timestamp.now();
    }
  }
  if (json is Map && json.containsKey('_seconds')) {
    return Timestamp(
        json['_seconds'] as int, (json['_nanoseconds'] ?? 0) as int);
  }
  return Timestamp.now();
}

// --- DATA MODEL ---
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

  factory AppNotification.fromFirestore(
      DocumentSnapshot doc, bool isReadLocally) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return AppNotification(
      id: doc.id,
      title: data['title'] ?? 'No Title',
      message: data['message'] ?? 'No message content.',
      type: data['type'] ?? 'general',
      isRead: isReadLocally,
      createdAt: _timestampFromJson(data['createdAt']),
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] ?? '',
      title: json['title'] ?? 'No Title',
      message: json['message'] ?? 'No message content.',
      type: json['type'] ?? 'general',
      isRead: json['isRead'] ?? false,
      createdAt: _timestampFromJson(json['createdAt']),
    );
  }
}

// =============================================================================
// 🔔 NOTIFICATION LOGIC (TRIGGERS)
// =============================================================================
class NotificationLogic {
  /// Checks product stock and triggers alerts for items with <= 5 quantity
  /// Call this on app init or when inventory is refreshed.
  static Future<void> checkLowStock(
      BuildContext context, List<Product> products, String storeId) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    for (var product in products) {
      if (product.quantity <= 5) {
        // Unique key to prevent spamming the same alert multiple times a day
        String alertKey = 'low_stock_${product.id}_$today';
        bool alreadyAlerted = prefs.getBool(alertKey) ?? false;

        if (!alreadyAlerted) {
          // 1. Create Cloud Notification (Persistent)
          await FirebaseFirestore.instance.collection('notifications').add({
            'storeId': storeId,
            'title': '⚠️ Low Stock Alert',
            'message':
                '${product.name} is running low! Only ${product.quantity} left.',
            'type': 'low_stock',
            'targetType': 'store',
            'targetStores': [storeId],
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });

          // 2. Local Visual Trigger (Snackbar or Local Push)
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                    "⚠️ ${product.name} is low on stock (${product.quantity})"),
                backgroundColor: Colors.orange.shade800,
                duration: const Duration(seconds: 4),
              ),
            );
          }

          // Mark as alerted for today
          await prefs.setBool(alertKey, true);
        }
      }
    }
  }

  /// Checks daily sales count and triggers milestone alert
  /// Call this after a successful sale in add_sale.dart
  static Future<void> checkSalesMilestone(
      BuildContext context, String storeId) async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Get sales count for today from Firestore to be accurate
    final startOfDay = Timestamp.fromDate(
        DateTime.now().copyWith(hour: 0, minute: 0, second: 0));
    final endOfDay = Timestamp.fromDate(
        DateTime.now().copyWith(hour: 23, minute: 59, second: 59));

    final query = await FirebaseFirestore.instance
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('createdAt', isGreaterThanOrEqualTo: startOfDay)
        .where('createdAt', isLessThanOrEqualTo: endOfDay)
        .count()
        .get();

    final count = query.count;

    if (count == 6) {
      // 1. Create Cloud Notification
      await FirebaseFirestore.instance.collection('notifications').add({
        'storeId': storeId,
        'title': '🎉 Great Job!',
        'message': 'Congratulations! You made 6 sales today! 🚀 Keep it up!',
        'type': 'sale_milestone',
        'targetType': 'store',
        'targetStores': [storeId],
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      // 2. Local Visual Trigger
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Ionicons.rocket, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                    child: Text("🎉 Congratulations! You hit 6 sales today!",
                        style: GoogleFonts.poppins())),
              ],
            ),
            backgroundColor: Colors.amber.shade700,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }
}

// =============================================================================
// 📱 NOTIFICATION SCREEN
// =============================================================================

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  Stream<List<AppNotification>>? _notificationsStream;
  String _storeId = '';
  List<String> _readIds = [];

  @override
  void initState() {
    super.initState();
    _loadReadStatus();
  }

  Future<void> _loadReadStatus() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _readIds = prefs.getStringList('read_notifications') ?? [];
    });
  }

  Future<void> _markLocalRead(String id) async {
    if (!_readIds.contains(id)) {
      setState(() => _readIds.add(id));
      final prefs = await SharedPreferences.getInstance();
      prefs.setStringList('read_notifications', _readIds);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _storeId = authProvider.storeId ?? '';
    _initializeStream();
  }

  void _initializeStream() {
    if (_storeId.isEmpty) {
      setState(() => _notificationsStream = Stream.value([]));
      return;
    }

    // We fetch broadly and filter in the map to prevent "Missing Index" errors
    final stream = FirebaseFirestore.instance
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(40)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) {
            final data = doc.data();
            final targetType = data['targetType'] ?? 'all';
            final targetStores = data['targetStores'] as List? ?? [];
            final docStoreId = data['storeId'] ?? '';

            bool isForMe = (targetType == 'all' ||
                targetStores.contains(_storeId) ||
                docStoreId == _storeId);

            if (!isForMe) return null;

            bool isReadLocally = _readIds.contains(doc.id);
            return AppNotification.fromFirestore(doc, isReadLocally);
          })
          .whereType<AppNotification>()
          .toList();
    });

    setState(() {
      _notificationsStream = stream;
    });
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
          if (snapshot.hasError) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(24.0),
              child:
                  Text('Error: ${snapshot.error}', textAlign: TextAlign.center),
            ));
          }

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
                  _markLocalRead(notification.id);
                  showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                            title: Text(notification.title,
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.bold)),
                            content: SingleChildScrollView(
                              child: Text(notification.message,
                                  style: GoogleFonts.poppins()),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text("Close"),
                              )
                            ],
                          ));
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

class _NotificationCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotificationCard({required this.notification, required this.onTap});

  Map<String, dynamic> _getAppearance(String type) {
    switch (type) {
      case 'admin_announcement':
        return {'icon': Ionicons.megaphone_outline, 'color': Colors.blueAccent};
      case 'sale_milestone':
        return {
          'icon': Ionicons.rocket_outline,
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
