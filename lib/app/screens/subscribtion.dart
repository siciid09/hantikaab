// lib/app/screens/subscribtion.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

// =========================================================================
// == DATA MODELS (NOW FIREBASE COMPATIBLE)
// =========================================================================

/// Represents a single subscription plan fetched from Firestore.
class Plan {
  final String id;
  final String name;
  final num price;
  final int durationDays;
  final int productLimit;
  final int userLimit;
  final bool support;
  final String billingCycle;
  // Added for UI consistency
  final IconData icon;
  final Color color;

  Plan({
    required this.id,
    required this.name,
    required this.price,
    required this.durationDays,
    required this.productLimit,
    required this.userLimit,
    required this.support,
    required this.billingCycle,
    this.icon = Ionicons.business_outline, // Default Icon
    this.color = Colors.blue, // Default Color
  });

  /// Creates a Plan object from a Firestore document.
  factory Plan.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    // Helper to assign icons and colors based on plan name
    IconData getIcon(String name) {
      if (name.toLowerCase().contains('pro'))
        return Ionicons.shield_checkmark_outline;
      if (name.toLowerCase().contains('unlimited'))
        return Ionicons.infinite_outline;
      // lib/app/screens/subscribtion.dart
      if (name.toLowerCase().contains('lifetime'))
        return Ionicons.ribbon_outline; // Correct name
      return Ionicons.business_outline;
    }

    Color getColor(String name) {
      if (name.toLowerCase().contains('pro')) return Colors.deepPurple;
      if (name.toLowerCase().contains('unlimited')) return Colors.green;
      if (name.toLowerCase().contains('lifetime')) return Colors.blueGrey;
      return Colors.blue;
    }

    return Plan(
      id: doc.id,
      name: data['name'] ?? 'Unnamed Plan',
      price: data['price'] ?? 0,
      durationDays: data['durationDays'] ?? 30,
      // Renamed maxProducts to productLimit for consistency
      productLimit: data['maxProducts'] ?? 10,
      // Assuming userLimit is a field you might add
      userLimit: data['userLimit'] ?? data['maxUsers'] ?? 1,
      support: data['support'] ?? false,
      billingCycle: data['billingCycle'] ?? 'monthly',
      icon: getIcon(data['name'] ?? ''),
      color: getColor(data['name'] ?? ''),
    );
  }
}

/// Represents the subscription status of a specific store.
class StoreSubscription {
  final String planId;
  final Timestamp expiryDate;
  final String status; // e.g., 'active', 'trial', 'expired'

  StoreSubscription({
    required this.planId,
    required this.expiryDate,
    required this.status,
  });

  factory StoreSubscription.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSubscription(
      planId: data['subscriptionType'] ?? 'trial',
      expiryDate: data['subscriptionExpiryDate'] ?? Timestamp.now(),
      status: data['status'] ?? 'expired',
    );
  }
}

// =========================================================================
// == SERVICE CLASS
// =========================================================================

class SubscriptionService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<StoreSubscription> getSubscriptionStream(String storeId) {
    return _firestore
        .collection('stores')
        .doc(storeId)
        .snapshots()
        .map((doc) => StoreSubscription.fromFirestore(doc));
  }

  Stream<int> getProductCountStream(String storeId) {
    return _firestore
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) => snapshot.size);
  }

  Stream<int> getUserCountStream(String storeId) {
    return _firestore
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) => snapshot.size);
  }
}

// =========================================================================
// == MAIN SUBSCRIPTION SCREEN WIDGET
// =========================================================================

class SubscriptionScreen extends StatelessWidget {
  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context);
    final storeId = authProvider.storeId;

    if (storeId == null) {
      return const Scaffold(
        body: Center(child: Text("Store information not found.")),
      );
    }

    final service = SubscriptionService();

    return Scaffold(
      appBar: AppBar(
        title: Text('Subscription Plans', style: GoogleFonts.poppins()),
      ),
      body: StreamBuilder<StoreSubscription>(
        stream: service.getSubscriptionStream(storeId),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final currentSubscription = snapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              _CurrentPlanCard(subscription: currentSubscription),
              const SizedBox(height: 24),
              Text(
                'Upgrade Your Plan',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              // --- DYNAMIC PLAN LIST FROM FIREBASE ---
              _buildPlanList(currentSubscription.planId),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPlanList(String currentPlanId) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('plans')
          .orderBy('price')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        final planDocs = snapshot.data!.docs;

        return Column(
          children: planDocs.map((doc) {
            final plan = Plan.fromFirestore(doc);
            // Don't show the trial plan in the upgrade list
            if (plan.id == 'trial') return const SizedBox.shrink();

            return _PlanCard(
              plan: plan,
              isCurrent: plan.id == currentPlanId,
            );
          }).toList(),
        );
      },
    );
  }
}

// =========================================================================
// == UI WIDGETS
// =========================================================================

class _CurrentPlanCard extends StatelessWidget {
  final StoreSubscription subscription;
  const _CurrentPlanCard({required this.subscription});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Plan',
              style: GoogleFonts.poppins(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Text(
              subscription.planId.toUpperCase(),
              style: GoogleFonts.poppins(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Status:',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
                ),
                Text(
                  subscription.status.toUpperCase(),
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: subscription.status == 'active'
                        ? Colors.green
                        : Colors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Expires On:',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
                ),
                Text(
                  DateFormat.yMMMd().format(subscription.expiryDate.toDate()),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final Plan plan;
  final bool isCurrent;

  const _PlanCard({required this.plan, this.isCurrent = false});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: isCurrent ? 0 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: isCurrent ? plan.color : Colors.transparent, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(plan.icon, color: plan.color, size: 28),
                const SizedBox(width: 12),
                Text(
                  plan.name,
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (isCurrent) ...[
                  const Spacer(),
                  const Chip(
                    label: Text('Current'),
                    backgroundColor: Colors.grey,
                  )
                ]
              ],
            ),
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(
                style: GoogleFonts.poppins(
                    fontSize: 28, fontWeight: FontWeight.bold),
                children: [
                  TextSpan(text: '\$${plan.price.toStringAsFixed(0)}'),
                  TextSpan(
                    text: '/${plan.billingCycle}',
                    style: const TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Divider(height: 24),
            _buildFeatureRow(true, 'Up to ${plan.productLimit} Products'),
            _buildFeatureRow(
                true, 'Up to ${plan.userLimit} Users/Team Members'),
            _buildFeatureRow(plan.support, 'Customer Support'),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isCurrent
                    ? null
                    : () {
                        // TODO: Implement payment logic
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: plan.color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(isCurrent ? 'YOUR CURRENT PLAN' : 'UPGRADE'),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureRow(bool included, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Icon(
            included ? Ionicons.checkmark_circle : Ionicons.close_circle,
            color: included ? Colors.green : Colors.red,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(text, style: GoogleFonts.poppins()),
        ],
      ),
    );
  }
}
