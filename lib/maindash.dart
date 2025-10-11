import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:async';

// =========================================================================
// == DATA MODELS (Unchanged)
// =========================================================================

class Plan {
  final String planId;
  final String name;
  final num price;
  final int durationDays;
  final int maxProducts;
  final int maxReports;
  final bool support;
  final String billingCycle;

  Plan({
    required this.planId,
    required this.name,
    required this.price,
    required this.durationDays,
    required this.maxProducts,
    required this.maxReports,
    required this.support,
    required this.billingCycle,
  });

  factory Plan.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Plan(
      planId: doc.id,
      name: data['name'] ?? 'Unknown Plan',
      price: data['price'] ?? 0,
      durationDays: data['durationDays'] ?? 30,
      maxProducts: data['maxProducts'] ?? 10,
      maxReports: data['maxReports'] ?? 10,
      support: data['support'] ?? false,
      billingCycle: data['billingCycle'] ?? 'monthly',
    );
  }
}

class Store {
  final String storeId;
  final String name;
  final String readableId;
  final String subscriptionType;
  final Timestamp subscriptionExpiryDate;
  final Timestamp createdAt;
  final bool isSuspended;
  final String address;
  final String phone;

  Store({
    required this.storeId,
    required this.name,
    required this.readableId,
    required this.subscriptionType,
    required this.subscriptionExpiryDate,
    required this.createdAt,
    required this.isSuspended,
    required this.address,
    required this.phone,
  });

  factory Store.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Store(
      storeId: doc.id,
      name: data['name'] ?? 'Unnamed Store',
      readableId: data['readableId'] ?? 'N/A',
      subscriptionType: data['subscriptionType'] ?? 'trial',
      subscriptionExpiryDate: data['subscriptionExpiryDate'] ?? Timestamp.now(),
      createdAt: data['createdAt'] ?? Timestamp.now(),
      isSuspended: data['isSuspended'] ?? false,
      address: data['address'] ?? '',
      phone: data['phone'] ?? '',
    );
  }
}

// =========================================================================
// == MAIN DASHBOARD CONTAINER
// =========================================================================

class AppManagementDashboard extends StatefulWidget {
  const AppManagementDashboard({super.key});

  @override
  State<AppManagementDashboard> createState() => _AppManagementDashboardState();
}

class _AppManagementDashboardState extends State<AppManagementDashboard> {
  int _selectedIndex = 0;

