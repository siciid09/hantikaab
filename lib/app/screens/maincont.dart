// lib/app/screens/maincont.dart
// Import the app tester
import 'package:hantikaab/app/market/apptest.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert'; // Added for JSON encoding/decoding
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:hantikaab/app/auth/wrapper.dart';
import 'package:hantikaab/app/market/nav.dart' hide brandBlue;
import 'package:hantikaab/app/market/orders.dart' hide brandBlue;
import 'package:hantikaab/app/market/storeslist.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:image_picker/image_picker.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/activitylog.dart';
import 'package:hantikaab/app/screens/backupres.dart';
import 'package:hantikaab/app/screens/calculator.dart';
import 'package:hantikaab/app/screens/notes.dart';
import 'package:hantikaab/app/screens/notify.dart';
import 'package:hantikaab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hantikaab/app/screens/support.dart';
import 'package:flutter/services.dart';
// --- Main App Screen Imports ---
import 'package:hantikaab/app/screens/dashboard_screen.dart';
import 'package:hantikaab/app/screens/reports_screen.dart';
import 'package:hantikaab/app/screens/sales_screen.dart';
import 'package:hantikaab/app/screens/debtscr.dart';
import 'package:hantikaab/app/screens/inventorydash.dart';
import 'package:hantikaab/app/screens/invoices.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';
import 'package:hantikaab/app/screens/inc_exp.dart' hide StringExtension;
import 'package:hantikaab/app/screens/settings.dart'
    hide SettingsStringExtension;
import 'package:hantikaab/app/screens/teamusers.dart';

// --- Page Imports for the "Add" Menu ---
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/app/pages/adddebit.dart'
    hide ExpensePage, AddSalePage;
import 'package:hantikaab/app/pages/addpro.dart';
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';

// --- NEW: Tutorials Import ---
import 'package:hantikaab/app/screens/tutorials_screen.dart';

