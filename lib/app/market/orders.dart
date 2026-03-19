import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

// ============================================================================
// 📊 MERCHANT ORDERS MANAGEMENT SCREEN
// ============================================================================
class MerchantOrdersScreen extends StatefulWidget {
  const MerchantOrdersScreen({super.key});

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  String _searchQuery = '';
  String _statusFilter = 'pending'; // 'all', 'pending', 'approved', 'rejected'
  final TextEditingController _searchController = TextEditingController();

  Future<String?> _fetchMerchantStoreId() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    // Attempt to get storeId from user profile
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    if (userDoc.exists && userDoc.data()!.containsKey('storeId')) {
      return userDoc.data()!['storeId'];
    }
    // Fallback: Assume the store ID is the user's UID (common in 1-to-1 setups)
    return user.uid;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: _buildAppBar(),
      body: FutureBuilder<String?>(
          future: _fetchMerchantStoreId(),
          builder: (context, storeSnapshot) {
            if (storeSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: brandBlue));
            }
            if (!storeSnapshot.hasData || storeSnapshot.data == null) {
              return _buildErrorState("Authentication Error",
                  "Could not verify your store access.");
            }

            final storeId = storeSnapshot.data!;

            return Column(
              children: [
                _buildSearchBar(),
                _buildFilterTabs(),
                Expanded(child: _buildOrdersStream(storeId)),
              ],
            );
          }),
    );
  }

  // --- 1. APP BAR ---
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Online Orders",
              style: TextStyle(
                  color: textDark, fontSize: 22, fontWeight: FontWeight.w900)),
          Text("Manage incoming customer purchases",
              style: TextStyle(
                  color: textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 20),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: brandBlue.withOpacity(0.1), shape: BoxShape.circle),
          child: const Icon(Icons.shopping_bag_rounded,
              color: brandBlue, size: 24),
        )
      ],
    );
  }

  // --- 2. SEARCH BAR ---
  Widget _buildSearchBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: bgLight,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, color: textMuted),
            hintText: "Search by ID, Name, or Phone...",
            hintStyle: const TextStyle(
                color: textMuted, fontSize: 14, fontWeight: FontWeight.w500),
            border: InputBorder.none,
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, color: textMuted, size: 20),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
          ),
        ),
      ),
    );
  }

  // --- 3. FILTER TABS ---
  Widget _buildFilterTabs() {
    final filters = ['pending', 'approved', 'rejected', 'all'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        height: 40,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: filters.length,
          itemBuilder: (context, index) {
            final filter = filters[index];
            final isActive = _statusFilter == filter;
            return GestureDetector(
              onTap: () => setState(() => _statusFilter = filter),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isActive ? textDark : bgLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: isActive ? textDark : Colors.grey.shade200),
                ),
                child: Text(
                  filter.toUpperCase(),
                  style: TextStyle(
                    color: isActive ? Colors.white : textMuted,
                    fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- 4. REAL-TIME ORDERS STREAM ---
  Widget _buildOrdersStream(String storeId) {
    Query query = FirebaseFirestore.instance
        .collection('orders')
        .where('storeId', isEqualTo: storeId)
        .orderBy('createdAt', descending: true);

    if (_statusFilter != 'all') {
      query = query.where('status', isEqualTo: _statusFilter);
    }

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return _buildErrorState(
              "Something went wrong", snapshot.error.toString());
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(
              child: CircularProgressIndicator(color: brandBlue));

        var docs = snapshot.data!.docs;

        // Apply Local Search Filtering
        if (_searchQuery.isNotEmpty) {
          final queryLower = _searchQuery.toLowerCase();
          docs = docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final displayId = (data['orderId'] ?? '').toString().toLowerCase();
            final name = (data['customerName'] ?? '').toString().toLowerCase();
            final phone =
                (data['customerPhone'] ?? '').toString().toLowerCase();
            return displayId.contains(queryLower) ||
                name.contains(queryLower) ||
                phone.contains(queryLower);
          }).toList();
        }

        if (docs.isEmpty) return _buildEmptyState();

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            return _buildOrderCard(docs[index]);
          },
        );
      },
    );
  }

  // --- 5. MODERN ORDER CARD ---
  Widget _buildOrderCard(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final String orderId = data['orderId'] ?? doc.id;
    final String status = data['status'] ?? 'pending';
    final String customerName = data['customerName'] ?? 'Unknown Customer';
    final String currency = data['currency'] ?? 'USD';
    final double total = (data['totalAmount'] as num?)?.toDouble() ?? 0.0;
    final int itemsCount = (data['items'] as List?)?.length ?? 0;

    DateTime date = DateTime.now();
    if (data['createdAt'] != null) {
      date = (data['createdAt'] as Timestamp).toDate();
    }
    final String timeAgo = DateFormat('MMM d, h:mm a').format(date);

    return GestureDetector(
      onTap: () {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => OrderDetailScreen(orderDoc: doc)));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: status == 'pending'
                  ? Colors.orange.shade100
                  : Colors.transparent),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(orderId,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: textDark,
                        fontSize: 16)),
                _buildStatusBadge(status),
              ],
            ),
            const SizedBox(height: 12),

            // Customer Info Row
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: bgLight,
                  child: const Icon(Icons.person, size: 20, color: textMuted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(customerName,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: textDark),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(timeAgo,
                          style: const TextStyle(
                              fontSize: 11,
                              color: textMuted,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$currency ${total.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: brandBlue)),
                    Text('$itemsCount items',
                        style: const TextStyle(
                            fontSize: 11,
                            color: textMuted,
                            fontWeight: FontWeight.bold)),
                  ],
                )
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- HELPERS ---
  Widget _buildStatusBadge(String status) {
    Color bg, text;
    IconData icon;
    if (status == 'approved') {
      bg = Colors.green.shade50;
      text = Colors.green.shade700;
      icon = Icons.check_circle;
    } else if (status == 'rejected') {
      bg = Colors.red.shade50;
      text = Colors.red.shade700;
      icon = Icons.cancel;
    } else {
      bg = Colors.orange.shade50;
      text = Colors.orange.shade800;
      icon = Icons.schedule;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: text),
          const SizedBox(width: 4),
          Text(status.toUpperCase(),
              style: TextStyle(
                  color: text,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined,
              size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text("No Orders Found",
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w900, color: textDark)),
          const SizedBox(height: 8),
          Text("There are no $_statusFilter orders matching your criteria.",
              style: const TextStyle(color: textMuted)),
        ],
      ),
    );
  }

  Widget _buildErrorState(String title, String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 60, color: Colors.redAccent),
            const SizedBox(height: 16),
            Text(title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(msg,
                textAlign: TextAlign.center,
                style: const TextStyle(color: textMuted)),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 📄 ORDER DETAIL SCREEN
// ============================================================================
class OrderDetailScreen extends StatefulWidget {
  final DocumentSnapshot orderDoc;
  const OrderDetailScreen({super.key, required this.orderDoc});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  bool _isProcessing = false;

  void _openWhatsApp(String phone, String name, String orderId) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final msg =
        "Hello $name, this is regarding your recent order ($orderId) on our store.";
    final Uri url =
        Uri.parse("https://wa.me/$cleanPhone?text=${Uri.encodeComponent(msg)}");

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _updateOrderStatus(String newStatus) async {
    // Show confirmation dialog
    bool confirm = await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  title: Text(newStatus == 'approved'
                      ? 'Approve Order?'
                      : 'Reject Order?'),
                  content: Text(newStatus == 'approved'
                      ? 'This will mark the order as approved. Make sure you have stock ready.'
                      : 'This will cancel the order for the customer.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: newStatus == 'approved'
                              ? Colors.green
                              : Colors.red),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Confirm',
                          style: TextStyle(color: Colors.white)),
                    )
                  ],
                )) ??
        false;

    if (!confirm) return;

    setState(() => _isProcessing = true);
    try {
      // Direct Firestore Update based on rules: allow update: if belongsToStore(resource.data);
      await widget.orderDoc.reference.update({
        'status': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Order $newStatus!'), backgroundColor: Colors.green));
        Navigator.pop(context); // Go back to list
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.orderDoc.data() as Map<String, dynamic>;
    final String status = data['status'] ?? 'pending';
    final items = (data['items'] as List?) ?? [];
    final String currency = data['currency'] ?? 'USD';

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: Text(data['orderId'] ?? 'Order Details',
            style:
                const TextStyle(color: textDark, fontWeight: FontWeight.w900)),
      ),
      body: _isProcessing
          ? const Center(child: CircularProgressIndicator(color: brandBlue))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // STATUS HEADER
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: status == 'approved'
                          ? Colors.green.shade50
                          : (status == 'rejected'
                              ? Colors.red.shade50
                              : Colors.orange.shade50),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: status == 'approved'
                              ? Colors.green.shade200
                              : (status == 'rejected'
                                  ? Colors.red.shade200
                                  : Colors.orange.shade200)),
                    ),
                    child: Column(
                      children: [
                        Text(status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: status == 'approved'
                                  ? Colors.green.shade800
                                  : (status == 'rejected'
                                      ? Colors.red.shade800
                                      : Colors.orange.shade800),
                            )),
                        const SizedBox(height: 8),
                        Text('Total: $currency ${data['totalAmount']}',
                            style: const TextStyle(
                                fontSize: 24,
                              fontWeight: FontWeight.w900,
                                color: textDark)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // CUSTOMER DETAILS
                  _buildSectionTitle(Icons.person, "Customer Details"),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      children: [
                        _buildInfoRow('Name', data['customerName']),
                        const Divider(height: 30),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                                child: _buildInfoRow(
                                    'Phone', data['customerPhone'])),
                            IconButton(
                              icon: const Icon(Icons.chat,
                                  color: Color(0xFF25D366)),
                              onPressed: () => _openWhatsApp(
                                  data['customerPhone'],
                                  data['customerName'],
                                  data['orderId']),
                            )
                          ],
                        ),
                        const Divider(height: 30),
                        _buildInfoRow('Address', data['customerAddress']),
                        if (data['notes'] != null &&
                            data['notes'].toString().isNotEmpty) ...[
                          const Divider(height: 30),
                          _buildInfoRow('Notes', data['notes'],
                              isHighlight: true),
                        ]
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ITEMS LIST
                  _buildSectionTitle(
                      Icons.shopping_bag, "Ordered Items (${items.length})"),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      children: items.map<Widget>((item) {
                        return ListTile(
                          leading: Container(
                            width: 45,
                            height: 45,
                            decoration: BoxDecoration(
                                color: bgLight,
                                borderRadius: BorderRadius.circular(10)),
                            child:
                                const Icon(Icons.inventory_2, color: brandBlue),
                          ),
                          title: Text(item['productName'] ?? 'Item',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text(
                              'Qty: ${item['quantity']} x $currency ${item['pricePerUnit']}'),
                          trailing: Text('$currency ${item['subtotal']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15)),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 100), // Bottom padding for buttons
                ],
              ),
            ),

      // BOTTOM ACTION BUTTONS (Only if pending)
      bottomNavigationBar: status == 'pending' && !_isProcessing
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white, boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -5))
                ]),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _updateOrderStatus('rejected'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          side:
                              BorderSide(color: Colors.red.shade200, width: 2),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('Reject',
                            style: TextStyle(
                                color: Colors.red,
                                fontWeight: FontWeight.bold,
                                fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () => _updateOrderStatus('approved'),
                        icon:
                            const Icon(Icons.check_circle, color: Colors.white),
                        label: const Text('Approve Order',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildSectionTitle(IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: textMuted),
          const SizedBox(width: 8),
          Text(title.toUpperCase(),
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: textMuted,
                  letterSpacing: 1.0)),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isHighlight = false}) {
    return Container(
      width: double.infinity,
      padding: isHighlight ? const EdgeInsets.all(12) : EdgeInsets.zero,
      decoration: isHighlight
          ? BoxDecoration(
              color: Colors.yellow.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.yellow.shade200))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12, color: textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isHighlight ? Colors.orange.shade800 : textDark)),
        ],
      ),
    );
  }
}