  static const List<Widget> _pages = <Widget>[
    DashboardHomePage(),
    ManagementSettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _handleLogout() async {
    final bool? confirmLogout = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmLogout == true) {
      await FirebaseAuth.instance.signOut();
      // The AuthWrapper will handle navigation to the login screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final pageTitles = ['Dashboard', 'Settings'];

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        centerTitle: false,
        title: Text(pageTitles[_selectedIndex],
            style: GoogleFonts.inter(
                fontWeight: FontWeight.bold,
                fontSize: 28,
                color: const Color(0xFF1A202C))),
        backgroundColor: const Color(0xFFF8F9FD),
        elevation: 0,
        actions: [
          IconButton(
            icon:
                const Icon(Ionicons.log_out_outline, color: Color(0xFF1A202C)),
            onPressed: _handleLogout,
            tooltip: 'Logout',
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: Theme.of(context).primaryColor,
        unselectedItemColor: Colors.grey.shade600,
        backgroundColor: Colors.white,
        type: BottomNavigationBarType.fixed,
        elevation: 5,
        selectedLabelStyle:
            GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 12),
        unselectedLabelStyle:
            GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 12),
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Ionicons.grid_outline),
            activeIcon: Icon(Ionicons.grid),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Ionicons.settings_outline),
            activeIcon: Icon(Ionicons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// == DASHBOARD HOME PAGE (The original dashboard content)
// =========================================================================

class DashboardHomePage extends StatefulWidget {
  const DashboardHomePage({super.key});

  @override
  State<DashboardHomePage> createState() => _DashboardHomePageState();
}

class _DashboardHomePageState extends State<DashboardHomePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late Future<void> _dashboardDataFuture;
  final Debouncer _debouncer = Debouncer(milliseconds: 500);

  // Store lists for each tab
  List<Store> _allStores = [];
  List<Store> _activeStores = [];
  List<Store> _trialStores = [];
  List<Store> _suspendedStores = [];
  List<Store> _expiredStores = [];

  // Filtered list based on current tab and search
  List<Store> _filteredStores = [];
  List<Plan> _allPlans = [];
  String _searchQuery = '';
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _dashboardDataFuture = _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    try {
      final results = await Future.wait([
        _firestore
            .collection('stores')
            .orderBy('createdAt', descending: true)
            .get(),
        _firestore.collection('plans').get(),
      ]);

      final storeDocs = results[0].docs;
      final planDocs = results[1].docs;

      _allPlans = planDocs.map((doc) => Plan.fromFirestore(doc)).toList();
      if (_allPlans.isEmpty) {
        await _createSamplePlans();
        final refreshedPlans = await _firestore.collection('plans').get();
        _allPlans =
            refreshedPlans.docs.map((doc) => Plan.fromFirestore(doc)).toList();
      }

      _allStores = storeDocs.map((doc) => Store.fromFirestore(doc)).toList();

      final now = DateTime.now();
      _activeStores = _allStores
          .where((s) =>
              s.subscriptionType != 'trial' &&
              !s.isSuspended &&
              s.subscriptionExpiryDate.toDate().isAfter(now))
          .toList();
      _trialStores = _allStores
          .where((s) =>
              s.subscriptionType == 'trial' &&
              !s.isSuspended &&
              s.subscriptionExpiryDate.toDate().isAfter(now))
          .toList();
      _suspendedStores = _allStores.where((s) => s.isSuspended).toList();
      _expiredStores = _allStores
          .where((s) =>
              !s.isSuspended && s.subscriptionExpiryDate.toDate().isBefore(now))
          .toList();

      _updateFilteredList();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error loading data: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _createSamplePlans() async {
    final batch = _firestore.batch();
    final plans = {
      'trial': {
        'name': 'Trial',
        'price': 0,
        'durationDays': 14,
        'maxProducts': 10,
        'maxReports': 10,
        'support': false,
        'billingCycle': 'none'
      },
      'basic': {
        'name': 'Basic',
        'price': 5,
        'durationDays': 30,
        'maxProducts': 50,
        'maxReports': 30,
        'support': false,
        'billingCycle': 'monthly'
      },
      'pro': {
        'name': 'Pro',
        'price': 15,
        'durationDays': 30,
        'maxProducts': 500,
        'maxReports': 100,
        'support': true,
        'billingCycle': 'monthly'
      },
      'unlimited': {
        'name': 'Unlimited',
        'price': 50,
        'durationDays': 365,
        'maxProducts': 100000,
        'maxReports': 100000,
        'support': true,
        'billingCycle': 'yearly'
      },
      'lifetime': {
        'name': 'Lifetime',
        'price': 200,
        'durationDays': 36500,
        'maxProducts': 999999,
        'maxReports': 999999,
        'support': true,
        'billingCycle': 'lifetime'
      },
    };

    plans.forEach((planId, data) {
      batch.set(_firestore.collection('plans').doc(planId), data);
    });
    await batch.commit();
  }

  void _onSearchChanged(String query) {
    _debouncer.run(() {
      if (mounted) {
        setState(() {
          _searchQuery = query;
          _updateFilteredList();
        });
      }
    });
  }

  void _onTabChanged(int index) {
    if (mounted) {
      setState(() {
        _currentTabIndex = index;
        _updateFilteredList();
      });
    }
  }

  void _updateFilteredList() {
    List<Store> sourceList;
    switch (_currentTabIndex) {
      case 1:
        sourceList = _activeStores;
        break;
      case 2:
        sourceList = _trialStores;
        break;
      case 3:
        sourceList = _suspendedStores;
        break;
      case 4:
        sourceList = _expiredStores;
        break;
      default:
        sourceList = _allStores;
    }

    if (_searchQuery.isEmpty) {
      _filteredStores = sourceList;
    } else {
      _filteredStores = sourceList.where((store) {
        final storeName = store.name.toLowerCase();
        final readableId = store.readableId.toLowerCase();
        final searchLower = _searchQuery.toLowerCase();
        return storeName.contains(searchLower) ||
            readableId.contains(searchLower);
      }).toList();
    }
  }

  List<double> _calculateWeeklySignups(List<Store> stores) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    List<double> dailyCounts = List.filled(7, 0);

    for (final store in stores) {
      final createdAt = store.createdAt.toDate();
      final daysAgo = today.difference(createdAt).inDays;
      if (daysAgo >= 0 && daysAgo < 7) {
        dailyCounts[6 - daysAgo]++;
      }
    }
    return dailyCounts;
  }

  Future<void> _refreshData() async {
    setState(() {
      _dashboardDataFuture = _fetchDashboardData();
    });
  }

  // DIALOGS & MODALS
  Future<void> _showChangePlanDialog(Store store) async {
    String selectedPlanId = store.subscriptionType;
    if (!_allPlans.any((p) => p.planId == selectedPlanId)) {
      selectedPlanId = _allPlans.isNotEmpty ? _allPlans.first.planId : '';
    }
    if (selectedPlanId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Error: No plans available.")));
      return;
    }

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Change Plan for ${store.name}',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: DropdownButtonFormField<String>(
          value: selectedPlanId,
          items: _allPlans
              .map((plan) => DropdownMenuItem(
                  value: plan.planId,
                  child: Text('${plan.name} (\$${plan.price})')))
              .toList(),
          onChanged: (value) => selectedPlanId = value!,
          decoration: InputDecoration(
            labelText: 'Select New Plan',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final selectedPlan =
                  _allPlans.firstWhere((p) => p.planId == selectedPlanId);
              final newExpiryDate = Timestamp.fromDate(DateTime.now()
                  .add(Duration(days: selectedPlan.durationDays)));
              await _firestore.collection('stores').doc(store.storeId).update({
                'subscriptionType': selectedPlan.planId,
                'subscriptionExpiryDate': newExpiryDate,
                'isSuspended': false, // Unsuspend on plan change
              });
              Navigator.pop(context);
              _refreshData();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).primaryColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Confirm Change'),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditStoreDialog(Store store) async {
    final nameController = TextEditingController(text: store.name);
    final addressController = TextEditingController(text: store.address);
    final phoneController = TextEditingController(text: store.phone);
    final formKey = GlobalKey<FormState>();

    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Edit Store',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(
                      labelText: 'Store Name',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12))),
                  validator: (v) => v!.isEmpty ? 'Name cannot be empty' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: addressController,
                  decoration: InputDecoration(
                      labelText: 'Address',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12))),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: phoneController,
                  decoration: InputDecoration(
                      labelText: 'Phone',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12))),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                await _firestore
                    .collection('stores')
                    .doc(store.storeId)
                    .update({
                  'name': nameController.text,
                  'address': addressController.text,
                  'phone': phoneController.text,
                });
                Navigator.pop(context);
                _refreshData();
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).primaryColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleSuspendStore(Store store) async {
    final newStatus = !store.isSuspended;
    final actionText = newStatus ? 'Suspend' : 'Unsuspend';

    bool? confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('$actionText Store?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to $actionText "${store.name}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor:
                    newStatus ? Colors.orange.shade700 : Colors.green.shade600,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: Text(actionText),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _firestore
          .collection('stores')
          .doc(store.storeId)
          .update({'isSuspended': newStatus});
      _refreshData();
    }
  }

  Future<void> _deleteStore(Store store) async {
    bool? confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete Store?',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold, color: Colors.red.shade700)),
        content: Text(
            'This action is irreversible. Are you sure you want to permanently delete "${store.name}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _firestore.collection('stores').doc(store.storeId).delete();
      _refreshData();
    }
  }

  // WIDGET BUILDERS
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _dashboardDataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Failed to load data.',
                  style: TextStyle(fontSize: 18)),
              const SizedBox(height: 8),
              ElevatedButton(
                  onPressed: _refreshData, child: const Text('Try Again')),
            ],
          ));
        }

        final weeklySignups = _calculateWeeklySignups(_allStores);
        return RefreshIndicator(
          onRefresh: _refreshData,
          child: DefaultTabController(
            length: 5,
            child: NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                return [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 16),
                          _buildMetricGrid(),
                          const SizedBox(height: 24),
                          _buildAnalyticsChart(weeklySignups),
                          const SizedBox(height: 24),
                          _buildHeaderAndSearch(),
                        ],
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    delegate: _SliverTabBarDelegate(
                      TabBar(
                        onTap: _onTabChanged,
                        isScrollable: true,
                        labelColor: Theme.of(context).primaryColor,
                        unselectedLabelColor: Colors.grey.shade600,
                        labelStyle: GoogleFonts.inter(
                            fontWeight: FontWeight.w600, fontSize: 15),
                        unselectedLabelStyle:
                            GoogleFonts.inter(fontWeight: FontWeight.w500),
                        indicatorSize: TabBarIndicatorSize.label,
                        indicator: UnderlineTabIndicator(
                          borderSide: BorderSide(
                              color: Theme.of(context).primaryColor, width: 3),
                          insets: const EdgeInsets.symmetric(horizontal: 16.0),
                        ),
                        tabs: const [
                          Tab(text: 'All Stores'),
                          Tab(text: 'Active'),
                          Tab(text: 'Trial'),
                          Tab(text: 'Suspended'),
                          Tab(text: 'Expired'),
                        ],
                      ),
                    ),
                    pinned: true,
                  ),
                ];
              },
              body: _buildStoreList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderAndSearch() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Stores',
          style: GoogleFonts.inter(
              fontWeight: FontWeight.bold,
              fontSize: 22,
              color: const Color(0xFF1A202C)),
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search by store name or ID...',
            hintStyle: GoogleFonts.inter(color: Colors.grey.shade500),
            prefixIcon: const Icon(Ionicons.search_outline,
                size: 20, color: Color(0xFF718096)),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildMetricGrid() {
    return GridView(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 2.1,
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _MetricCard(
            title: 'Total Stores',
            value: _allStores.length.toString(),
            icon: Ionicons.business_outline,
            color: const Color(0xFF4299E1)),
        _MetricCard(
            title: 'Active Subs',
            value: _activeStores.length.toString(),
            icon: Ionicons.shield_checkmark_outline,
            color: const Color(0xFF48BB78)),
        _MetricCard(
            title: 'Trial Users',
            value: _trialStores.length.toString(),
            icon: Ionicons.hourglass_outline,
            color: const Color(0xFFED8936)),
        _MetricCard(
            title: 'Suspended',
            value: _suspendedStores.length.toString(),
            icon: Ionicons.lock_closed_outline,
            color: const Color(0xFFF56565)),
      ],
    );
  }

  Widget _buildAnalyticsChart(List<double> weeklySignups) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.08),
            spreadRadius: 2,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Growth Analytics',
                      style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1A202C))),
                  Text('New sign-ups in last 7 days',
                      style: GoogleFonts.inter(color: const Color(0xFF718096))),
                ],
              ),
              const Icon(Ionicons.analytics_outline, color: Color(0xFF718096))
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 160,
            child: LineChart(
              LineChartData(
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                        return Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(days[value.toInt() % 7],
                              style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.w500)),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: weeklySignups
                        .asMap()
                        .entries
                        .map((e) => FlSpot(e.key.toDouble(), e.value))
                        .toList(),
                    isCurved: true,
                    gradient: const LinearGradient(
                        colors: [Color(0xFF4299E1), Color(0xFF3182CE)]),
                    barWidth: 5,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFF4299E1).withOpacity(0.3),
                          const Color(0xFF3182CE).withOpacity(0.0)
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoreList() {
    if (_filteredStores.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Ionicons.cloud_offline_outline,
                size: 60, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty
                  ? 'No stores in this category.'
                  : 'No stores match your search.',
              style: GoogleFonts.inter(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      itemCount: _filteredStores.length,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      itemBuilder: (context, index) {
        final store = _filteredStores[index];
        return _StoreListCard(
          store: store,
          onEdit: () => _showEditStoreDialog(store),
          onChangePlan: () => _showChangePlanDialog(store),
          onSuspend: () => _toggleSuspendStore(store),
          onDelete: () => _deleteStore(store),
        );
      },
    );
  }
}

