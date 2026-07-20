import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'chat.dart'; // Add this so the button can route to ChatCenter
import 'gateway.dart'; // To route back to Gateway when switching modes

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);
const Color errorRed = Color(0xFFE53935); // Added for Danger Zone

// ============================================================================
// 👤 MAIN PROFILE & SETTINGS SCREEN
// ============================================================================
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  bool notifyOrderUpdates = true;
  bool notifyPromotions = false;
  bool isDarkMode = false;

  String selectedLanguage = 'English';
  String selectedCurrency = 'USD';
  int favCount = 0; // Added for Favorites tracking

  User? currentUser;
  Map<String, dynamic>? userData;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLocalSettings();
    _initializeProfile();
  }

  // 🛡️ Load Persistent Settings
  Future<void> _loadLocalSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final favList = prefs.getStringList('favorite_ids') ?? [];
    if (mounted) {
      setState(() {
        selectedLanguage = prefs.getString('app_lang') ?? 'English';
        selectedCurrency = prefs.getString('app_curr') ?? 'USD';
        favCount = favList.length;
      });
    }
  }

  // 🔥 FIX: OPTIMISTIC UI (Instant Load)
  Future<void> _initializeProfile() async {
    User? immediateUser = FirebaseAuth.instance.currentUser;

    setState(() {
      currentUser = immediateUser;
      isLoading = false; // ⚡ Unlock UI instantly! No spinning circle.
    });

    if (immediateUser != null) {
      _fetchUserData(immediateUser.uid); // Fetch silently in background
    }

    FirebaseAuth.instance.authStateChanges().listen((User? streamUser) async {
      if (streamUser?.uid != currentUser?.uid) {
        if (mounted) setState(() => currentUser = streamUser);
        if (streamUser != null) {
          await _fetchUserData(streamUser.uid);
        } else {
          if (mounted) {
            setState(() {
              userData = null;
              isLoading = false;
            });
          }
        }
      }
    });
  }

  Future<void> _fetchUserData(String uid) async {
    try {
      DocumentSnapshot doc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (doc.exists && mounted) {
        setState(() => userData = doc.data() as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint("Error fetching user data: $e");
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> _handleLogout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Successfully logged out'),
          backgroundColor: Colors.green),
    );
  }

  Future<void> _switchAppMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('app_mode');

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushReplacement(
      MaterialPageRoute(builder: (_) => const GatewayScreen()),
    );
  }

  void _navigateTo(Widget screen, {bool requiresAuth = false}) {
    if (requiresAuth && currentUser == null) {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => const AuthScreen()));
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (context) => screen))
          .then((_) => _loadLocalSettings()); // Refresh stats when returning
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(
          backgroundColor: bgLight,
          body: Center(child: CircularProgressIndicator(color: brandBlue)));
    }

    return Scaffold(
      backgroundColor: bgLight,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildSliverHeader(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 120, top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildQuickStatsBar(), // NEW: Favorites & Wallet
                  _buildOrdersAndPaymentsSection(),
                  _buildNotificationsSection(),
                  _buildAppPreferencesSection(),
                  _buildHelpAndSupportSection(),
                  _buildAboutLegalSection(),
                  if (currentUser != null)
                    _buildDangerZone(), // NEW: Delete Account
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // 1. DYNAMIC HEADER
  // ==========================================================================
  Widget _buildSliverHeader() {
    bool isGuest = currentUser == null;
    String name =
        isGuest ? "Welcome, Guest" : (userData?['name'] ?? "Hantikaab User");
    String email =
        isGuest ? "Log in to manage your account" : (currentUser?.email ?? "");

    return SliverAppBar(
      expandedHeight: isGuest ? 290 : 270,
      backgroundColor: brandBlue,
      pinned: true,
      elevation: 0,
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16, top: 4),
          decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15), shape: BoxShape.circle),
          child: IconButton(
            icon: const Icon(Icons.support_agent_rounded, color: Colors.white),
            onPressed: () => _navigateTo(const ChatCenter()),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            color: brandBlue,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 45,
                      backgroundColor: Colors.white,
                      child: CircleAvatar(
                        radius: 42,
                        backgroundColor: brandBlue.withOpacity(0.1),
                        backgroundImage: isGuest
                            ? null
                            : NetworkImage(
                                "https://ui-avatars.com/api/?name=${name.replaceAll(' ', '+')}&background=0D8ABC&color=fff&size=128"),
                        child: isGuest
                            ? const Icon(Icons.person,
                                size: 40, color: brandBlue)
                            : null,
                      ),
                    ),
                    if (!isGuest) // NEW: Edit Profile Button
                      GestureDetector(
                        // 🔥 FIX: Pass the cached data so the edit screen opens instantly pre-filled
                        onTap: () => _navigateTo(
                            EditProfileScreen(initialData: userData)),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.edit,
                              size: 16, color: brandBlue),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(name,
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white)),
                const SizedBox(height: 4),
                Text(email,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withOpacity(0.8))),
                const SizedBox(height: 20),

                // --- SWITCH APP MODE BUTTON ---
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isGuest)
                      ElevatedButton(
                        onPressed: () => _navigateTo(const AuthScreen()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: brandBlue,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                        ),
                        child: const Text("Log In / Sign Up",
                            style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    if (isGuest) const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _switchAppMode,
                      icon: const Icon(Icons.swap_horiz, size: 18),
                      label: const Text("Switch to Business",
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                            color: Colors.white.withOpacity(0.5), width: 1.5),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 2. SECTIONS (Orders, Prefs, Legal)
  // ==========================================================================

  // NEW: Quick Stats for Favorites
  Widget _buildQuickStatsBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _navigateTo(const FavoritesScreen()),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.03), blurRadius: 15)
                    ]),
                child: Column(
                  children: [
                    const Icon(Icons.favorite_rounded,
                        color: Colors.pink, size: 28),
                    const SizedBox(height: 8),
                    Text(favCount.toString(),
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: textDark)),
                    const Text("Favorites",
                        style: TextStyle(
                            fontSize: 12,
                            color: textMuted,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () {},
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.03), blurRadius: 15)
                    ]),
                child: const Column(
                  children: [
                    Icon(Icons.account_balance_wallet_rounded,
                        color: Colors.green, size: 28),
                    SizedBox(height: 8),
                    Text("\$0.00",
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: textDark)),
                    Text("Wallet",
                        style: TextStyle(
                            fontSize: 12,
                            color: textMuted,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersAndPaymentsSection() {
    return _buildSettingsGroup(title: "Orders & Payments", children: [
      _buildSettingsTile(
          icon: Icons.shopping_bag_outlined,
          iconBgColor: Colors.blue.shade100,
          iconColor: Colors.blue.shade700,
          title: "My Orders",
          subtitle: "Track, return, or buy things again",
          onTap: () => _navigateTo(const MyOrdersScreen(), requiresAuth: true)),
      _buildDivider(),
      _buildSettingsTile(
          icon: Icons.location_on_outlined,
          iconBgColor: Colors.orange.shade100,
          iconColor: Colors.orange.shade700,
          title: "Saved Addresses",
          subtitle: "Manage delivery locations",
          onTap: () =>
              _navigateTo(const SavedAddressesScreen(), requiresAuth: true)),
    ]);
  }

  Widget _buildNotificationsSection() {
    return _buildSettingsGroup(title: "Notifications", children: [
      _buildToggleTile(
          icon: Icons.local_shipping_outlined,
          iconBgColor: Colors.teal.shade100,
          iconColor: Colors.teal.shade700,
          title: "Order Updates",
          value: notifyOrderUpdates,
          onChanged: (val) => setState(() => notifyOrderUpdates = val)),
      _buildDivider(),
      _buildToggleTile(
          icon: Icons.local_offer_outlined,
          iconBgColor: Colors.pink.shade100,
          iconColor: Colors.pink.shade700,
          title: "Promotions & Offers",
          value: notifyPromotions,
          onChanged: (val) => setState(() => notifyPromotions = val)),
    ]);
  }

  Widget _buildAppPreferencesSection() {
    return _buildSettingsGroup(title: "App Preferences", children: [
      _buildSettingsTile(
          icon: Icons.language_outlined,
          iconBgColor: Colors.indigo.shade100,
          iconColor: Colors.indigo.shade700,
          title: "Language",
          trailingText: selectedLanguage,
          onTap: () => _navigateTo(const LanguageScreen())),
    ]);
  }

  Widget _buildHelpAndSupportSection() {
    return _buildSettingsGroup(title: "Help & Support", children: [
      _buildSettingsTile(
          icon: Icons.support_agent_outlined,
          iconBgColor: brandBlue.withOpacity(0.1),
          iconColor: brandBlue,
          title: "Contact Support",
          subtitle: "Chat, Call, or Email us",
          onTap: () => _navigateTo(const ChatCenter())),
    ]);
  }

  Widget _buildAboutLegalSection() {
    return _buildSettingsGroup(title: "About & Legal", children: [
      _buildSettingsTile(
          icon: Icons.description_outlined,
          iconBgColor: Colors.grey.shade200,
          iconColor: Colors.grey.shade700,
          title: "Terms & Conditions",
          onTap: () =>
              _navigateTo(const LegalScreen(title: "Terms & Conditions"))),
      _buildDivider(),
      _buildSettingsTile(
          icon: Icons.privacy_tip_outlined,
          iconBgColor: Colors.grey.shade200,
          iconColor: Colors.grey.shade700,
          title: "Privacy Policy",
          onTap: () => _navigateTo(const LegalScreen(title: "Privacy Policy"))),
    ]);
  }

  // NEW: Delete Account Logic
  Widget _buildDangerZone() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          _buildLogoutButton(),
          TextButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text("Delete Account?"),
                  content: const Text(
                      "This action is permanent and will remove all your data."),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text("Cancel")),
                    TextButton(
                        onPressed: () async {
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(currentUser!.uid)
                              .delete();
                          await currentUser!.delete();
                          if (mounted) Navigator.pop(ctx);
                        },
                        child: const Text("Delete",
                            style: TextStyle(color: errorRed))),
                  ],
                ),
              );
            },
            child: const Text("Delete Account",
                style: TextStyle(color: errorRed, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoutButton() {
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 10),
      child: SizedBox(
        width: double.infinity,
        height: 60,
        child: ElevatedButton(
          onPressed: _handleLogout,
          style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade50,
              foregroundColor: Colors.red.shade700,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20))),
          child:
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.logout_rounded),
            SizedBox(width: 10),
            Text("Log Out",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))
          ]),
        ),
      ),
    );
  }

  // --- DRY UI Builders ---
  Widget _buildSettingsGroup(
      {required String title, required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 12),
              child: Text(title.toUpperCase(),
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: textMuted,
                      letterSpacing: 1.2))),
          Container(
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 15,
                        offset: const Offset(0, 5))
                  ]),
              child: Column(children: children)),
        ],
      ),
    );
  }

  Widget _buildSettingsTile(
      {required IconData icon,
      required Color iconBgColor,
      required Color iconColor,
      required String title,
      String? subtitle,
      String? trailingText,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: iconColor, size: 22)),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: textDark)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 12,
                            color: textMuted,
                            fontWeight: FontWeight.w600))
                  ]
                ])),
            if (trailingText != null)
              Text(trailingText,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: textMuted)),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_ios_rounded,
                color: textMuted, size: 14),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleTile(
      {required IconData icon,
      required Color iconBgColor,
      required Color iconColor,
      required String title,
      required bool value,
      required Function(bool) onChanged}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: iconBgColor, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: iconColor, size: 22)),
          const SizedBox(width: 16),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textDark))),
          CupertinoSwitch(
              value: value, activeColor: brandBlue, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _buildDivider() => const Padding(
      padding: EdgeInsets.only(left: 65, right: 20),
      child: Divider(height: 1, thickness: 1, color: bgLight));
}

