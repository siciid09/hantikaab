// lib/app/auth/registration_screen.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/utils/phone_utils.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
// IMPORT MAIN SCREEN SO WE CAN NAVIGATE DIRECTLY
import 'package:hantikaab/app/screens/maincont.dart';

class RegistrationScreen extends StatefulWidget {
  final String initialPhone;
  const RegistrationScreen({super.key, required this.initialPhone});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  // Page 0 = OTP, 1 = Form
  int _page = 0;
  bool _isLoading = false;
  String? _verificationId;

  // Language Toggle State
  bool _isSomali = false;

  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();
  final _businessNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _passwordController = TextEditingController();

  // Data State
  String? _selectedType;
  List<String> _selectedCurrencies = ["USD"];

  // --- DATA LISTS ---
  List<String> _allCurrencies = ["USD", "SLSH", "SOS", "KES", "FRANC", "ETB"];
  final List<String> _businessTypes = [
    "Retail (Tafaariiq)",
    "Wholesale (Jumlad)",
    "General Trading (Ganacsi Guud)",
    "Grocery / Supermarket (Bakaar)",
    "Pharmacy (Farmashiye)",
    "Restaurant / Cafe (Maqaaxi)",
    "Hotel / Hospitality",
    "Electronics (Koronto)",
    "Mobile & Accessories (Mobiles)",
    "Clothing / Fashion (Dhar)",
    "Beauty / Salon (Qurxinta)",
    "Hardware (Qalabka Dhismaha)",
    "Furniture (Alaabta Guriga)",
    "Stationery (Qalab Xafiis)",
    "Auto Parts / Garage (Gareesh)",
    "Money Exchange (Xawaalad)",
    "Service (Adeeg)",
    "Other (Kuwa kale)"
  ];

  final Color _primaryColor = const Color(0xFF0D47A1);
  final Color _accentColor = const Color(0xFF1565C0);

  // --- TRANSLATION HELPER ---
  String _t(String en, String so) => _isSomali ? so : en;

  @override
  void initState() {
    super.initState();
    _sendOtp();
    _fetchCurrencies(); // 🔥 Fetch on load
  }

  // 🔥 1. FETCH DYNAMIC CURRENCIES
  Future<void> _fetchCurrencies() async {
    try {
      final snap =
          await FirebaseFirestore.instance.collection('currencies').get();
      if (snap.docs.isNotEmpty) {
        final globalCurrencies = snap.docs
            .map((doc) =>
                (doc.data()['code'] ?? doc.id).toString().toUpperCase())
            .toList();
        if (mounted) {
          setState(() {
            _allCurrencies = {..._allCurrencies, ...globalCurrencies}.toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching currencies: $e');
    }
  }

  // 🔥 2. ADD CUSTOM CURRENCY DIALOG
  void _showAddCurrencyDialog() {
    final customCurrController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(_t("Add Custom Currency", "Kudar Lacag Cusub"),
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: customCurrController,
          maxLength: 5,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
              hintText: "e.g., GBP, AED, EUR", border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _primaryColor, foregroundColor: Colors.white),
            onPressed: () {
              final newCurr = customCurrController.text.trim().toUpperCase();
              if (newCurr.isNotEmpty) {
                setState(() {
                  if (!_allCurrencies.contains(newCurr))
                    _allCurrencies.add(newCurr);
                  if (!_selectedCurrencies.contains(newCurr))
                    _selectedCurrencies.add(newCurr);
                });
                Navigator.pop(ctx);
              }
            },
            child: const Text("Add"),
          ),
        ],
      ),
    );
  }