// =========================================================================
// == MANAGEMENT SETTINGS SCREEN
// =========================================================================
class ManagementSettingsScreen extends StatelessWidget {
  const ManagementSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24.0),
      children: [
        Text(
          "App Management",
          style: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1A202C),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Manage global settings and configurations.",
          style: GoogleFonts.inter(fontSize: 14, color: Colors.grey.shade600),
        ),
        const Divider(height: 40),
        _SettingsTile(
          icon: Ionicons.server_outline,
          title: 'Manage Subscription Plans',
          subtitle: 'Add, edit, or remove pricing plans',
          onTap: () {
            // TODO: Navigate to a plan management screen
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Navigate to Plan Management')),
            );
          },
        ),
        _SettingsTile(
          icon: Ionicons.shield_checkmark_outline,
          title: 'User Roles & Permissions',
          subtitle: 'Define access levels for different users',
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Navigate to Role Management')),
            );
          },
        ),
        _SettingsTile(
          icon: Ionicons.megaphone_outline,
          title: 'Send Global Notifications',
          subtitle: 'Broadcast messages to all store owners',
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Navigate to Notifications Sender')),
            );
          },
        ),
        _SettingsTile(
          icon: Ionicons.analytics_outline,
          title: 'View System Analytics',
          subtitle: 'Monitor overall app performance and usage',
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Navigate to System Analytics')),
            );
          },
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 0),
      leading: Icon(icon, size: 28, color: Theme.of(context).primaryColor),
      title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle, style: GoogleFonts.inter()),
      trailing: const Icon(Ionicons.chevron_forward, color: Colors.grey),
    );
  }
}