// ============================================================================
// 🔐 AUTHENTICATION SCREEN (Exact Original)
// ============================================================================
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool isLogin = true;
  bool isProcessing = false;
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  Future<void> _submitAuth() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => isProcessing = true);
    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim());
      } else {
        UserCredential cred = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
                email: _emailController.text.trim(),
                password: _passwordController.text.trim());

        await FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid)
            .set({
          'name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'role': 'customer',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('Successfully ${isLogin ? "Logged In" : "Signed Up"}!'),
            backgroundColor: Colors.green));
      }
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.message ?? 'Authentication failed'),
          backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          iconTheme: const IconThemeData(color: textDark)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(isLogin ? "Welcome Back!" : "Create Account",
                  style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: textDark)),
              const SizedBox(height: 8),
              Text(
                  isLogin
                      ? "Log in to manage your orders."
                      : "Sign up to start shopping on Hantikaab.",
                  style: const TextStyle(fontSize: 16, color: textMuted)),
              const SizedBox(height: 40),
              if (!isLogin) ...[
                _buildTextField(
                    label: "Full Name",
                    controller: _nameController,
                    icon: Icons.person_outline,
                    validator: (v) => v!.isEmpty ? "Required" : null),
                const SizedBox(height: 20),
              ],
              _buildTextField(
                  label: "Email Address",
                  controller: _emailController,
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => !v!.contains('@') ? "Invalid email" : null),
              const SizedBox(height: 20),
              _buildTextField(
                  label: "Password",
                  controller: _passwordController,
                  icon: Icons.lock_outline,
                  obscureText: true,
                  validator: (v) => v!.length < 6 ? "Min 6 chars" : null),
              const SizedBox(height: 40),
              SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: ElevatedButton(
                      onPressed: isProcessing ? null : _submitAuth,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: brandBlue,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20))),
                      child: isProcessing
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(isLogin ? "Log In" : "Sign Up",
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white)))),
              const SizedBox(height: 20),
              TextButton(
                  onPressed: () => setState(() => isLogin = !isLogin),
                  child: Text(
                      isLogin
                          ? "Don't have an account? Sign Up"
                          : "Already have an account? Log In",
                      style: const TextStyle(
                          color: brandBlue,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)))
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
      {required String label,
      required TextEditingController controller,
      required IconData icon,
      bool obscureText = false,
      TextInputType? keyboardType,
      String? Function(String?)? validator}) {
    return TextFormField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        validator: validator,
        decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, color: textMuted),
            filled: true,
            fillColor: bgLight,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none)));
  }
}

