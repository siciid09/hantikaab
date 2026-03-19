import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';

// 🔗 IMPORTS
import 'shop_provider.dart';

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

class SuperModernCheckoutScreen extends StatefulWidget {
  final String currency;
  const SuperModernCheckoutScreen({super.key, required this.currency});

  @override
  State<SuperModernCheckoutScreen> createState() =>
      _SuperModernCheckoutScreenState();
}

class _SuperModernCheckoutScreenState extends State<SuperModernCheckoutScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final TextEditingController nameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController cityController =
      TextEditingController(text: 'Hargeisa');
  final TextEditingController addressController = TextEditingController();

  String selectedPaymentMethod = 'Zaad';
  final List<String> paymentMethods = ['Zaad', 'eDahab', 'Cash on Delivery'];

  bool isProcessing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAuthStatus();
    });
  }

  // 🛡️ AUTH INTERCEPTOR
  void _checkAuthStatus() {
    User? currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      _showAuthBottomSheet();
    } else {
      // Pre-fill if logged in
      nameController.text = currentUser.displayName ?? '';
      // If phone exists in user doc, fetch it here
    }
  }

  void _showAuthBottomSheet() {
    showModalBottomSheet(
        context: context,
        isDismissible: false,
        enableDrag: false,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        builder: (context) {
          return Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_person_rounded,
                    size: 60, color: brandBlue),
                const SizedBox(height: 16),
                Text('Sign In Required',
                    style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: textDark)),
                const SizedBox(height: 8),
                Text(
                    'Please sign in or register to complete your order safely.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(color: textMuted)),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context); // Close sheet
                      Navigator.pop(context); // Go back from checkout
                      // TODO: Trigger navigation to your Registration/Login Screen here
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: brandBlue,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15))),
                    child: Text('Go to Login',
                        style: GoogleFonts.poppins(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                )
              ],
            ),
          );
        });
  }

  // 🚀 PLACE ORDER & SPLIT BY STORE
  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) return;

    final shopProvider = Provider.of<ShopProvider>(context, listen: false);
    if (shopProvider.cartItems.isEmpty) return;

    setState(() => isProcessing = true);

    try {
      final firestore = FirebaseFirestore.instance;
      final String orderPrefix = 'ORD-${Random().nextInt(900000) + 100000}';

      // 1. Group Items By Store
      Map<String, List<CartItemModel>> groupedItems = {};
      for (var item in shopProvider.cartItems) {
        String sId = item.product
            .id; // Assuming dynamic product has store logic mapped. If you have explicit storeId, use it here.
        String storeName = item.product.storeName;
        groupedItems.putIfAbsent(storeName, () => []).add(item);
      }

      WriteBatch batch = firestore.batch();
      String masterWhatsAppText = "🛒 *NEW MARKETPLACE ORDER*\n\n"
          "👤 *Customer Info*\n"
          "Name: ${nameController.text.trim()}\n"
          "Phone: ${phoneController.text.trim()}\n"
          "City: ${cityController.text.trim()}\n"
          "Address: ${addressController.text.trim()}\n\n"
          "💳 Payment: $selectedPaymentMethod\n"
          "-------------------------\n";

      double masterTotal = 0.0;

      // 2. Create individual orders for each store
      for (var entry in groupedItems.entries) {
        String storeName = entry.key;
        List<CartItemModel> items = entry.value;
        double storeSubtotal =
            items.fold(0, (sum, item) => sum + (item.price * item.quantity));
        masterTotal += storeSubtotal;

        String storeOrderId =
            '$orderPrefix-${storeName.substring(0, min(3, storeName.length)).toUpperCase()}';

        // Build items array for Firestore
        List<Map<String, dynamic>> itemsPayload = items
            .map((i) => {
                  'productId': i.product.id,
                  'productName': i.product.name,
                  'quantity': i.quantity,
                  'pricePerUnit': i.price,
                  'subtotal': i.price * i.quantity,
                  'variant': '${i.size} / ${i.color}'
                })
            .toList();

        // 📝 Add to Firestore Batch
        DocumentReference orderRef = firestore.collection('orders').doc();
        batch.set(orderRef, {
          'id': orderRef.id,
          'orderId': storeOrderId,
          'storeName': storeName,
          // 'storeId': items.first.product.storeId, // Add if you have explicit storeId
          'customerName': nameController.text.trim(),
          'customerPhone': phoneController.text.trim(),
          'customerAddress':
              '${cityController.text.trim()}, ${addressController.text.trim()}',
          'currency': widget.currency,
          'totalAmount': storeSubtotal,
          'items': itemsPayload,
          'paymentMethod': selectedPaymentMethod,
          'status': 'pending',
          'isPaid': false,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // 💬 Build WhatsApp Section for this store
        masterWhatsAppText += "🏪 *Store:* $storeName\n"
            "🔗 *Forward to Store:* https://wa.me/?text=${Uri.encodeComponent('New order for $storeName: $storeOrderId')}\n"
            "📦 *Items:*\n";

        for (var item in items) {
          masterWhatsAppText +=
              "▪️ ${item.quantity}x ${item.product.name} - ${widget.currency} ${item.price}\n";
        }
        masterWhatsAppText +=
            "💰 *Store Total: ${widget.currency} $storeSubtotal*\n\n";
      }

      masterWhatsAppText += "-------------------------\n"
          "🚨 *GRAND TOTAL:* ${widget.currency} $masterTotal\n"
          "🚚 *Delivery:* Store will calculate";

      // 3. Commit to Database
      await batch.commit();

      // 4. Clear Global Cart
      shopProvider.clearCart();

      // 5. Safely Launch WhatsApp (Using your exact admin number)
      await _launchWhatsApp('+252653227084', masterWhatsAppText);

      if (!mounted) return;
      Navigator.pop(context); // Go back to empty cart/home
    } catch (e) {
      setState(() => isProcessing = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // 🚀 Bulletproof WhatsApp Launcher
  Future<void> _launchWhatsApp(String phone, String message) async {
    final String encodedMsg = Uri.encodeComponent(message);
    final Uri url = Uri.parse("https://wa.me/$phone?text=$encodedMsg");

    try {
      // mode: LaunchMode.externalApplication strictly forces it to open the native WA app
      bool launched =
          await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!launched) {
        throw Exception('Could not open WhatsApp');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not open WhatsApp automatically. Your order is saved.'),
            backgroundColor: Colors.orange));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: bgLight,
        elevation: 0,
        centerTitle: true,
        title: Text('Checkout',
            style: GoogleFonts.poppins(
                color: textDark, fontWeight: FontWeight.bold, fontSize: 20)),
        iconTheme: const IconThemeData(color: textDark),
      ),
      body: isProcessing
          ? const Center(child: CircularProgressIndicator(color: brandBlue))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(24),
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildSectionTitle(
                      Icons.local_shipping_outlined, 'Delivery Details'),
                  const SizedBox(height: 16),
                  _buildTextField(
                      nameController, 'Full Name', Icons.person_outline,
                      required: true),
                  const SizedBox(height: 12),
                  _buildTextField(phoneController,
                      'Phone Number (e.g. +252...)', Icons.phone_outlined,
                      isPhone: true, required: true),
                  const SizedBox(height: 12),
                  _buildTextField(
                      cityController, 'City', Icons.location_city_outlined,
                      required: true),
                  const SizedBox(height: 12),
                  _buildTextField(addressController,
                      'Neighborhood / Exact Address', Icons.home_outlined,
                      required: true),

                  const SizedBox(height: 32),

                  _buildSectionTitle(
                      Icons.account_balance_wallet_outlined, 'Payment Method'),
                  const SizedBox(height: 16),
                  ...paymentMethods
                      .map((method) => _buildPaymentOption(method))
                      .toList(),

                  const SizedBox(height: 40),

                  // Notice
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.orange),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                              "Delivery fee is not included. The store will confirm the fee based on your neighborhood.",
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: Colors.orange[800])),
                        )
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  SizedBox(
                    height: 60,
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _placeOrder,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brandBlue,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        elevation: 0,
                      ),
                      child: Text('Confirm Order via WhatsApp',
                          style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white)),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildSectionTitle(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, color: brandBlue, size: 24),
        const SizedBox(width: 12),
        Text(title,
            style: GoogleFonts.poppins(
                fontSize: 18, fontWeight: FontWeight.bold, color: textDark)),
      ],
    );
  }

  Widget _buildTextField(
      TextEditingController controller, String hint, IconData icon,
      {bool isPhone = false, bool required = false}) {
    return TextFormField(
      controller: controller,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
      style: GoogleFonts.poppins(fontSize: 15),
      validator: (value) {
        if (required && (value == null || value.trim().isEmpty)) {
          return 'This field is required';
        }
        return null;
      },
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.poppins(color: textMuted),
        prefixIcon: Icon(icon, color: textMuted, size: 20),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildPaymentOption(String title) {
    bool isSelected = selectedPaymentMethod == title;
    return GestureDetector(
      onTap: () => setState(() => selectedPaymentMethod = title),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? brandBlue.withOpacity(0.05) : Colors.white,
          border: Border.all(
              color: isSelected ? brandBlue : Colors.grey.shade200, width: 2),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: isSelected ? brandBlue : textMuted),
            const SizedBox(width: 16),
            Text(title,
                style: GoogleFonts.poppins(
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: textDark,
                    fontSize: 15)),
          ],
        ),
      ),
    );
  }
}