// =========================================================================
// == CUSTOM WIDGETS
// =========================================================================

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  _SliverTabBarDelegate(this._tabBar);

  @override
  double get minExtent => _tabBar.preferredSize.height + 10;
  @override
  double get maxExtent => _tabBar.preferredSize.height + 10;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      color: const Color(0xFFF8F9FD),
      child: Container(
          decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200, width: 1.5))),
          child: _tabBar),
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) => false;
}

class _MetricCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;

  const _MetricCard(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.grey.withOpacity(0.08),
              spreadRadius: 2,
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: GoogleFonts.inter(
                      color: const Color(0xFF718096),
                      fontWeight: FontWeight.w600)),
              Icon(icon, size: 22, color: color),
            ],
          ),
          Text(value,
              style: GoogleFonts.inter(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1A202C))),
        ],
      ),
    );
  }
}

class _StoreListCard extends StatelessWidget {
  final Store store;
  final VoidCallback onEdit, onChangePlan, onSuspend, onDelete;

  const _StoreListCard(
      {required this.store,
      required this.onEdit,
      required this.onChangePlan,
      required this.onSuspend,
      required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final isExpired =
        store.subscriptionExpiryDate.toDate().isBefore(DateTime.now());
    final statusText =
        store.isSuspended ? 'Suspended' : (isExpired ? 'Expired' : 'Active');
    final statusColor = store.isSuspended
        ? const Color(0xFFF56565)
        : (isExpired
            ? const Color(0xFFED8936)
            : (store.subscriptionType == 'trial'
                ? const Color(0xFF4299E1)
                : const Color(0xFF48BB78)));

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.shade200, width: 1.5)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(store.name,
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: const Color(0xFF1A202C)),
                      overflow: TextOverflow.ellipsis),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Ionicons.ellipsis_horizontal,
                      color: Color(0xFF718096)),
                  onSelected: (value) {
                    if (value == 'edit') {
                      onEdit();
                    } else if (value == 'plan') {
                      onChangePlan();
                    } else if (value == 'suspend') {
                      onSuspend();
                    } else if (value == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                        value: 'edit', child: Text('Edit Store')),
                    const PopupMenuItem(
                        value: 'plan', child: Text('Change Plan')),
                    PopupMenuItem(
                        value: 'suspend',
                        child:
                            Text(store.isSuspended ? 'Unsuspend' : 'Suspend')),
                    const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete',
                            style: TextStyle(color: Colors.red))),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('ID: ${store.readableId}',
                style: GoogleFonts.inter(color: Colors.grey.shade600)),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PLAN',
                        style: GoogleFonts.inter(
                            color: Colors.grey.shade500,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                    Text(store.subscriptionType.toUpperCase(),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.bold, fontSize: 14)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('EXPIRES',
                        style: GoogleFonts.inter(
                            color: Colors.grey.shade500,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                    Text(
                        DateFormat.yMMMd()
                            .format(store.subscriptionExpiryDate.toDate()),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600, fontSize: 14)),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(statusText,
                      style: GoogleFonts.inter(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class Debouncer {
  final int milliseconds;
  Timer? _timer;

  Debouncer({required this.milliseconds});

  run(VoidCallback action) {
    if (_timer != null) {
      _timer!.cancel();
    }
    _timer = Timer(Duration(milliseconds: milliseconds), action);
  }
}