// ============================================================================
// 📱 DYNAMIC SUB-SCREENS (Original + Updates)
// ============================================================================

// 1. LIVE ORDERS SCREEN (Exact Original)
class MyOrdersScreen extends StatelessWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
          backgroundColor: brandBlue,
          title: const Text("My Orders",
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          iconTheme: const IconThemeData(color: Colors.white)),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('customerEmail', isEqualTo: user?.email)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(
                child: CircularProgressIndicator(color: brandBlue));
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
                child: Text("You haven't placed any orders yet.",
                    style: TextStyle(
                        fontSize: 16,
                        color: textMuted,
                        fontWeight: FontWeight.bold)));
          }
          var orders = snapshot.data!.docs;
          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              var order = orders[index].data() as Map<String, dynamic>;
              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("Order ${order['orderId'] ?? 'N/A'}",
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: textDark)),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: brandBlue.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text(
                                  (order['status'] ?? 'Pending').toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: brandBlue))),
                        ]),
                    const SizedBox(height: 8),
                    Text("Store: ${order['storeName'] ?? 'Unknown'}",
                        style: const TextStyle(fontSize: 13, color: textMuted)),
                    const SizedBox(height: 8),
                    Text(
                        "Total: ${order['currency'] ?? 'USD'} ${order['totalAmount']}",
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textDark)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// 2. SAVED ADDRESSES (Original + Dialog Logic)
class SavedAddressesScreen extends StatefulWidget {
  const SavedAddressesScreen({super.key});
  @override
  State<SavedAddressesScreen> createState() => _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends State<SavedAddressesScreen> {
  final user = FirebaseAuth.instance.currentUser;

  void _showAddAddressDialog() {
    TextEditingController controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Add New Address"),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: "E.g., Jigjiga Yar, Hargeisa",
            filled: true,
            fillColor: bgLight,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: brandBlue),
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user!.uid)
                    .update({
                  'addresses': FieldValue.arrayUnion([controller.text.trim()])
                });
                if (mounted) Navigator.pop(ctx);
              }
            },
            child: const Text("Save", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
          backgroundColor: brandBlue,
          title: const Text("Saved Addresses",
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          iconTheme: const IconThemeData(color: Colors.white)),
      floatingActionButton: FloatingActionButton(
        backgroundColor: brandBlue,
        onPressed: _showAddAddressDialog,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user?.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(
                child: CircularProgressIndicator(color: brandBlue));
          List addresses =
              (snapshot.data?.data() as Map<String, dynamic>?)?['addresses'] ??
                  [];

          if (addresses.isEmpty)
            return const Center(
                child: Text("No addresses saved yet.",
                    style: TextStyle(
                        fontSize: 16,
                        color: textMuted,
                        fontWeight: FontWeight.bold)));

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: addresses.length,
            itemBuilder: (context, index) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Icon(Icons.location_on, color: brandBlue),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Text(addresses[index],
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: errorRed),
                    onPressed: () async {
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(user!.uid)
                          .update({
                        'addresses': FieldValue.arrayRemove([addresses[index]])
                      });
                    },
                  )
                ]),
              );
            },
          );
        },
      ),
    );
  }
}