// 🔥 FIX: Import Login Screen for Logout Navigation
import 'package:hantikaab/app/auth/logins.dart';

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
  Stream<int>? _notificationStream; // Nullable to prevent premature init

  static const List<Widget> _pages = <Widget>[
    DashboardScreen(), // Index 0: Home
    AnalyticsScreen(), // Index 1: Reports
    DebitsScreen(), // Index 2: Customers
    SalesScreen(), // Index 3: Sales
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkNewUserAlert();
      _initNotificationStream();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 🔥 CRITICAL FIX: Reactively listen to AuthProvider. If the user's role
    // updates from 'user' (cached) to 'admin' (live), the branch dropdown instantly unlocks!
    final auth = Provider.of<AppAuthProvider>(context);
    if (auth.storeId != null) {
      // fetchBranches is now safely guarded to cost strictly 1 Read per role change
      Provider.of<BranchProvider>(context, listen: false).fetchBranches(
          auth.storeId!,
          auth.user?.role ?? 'user',
          auth.user?.assignedBranchId ?? 'all');
    }
  }

  void _initNotificationStream() {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    if (authProvider.storeId != null) {
      setState(() {
        _notificationStream =
            _buildRealNotificationStream(authProvider.storeId!);
      });
    }
  }

  Stream<int> _buildRealNotificationStream(String storeId) {
    return FirebaseFirestore.instance
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .asyncMap((snapshot) async {
      final prefs = await SharedPreferences.getInstance();
      final readIds = prefs.getStringList('read_notifications') ?? [];

      int count = 0;
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final String id = doc.id;

        bool isForMe = false;
        if (data['targetType'] == 'all') isForMe = true;
        if (data['targetStores'] is List &&
            (data['targetStores'] as List).contains(storeId)) {
          isForMe = true;
        }

        if (isForMe && !readIds.contains(id)) {
          count++;
        }
      }
      return count;
    });
  }

  Future<void> _checkNewUserAlert() async {
    final prefs = await SharedPreferences.getInstance();
    final isNewUser = prefs.getBool('is_new_signup') ?? false;

    if (isNewUser && mounted) {
      await prefs.remove('is_new_signup');
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Welcome to HantiKaab!"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Ionicons.gift_outline, size: 50, color: Colors.blue),
              const SizedBox(height: 16),
              Text(
                "Your account has been created successfully.\n\nYou have received a 2-day free trial to explore all features.",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 14),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text("Get Started",
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }
  }

// 🔥 NEW: Modern Exit Confirmation Dialog
  Future<void> _handleBackPress() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Ionicons.exit_outline, color: Colors.red.shade400),
            const SizedBox(width: 8),
            Text("Bixid (Exit)",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Text("Ma hubtaa inaad ka baxdo app-ka?",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child:
                Text("Kansal", style: GoogleFonts.poppins(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text("Haa, Bax",
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (shouldExit == true) {
      SystemNavigator.pop(); // 💥 Completely kills the app from RAM
    }
  }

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
              Text('Shaqo Cusub Ku Dar',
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
                      context, Ionicons.cart_outline, 'Iib', Colors.blue,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const AddSalePage()))),
                  _buildMenuOption(
                      context, Ionicons.trending_down, 'Kharash', Colors.red,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const ExpensePage()))),
                  _buildMenuOption(
                      context, Ionicons.trending_up, 'Dakhli', Colors.green,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const IncomePage()))),
                  _buildMenuOption(context, Ionicons.person_add_outline, 'Dayn',
                      Colors.orange,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const DebitPage()))),
                  _buildMenuOption(
                      context, Ionicons.cube_outline, 'Badeecad', Colors.purple,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const AddProductScreen()))),
                  // 🔥 NEW: INVENTORY BUTTON IN THE POPUP
                  _buildMenuOption(context, Ionicons.layers_outline,
                      'Inventory', Colors.cyan.shade700,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const InventoryScreen()))),
                  _buildMenuOption(context, Ionicons.document_text_outline,
                      'Invoice', Colors.teal,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const InvoiceScreen(
                                  startWithAddInvoice: true)))),
                  _buildMenuOption(context, Ionicons.school_outline,
                      'Tusmo iyo hagid (barao)', Colors.indigo,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const TutorialsScreen()))),
                  // 🚀 ADD THIS NEW BUTTON FOR THE APP TESTER
                  _buildMenuOption(context, Ionicons.bug_outline, 'Shop Now',
                      Colors.redAccent,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) =>
                                  const MainMarketplaceContainer()))),
                  // 🚀 ADD THIS NEW BUTTON FOR THE APP TESTER
                  _buildMenuOption(context, Ionicons.bug_outline,
                      'Online Orders', Colors.redAccent,
                      onTapPage: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) =>
                                  const MerchantOrdersScreen()))),
                  _buildMenuOption(context, Ionicons.eye_outline,
                      'Public Store', Colors.blueGrey, onTapPage: () {
                    final auth =
                        Provider.of<AppAuthProvider>(context, listen: false);
                    // Grab the actual store name from your branch provider
                    final branchProv =
                        Provider.of<BranchProvider>(context, listen: false);
                    final actualStoreName = branchProv.branches.isNotEmpty
                        ? branchProv.branches.first.name
                        : 'My Store';

                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => StoreDetailScreen(
                                storeId:
                                    auth.storeId ?? auth.user?.storeId ?? '',
                                storeName:
                                    actualStoreName // ✅ Now it passes the real business name
                                )));
                  }),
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
        Navigator.pop(context);
        onTapPage?.call();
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
// 🔥 Permission check: only admin and manager can see branch tools
    final bool canManageBranches =
        appUser?.role == 'admin' || appUser?.role == 'manager';
    final displayName = appUser?.name ?? 'User';
    final themeProvider = Provider.of<ThemeProvider>(context);

    // 🔥 NEW: PopScope intercepts the hardware back button
    return PopScope(
      canPop: false, // Prevents default back action
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_selectedIndex != 0) {
          // If NOT on Home Tab -> Send them to Home Tab
          setState(() {
            _selectedIndex = 0;
          });
        } else {
          // If ON Home Tab -> Ask to Exit
          _handleBackPress();
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,

        // ---------------------------------------------------------
        // 🔥 FIX: SAFE LOGOUT LOGIC APPLIED HERE
        // ---------------------------------------------------------
        drawer: CustomDrawer(
          onNavigateToTab: (index) {
            Navigator.pop(context); // Close drawer first
            _onItemTapped(index);
          },

          // 1. CLEAR THE UI STACK
          // This closes the drawer and any open dialogs/sheets immediately.
          // It forces the app back to the "Root" (AuthWrapper).
          // 1. THE NUCLEAR RESET: Wipe all screens from RAM and restart at AuthWrapper
          // 🛡️ THE NUCLEAR RESET: Wipe all screens from RAM and restart at AuthWrapper
          onLogout: () {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (context) => const AuthWrapper()),
              (route) =>
                  false, // This deletes all "Recent" screens from memory (RAM)
            );

            // Clear session data and listeners in the background
            Provider.of<AppAuthProvider>(context, listen: false).signOut();
          },
        ),

        // ---------------------------------------------------------
        // REST OF YOUR CODE (UNTOUCHED)
        // ---------------------------------------------------------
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
          title: Consumer<BranchProvider>(
            builder: (context, branchProv, child) {
              // 🔥 1. NON-BLOCKING INLINE LOADER: Shows a tiny spinner while fetching branches!
              if (branchProv.isLoading && branchProv.branches.isEmpty) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white70),
                    ),
                    const SizedBox(width: 8),
                    Text('Loading...',
                        style: GoogleFonts.poppins(
                            color: Colors.white70, fontSize: 14)),
                  ],
                );
              }

              if (branchProv.branches.isEmpty) {
                return Text('Hello, $displayName!',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, fontSize: 16));
              }

              final currentBranchName =
                  branchProv.currentBranch?.name ?? 'Main Branch';

              // 🔥 IF ADMIN/MANAGER AND MULTIPLE BRANCHES: Show Modern Dropdown
              if (canManageBranches && branchProv.branches.length > 1) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: Colors.white.withOpacity(0.3), width: 1),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<dynamic>(
                      value: branchProv.currentBranch,
                      dropdownColor: Theme.of(context).primaryColor,
                      isDense: true,
                      icon: const Padding(
                        padding: EdgeInsets.only(left: 8.0),
                        child: Icon(Ionicons.chevron_down,
                            color: Colors.white, size: 16),
                      ),
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                      items: branchProv.branches
                          .map((b) => DropdownMenuItem<dynamic>(
                                value: b,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Ionicons.business_outline,
                                        color: Colors.white70, size: 16),
                                    const SizedBox(width: 8),
                                    Text(b.name),
                                  ],
                                ),
                              ))
                          .toList(),
                      onChanged: (b) {
                        if (b != null) {
                          final auth = Provider.of<AppAuthProvider>(context,
                              listen: false);
                          branchProv.switchBranch(b, auth.user?.role ?? 'user');
                          setState(() {});
                        }
                      },
                    ),
                  ),
                );
              }

              // 🔥 ELSE: Show Locked Modern Badge (For Standard Users or 1 Branch)
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                      color: Colors.white.withOpacity(0.2), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Ionicons.business_outline,
                        color: Colors.white70, size: 16),
                    const SizedBox(width: 8),
                    Text(currentBranchName,
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    if (!canManageBranches) ...[
                      const SizedBox(width: 8),
                      Icon(Ionicons.lock_closed,
                          color: Colors.white.withOpacity(0.5), size: 14),
                    ]
                  ],
                ),
              );
            },
          ),
          centerTitle: true,
          actions: [
            // 🔥 Only show the PLUS icon if the user is an admin or manager
            if (canManageBranches)
              IconButton(
                icon: const Icon(Ionicons.add_circle_outline),
                tooltip: 'Add Branch',
                onPressed: () {
                  final auth =
                      Provider.of<AppAuthProvider>(context, listen: false);
                  final branchProv =
                      Provider.of<BranchProvider>(context, listen: false);
                  _showAddBranchDialog(context, auth, branchProv);
                },
              ),
            IconButton(
              icon: Icon(themeProvider.isDarkMode
                  ? Ionicons.sunny_outline
                  : Ionicons.moon_outline),
              onPressed: () {
                themeProvider.toggleTheme();
              },
              tooltip: 'Toggle Theme',
            ),
            StreamBuilder<int>(
                stream: _notificationStream ?? Stream.value(0),
                builder: (context, snapshot) {
                  int unreadCount = snapshot.data ?? 0;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        icon: const Icon(Ionicons.notifications_outline),
                        onPressed: () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const NotificationScreen())).then((_) {
                            setState(() {});
                          });
                        },
                        tooltip: 'Notifications',
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                                color: Colors.red, shape: BoxShape.circle),
                            constraints: const BoxConstraints(
                                minWidth: 16, minHeight: 16),
                            child: Text(unreadCount > 9 ? '9+' : '$unreadCount',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold),
                                textAlign: TextAlign.center),
                          ),
                        ),
                    ],
                  );
                }),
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
                _buildNavItem(
                    Ionicons.home_outline, Ionicons.home, 'Guudka', 0),
                _buildNavItem(Ionicons.stats_chart_outline,
                    Ionicons.stats_chart, 'Falanqayn', 1),
                const SizedBox(width: 40),
                _buildNavItem(
                    Ionicons.people_outline, Ionicons.people, 'Daymaha', 2),
                _buildNavItem(Ionicons.cash_outline, Ionicons.cash, 'IIbka', 3),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddBranchDialog(
      BuildContext context, AppAuthProvider auth, BranchProvider branchProv) {
    TextEditingController c = TextEditingController();
    bool isSaving = false; // 🔥 Track loading state

    showDialog(
        context: context,
        barrierDismissible: false, // Prevent clicking outside while saving
        builder: (ctx) => StatefulBuilder(
              // 🔥 StatefulBuilder allows UI updates inside dialogs
              builder: (context, setStateDialog) {
                return AlertDialog(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  title: const Text("New Branch"),
                  content: TextField(
                      controller: c,
                      enabled: !isSaving, // Lock text field while saving
                      decoration: const InputDecoration(
                          hintText: "Branch Name",
                          prefixIcon: Icon(Ionicons.business_outline))),
                  actions: [
                    if (!isSaving) // Hide cancel button while saving
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text("Cancel")),
                    ElevatedButton(
                        onPressed: isSaving
                            ? null // Disable button while saving
                            : () async {
                                if (c.text.isEmpty) return;

                                setStateDialog(
                                    () => isSaving = true); // Start Loading UI

                                bool success = await branchProv.createNewBranch(
                                  context: ctx,
                                  storeId: auth.storeId ?? '',
                                  branchName: c.text,
                                  planId: auth.subscription?.planId ?? 'trial',
                                  role: auth.user?.role ?? 'user',
                                  assignedBranchId:
                                      auth.user?.assignedBranchId ?? 'all',
                                );

                                // 🔥 FIX: Removed tricky ctx.mounted check that was freezing the dialog
                                if (success) {
                                  Navigator.pop(
                                      context); // Close using the main screen context
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content:
                                          Text("Branch created successfully!"),
                                      backgroundColor: Colors.green,
                                    ),
                                  );
                                } else {
                                  // If it fails, stop loading so they can try again
                                  setStateDialog(() => isSaving = false);
                                }
                              },
                        child: isSaving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Text("Save"))
                  ],
                );
              },
            ));
  }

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
// == CUSTOM DRAWER WIDGET (OPTIMIZED)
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
  // Use a map to hold data. Keys: 'name', 'subtitle', 'logoUrl', 'isAdmin'
  Map<String, dynamic> _drawerData = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDrawerData();
  }

  /// Loads Drawer data from Cache (SharedPrefs) immediately.
  /// Only fetches from Network if cache is empty.
  Future<void> _loadDrawerData() async {
    final provider = Provider.of<AppAuthProvider>(context, listen: false);
    final user = provider.user;

    // 1. Initial State from Provider (Instant)
    if (user != null) {
      _drawerData = {
        'name': user.name ?? 'User',
        'subtitle': user.role?.capitalize() ?? 'Member',
        // 🔥 FIX: Allow both admins and managers to access the Edit Profile
        'isAdmin': user.role == 'admin' || user.role == 'manager',
        'logoUrl': '', // Placeholder until cache/network loads
        'storeId': user.storeId,
        'email': user.email,
        'phone': user.phone,
      };
    }

    // 2. Load from SharedPreferences (Fast Local)
    final prefs = await SharedPreferences.getInstance();
    final cachedStoreInfo =
        prefs.getString('cached_store_info_${user?.storeId}');
    if (cachedStoreInfo != null) {
      try {
        final info = jsonDecode(cachedStoreInfo);
        if (mounted) {
          setState(() {
            _drawerData['name'] = info['storeName'] ?? _drawerData['name'];
            _drawerData['subtitle'] =
                info['category'] ?? _drawerData['subtitle'];
            _drawerData['logoUrl'] = info['logoUrl'] ?? '';
            // Also store these for EditProfileSheet
            _drawerData['storePhone'] = info['storePhone'];
            _drawerData['storeAddress'] = info['storeAddress'];
            _isLoading = false;
          });
        }
      } catch (e) {
        // Cache corrupted, ignore
      }
    }

    // 3. Network Fetch (Lazy - only if needed)
    // If we have no logo or name from cache, fetch it.
    // Or if we just want to ensure freshness silently.
    if (_drawerData['logoUrl'] == '' && user?.storeId != null) {
      _fetchNetworkData(user!.storeId!);
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchNetworkData(String storeId) async {
    try {
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('stores').doc(storeId).get(),
        FirebaseFirestore.instance
            .collection('settings')
            .where('storeId', isEqualTo: storeId)
            .limit(1)
            .get(),
      ]);

      final storeDoc = results[0] as DocumentSnapshot;
      final settingsQuery = results[1] as QuerySnapshot;

      Map<String, dynamic> newData = {};
      if (storeDoc.exists) {
        final data = storeDoc.data() as Map<String, dynamic>;
        newData['storeName'] = data['name'];
        newData['category'] = data['category'];
        newData['storePhone'] = data['phone'];
        newData['storeAddress'] = data['address'];
      }
      if (settingsQuery.docs.isNotEmpty) {
        final data = settingsQuery.docs.first.data() as Map<String, dynamic>;
        newData['logoUrl'] = data['logoUrl'];
      }

      // Update UI
      if (mounted) {
        setState(() {
          if (newData['storeName'] != null)
            _drawerData['name'] = newData['storeName'];
          if (newData['category'] != null)
            _drawerData['subtitle'] = newData['category'];
          if (newData['logoUrl'] != null)
            _drawerData['logoUrl'] = newData['logoUrl'];
          _drawerData['storePhone'] = newData['storePhone'];
          _drawerData['storeAddress'] = newData['storeAddress'];
          _isLoading = false;
        });

        // Update Cache
        final prefs = await SharedPreferences.getInstance();
        prefs.setString(
            'cached_store_info_$storeId', jsonEncode(newData)); // Save minimal
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToScreen(BuildContext context, Widget screen) {
    Navigator.pop(context);
    // Slight delay to allow drawer close animation to finish smoothy
    Future.delayed(const Duration(milliseconds: 200), () {
      Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
    });
  }

  void _showEditProfileSheet(BuildContext context) {
    Navigator.pop(context);

    // Pass existing data to the sheet so it doesn't need to load again!
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditProfileSheet(
        initialData: _drawerData, // <--- PASSING DATA HERE
        onProfileUpdated: () {
          // Force refresh on parent when done
          if (_drawerData['storeId'] != null) {
            _fetchNetworkData(_drawerData['storeId']);
          }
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
    final bool isAdmin = _drawerData['isAdmin'] ?? false;
    final String displayName = _drawerData['name'] ?? 'User';
    final String displaySubtitle = _drawerData['subtitle'] ?? 'Member';
    final String? logoUrl = _drawerData['logoUrl'];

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.white.withOpacity(0.9),
                      backgroundImage: (logoUrl != null && logoUrl.isNotEmpty)
                          ? NetworkImage(logoUrl)
                          : null,
                      child: (logoUrl == null || logoUrl.isEmpty)
                          ? Icon(
                              isAdmin
                                  ? Ionicons.business_outline
                                  : Ionicons.person_outline,
                              size: 32,
                              color: primaryBlue)
                          : null,
                    ),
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
          const SizedBox(height: 10),
          _buildDrawerItem(Ionicons.grid_outline, 'Dashboard',
              () => widget.onNavigateToTab(0)),
          _buildDrawerItem(Ionicons.document_text_outline, 'Invoices',
              () => _navigateToScreen(context, const InvoiceScreen())),
          _buildDrawerItem(Ionicons.cash_outline, 'Dakhli iyo Kharash',
              () => _navigateToScreen(context, const IncomeExpensesScreen())),
          _buildDrawerItem(Ionicons.calculator_outline, 'Xisaabiye',
              () => _navigateToScreen(context, const CalculatorScreen())),
          _buildDrawerItem(Ionicons.cube_outline, 'Inventory',
              () => _navigateToScreen(context, const InventoryScreen())),
          _buildDrawerItem(Ionicons.reader_outline, 'Xasuus Qor',
              () => _navigateToScreen(context, const NotesPage())),
          _buildDrawerItem(Ionicons.help_buoy_outline, 'Support & Feedback',
              () => _navigateToScreen(context, const SupportScreen())),
          _buildDrawerItem(Ionicons.time_outline, 'Activity Log',
              () => _navigateToScreen(context, const ActivityLogScreen())),
          _buildDrawerItem(Ionicons.settings_outline, 'Settings',
              () => _navigateToScreen(context, const SettingsScreen())),
          _buildDrawerItem(Ionicons.archive_outline, 'Backup & Restore',
              () => _navigateToScreen(context, const BackupRestoreScreen())),
          _buildDrawerItem(Ionicons.calendar_outline, 'Subscription',
              () => _navigateToScreen(context, const SubscriptionScreen())),
          _buildDrawerItem(Ionicons.cart_outline, 'Online Orders',
              () => _navigateToScreen(context, const MerchantOrdersScreen())),
          _buildDrawerItem(Ionicons.school_outline, 'Hage iyo Tusmo',
              () => _navigateToScreen(context, const TutorialsScreen())),
          if (isAdmin)
            _buildDrawerItem(Ionicons.people_circle_outline, 'Team / Users',
                () => _navigateToScreen(context, const TeamScreen())),
          Padding(
            // 🔥 FIX: Replaced .all(20.0) with custom padding to lift the button above the nav bar
            padding: const EdgeInsets.only(
                left: 20.0, right: 20.0, top: 20.0, bottom: 50.0),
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
// == EDIT PROFILE DRAGGABLE SHEET (UPDATED)
// =========================================================================
class EditProfileSheet extends StatefulWidget {
  final VoidCallback onProfileUpdated;
  final Map<String, dynamic>? initialData; // Added to prevent reloading

  const EditProfileSheet(
      {super.key, required this.onProfileUpdated, this.initialData});

  @override
  State<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading =
      false; // 🔥 FIX: Set to false so the form UI renders instantly
  bool _isSaving = false;
  String? _storeId;

  // Form Controllers
  final _businessNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _businessTypeController = TextEditingController();
  final _emailController = TextEditingController();

  List<Map<String, dynamic>> _businessTypes = []; // 🔥 Store types from nam5
  String? _selectedBusinessTypeId; // 🔥 Track selected ID

  List<String> _selectedCurrencies = [];
  List<String> _availableCurrencies = [
    'USD',
    'SLSH',
    'SOS',
    'KES',
    'ETB' 'FRANC'
  ]; // Default fallbacks
  File? _logoImageFile;
  String? _existingLogoUrl;
  bool _logoRemoved = false;

  @override
  void initState() {
    super.initState();
    _initializeData();
  }

  // 🔥 Fetch from nam5 (Safe Local Sorting)
  Future<void> _fetchBusinessTypes() async {
    try {
      final snap = await FirebaseFirestore.instance.collection('nam5').get();
      if (snap.docs.isNotEmpty && mounted) {
        setState(() {
          _businessTypes = snap.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            data['id'] = data['id'] ?? doc.id; // Ensure ID exists
            return data;
          }).toList();

          // Sort locally to avoid Firestore missing-field omissions
          _businessTypes.sort((a, b) {
            final nameMapA = a['name'] as Map<String, dynamic>?;
            final nameMapB = b['name'] as Map<String, dynamic>?;
            String nameA = nameMapA?['en'] ?? a['id'] ?? '';
            String nameB = nameMapB?['en'] ?? b['id'] ?? '';
            return nameA.compareTo(nameB);
          });

          _matchBusinessType(); // Try matching immediately after load
        });
      }
    } catch (e) {
      debugPrint('Error fetching nam5: $e');
    }
  }

  // 🔥 Safely select the dropdown item based on existing text
  void _matchBusinessType() {
    if (_businessTypeController.text.isNotEmpty && _businessTypes.isNotEmpty) {
      try {
        final match = _businessTypes.firstWhere((t) {
          final nameMap = t['name'] as Map<String, dynamic>?;
          final nameEn = nameMap?['en'] ?? t['id'] ?? '';
          return nameEn == _businessTypeController.text ||
              t['id'] == _businessTypeController.text;
        });
        setState(() => _selectedBusinessTypeId = match['id']);
      } catch (e) {
        setState(() => _selectedBusinessTypeId = null);
      }
    }
  }

  Future<void> _initializeData() async {
    _fetchBusinessTypes(); // 🔥 Start fetch immediately

    // 1. 🔥 INSTANT LOAD: Populate text fields immediately from cache
    if (widget.initialData != null && widget.initialData!['storeId'] != null) {
      _populateFromInitialData();
      // 🔥 CRITICAL FIX: Always force-fetch real currencies from DB so we don't overwrite them with defaults!
      _fetchLiveCurrencies(widget.initialData!['storeId']);
    } else {
      _loadBusinessDataOptimized(); // Fills empty fields dynamically when ready
    }

    // 2. Fetch dynamic global currencies silently in the background
    try {
      final snap =
          await FirebaseFirestore.instance.collection('currencies').get();
      if (snap.docs.isNotEmpty) {
        final globalCurrencies = snap.docs
            .map((doc) =>
                ((doc.data() as Map<String, dynamic>)['code'] ?? doc.id)
                    .toString()
                    .toUpperCase())
            .toList();
        if (mounted) {
          setState(() {
            _availableCurrencies =
                {..._availableCurrencies, ...globalCurrencies}.toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching currencies: $e');
    }
  }

  // 🔥 NEW FUNCTION: Guarantees currencies are 100% accurate to the DB
  Future<void> _fetchLiveCurrencies(String storeId) async {
    try {
      final setSnap = await FirebaseFirestore.instance
          .collection('settings')
          .where('storeId', isEqualTo: storeId)
          .limit(1)
          .get();
      if (setSnap.docs.isNotEmpty) {
        final data = setSnap.docs.first.data() as Map<String, dynamic>;
        if (data['currencies'] != null) {
          if (mounted) {
            setState(() {
              _selectedCurrencies = List<String>.from(data['currencies']);
              _availableCurrencies =
                  {..._availableCurrencies, ..._selectedCurrencies}.toList();
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching live currencies: $e');
    }
  }

  // 🔥 Dialog to add a custom currency code
  void _showAddCurrencyDialog() {
    final customCurrController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Add Custom Currency",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: customCurrController,
          maxLength: 5, // Keep it short (e.g. GBP, AED)
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: "e.g., GBP, AED, EUR",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: brandBlue, foregroundColor: Colors.white),
            onPressed: () {
              final newCurr = customCurrController.text.trim().toUpperCase();
              if (newCurr.isNotEmpty) {
                setState(() {
                  if (!_availableCurrencies.contains(newCurr)) {
                    _availableCurrencies.add(newCurr);
                  }
                  if (!_selectedCurrencies.contains(newCurr)) {
                    _selectedCurrencies.add(newCurr);
                  }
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

  void _populateFromInitialData() {
    final data = widget.initialData!;
    _storeId = data['storeId'];
    _businessNameController.text = data['name'] ?? '';
    _businessTypeController.text = data['subtitle'] ?? ''; // Category usually
    _matchBusinessType(); // 🔥 Try match instantly
    _existingLogoUrl = data['logoUrl'];
    _phoneController.text = data['storePhone'] ?? data['phone'] ?? '';
    _addressController.text = data['storeAddress'] ?? '';
    _emailController.text = data['email'] ?? '';
    setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _businessTypeController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String _getPlanId(String? rawPlanId) {
    final plan = rawPlanId?.toLowerCase() ?? 'trial';
    if (['pro', 'standard'].contains(plan)) return 'standard';
    if (['plan3', 'business'].contains(plan)) return 'business';
    return 'trial';
  }

  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Upgrade Required",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(
            "To upload a company logo, please upgrade your plan to Standard or Business.",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SubscriptionScreen()));
            },
            child: const Text("Upgrade Now"),
          ),
        ],
      ),
    );
  }

  Future<void> _pickLogoImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (pickedFile != null) {
      setState(() {
        _logoImageFile = File(pickedFile.path);
        _logoRemoved = false;
      });
    }
  }

  void _removeLogo() {
    setState(() {
      _logoImageFile = null;
      _existingLogoUrl = null;
      _logoRemoved = true;
    });
  }

  Future<String?> _uploadLogo(File imageFile) async {
    if (_storeId == null || _storeId!.isEmpty) return null;
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('company_logos')
          .child('$_storeId.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }

  Future<void> _loadBusinessDataOptimized() async {
    // 🔥 FIX: Removed `_isLoading = true` so the form stays visible while data loads into it
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not logged in");

      // Fetch user doc first to get store ID
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (!userDoc.exists) throw Exception("User profile not found");

      _storeId = userDoc.data()?['storeId'];
      if (_storeId == null) throw Exception("Store ID not found");

      // Parallel Fetch: Store Doc + Settings Doc
      final results = await Future.wait([
        FirebaseFirestore.instance.collection('stores').doc(_storeId).get(),
        FirebaseFirestore.instance
            .collection('settings')
            .where('storeId', isEqualTo: _storeId)
            .limit(1)
            .get()
      ]);

      final storeDoc = results[0] as DocumentSnapshot;
      final settingsQuery = results[1] as QuerySnapshot;

      Map<String, dynamic>? settingsData;
      if (settingsQuery.docs.isNotEmpty) {
        settingsData = settingsQuery.docs.first.data() as Map<String, dynamic>;
        _existingLogoUrl = settingsData['logoUrl'];
      }

      if (storeDoc.exists) {
        final storeData = storeDoc.data() as Map<String, dynamic>;

        _businessNameController.text =
            storeData['storeName'] ?? storeData['name'] ?? '';
        _phoneController.text = storeData['storePhone'] ??
            storeData['phone'] ??
            settingsData?['storePhone'] ??
            '';
        _addressController.text = storeData['storeAddress'] ??
            storeData['address'] ??
            settingsData?['storeAddress'] ??
            '';
        _businessTypeController.text =
            storeData['category'] ?? storeData['businessType'] ?? '';
        _matchBusinessType(); // 🔥 Try match after network load
        _emailController.text = storeData['email'] ?? '';

        if (settingsData != null && settingsData['currencies'] != null) {
          _selectedCurrencies = List<String>.from(settingsData['currencies']);
        } else if (storeData['currencies'] != null) {
          _selectedCurrencies = List<String>.from(storeData['currencies']);
        }

        // 🔥 Ensure any saved custom currencies are added to the available chips
        _availableCurrencies =
            {..._availableCurrencies, ..._selectedCurrencies}.toList();
      }
    } catch (e) {
      // Handle error silent or toast
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;
    if (_storeId == null) return;
    if (_selectedCurrencies.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please select at least one currency"),
          backgroundColor: Colors.red));
      return;
    }

    setState(() => _isSaving = true);
    try {
      String? finalLogoUrl = _existingLogoUrl;

      if (_logoImageFile != null) {
        finalLogoUrl = await _uploadLogo(_logoImageFile!);
      } else if (_logoRemoved) {
        finalLogoUrl = '';
      }

      // 🔥 Get the English name for the UI fallback
      String typeName = _businessTypeController.text.trim();
      if (_selectedBusinessTypeId != null && _businessTypes.isNotEmpty) {
        try {
          typeName = _businessTypes.firstWhere(
              (t) => t['id'] == _selectedBusinessTypeId)['name']['en'];
        } catch (e) {/* fallback to controller text */}
      }

      final apiService = Provider.of<ApiService>(context, listen: false);
      await apiService.updateSettings({
        'storeName': _businessNameController.text.trim(),
        'storePhone': _phoneController.text.trim(),
        'storeAddress': _addressController.text.trim(),
        'storeType': _selectedBusinessTypeId ?? typeName,
        'currencies': _selectedCurrencies,
        if (finalLogoUrl != null) 'logoUrl': finalLogoUrl,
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

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final rawPlan = authProvider.subscription?.planId;
    final planId = _getPlanId(rawPlan);
    final bool canUploadLogo = ['standard', 'business'].contains(planId);
    final bool hasLogo = _logoImageFile != null ||
        (_existingLogoUrl != null && _existingLogoUrl!.isNotEmpty);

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
                          Center(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                InkWell(
                                  onTap: canUploadLogo
                                      ? _pickLogoImage
                                      : _showUpgradeDialog,
                                  borderRadius: BorderRadius.circular(60),
                                  child: Stack(
                                    children: [
                                      CircleAvatar(
                                        radius: 50,
                                        backgroundColor: Colors.grey.shade200,
                                        backgroundImage: _logoImageFile != null
                                            ? FileImage(_logoImageFile!)
                                            : (_existingLogoUrl != null &&
                                                    _existingLogoUrl!.isNotEmpty
                                                ? NetworkImage(
                                                    _existingLogoUrl!)
                                                : null) as ImageProvider?,
                                        child: !hasLogo
                                            ? Icon(Ionicons.business_outline,
                                                size: 40,
                                                color: Colors.grey.shade500)
                                            : null,
                                      ),
                                      Positioned(
                                        bottom: 0,
                                        right: 0,
                                        child: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .primaryColor,
                                              shape: BoxShape.circle),
                                          child: Icon(
                                              canUploadLogo
                                                  ? Ionicons.camera_outline
                                                  : Ionicons
                                                      .lock_closed_outline,
                                              color: Colors.white,
                                              size: 16),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (hasLogo && canUploadLogo)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: InkWell(
                                      onTap: _removeLogo,
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                            color: Colors.red.withOpacity(0.9),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: Colors.white, width: 2)),
                                        child: const Icon(
                                            Ionicons.trash_outline,
                                            size: 16,
                                            color: Colors.white),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Form(
                            key: _formKey,
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _businessNameController,
                                  decoration: InputDecoration(
                                      labelText: 'Business Name',
                                      prefixIcon:
                                          const Icon(Ionicons.business_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                  validator: (v) => v!.isEmpty
                                      ? 'Business Name is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                DropdownButtonFormField<String>(
                                  value: _selectedBusinessTypeId,
                                  decoration: InputDecoration(
                                      labelText: 'Company Category/Type',
                                      prefixIcon: const Icon(
                                          Ionicons.briefcase_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                  // 🔥 2. INLINE LOADER: Tells the user the list is fetching instead of looking broken/empty!
                                  hint: _businessTypes.isEmpty
                                      ? const Text("Loading categories...")
                                      : const Text("Select Category"),
                                  // Disable the dropdown completely until the types finish loading
                                  items: _businessTypes.isEmpty
                                      ? null
                                      : _businessTypes.map((type) {
                                          final nameMap = type['name']
                                              as Map<String, dynamic>?;
                                          final nameEn = nameMap?['en'] ??
                                              type['id'] ??
                                              'Unknown Category';

                                          return DropdownMenuItem<String>(
                                            value: type['id'].toString(),
                                            child: Text(nameEn,
                                                style: GoogleFonts.poppins(
                                                    fontSize: 14)),
                                          );
                                        }).toList(),
                                  onChanged: (val) {
                                    setState(() {
                                      _selectedBusinessTypeId = val;
                                      if (val != null) {
                                        final match = _businessTypes
                                            .firstWhere((t) => t['id'] == val);
                                        final nameMap = match['name']
                                            as Map<String, dynamic>?;
                                        _businessTypeController.text =
                                            nameMap?['en'] ?? match['id'] ?? '';
                                      }
                                    });
                                  },
                                  validator: (v) => v == null
                                      ? 'Business Type is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: InputDecoration(
                                      labelText: 'Contact Email (Optional)',
                                      prefixIcon:
                                          const Icon(Ionicons.mail_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                  validator: (v) => null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                      labelText: 'Company Phone',
                                      prefixIcon:
                                          const Icon(Ionicons.call_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                  validator: (v) => v!.isEmpty
                                      ? 'Phone Number is required'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _addressController,
                                  decoration: InputDecoration(
                                      labelText: 'Company Address',
                                      prefixIcon:
                                          const Icon(Ionicons.location_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                ),
                                const SizedBox(height: 16),
                                InputDecorator(
                                  decoration: InputDecoration(
                                      labelText: 'Accepted Currencies',
                                      prefixIcon:
                                          const Icon(Ionicons.cash_outline),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8)),
                                  child: Wrap(
                                    spacing: 8.0,
                                    runSpacing: 8.0,
                                    children: [
                                      ..._availableCurrencies.map((currency) {
                                        return FilterChip(
                                          label: Text(currency),
                                          selected: _selectedCurrencies
                                              .contains(currency),
                                          onSelected: (selected) {
                                            setState(() {
                                              if (selected) {
                                                _selectedCurrencies
                                                    .add(currency);
                                              } else {
                                                if (_selectedCurrencies.length >
                                                    1) {
                                                  _selectedCurrencies
                                                      .remove(currency);
                                                } else {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(const SnackBar(
                                                          content: Text(
                                                              'At least one currency must be selected.'),
                                                          duration: Duration(
                                                              seconds: 2)));
                                                }
                                              }
                                            });
                                          },
                                        );
                                      }),
                                      // 🔥 New Add Custom Currency Button
                                      ActionChip(
                                        label: const Text('+ Custom'),
                                        backgroundColor:
                                            brandBlue.withOpacity(0.1),
                                        side: BorderSide.none,
                                        labelStyle: const TextStyle(
                                            color: brandBlue,
                                            fontWeight: FontWeight.bold),
                                        onPressed: _showAddCurrencyDialog,
                                      )
                                    ],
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
                                              BorderRadius.circular(12))),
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