  // --- 1. OTP LOGIC ---
  void _sendOtp() async {
    setState(() => _isLoading = true);
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: widget.initialPhone,
      verificationCompleted: (cred) async {
        await FirebaseAuth.instance.signInWithCredential(cred);
        if (mounted) {
          setState(() {
            _isLoading = false;
            _page = 1;
          });
        }
      },
      verificationFailed: (e) {
        if (mounted) setState(() => _isLoading = false);
        _showSnack(e.message ?? "Verification Failed", isError: true);
      },
      codeSent: (vid, token) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _verificationId = vid;
          });
        }
      },
      codeAutoRetrievalTimeout: (vid) {},
    );
  }

  void _verifyOtp() async {
    if (_otpController.text.length < 6) return;
    setState(() => _isLoading = true);
    try {
      final cred = PhoneAuthProvider.credential(
          verificationId: _verificationId!, smsCode: _otpController.text);
      await FirebaseAuth.instance.signInWithCredential(cred);
      if (mounted) {
        setState(() {
          _isLoading = false;
          _page = 1;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showSnack(_t("Invalid OTP Code", "Code-ka aad galisay waa qalad"),
          isError: true);
    }
  }

  // --- 2. ID GENERATION LOGIC ---
  Future<String> _generateNextReadableId() async {
    final counterRef =
        FirebaseFirestore.instance.collection('counters').doc('storeCounter');
    return FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      if (!snapshot.exists) {
        transaction.set(counterRef, {'currentNumber': 1});
        return 'STR-0001';
      }
      final currentNumber = (snapshot.data()?['currentNumber'] as int?) ?? 0;
      final newNumber = currentNumber + 1;
      transaction.update(counterRef, {'currentNumber': newNumber});
      final formattedNumber = newNumber.toString().padLeft(4, '0');
      return 'STR-$formattedNumber';
    });
  }

  // --- 3. REGISTRATION & SETUP LOGIC ---
// --- 3. REGISTRATION & SETUP LOGIC ---
// --- 3. REGISTRATION & SETUP LOGIC ---
  void _completeSetup() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedType == null) {
      _showSnack(
          _t("Please select business type", "Fadlan dooro nooca ganacsiga"),
          isError: true);
      return;
    }

    setState(() => _isLoading = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final db = FirebaseFirestore.instance;

      // 🛡️ CRITICAL SAFETY GUARD: PREVENT OVERWRITE
      // Check if this user ID already has a profile.
      DocumentSnapshot userDoc =
          await db.collection('users').doc(user.uid).get();

      if (userDoc.exists) {
        if (mounted) {
          _showSnack("Account already exists. Logging you in...",
              isError: false);

          // Refresh provider to load the EXISTING data
          final authProvider =
              Provider.of<AppAuthProvider>(context, listen: false);
          await authProvider.refreshUser();

          // Navigate directly to MainScreen
          Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (context) => const MainScreen()),
              (route) => false);
        }
        return; // 🛑 STOP HERE. Do not execute the batch.set below.
      }

      // =======================================================================
      // IF WE ARE HERE, IT IS SAFE TO CREATE A NEW ACCOUNT
      // =======================================================================

      // A. Create "Fake Email" Credential for Password Login later
      final email = PhoneUtils.makeEmail(widget.initialPhone);
      final cred = EmailAuthProvider.credential(
          email: email, password: _passwordController.text);
      try {
        await user.linkWithCredential(cred);
      } catch (e) {
        // Ignore if already linked
      }

      // B. Prepare Data
      String storeId = user.uid; // Use UID as StoreID
      String readableId = await _generateNextReadableId();
      String address = _addressController.text.isEmpty
          ? "Hargeisa"
          : _addressController.text;

      final batch = db.batch();

      // C. CREATE USER
      batch.set(db.collection('users').doc(user.uid), {
        'name': _nameController.text,
        'email': email,
        'phone': widget.initialPhone,
        'role': 'admin',
        'storeId': storeId,
        'status': 'approved',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // D. CREATE STORE (With Trial & IDs)
      batch.set(db.collection('stores').doc(storeId), {
        'storeId': storeId,
        'readableId': readableId,
        'name': _businessNameController.text,
        'storeName': _businessNameController.text, // Compatibility
        'type': _selectedType,
        'category': _selectedType,
        'currencies': _selectedCurrencies,
        'primaryCurrency': _selectedCurrencies.first,
        'ownerId': user.uid,
        'phone': widget.initialPhone,
        'storePhone': widget.initialPhone, // Required for settings
        'address': address,
        'storeAddress': address, // Required for settings
        'createdAt': FieldValue.serverTimestamp(),
        // Trial Logic
        'subscriptionType': 'trial',
        'status': 'trial',
        'subscriptionExpiryDate':
            Timestamp.fromDate(DateTime.now().add(const Duration(days: 2))),
      });

      // E. CREATE SETTINGS (Fixes Infinite Loading)
      DocumentReference settingsRef = db.collection('settings').doc();
      batch.set(settingsRef, {
        'storeId': storeId,
        'storeName': _businessNameController.text,
        'name': _businessNameController.text,
        'storePhone': widget.initialPhone,
        'storeAddress': address,
        'currencies': _selectedCurrencies,
        'language': 'en',
        'isDarkMode': false,
        'invoiceTemplate': 'default',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      // F. Finish
      if (mounted) {
        final authProvider =
            Provider.of<AppAuthProvider>(context, listen: false);

        await authProvider.refreshUser();
        await Future.delayed(const Duration(milliseconds: 1000));

        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const MainScreen()),
            (route) => false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showSnack("Error: $e", isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.red.shade700 : Colors.green,
      behavior: SnackBarBehavior.floating,
    ));
  }

  // ===========================================================================
  // UI BUILDER
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    // Get keyboard height
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      // Ensure the scaffold resizes when keyboard opens
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // HEADER (Keep as is)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 280,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_primaryColor, _accentColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(30),
                  bottomRight: Radius.circular(30),
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24.0, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Ionicons.arrow_back,
                                color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                          // Language Toggle
                          Switch(
                            value: _isSomali,
                            activeColor: Colors.white,
                            onChanged: (val) => setState(() => _isSomali = val),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _page == 0
                            ? _t("Verification", "Xaqiijinta")
                            : _t("Setup Business", "Fayl-gareynta"),
                        style: GoogleFonts.poppins(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // CONTENT CARD
          Positioned.fill(
            top: 200,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(30),
                  topRight: Radius.circular(30),
                ),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 20,
                      offset: const Offset(0, -5))
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30)),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(24, 30, 24, bottomPadding + 20),
                  child: _page == 0 ? _buildOtpForm() : _buildDetailsForm(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // FORM 1: OTP
// FORM 1: OTP (Super Modern UI)
  Widget _buildOtpForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _primaryColor.withOpacity(0.05),
            shape: BoxShape.circle,
          ),
          child: Icon(Ionicons.phone_portrait_outline,
              size: 40, color: _primaryColor),
        ),
        const SizedBox(height: 24),
        Text(
          _t("We just sent an SMS", "Waan kuu dirnay SMS"),
          style: GoogleFonts.poppins(
              fontSize: 22, fontWeight: FontWeight.w900, color: Colors.black87),
        ),
        const SizedBox(height: 12),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: GoogleFonts.poppins(
                color: Colors.grey[600], fontSize: 14, height: 1.5),
            children: [
              TextSpan(
                  text: _t("Enter the security code we sent to\n",
                      "Gali code-ka amniga ee aan u dirnay\n")),
              TextSpan(
                  text: widget.initialPhone,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.black87)),
            ],
          ),
        ),
        const SizedBox(height: 35),

        // Stylized Modern Input Box
        SizedBox(
          width: 260, // Constrain width for a sleek look
          child: TextField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            autofocus: true,
            style: GoogleFonts.poppins(
                fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 14),
            decoration: InputDecoration(
              counterText: "", // Hides the "0/6" character counter
              contentPadding: const EdgeInsets.symmetric(vertical: 18),
              filled: true,
              fillColor: Colors.white,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: Colors.grey.shade300, width: 2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: _primaryColor, width: 2),
              ),
            ),
            onChanged: (val) {
              // 🔥 Auto-verify when 6 digits are entered
              if (val.length == 6) {
                FocusScope.of(context).unfocus();
                _verifyOtp();
              }
            },
          ),
        ),

        const SizedBox(height: 35),

        SizedBox(
          width: double.infinity,
          height: 55,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _verifyOtp,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              elevation: 0, // Flat modern look
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 3))
                : Text(_t("Verify", "Xaqiiji"),
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
          ),
        ),

        const SizedBox(height: 24),

        // Resend Text
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_t("Didn't receive code? ", "Madan helin code-ka? "),
                style:
                    GoogleFonts.poppins(color: Colors.grey[600], fontSize: 14)),
            GestureDetector(
              onTap: _isLoading ? null : _sendOtp,
              child: Text(_t("Resend", "Dib u dir"),
                  style: GoogleFonts.poppins(
                      color: _primaryColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
            ),
          ],
        ),
      ],
    );
  }

  // FORM 2: DETAILS
  Widget _buildDetailsForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(_t("Personal Details", "Faahfaahinta Shaqsi")),
          _textInput(
            controller: _nameController,
            label: _t("Your Name", "Magacaaga"),
            icon: Ionicons.person_outline,
            validator: (v) => v!.isEmpty
                ? _t("Name is required", "Magacu waa loo baahan yahay")
                : null,
          ),
          const SizedBox(height: 15),
          _textInput(
            controller: _passwordController,
            label: _t("Create Password", "Sameeyo Fure (Password)"),
            icon: Ionicons.lock_closed_outline,
            isPass: true,
            validator: (v) => v!.length < 6
                ? _t("Min 6 chars required", "Ugu yaraan 6 xaraf")
                : null,
          ),
          const SizedBox(height: 25),
          _sectionLabel(_t("Business Details", "Faahfaahinta Ganacsiga")),
          _textInput(
            controller: _businessNameController,
            label: _t("Business Name", "Magaca Ganacsiga"),
            icon: Ionicons.business_outline,
            validator: (v) => v!.isEmpty
                ? _t("Business Name is required",
                    "Magaca ganacsiga waa loo baahan yahay")
                : null,
          ),
          const SizedBox(height: 15),
          _textInput(
            controller: _addressController,
            label: _t("City / Location", "Magaalada / Goobta"),
            icon: Ionicons.location_outline,
            validator: (v) => v!.isEmpty
                ? _t("Location is required", "Goobta waa loo baahan yahay")
                : null,
          ),
          const SizedBox(height: 15),
          DropdownButtonFormField<String>(
            value: _selectedType,
            items: _businessTypes
                .map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(t, style: GoogleFonts.poppins(fontSize: 14))))
                .toList(),
            onChanged: (v) => setState(() => _selectedType = v!),
            validator: (v) => v == null
                ? _t("Please select a type", "Fadlan dooro nooc")
                : null,
            decoration: InputDecoration(
              labelText: _t("Business Type", "Nooca Ganacsiga"),
              prefixIcon: const Icon(Ionicons.briefcase_outline, size: 20),
              filled: true,
              fillColor: Colors.grey[50],
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            ),
          ),
          const SizedBox(height: 25),
          _sectionLabel(_t("Accepted Currencies", "Lacagaha la Ogol yahay")),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ..._allCurrencies.map((currency) {
                final isSelected = _selectedCurrencies.contains(currency);
                return FilterChip(
                  label: Text(currency),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedCurrencies.add(currency);
                      } else {
                        if (_selectedCurrencies.length > 1) {
                          _selectedCurrencies.remove(currency);
                        } else {
                          _showSnack(
                              _t("At least one currency required",
                                  "Ugu yaraan hal lacag dooro"),
                              isError: true);
                        }
                      }
                    });
                  },
                  selectedColor: _primaryColor,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(
                      color: isSelected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600),
                  backgroundColor: Colors.grey[100],
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                          color: isSelected
                              ? Colors.transparent
                              : Colors.grey.shade300)),
                );
              }),
              // 🔥 NEW: Add Custom Currency Button
              ActionChip(
                label: const Text('+ Custom'),
                backgroundColor: _primaryColor.withOpacity(0.1),
                side: BorderSide.none,
                labelStyle: TextStyle(
                    color: _primaryColor, fontWeight: FontWeight.bold),
                onPressed: _showAddCurrencyDialog,
              )
            ],
          ),
          const SizedBox(height: 35),
          SizedBox(
            width: double.infinity,
            height: 55,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _completeSetup,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 4,
                shadowColor: _primaryColor.withOpacity(0.4),
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(_t("COMPLETE SETUP", "DHAMMAYSTIR"),
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(label,
          style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey[700])),
    );
  }

  Widget _textInput({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isPass = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isPass,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: GoogleFonts.poppins(fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: Colors.grey[600]),
        filled: true,
        fillColor: Colors.grey[50],
        contentPadding:
            const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: _primaryColor, width: 1.5)),
      ),
    );
  }
}