// 3. LANGUAGE SCREEN (Original + Local Storage Fix)
class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key});
  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  String currentLang = 'English';

  @override
  void initState() {
    super.initState();
    _loadLang();
  }

  _loadLang() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => currentLang = prefs.getString('app_lang') ?? 'English');
  }

  _setLang(String lang) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang', lang);
    setState(() => currentLang = lang);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
          backgroundColor: brandBlue,
          title: const Text("Language",
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          iconTheme: const IconThemeData(color: Colors.white)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        _buildLangTile("English"),
        const SizedBox(height: 10),
        _buildLangTile("Somali (Af-Soomaali)"),
      ]),
    );
  }

  Widget _buildLangTile(String lang) {
    bool isSelected = currentLang == lang;
    return GestureDetector(
      onTap: () => _setLang(lang),
      child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: isSelected ? brandBlue : Colors.transparent,
                  width: 2)),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(lang,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                    color: textDark)),
            if (isSelected) const Icon(Icons.check_circle, color: brandBlue)
          ])),
    );
  }
}

// 4. DYNAMIC LEGAL SCREEN (Exact Original)
class LegalScreen extends StatelessWidget {
  final String title;
  const LegalScreen({super.key, required this.title});

  Future<String> fetchLegalText() async {
    await Future.delayed(const Duration(seconds: 1));
    return "Last updated: October 2025\n\nWelcome to Hantikaab. These terms govern your use of our marketplace application...\n\n(This is a legally binding document generated dynamically for $title.)\n\n1. Acceptance of Terms\nBy accessing and using this app, you accept and agree to be bound by the terms and provision of this agreement.\n\n2. User Accounts\nTo use certain features, you must register for an account. You agree to provide accurate information.";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          backgroundColor: brandBlue,
          title: Text(title,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: Colors.white)),
          iconTheme: const IconThemeData(color: Colors.white)),
      body: FutureBuilder<String>(
          future: fetchLegalText(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(
                  child: CircularProgressIndicator(color: brandBlue));
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Text(snapshot.data ?? "Error loading document",
                  style: const TextStyle(
                      fontSize: 15, color: textDark, height: 1.6)),
            );
          }),
    );
  }
}

