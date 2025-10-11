// lib/app/screens/maincont.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/activitylog.dart';
import 'package:hantikaab/app/screens/backupres.dart';
import 'package:hantikaab/app/screens/calculator.dart';
import 'package:hantikaab/app/screens/notes.dart';
import 'package:hantikaab/app/screens/notify.dart';
import 'package:hantikaab/theme.dart';
import 'package:provider/provider.dart';

// --- Main App Screen Imports ---
import 'package:hantikaab/app/screens/dashboard_screen.dart';
import 'package:hantikaab/app/screens/reports_screen.dart';
import 'package:hantikaab/app/screens/sales_screen.dart';
import 'package:hantikaab/app/screens/debtscr.dart';
import 'package:hantikaab/app/screens/inventorydash.dart';
import 'package:hantikaab/app/screens/inc_exp.dart';
import 'package:hantikaab/app/screens/invoices.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';
import 'package:hantikaab/app/screens/teamusers.dart';
import 'package:hantikaab/maindash.dart';

// --- Page Imports for the "Add" Menu ---
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/app/pages/adddebit.dart'
    hide ExpensePage, AddSalePage;
import 'package:hantikaab/app/pages/addpro.dart';
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}

// =========================================================================
// == MAIN SCREEN CONTAINER WIDGET
// =========================================================================
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  static const List<Widget> _pages = <Widget>[
    DashboardScreen(), // Index 0: Home
    AnalyticsScreen(), // Index 1: Reports
    DebitsScreen(), // Index 2: Customers
    SalesScreen(), // Index 3: Sales
  ];

  void _onItemTapped(int index) {
    if (index < _pages.length) {
      setState(() {
        _selectedIndex = index;
      });
    }
  }

  void _showAddMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.all(Radius.circular(24.0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Create New',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 20)),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: <Widget>[
                  _buildMenuOption(
                      context, Ionicons.cart_outline, 'Sale', Colors.blue,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const AddSalePage()))),
                  _buildMenuOption(
                      context, Ionicons.trending_down, 'Expense', Colors.red,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const ExpensePage()))),
                  _buildMenuOption(
                      context, Ionicons.trending_up, 'Income', Colors.green,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const IncomePage()))),
                  _buildMenuOption(context, Ionicons.person_add_outline,
                      'Customer (Debt)', Colors.orange,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const DebitPage()))),
                  _buildMenuOption(
                      context, Ionicons.cube_outline, 'Product', Colors.purple,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const AddProductScreen()))),
                  _buildMenuOption(context, Ionicons.document_text_outline,
                      'Invoice', Colors.teal,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const InvoiceScreen(
                                  startWithAddInvoice: true)))),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMenuOption(
      BuildContext context, IconData icon, String label, Color color,
      {VoidCallback? onTapPage}) {
    return InkWell(
      onTap: () {
        Navigator.pop(context); // Close the bottom sheet first
        onTapPage?.call(); // Execute the specific page navigation
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(16)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appUser = Provider.of<AppAuthProvider>(context).user;
    final displayName = appUser?.name ?? 'User';
    final themeProvider = Provider.of<ThemeProvider>(context);

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: CustomDrawer(
        onLogout: () async {
          await FirebaseAuth.instance.signOut();
        },
        onNavigateToTab: (index) {
          Navigator.pop(context);
          _onItemTapped(index);
        },
      ),
      appBar: AppBar(
        scrolledUnderElevation: 0.0,
        elevation: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Ionicons.reorder_four_outline, size: 28),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            tooltip: 'Menu',
          ),
        ),
        title: Text('Hello, $displayName!',
            style: Theme.of(context).appBarTheme.titleTextStyle),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(themeProvider.isDarkMode
                ? Ionicons.sunny_outline
                : Ionicons.moon_outline),
            onPressed: () {
              themeProvider.toggleTheme();
            },
            tooltip: 'Toggle Theme',
          ),
          IconButton(
            icon: const Icon(Ionicons.notifications_outline),
            onPressed: () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const NotificationScreen()));
            },
            tooltip: 'Notifications',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: _pages),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddMenu(context),
        shape: const CircleBorder(),
        elevation: 4.0,
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 10.0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: <Widget>[
              // ✅ FIXED: Updated calls to _buildNavItem with solid icons
              _buildNavItem(Ionicons.home_outline, Ionicons.home, 'Guudka', 0),
              _buildNavItem(Ionicons.stats_chart_outline, Ionicons.stats_chart,
                  'Falanqayn', 1),
              const SizedBox(width: 40), // Space for the FAB
              _buildNavItem(
                  Ionicons.people_outline, Ionicons.people, 'Daymaha', 2),
              _buildNavItem(Ionicons.cash_outline, Ionicons.cash, 'IIbka', 3),
            ],
          ),
        ),
      ),
    );
  }

  // ✅ FIXED: Bottom navigation item style updated
  Widget _buildNavItem(
      IconData outlineIcon, IconData solidIcon, String label, int index) {
    final isSelected = _selectedIndex == index;
    final color = isSelected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).iconTheme.color?.withOpacity(0.7);

    return InkWell(
      onTap: () => _onItemTapped(index),
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 65,
        height: kBottomNavigationBarHeight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isSelected ? solidIcon : outlineIcon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(label,
                style: GoogleFonts.poppins(
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                    color: color,
                    fontSize: 10),
                maxLines: 1),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// == CUSTOM DRAWER WIDGET
// =========================================================================
class CustomDrawer extends StatefulWidget {
  final VoidCallback onLogout;
  final Function(int) onNavigateToTab;
  const CustomDrawer(
      {super.key, required this.onLogout, required this.onNavigateToTab});

  @override
  State<CustomDrawer> createState() => _CustomDrawerState();
}

class _CustomDrawerState extends State<CustomDrawer> {
  Map<String, dynamic>? _userData;
  Map<String, dynamic>? _storeData;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadData();
      }
    });
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final user = Provider.of<AppAuthProvider>(context, listen: false).user;
      if (user == null) return;

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (userDoc.exists && mounted) {
        setState(() => _userData = userDoc.data());
      }

      final storeId = userDoc.data()?['storeId'];
      if (storeId == null) return;

      final storeDoc = await FirebaseFirestore.instance
          .collection('stores')
          .doc(storeId)
          .get();
      if (storeDoc.exists && mounted) {
        setState(() => _storeData = storeDoc.data());
      }
    } catch (e) {
      debugPrint("Error loading drawer data: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToScreen(BuildContext context, Widget screen) {
    Navigator.pop(context); // Close drawer first
    Future.delayed(const Duration(milliseconds: 250), () {
      Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
    });
  }

  // ✅ FIXED: Method now correctly shows the improved EditProfileSheet
  void _showEditProfileSheet(BuildContext context) {
    Navigator.pop(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditProfileSheet(
        onProfileUpdated: () {
          _loadData(); // Refresh drawer data after profile is updated
        },
      ),
    );
  }

  Widget _buildDrawerItem(IconData icon, String title, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: ListTile(
        leading: Icon(icon, size: 22),
        title: Text(title,
            style:
                GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w500)),
        onTap: onTap,
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryBlue = Theme.of(context).primaryColor;
    final bool isAdmin = _userData?['role'] == 'admin';
    final String displayName = isAdmin
        ? (_storeData?['name'] ?? 'Business Owner')
        : (_userData?['name'] ?? 'Team Member');

    final String displaySubtitle = isAdmin
        ? '${StringExtension((_storeData?['businessType'] as String?) ?? 'Business').capitalize()} Plan'
        : StringExtension((_userData?['role'] as String?) ?? 'Member')
            .capitalize();

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 10.0,
                left: 20.0,
                right: 10.0,
                bottom: 15.0),
            decoration: BoxDecoration(
                color: primaryBlue,
                borderRadius: const BorderRadius.only(
                    bottomRight: Radius.circular(25.0))),
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white.withOpacity(0.9),
                              child: Icon(
                                  isAdmin
                                      ? Ionicons.business_outline
                                      : Ionicons.person_outline,
                                  size: 32,
                                  color: primaryBlue)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName,
                                    style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600)),
                                Text(displaySubtitle,
                                    style: GoogleFonts.poppins(
                                        color: Colors.white70, fontSize: 12)),
                                const SizedBox(height: 6),
                                if (isAdmin)
                                  InkWell(
                                    // ✅ FIXED: Tap handler is now correct
                                    onTap: () => _showEditProfileSheet(context),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8.0, vertical: 4.0),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Ionicons.create_outline,
                                              size: 16, color: Colors.white),
                                          const SizedBox(width: 4),
                                          Text('Edit Profile',
                                              style: GoogleFonts.poppins(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500)),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
          // ... The rest of the drawer items remain the same
          const SizedBox(height: 10),
          _buildDrawerItem(Ionicons.grid_outline, 'Dashboard',
              () => widget.onNavigateToTab(0)),
          _buildDrawerItem(Ionicons.document_text_outline, 'Invoices',
              () => _navigateToScreen(context, const InvoiceScreen())),
          _buildDrawerItem(Ionicons.cash_outline, 'Income & Expenses',
              () => _navigateToScreen(context, const IncomeExpensesScreen())),
          _buildDrawerItem(Ionicons.calculator_outline, 'Xisaabiye',
              () => _navigateToScreen(context, const CalculatorScreen())),
          _buildDrawerItem(Ionicons.cube_outline, 'Inventory',
              () => _navigateToScreen(context, const InventoryScreen())),
          _buildDrawerItem(Ionicons.reader_outline, 'Xasuus Qor',
              () => _navigateToScreen(context, const NotesPage())),
          _buildDrawerItem(
              Ionicons.notifications_outline,
              'Reminders',
              () => _navigateToScreen(
                  context, const PlaceholderScreen(title: 'Reminders'))),
          _buildDrawerItem(Ionicons.time_outline, 'Activity Log',
              () => _navigateToScreen(context, const ActivityLogScreen())),
          _buildDrawerItem(Ionicons.settings_outline, 'Settings',
              () => _navigateToScreen(context, const SettingsScreen())),
          _buildDrawerItem(Ionicons.archive_outline, 'Backup & Restore',
              () => _navigateToScreen(context, const BackupRestoreScreen())),
          _buildDrawerItem(Ionicons.calendar_outline, 'Subscription',
              () => _navigateToScreen(context, const SubscriptionScreen())),
          if (isAdmin)
            _buildDrawerItem(Ionicons.people_circle_outline, 'Team / Users',
                () => _navigateToScreen(context, const TeamScreen())),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: OutlinedButton.icon(
              onPressed: widget.onLogout,
              icon: Icon(Ionicons.log_out_outline,
                  color: Theme.of(context).colorScheme.error),
              label: Text('Logout',
                  style: GoogleFonts.poppins(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                side: BorderSide(color: Theme.of(context).colorScheme.error!),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// == EDIT PROFILE DRAGGABLE SHEET (✅ FIXED)
// =========================================================================
class EditProfileSheet extends StatefulWidget {
  final VoidCallback onProfileUpdated;
  const EditProfileSheet({super.key, required this.onProfileUpdated});

  @override
  State<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _storeId;

  final _businessNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _businessTypeController = TextEditingController();
  final _currencyController = TextEditingController();
  final _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadBusinessData();
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _businessTypeController.dispose();
    _currencyController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadBusinessData() async {
    // ... load data logic remains the same
    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not logged in");

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (!userDoc.exists) throw Exception("User profile not found");

      _storeId = userDoc.data()?['storeId'];
      if (_storeId == null) throw Exception("Store ID not found for user");

      final storeDoc = await FirebaseFirestore.instance
          .collection('stores')
          .doc(_storeId)
          .get();
      if (!storeDoc.exists) throw Exception("Store data not found");

      final storeData = storeDoc.data();
      _businessNameController.text = storeData?['name'] ?? '';
      _phoneController.text = storeData?['phone'] ?? '';
      _addressController.text = storeData?['address'] ?? '';
      _businessTypeController.text = storeData?['businessType'] ?? '';
      _currencyController.text = storeData?['currency'] ?? 'USD';
      _emailController.text = storeData?['email'] ?? '';
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Error loading data: $e"),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveChanges() async {
    // ... save changes logic remains the same
    if (!_formKey.currentState!.validate()) return;
    if (_storeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Error: Store ID is missing."),
          backgroundColor: Colors.red));
      return;
    }

    setState(() => _isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('stores')
          .doc(_storeId)
          .update({
        'name': _businessNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'businessType': _businessTypeController.text.trim(),
        'currency': _currencyController.text.trim(),
        'email': _emailController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Profile updated successfully!"),
            backgroundColor: Colors.green));
        widget.onProfileUpdated();
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Error saving changes: $e"),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ✅ FIXED: New method to show a currency selection dialog
  void _showCurrencySelectionDialog(BuildContext context) {
    final availableCurrencies = [
      'USD',
      'SLSH',
      'EUR',
      'SOS',
      'ETB',
      'KES',
      'DJF',
    ];

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Select Currency'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: availableCurrencies.length,
              itemBuilder: (context, index) {
                final currency = availableCurrencies[index];
                return RadioListTile<String>(
                  title: Text(currency),
                  value: currency,
                  groupValue: _currencyController.text,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _currencyController.text = value;
                      });
                      Navigator.of(context).pop();
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, controller) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24.0)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text('Edit Business Profile',
                    style: GoogleFonts.poppins(
                        fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        controller: controller,
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        children: [
                          Form(
                            key: _formKey,
                            child: Column(
                              children: [
                                // ✅ FIXED: Replaced custom widget with standard TextFormField
                                TextFormField(
                                  controller: _businessNameController,
                                  decoration: InputDecoration(
                                    labelText: 'Business Name',
                                    prefixIcon:
                                        const Icon(Ionicons.business_outline),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  validator: (v) => v!.isEmpty
                                      ? 'Business Name is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _businessTypeController,
                                  decoration: InputDecoration(
                                    labelText: 'Business Type',
                                    hintText: 'e.g., Retail, Service',
                                    prefixIcon:
                                        const Icon(Ionicons.briefcase_outline),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  validator: (v) => v!.isEmpty
                                      ? 'Business Type is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: InputDecoration(
                                    labelText: 'Contact Email',
                                    prefixIcon:
                                        const Icon(Ionicons.mail_outline),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  validator: (v) => v!.isEmpty
                                      ? 'Contact Email is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    labelText: 'Phone Number',
                                    prefixIcon:
                                        const Icon(Ionicons.call_outline),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  validator: (v) => v!.isEmpty
                                      ? 'Phone Number is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _addressController,
                                  decoration: InputDecoration(
                                    labelText: 'Address (Optional)',
                                    prefixIcon:
                                        const Icon(Ionicons.location_outline),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                // ✅ FIXED: Currency text field that opens a dialog
                                GestureDetector(
                                  onTap: () =>
                                      _showCurrencySelectionDialog(context),
                                  child: AbsorbPointer(
                                    child: TextFormField(
                                      controller: _currencyController,
                                      decoration: InputDecoration(
                                        labelText: 'Currency',
                                        prefixIcon:
                                            const Icon(Ionicons.cash_outline),
                                        border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12)),
                                      ),
                                      validator: (v) => v!.isEmpty
                                          ? 'Currency is required'
                                          : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                ElevatedButton.icon(
                                  onPressed: _isSaving ? null : _saveChanges,
                                  icon: _isSaving
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 3,
                                              color: Colors.white))
                                      : const Icon(Ionicons.save_outline),
                                  label: Text(
                                      _isSaving ? 'SAVING...' : 'SAVE CHANGES'),
                                  style: ElevatedButton.styleFrom(
                                    minimumSize:
                                        const Size(double.infinity, 50),
                                    backgroundColor:
                                        Theme.of(context).primaryColor,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                )
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// =========================================================================
// == UTILITY WIDGETS
// =========================================================================
class PlaceholderScreen extends StatelessWidget {
  final String title;
  const PlaceholderScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
          child: Text('$title Page', style: GoogleFonts.poppins(fontSize: 24))),
    );
  }
}

// Note: _ModernTextField is no longer used and can be safely removed.