// ============================================================================
// ❤️ 5. NEW: FAVORITES SCREEN (Local Storage Persistence)
// ============================================================================
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});
  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<String> favorites = [];

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => favorites = prefs.getStringList('favorite_ids') ?? []);
  }

  _removeFavorite(String id) async {
    final prefs = await SharedPreferences.getInstance();
    favorites.remove(id);
    await prefs.setStringList('favorite_ids', favorites);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
          backgroundColor: brandBlue,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text("My Favorites",
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      body: favorites.isEmpty
          ? const Center(
              child: Text("No favorites saved yet.",
                  style: TextStyle(
                      color: textMuted,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)))
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: favorites.length,
              itemBuilder: (context, index) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: Colors.pink.shade50,
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.favorite, color: Colors.pink),
                    ),
                    title: Text("Product ID: ${favorites[index]}",
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: errorRed),
                        onPressed: () => _removeFavorite(favorites[index])),
                  ),
                );
              },
            ),
    );
  }
}

// ============================================================================
// 📝 6. NEW: EDIT PROFILE SCREEN (Firestore Update)
// ============================================================================
class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic>? initialData; // 🔥 FIX: Accept cached data

  const EditProfileScreen({super.key, this.initialData});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    // 🔥 FIX: Instantly populate fields from cached data (No empty fields!)
    if (widget.initialData != null) {
      _nameController.text = widget.initialData!['name'] ?? "";
      _phoneController.text = widget.initialData!['phone'] ?? "";
    }
    _loadCurrentData(); // Fetch silently in background to ensure it's up to date
  }

  _loadCurrentData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      final doc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _nameController.text = doc.data()?['name'] ?? _nameController.text;
          _phoneController.text = doc.data()?['phone'] ?? _phoneController.text;
        });
      }
    } catch (e) {
      // Ignore silent background error
    }
  }

  _save() async {
    setState(() => isSaving = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'name': _nameController.text.trim(),
      'phone': _phoneController.text.trim(),
    });
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          backgroundColor: brandBlue,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text("Edit Profile",
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text("Personal Information",
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w900, color: textDark)),
          const SizedBox(height: 20),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
                labelText: "Full Name",
                prefixIcon: const Icon(Icons.person_outline),
                filled: true,
                fillColor: bgLight,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none)),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: "Phone Number (e.g. Zaad/e-Dahab)",
                prefixIcon: const Icon(Icons.phone_outlined),
                filled: true,
                fillColor: bgLight,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none)),
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton(
              onPressed: isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                  backgroundColor: brandBlue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20))),
              child: isSaving
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("Update Profile",
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white)),
            ),
          )
        ],
      ),
    );
  }
}
