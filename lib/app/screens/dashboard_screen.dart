// lib/app/screens/dashboard_screen.dart

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

// --- External Packages ---
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- App Imports ---
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';
import 'package:hantikaab/app/pages/adddebit.dart';
import 'package:hantikaab/app/pages/addpro.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart' show Sale;
import 'package:hantikaab/app/screens/search_results_page.dart';

// =========================================================================
// == MAIN DASHBOARD SCREEN
// =========================================================================

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  // --- Animation & State Variables ---
  String _selectedDateFilter = "Toddobaadkan";
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  late ApiService _apiService;
  late Future<DashboardPageData> _pageDataFuture;
  String _storeId = '';

  String _selectedCurrency = 'USD';
  StoreSettings _storeSettings = StoreSettings();
  bool _dataInitialized = false;
  String _activeBranchId =
      'UNKNOWN'; // 🔥 ADDED: Tracks when the dropdown changes

  // Guide State
  bool _showGuideOverlay = false;
  final GlobalKey _videoButtonKey = GlobalKey();

  late Stream<StoreSettings> _settingsStream;

  DateTime _startDate =
      DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
  DateTime _endDate = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);

  late final List<ActionItem> actions;

  // --- Helpers ---
  String _formatNumber(double amount) {
    final formatPattern = _selectedCurrency == 'USD' ? '#,##0.00' : '#,##0';
    final formatter = NumberFormat(formatPattern, 'en_US');
    return formatter.format(amount);
  }

  String _getCurrencyPrefix(String currency) {
    return currency == 'USD' ? '\$' : '$currency ';
  }

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    // Check for guide
    _checkGuideStatus();

    actions = [
      ActionItem(
          "Dakhli", Ionicons.receipt_outline, const IncomePage(), Colors.green),
      ActionItem("Kharash", Ionicons.remove_circle_outline, const ExpensePage(),
          Colors.red),
      ActionItem("Macmiil", Ionicons.person_add_outline, const DebitPage(),
          Colors.orange),
      ActionItem("Alaab", Ionicons.duplicate_outline, const AddProductScreen(),
          Colors.purple),
    ];
  }

  Future<void> _checkGuideStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool('hasSeenVideoGuide') ?? false;
    if (!seen) {
      // Delay slightly to let UI build
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) {
        setState(() {
          _showGuideOverlay = true;
        });
      }
    }
  }

  Future<void> _dismissGuide() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenVideoGuide', true);
    if (mounted) {
      setState(() {
        _showGuideOverlay = false;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _storeId = authProvider.storeId ?? '';
    _apiService = Provider.of<ApiService>(context, listen: false);

    // 🔥 1. SILENTLY LISTEN TO THE BRANCH PROVIDER
    final branchProv = Provider.of<BranchProvider>(context);
    final currentBranchId = branchProv.currentBranch?.id ?? 'all';

    // 🔥 2. IF FIRST LOAD -OR- IF THE BRANCH WAS CHANGED IN THE DROPDOWN:
    if (!_dataInitialized || _activeBranchId != currentBranchId) {
      _activeBranchId = currentBranchId; // Update tracking ID

      if (!_dataInitialized) {
        _settingsStream = _apiService.getSettingsStream();
        _setInitialDateFilter();
        _dataInitialized = true;
      }

      // 🔥 3. FORCE ONLY THE DASHBOARD DATA TO REFETCH SMOOTHLY
      Future.microtask(() => _fetchData());
    }
  }

  Future<void> _handleRefresh() async {
    _fetchData();
  }

  void _setInitialDateFilter() {
    final now = DateTime.now();
    _startDate = now
        .subtract(Duration(days: now.weekday - 1))
        .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
    _endDate = _startDate
        .add(const Duration(days: 6))
        .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
  }

  void _fetchData() {
    setState(() {
      _pageDataFuture = _apiService.getDashboardPageData(
        _startDate,
        _endDate,
        _selectedCurrency,
        branchId: _activeBranchId, // 🔥 FIX: Pass the active branch ID here!
      );
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  // --- Date Picker Logic ---
  Future<void> _selectDateRange(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0955BA),
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted =
          "${DateFormat('dd/MM').format(picked.start)} - ${DateFormat('dd/MM/yy').format(picked.end)}";
      setState(() {
        _selectedDateFilter = formatted;
        _startDate = picked.start
            .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
        _endDate = picked.end
            .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
        _fetchData();
      });
    }
  }

  // --- Navigation ---
  void _navigateToDetailList(String type, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DetailedListScreen(
          title: title,
          type: type,
          apiService: _apiService,
          currency: _selectedCurrency,
          startDate: _startDate,
          endDate: _endDate,
          branchId:
              _activeBranchId, // 🔥 FIX: Pass it down to the detail screen
        ),
      ),
    );
  }

  // --- Video Guide Dialog ---
  void _showVideoTutorialDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return FutureBuilder<QuerySnapshot>(
          future:
              FirebaseFirestore.instance.collection('youtube').limit(1).get(),
          builder: (context, snapshot) {
            String videoUrl = "http://hantikaab.hiigsitech.com/video";

            if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
              final data =
                  snapshot.data!.docs.first.data() as Map<String, dynamic>;
              if (data.containsKey('link')) {
                videoUrl = data['link'];
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Column(
                children: [
                  const Icon(Ionicons.logo_youtube,
                      color: Colors.red, size: 40),
                  const SizedBox(height: 10),
                  Text(
                    "Hagaha Isticmaalka\nUser Guide",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Ka daawo muuqaalkan sida loo isticmaalo abka.\nWatch this video to learn how to use the app.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                        fontSize: 14, color: Colors.grey[700]),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Xidh (Close)"),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Ionicons.play_circle_outline),
                  label: const Text("Daawo (Watch)"),
                  onPressed: () async {
                    final Uri url = Uri.parse(videoUrl);
                    if (!await launchUrl(url,
                        mode: LaunchMode.externalApplication)) {
                      await launchUrl(url, mode: LaunchMode.platformDefault);
                    }
                    if (mounted) Navigator.pop(context);
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  // =========================================================================
  // == UI BUILDER
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    const mainColor = Color(0xFF0b65dd);
    final headerColor = isDarkMode ? const Color(0xFF1E1E1E) : mainColor;
    final scaffoldBg =
        isDarkMode ? const Color(0xFF121212) : const Color(0xFFF7F8FC);

    // 🔥 ROLE-BASED UI GATING: Fetch user role securely
    final authProvider = Provider.of<AppAuthProvider>(context);
    final userRole = authProvider.user?.role ?? 'user';
    final isAdminOrManager = userRole == 'admin' || userRole == 'manager';

    return StreamBuilder<StoreSettings>(
      stream: _settingsStream,
      builder: (context, settingsSnapshot) {
        if (settingsSnapshot.hasData) {
          final newSettings = settingsSnapshot.data!;
          final settingsHaveChanged = _storeSettings.currencies.isEmpty ||
              (newSettings.currencies.join(',') !=
                  _storeSettings.currencies.join(','));

          if (!_dataInitialized || settingsHaveChanged) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _storeSettings = newSettings;
                  if (!newSettings.currencies.contains(_selectedCurrency)) {
                    _selectedCurrency = newSettings.currencies.isNotEmpty
                        ? newSettings.currencies.first
                        : 'USD';
                  }
                  _dataInitialized = true;
                  _fetchData();
                });
              }
            });
          }
        }

        return Stack(
          children: [
            // --- MAIN CONTENT ---
            SafeArea(
              top: false,
              child: Scaffold(
                backgroundColor: scaffoldBg,
                body: FadeTransition(
                  opacity: _fadeAnimation,
                  child: RefreshIndicator(
                    onRefresh: _handleRefresh,
                    child: FutureBuilder<DashboardPageData>(
                      // 🔥 FIX: Forces the FutureBuilder to destroy old data and rebuild fresh when branch changes
                      key: ValueKey(_activeBranchId),
                      future: _pageDataFuture,
                      builder: (context, snapshot) {
                        // --- 1. FULL PAGE SKELETON (No Spinner) ---
                        if (snapshot.connectionState ==
                                ConnectionState.waiting &&
                            !snapshot.hasData) {
                          return _buildFullPageSkeleton(
                              isDarkMode, headerColor);
                        }

                        // --- 2. ERROR ---
                        if (snapshot.hasError) {
                          return ListView(
                            children: [
                              _buildHeader(headerColor,
                                  isDarkMode: isDarkMode, isLoading: false),
                              _buildFilterBar(mainColor, isDarkMode),
                              Container(
                                height: 400,
                                alignment: Alignment.center,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Ionicons.cloud_offline_outline,
                                        size: 64,
                                        color: isDarkMode
                                            ? Colors.grey
                                            : Colors.grey[400]),
                                    const SizedBox(height: 16),
                                    Text(
                                      "Khalad ayaa dhacay xogta la soo qaadayo.",
                                      style: GoogleFonts.poppins(
                                          color: isDarkMode
                                              ? Colors.white70
                                              : Colors.grey),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton.icon(
                                      onPressed: _fetchData,
                                      icon: const Icon(Ionicons.refresh),
                                      label: const Text("Isku day mar kale"),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: mainColor,
                                        foregroundColor: Colors.white,
                                      ),
                                    )
                                  ],
                                ),
                              ),
                            ],
                          );
                        }

                        if (!snapshot.hasData) {
                          return const Center(child: Text("No data found."));
                        }

                        // --- 3. SUCCESS DATA ---
                        final summary = snapshot.data!.summary;

                        return ListView(
                          padding: EdgeInsets.zero,
                          children: [
                            _buildHeader(
                              headerColor,
                              isDarkMode: isDarkMode,
                              isLoading: false,
                              summary: summary,
                              isAdminOrManager:
                                  isAdminOrManager, // 🔥 Passed gating flag
                            ),
                            _buildFilterBar(mainColor, isDarkMode),
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _SectionHeader(
                                      title: "Xaalada Bakhaarka",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 16),
                                  _buildKpiGrid(summary, mainColor, isDarkMode,
                                      isAdminOrManager), // 🔥 Passed gating flag
                                  const SizedBox(height: 24),

                                  // 🔥 SECURE UI GATING: Only Admins/Managers see exact Accounts
                                  if (isAdminOrManager) ...[
                                    _SectionHeader(
                                        title: "Accounts",
                                        isDarkMode: isDarkMode),
                                    const SizedBox(height: 16),
                                    _buildAccountCards(summary, isDarkMode),
                                    const SizedBox(height: 24),
                                  ],

                                  _SectionHeader(
                                      title: "Warbixin & Digniino",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 16),
                                  _SmartAlertsSection(
                                      summary: summary, isDarkMode: isDarkMode),
                                  const SizedBox(height: 24),

                                  // 🔥 SECURE UI GATING: Only Admins/Managers see Analytics
                                  if (isAdminOrManager) ...[
                                    _SectionHeader(
                                        title: "Analytics",
                                        isDarkMode: isDarkMode),
                                    const SizedBox(height: 16),
                                    _AnalyticsCharts(
                                      isDarkMode: isDarkMode,
                                      mainColor: mainColor,
                                      incomeExpenseTrend:
                                          summary.incomeExpenseTrend,
                                      expenseBreakdown:
                                          summary.expenseBreakdown,
                                    ),
                                    const SizedBox(height: 24),
                                  ],

                                  _SectionHeader(
                                      title: "Hawlaha Degdega ah",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    height: 90,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: actions.length,
                                      separatorBuilder: (context, index) =>
                                          const SizedBox(width: 12),
                                      itemBuilder: (context, index) =>
                                          _ActionCard(
                                              action: actions[index],
                                              isDarkMode: isDarkMode),
                                    ),
                                  ),
                                  const SizedBox(height: 30),
                                  _SectionHeader(
                                      title: "Top Performing Products",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 12),
                                  _buildTopProductsSection(
                                      summary, isDarkMode, _selectedCurrency),
                                  const SizedBox(height: 24),
                                  _SectionHeader(
                                      title:
                                          "Macaamiisha Ugu Fiican (Top Customers)",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 12),
                                  _buildTopCustomersSection(
                                      summary, isDarkMode, _selectedCurrency),
                                  const SizedBox(height: 24),

                                  // 🔥 SECURE UI GATING: Only Admins/Managers see Profit Margins
                                  if (isAdminOrManager) ...[
                                    _SectionHeader(
                                        title: "Operating Efficiency",
                                        isDarkMode: isDarkMode),
                                    const SizedBox(height: 12),
                                    _buildDynamicEfficiency(
                                        summary, isDarkMode),
                                    const SizedBox(height: 24),
                                  ],

                                  _SectionHeader(
                                      title: "Dhaqdhaqaaqyadii Ugu Dambeeyay",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 16),
                                  _TransactionList(
                                    transactions: summary.recentSales,
                                    selectedCurrency: _selectedCurrency,
                                    formatNumber: _formatNumber,
                                    isDarkMode: isDarkMode,
                                  ),
                                  const SizedBox(height: 30),

                                  // 🔥 SECURE UI GATING: Only Admins/Managers see Financial Health
                                  if (isAdminOrManager) ...[
                                    _SectionHeader(
                                        title: "Financial Health Overview",
                                        isDarkMode: isDarkMode),
                                    const SizedBox(height: 12),
                                    _buildFinancialHealthBar(
                                        summary, isDarkMode),
                                    const SizedBox(height: 24),
                                  ],

                                  _SectionHeader(
                                      title: "Average Sale Value (AOV)",
                                      isDarkMode: isDarkMode),
                                  const SizedBox(height: 12),
                                  _buildAverageSaleCard(summary, isDarkMode),
                                  const SizedBox(height: 80),
                                ],
                              ),
                            )
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),

            // --- 2. INTERACTIVE GUIDE OVERLAY ---
            if (_showGuideOverlay)
              Positioned.fill(
                child: GestureDetector(
                  onTap: _dismissGuide,
                  child: Container(
                    color: Colors.black.withOpacity(0.75),
                    child: Stack(
                      children: [
                        Positioned(
                          top: MediaQuery.of(context).padding.top + 70,
                          right: 30,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Transform.rotate(
                                angle: -0.5,
                                child: const Icon(Ionicons.arrow_up,
                                    color: Colors.white, size: 60),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(16),
                                width: 250,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Baro Sida Loo Isticmaalo",
                                      style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      "Guji badhankan sare si aad u daawato muuqaal ku baraya sida loo isticmaalo app-ka.\n\nClick the button above to watch the tutorial.",
                                      style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          color: Colors.grey[800]),
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        "Guji si aad u xidho (Tap to dismiss)",
                                        style: GoogleFonts.poppins(
                                            fontSize: 10,
                                            color: Colors.blue,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    )
                                  ],
                                ),
                              )
                            ],
                          ),
                        ),
                        Positioned(
                          top: MediaQuery.of(context).padding.top + 16,
                          right: 20,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                              border:
                                  Border.all(color: Colors.yellow, width: 2),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  "Daawo/Watch ",
                                  style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
                                ),
                                const Icon(Ionicons.help_circle,
                                    color: Colors.white, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // =========================================================================
  // == WIDGETS (Dark Mode Enabled)
  // =========================================================================

  // HEADER (Dark Mode Ready)
  Widget _buildHeader(Color headerColor,
      {required bool isDarkMode,
      required bool isLoading,
      DashboardSummary? summary,
      bool isAdminOrManager = false}) {
    // 🔥 ADDED THE MISSING PARAMETER HERE
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      padding: EdgeInsets.fromLTRB(20, topPadding + 16, 20, 16),
      decoration: BoxDecoration(
        color: headerColor,
        borderRadius: const BorderRadius.only(
          bottomRight: Radius.circular(40),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Wadarta Guud ee Hadhaaga",
                style: GoogleFonts.poppins(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
              // VIDEO BUTTON
              InkWell(
                key: _videoButtonKey,
                onTap: _showVideoTutorialDialog,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white30)),
                  child: Row(
                    children: [
                      Text(
                        "Daawo/Watch ",
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                      const Icon(Ionicons.help_circle,
                          color: Colors.white, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (isAdminOrManager) // 🔥 USE IT TO HIDE THE BALANCE FROM STAFF
            _HeaderBalanceDisplay(
              isLoading: isLoading,
              summary: summary,
              getCurrencyPrefix: _getCurrencyPrefix,
              formatNumber: _formatNumber,
              selectedCurrency: _selectedCurrency,
            ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _SearchBar(
                    storeId:
                        _storeId), // SearchBar handles its own dark mode internally
              ),
              const SizedBox(width: 12),
              if (_storeSettings.currencies.isNotEmpty)
                _CurrencyFilterDropdown(
                  selectedCurrency: _selectedCurrency,
                  availableCurrencies: _storeSettings.currencies,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedCurrency = value;
                        _fetchData();
                      });
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  // TOP PRODUCTS (Dark Mode Ready)
  Widget _buildTopProductsSection(
      DashboardSummary summary, bool isDarkMode, String selectedCurrency) {
    final Map<String, double> productRevenue = {};
    final Map<String, int> productCount = {};
    final Color cardColor = isDarkMode ? const Color(0xFF1E1E1E) : Colors.white;
    final Color textColor = isDarkMode ? Colors.white : Colors.black;

    for (var sale in summary.recentSales) {
      if (sale.items.isNotEmpty) {
        for (var item in sale.items) {
          final name = item.productName.isNotEmpty
              ? item.productName
              : "Item-${item.productId.substring(0, 4)}";
          double lineTotal = item.itemTotal;
          if (lineTotal == 0 && item.pricePerUnit > 0) {
            lineTotal = item.quantity * item.pricePerUnit;
          }
          productRevenue[name] = (productRevenue[name] ?? 0) + lineTotal;
          productCount[name] =
              (productCount[name] ?? 0) + item.quantity.toInt();
        }
      } else {
        String genericName = "Quick Sale / Iib";
        productRevenue[genericName] =
            (productRevenue[genericName] ?? 0) + sale.totalAmount;
        productCount[genericName] = (productCount[genericName] ?? 0) + 1;
      }
    }

    final sortedKeys = productRevenue.keys.toList()
      ..sort((a, b) => productRevenue[b]!.compareTo(productRevenue[a]!));
    final top5 = sortedKeys.take(5).toList();

    if (top5.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
          border: isDarkMode ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Center(
            child: Text("Weli wax alaab ah lama iibin.",
                style: TextStyle(color: textColor))),
      );
    }

    return Column(
      children: top5.map((name) {
        final revenue = productRevenue[name]!;
        final count = productCount[name]!;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
            border: isDarkMode ? null : Border.all(color: Colors.grey.shade100),
            boxShadow: isDarkMode
                ? null
                : [
                    BoxShadow(
                        color: Colors.grey.shade100,
                        blurRadius: 4,
                        offset: const Offset(0, 2))
                  ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Ionicons.cube, color: Colors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: textColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      "$count Pcs Sold",
                      style:
                          GoogleFonts.poppins(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Text(
                "${_getCurrencyPrefix(selectedCurrency)}${_formatNumber(revenue)}",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, color: Colors.green),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // TOP CUSTOMERS (Dark Mode Ready)
  Widget _buildTopCustomersSection(
      DashboardSummary summary, bool isDarkMode, String selectedCurrency) {
    final Map<String, double> customerSpending = {};
    final Color cardColor = isDarkMode ? const Color(0xFF1E1E1E) : Colors.white;
    final Color textColor = isDarkMode ? Colors.white : Colors.black;

    for (var sale in summary.recentSales) {
      String name = sale.customerName;
      if (name.isEmpty ||
          name.toLowerCase() == 'guest' ||
          name.toLowerCase() == 'macmiil') {
        name = "Walk-in Customer";
      }
      customerSpending[name] = (customerSpending[name] ?? 0) + sale.totalAmount;
    }

    final sortedCustomers = customerSpending.keys.toList()
      ..sort((a, b) => customerSpending[b]!.compareTo(customerSpending[a]!));
    final topCustomers = sortedCustomers.take(5).toList();

    if (topCustomers.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        width: double.infinity,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
          border: isDarkMode ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Text("No customer data available.",
            style: TextStyle(color: textColor)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: isDarkMode ? null : Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: topCustomers.map((name) {
          final total = customerSpending[name]!;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12.0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.purple.withOpacity(0.2),
                  child: Text(name[0].toUpperCase(),
                      style: TextStyle(
                          color: Colors.purple,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(name,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w500, color: textColor)),
                ),
                Text(
                  "${_getCurrencyPrefix(selectedCurrency)}${_formatNumber(total)}",
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      color: isDarkMode
                          ? Colors.purpleAccent
                          : Colors.purple.shade700),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // FINANCIAL HEALTH BAR (Dark Mode Ready)
  Widget _buildFinancialHealthBar(DashboardSummary summary, bool isDarkMode) {
    final double income = summary.totalIncomes;
    final double expense = summary.totalExpenses;
    final double total = income + expense;
    final double incomePct = total == 0 ? 0.5 : (income / total);
    final Color cardColor = isDarkMode ? const Color(0xFF1E1E1E) : Colors.white;
    final Color textColor = isDarkMode ? Colors.white : Colors.black;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDarkMode
            ? null
            : [
                BoxShadow(
                    color: Colors.grey.shade100,
                    blurRadius: 10,
                    offset: const Offset(0, 5))
              ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Income",
                      style: GoogleFonts.poppins(
                          color: Colors.green, fontWeight: FontWeight.bold)),
                  Text("\$${_formatNumber(income)}",
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textColor)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text("Expense",
                      style: GoogleFonts.poppins(
                          color: Colors.red, fontWeight: FontWeight.bold)),
                  Text("\$${_formatNumber(expense)}",
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textColor)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  // Added .clamp(1, 99) to prevent flex: 0 rendering crashes
                  Expanded(
                      flex: (incomePct * 100).clamp(1, 99).toInt(),
                      child: Container(color: Colors.green)),
                  Expanded(
                      flex: ((1 - incomePct) * 100).clamp(1, 99).toInt(),
                      child: Container(color: Colors.red)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Visual ratio of Money In vs Money Out",
            style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey),
          )
        ],
      ),
    );
  }

  // ACCOUNT CARDS (Dark Mode Ready)
  Widget _buildAccountCards(DashboardSummary summary, bool isDarkMode) {
    // Problem 2 Fixed: Use the exact cash balance from the API
    final double cash = summary.cashBalance;

    // Problem 2 Fixed: Calculate digital balance by summing non-CASH accounts directly from the API list.
    // This avoids the "Income - Cash" subtraction error which accidentally added expenses back.
    double digital = 0.0;
    if (summary.accountBalances.isNotEmpty) {
      for (var acc in summary.accountBalances) {
        if (acc.name.toUpperCase() != 'CASH') {
          digital += acc.value;
        }
      }
    }

    final List<Map<String, dynamic>> accounts = [
      {
        'name': 'CASH',
        'value': cash,
        'color': const Color(0xFF1E88E5),
        'icon': Ionicons.cash
      },
      if (digital > 0)
        {
          'name': 'Digital Accounts',
          'value': digital,
          'color': Colors.green.shade700,
          'icon': Ionicons.phone_portrait
        },
    ];

    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accounts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final acc = accounts[index];
          final Color bg = acc['color'];

          return Container(
            width: 220,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                    color: bg.withOpacity(0.3),
                    blurRadius: 8,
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
                    Text(acc['name'],
                        style: GoogleFonts.poppins(
                            color: Colors.white70,
                            fontWeight: FontWeight.w600)),
                    Icon(acc['icon'], color: Colors.white, size: 20),
                  ],
                ),
                Text(
                  "\$${_formatNumber(acc['value'])}",
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  "Available Balance",
                  style:
                      GoogleFonts.poppins(color: Colors.white54, fontSize: 10),
                )
              ],
            ),
          );
        },
      ),
    );
  }

  // --- SKELETON LOADER (Zero Spinning!) ---
  // Replicates the full page structure
  Widget _buildFullPageSkeleton(bool isDarkMode, Color headerColor) {
    return ListView(
      children: [
        // Header Skeleton
        Container(
          height: 180,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: headerColor,
            borderRadius:
                const BorderRadius.only(bottomRight: Radius.circular(40)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 30),
              _SkeletonAnimation(height: 14, width: 150, color: Colors.white10),
              const SizedBox(height: 10),
              _SkeletonAnimation(height: 40, width: 200, color: Colors.white24),
              const SizedBox(height: 20),
              _SkeletonAnimation(
                  height: 50,
                  width: double.infinity,
                  color: Colors.white10,
                  radius: 25),
            ],
          ),
        ),

        // Body Skeleton
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Filters
              const SizedBox(height: 10),
              Row(children: [
                for (int i = 0; i < 4; i++)
                  Container(
                      margin: const EdgeInsets.only(right: 8),
                      child:
                          _SkeletonAnimation(height: 30, width: 80, radius: 15))
              ]),

              // KPI Grid
              const SizedBox(height: 20),
              const _SkeletonAnimation(height: 20, width: 150), // Title
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                      child: _SkeletonAnimation(
                          height: 100, width: double.infinity)),
                  const SizedBox(width: 16),
                  const Expanded(
                      child: _SkeletonAnimation(
                          height: 100, width: double.infinity)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                      child: _SkeletonAnimation(
                          height: 100, width: double.infinity)),
                  const SizedBox(width: 16),
                  const Expanded(
                      child: _SkeletonAnimation(
                          height: 100, width: double.infinity)),
                ],
              ),
              // Account Cards
              const SizedBox(height: 24),
              _SkeletonAnimation(height: 20, width: 100),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _SkeletonAnimation(height: 120, width: 200),
                  const SizedBox(width: 12),
                  _SkeletonAnimation(height: 120, width: 200),
                ]),
              ),

              // Charts
              const SizedBox(height: 24),
              _SkeletonAnimation(height: 200, width: double.infinity),

              // Lists
              const SizedBox(height: 24),
              _SkeletonAnimation(height: 20, width: 150),
              const SizedBox(height: 10),
              for (int i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _SkeletonAnimation(height: 60, width: double.infinity),
                )
            ],
          ),
        )
      ],
    );
  }

  // --- HELPER COMPONENTS (Adapted for Dark Mode) ---

  Widget _buildAverageSaleCard(DashboardSummary summary, bool isDarkMode) {
    final double totalSales = summary.totalIncomes;
    final int count = summary.totalSalesCount > 0 ? summary.totalSalesCount : 1;
    final double avg = totalSales / count;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [Colors.blue.shade800, Colors.blue.shade500]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Average Order Value",
                  style:
                      GoogleFonts.poppins(color: Colors.white70, fontSize: 12)),
              Text("Celcelis Iibka",
                  style:
                      GoogleFonts.poppins(color: Colors.white70, fontSize: 10)),
              const SizedBox(height: 4),
              Text(
                "\$${_formatNumber(avg)}",
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Ionicons.cart_outline,
                color: Colors.white, size: 28),
          )
        ],
      ),
    );
  }

  Widget _buildDynamicEfficiency(DashboardSummary summary, bool isDarkMode) {
    final margin = summary.profitMargin;
    final Color cardColor = isDarkMode ? const Color(0xFF1E1E1E) : Colors.white;
    final Color textColor = isDarkMode ? Colors.white : Colors.black;

    Color color = Colors.red;
    String status = "Critical / Khatar";
    if (margin > 15) {
      color = Colors.orange;
      status = "Fair / Dhexdhexaad";
    }
    if (margin > 30) {
      color = Colors.green;
      status = "Excellent / Wanaagsan";
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: isDarkMode ? null : Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Profit Margin (Faa'iidada)",
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, color: textColor)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text("${margin.toStringAsFixed(1)}%",
                    style: GoogleFonts.poppins(
                        color: color, fontWeight: FontWeight.bold)),
              )
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: (margin / 100).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor:
                  isDarkMode ? Colors.grey[800] : Colors.grey.shade100,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Status: $status",
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(Color mainColor, bool isDarkMode) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: _DateFilterBar(
        selectedIndex: _selectedDateFilter,
        mainColor: mainColor,
        isDarkMode: isDarkMode,
        onSelect: (filter) {
          if (filter == "Custom") {
            _selectDateRange(context);
          } else {
            setState(() {
              _selectedDateFilter = filter;
              final now = DateTime.now();
              if (filter == "Maanta") {
                _startDate =
                    now.copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
                _endDate = now.copyWith(
                    hour: 23, minute: 59, second: 59, millisecond: 999);
              } else if (filter == "Shalay") {
                final yesterday = now.subtract(const Duration(days: 1));
                _startDate = yesterday.copyWith(
                    hour: 0, minute: 0, second: 0, millisecond: 0);
                _endDate = yesterday.copyWith(
                    hour: 23, minute: 59, second: 59, millisecond: 999);
              } else if (filter == "Toddobaadkan") {
                _setInitialDateFilter();
              } else if (filter == "Bishan") {
                _startDate = DateTime(now.year, now.month, 1);
                _endDate = DateTime(now.year, now.month + 1, 1)
                    .subtract(const Duration(days: 1))
                    .copyWith(hour: 23, minute: 59, second: 59);
              } else if (filter == "Sanadkan") {
                _startDate = DateTime(now.year, 1, 1);
                _endDate = DateTime(now.year, 12, 31)
                    .copyWith(hour: 23, minute: 59, second: 59);
              }
              _fetchData();
            });
          }
        },
      ),
    );
  }

  // 🔥 SECURE UI GATING: Only Admins/Managers see Expenses and Profit
  Widget _buildKpiGrid(DashboardSummary summary, Color mainColor,
      bool isDarkMode, bool isAdminOrManager) {
    final profit = summary.netProfit;

    // We dynamically build the list based on the user's role
    final List<Metric> dynamicMetrics = [
      Metric(
          "Dakhliga",
          "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(summary.totalIncomes)}",
          Ionicons.arrow_up_circle,
          Colors.green,
          type: 'income'),
    ];

    // If they are an admin or manager, add the sensitive financial cards
    if (isAdminOrManager) {
      dynamicMetrics.addAll([
        Metric(
            "Kharashka",
            "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(summary.totalExpenses)}",
            Ionicons.arrow_down_circle,
            Colors.red,
            type: 'expense'),
        Metric(
            "Faa'iido",
            "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(profit)}",
            Ionicons.wallet_outline,
            profit >= 0 ? mainColor : Colors.red,
            type: 'profit'),
      ]);
    }

    // Always add the low stock alert at the end
    dynamicMetrics.add(Metric("Alaabta Yar", "${summary.lowStockCount} Shay",
        Ionicons.cube_outline, Colors.orange,
        type: 'product'));

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 1.6,
      ),
      itemCount: dynamicMetrics.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final metric = dynamicMetrics[index];
        return InkWell(
          onTap: () {
            if (metric.type != null) {
              _navigateToDetailList(metric.type!, metric.title);
            }
          },
          borderRadius: BorderRadius.circular(20),
          child: _MetricCard(metric: metric, isDarkMode: isDarkMode),
        );
      },
    );
  }
}

// =========================================================================
// == REUSABLE SKELETON ANIMATION
// =========================================================================

class _SkeletonAnimation extends StatefulWidget {
  final double height;
  final double width;
  final double radius;
  final Color? color;

  const _SkeletonAnimation(
      {required this.height,
      required this.width,
      this.radius = 12,
      this.color});

  @override
  State<_SkeletonAnimation> createState() => _SkeletonAnimationState();
}

class _SkeletonAnimationState extends State<_SkeletonAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 1000), vsync: this)
      ..repeat(reverse: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        widget.color ?? (isDark ? Colors.white10 : Colors.grey.shade300);
    final highlightColor = isDark ? Colors.white12 : Colors.grey.shade100;

    _colorAnimation =
        ColorTween(begin: baseColor, end: highlightColor).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) => Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: _colorAnimation.value,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

// =========================================================================
// == HELPER CLASSES
// =========================================================================

class Metric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final String? type;
  Metric(this.title, this.value, this.icon, this.color, {this.type});
}

class _CurrencyFilterDropdown extends StatelessWidget {
  final String selectedCurrency;
  final List<String> availableCurrencies;
  final ValueChanged<String?> onChanged;

  const _CurrencyFilterDropdown({
    required this.selectedCurrency,
    required this.availableCurrencies,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2C) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedCurrency,
          onChanged: onChanged,
          isDense: true,
          dropdownColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
          icon: Icon(Ionicons.chevron_down,
              size: 18, color: isDark ? Colors.white : Colors.black87),
          items: availableCurrencies.map((String currency) {
            return DropdownMenuItem<String>(
              value: currency,
              child: Text(
                currency,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _HeaderBalanceDisplay extends StatefulWidget {
  final bool isLoading;
  final DashboardSummary? summary;
  final String Function(String) getCurrencyPrefix;
  final String Function(double) formatNumber;
  final String selectedCurrency;

  const _HeaderBalanceDisplay({
    required this.isLoading,
    this.summary,
    required this.getCurrencyPrefix,
    required this.formatNumber,
    required this.selectedCurrency,
  });

  @override
  State<_HeaderBalanceDisplay> createState() => _HeaderBalanceDisplayState();
}

class _HeaderBalanceDisplayState extends State<_HeaderBalanceDisplay> {
  bool _isBalanceVisible = false;
  static const String _visibilityPrefKey = 'isBalanceVisible';

  @override
  void initState() {
    super.initState();
    _loadVisibilityPreference();
  }

  Future<void> _loadVisibilityPreference() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isBalanceVisible = prefs.getBool(_visibilityPrefKey) ?? false;
    });
  }

  Future<void> _toggleVisibility() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isBalanceVisible = !_isBalanceVisible;
      prefs.setBool(_visibilityPrefKey, _isBalanceVisible);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) return const SizedBox.shrink();

    // Problem 1 Fixed: Use totalBalance (All Time) instead of netProfit (Filtered)
    // This assumes your DashboardSummary model has a 'totalBalance' field
    // as provided by the backend.
    final double balance = widget.summary?.totalBalance ?? 0.0;

    final formattedAmount =
        "${widget.getCurrencyPrefix(widget.selectedCurrency)}${widget.formatNumber(balance)}";

    final textStyle = GoogleFonts.poppins(
      color: Colors.white,
      fontSize: 32,
      fontWeight: FontWeight.bold,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (Widget child, Animation<double> animation) {
            return FadeTransition(opacity: animation, child: child);
          },
          child: Text(
            _isBalanceVisible ? formattedAmount : '******',
            key: ValueKey<bool>(_isBalanceVisible),
            style: textStyle,
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: Icon(
            _isBalanceVisible ? Ionicons.eye_outline : Ionicons.eye_off_outline,
            color: Colors.white70,
          ),
          onPressed: _toggleVisibility,
        ),
      ],
    );
  }
}

class _SearchBar extends StatefulWidget {
  final String storeId;
  const _SearchBar({required this.storeId});

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  final TextEditingController _searchController = TextEditingController();

  void _performSearch(String query) {
    if (query.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchResultsPage(
          searchQuery: query,
          storeId: widget.storeId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: _searchController,
      style: GoogleFonts.poppins(color: isDark ? Colors.white : Colors.black),
      decoration: InputDecoration(
        hintText: "Baadh...",
        hintStyle:
            GoogleFonts.poppins(color: isDark ? Colors.grey : Colors.grey[400]),
        prefixIcon: const Icon(Ionicons.search, color: Colors.grey),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide.none,
        ),
      ),
      onSubmitted: _performSearch,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}

class _DateFilterBar extends StatelessWidget {
  final String selectedIndex;
  final ValueChanged<String> onSelect;
  final Color mainColor;
  final bool isDarkMode;

  const _DateFilterBar(
      {required this.selectedIndex,
      required this.onSelect,
      required this.mainColor,
      required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    final filters = [
      "Maanta",
      "Shalay",
      "Toddobaadkan",
      "Bishan",
      "Sanadkan",
      "Custom"
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = selectedIndex == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: isSelected,
            onSelected: (selected) => onSelect(filter),
            labelStyle: GoogleFonts.poppins(
              color: isSelected
                  ? Colors.white
                  : (isDarkMode ? Colors.white70 : Colors.black),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            selectedColor: mainColor,
            backgroundColor:
                isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.transparent),
            ),
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final bool isDarkMode;
  const _SectionHeader({required this.title, required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: isDarkMode ? Colors.white : Colors.black87,
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final Metric metric;
  final bool isDarkMode;
  const _MetricCard({required this.metric, required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(isDarkMode ? 0.25 : 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(metric.icon, color: metric.color, size: 28),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                metric.title,
                style: GoogleFonts.poppins(
                  color: metric.color,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                metric.value,
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final ActionItem action;
  final bool isDarkMode;
  const _ActionCard({required this.action, required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
            context, MaterialPageRoute(builder: (context) => action.page));
      },
      child: Container(
        width: 80,
        decoration: BoxDecoration(
          color: action.color.withOpacity(isDarkMode ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: action.color.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, color: action.color, size: 30),
            const SizedBox(height: 8),
            Text(
              action.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                  color: isDarkMode ? Colors.white70 : Colors.black87),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalyticsCharts extends StatefulWidget {
  final bool isDarkMode;
  final Color mainColor;
  final List<SalesTrendItem> incomeExpenseTrend;
  final List<BreakdownItem> expenseBreakdown;

  const _AnalyticsCharts({
    required this.isDarkMode,
    required this.mainColor,
    required this.incomeExpenseTrend,
    required this.expenseBreakdown,
  });

  @override
  State<_AnalyticsCharts> createState() => _AnalyticsChartsState();
}

class _AnalyticsChartsState extends State<_AnalyticsCharts> {
  LineChartBarData _makeLineData(Color color, List<FlSpot> spots) {
    if (spots.length == 1) spots.add(spots.first);
    return LineChartBarData(
      spots: spots.isEmpty ? [FlSpot(0, 0)] : spots,
      isCurved: true,
      gradient: LinearGradient(colors: [color.withOpacity(0.8), color]),
      barWidth: 4,
      isStrokeCapRound: true,
      dotData: FlDotData(show: true),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [color.withOpacity(0.3), color.withOpacity(0)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );
  }

  Widget _bottomTitles(double value, TitleMeta meta) {
    final int index = value.toInt();
    if (index < 0 || index >= widget.incomeExpenseTrend.length)
      return Container();
    final date = widget.incomeExpenseTrend[index].date;
    final duration = widget.incomeExpenseTrend.length;
    String titleText = duration <= 2
        ? DateFormat.jm().format(date)
        : DateFormat('dd MMM').format(date);
    return SideTitleWidget(
      axisSide: meta.axisSide,
      space: 10,
      child: Text(titleText,
          style: GoogleFonts.poppins(color: Colors.grey, fontSize: 10)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<FlSpot> incomeSpots = [];
    final List<FlSpot> expenseSpots = [];
    for (int i = 0; i < widget.incomeExpenseTrend.length; i++) {
      final item = widget.incomeExpenseTrend[i];
      incomeSpots.add(FlSpot(i.toDouble(), item.income));
      expenseSpots.add(FlSpot(i.toDouble(), item.expense));
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      color: widget.isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      shadowColor: Colors.black.withOpacity(0.1),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Dakhliga vs Kharashka",
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: widget.isDarkMode ? Colors.white : Colors.black)),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: (incomeSpots.isEmpty && expenseSpots.isEmpty)
                  ? Center(
                      child: Text("Xog shaxan lama helin.",
                          style: GoogleFonts.poppins(
                              fontSize: 16, color: Colors.grey)))
                  : LineChart(
                      LineChartData(
                        gridData: FlGridData(show: false),
                        titlesData: FlTitlesData(
                          show: true,
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: _bottomTitles,
                              reservedSize: 30,
                              interval: (widget.incomeExpenseTrend.length / 4)
                                  .ceil()
                                  .toDouble(),
                            ),
                          ),
                          leftTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          topTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          rightTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                        ),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          _makeLineData(Colors.green.shade400, incomeSpots),
                          _makeLineData(Colors.red.shade400, expenseSpots),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionList extends StatelessWidget {
  final List<Sale> transactions;
  final String selectedCurrency;
  final Function(double) formatNumber;
  final bool isDarkMode;

  const _TransactionList(
      {required this.transactions,
      required this.selectedCurrency,
      required this.formatNumber,
      required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) {
      return Center(
        child: Text('No recent sales found.',
            style: GoogleFonts.poppins(
                color: isDarkMode ? Colors.white70 : Colors.black)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDarkMode
            ? null
            : [
                BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4))
              ],
      ),
      child: Column(
        children: transactions.map((tx) {
          const color = Colors.green;
          final formattedAmount =
              "+${selectedCurrency == 'USD' ? '\$' : '$selectedCurrency '}${formatNumber(tx.totalAmount)}";
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withOpacity(0.1),
              child: const Icon(Ionicons.arrow_up, color: color),
            ),
            title: Text(tx.customerName,
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? Colors.white : Colors.black)),
            subtitle: Text(
                tx.items.isNotEmpty ? tx.items.first.productName : "Sale",
                style: GoogleFonts.poppins(color: Colors.grey)),
            trailing: Text(formattedAmount,
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: color, fontSize: 16)),
          );
        }).toList(),
      ),
    );
  }
}

class _SmartAlertsSection extends StatelessWidget {
  final DashboardSummary summary;
  final bool isDarkMode;

  const _SmartAlertsSection({required this.summary, required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    final List<Widget> alerts = [];
    alerts.add(_AlertCard(
        icon: Ionicons.bulb_outline,
        color: Colors.blue.shade700,
        message: summary.smartInsight,
        isDarkMode: isDarkMode));
    if (summary.lowStockCount > 0) {
      alerts.add(_AlertCard(
          icon: Ionicons.trending_down_outline,
          color: Colors.orange.shade800,
          message:
              "Waxaa jirta ${summary.lowStockCount} alaab oo keydkoodu hooseeyo. Fadlan dib u eeg.",
          isDarkMode: isDarkMode));
    }
    if (summary.netProfit < 0) {
      alerts.add(_AlertCard(
          icon: Ionicons.warning_outline,
          color: Colors.red.shade800,
          message:
              "Khasaarahaagu wuu ka badan yahay dakhligaaga muddadan. Fadlan dib u eeg kharashyadaada.",
          isDarkMode: isDarkMode));
    }
    if (alerts.isEmpty) {
      return _AlertCard(
          icon: Ionicons.checkmark_circle_outline,
          color: Colors.teal,
          message: "Wax walba si caadi ah ayey u socdaan. Shaqo wanaagsan!",
          isDarkMode: isDarkMode);
    }
    return Column(children: alerts);
  }
}

class _AlertCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String message;
  final bool isDarkMode;

  const _AlertCard(
      {required this.icon,
      required this.color,
      required this.message,
      required this.isDarkMode});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(isDarkMode ? 0.2 : 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w500,
                  color: isDarkMode ? Colors.white : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}

class DetailedListScreen extends StatefulWidget {
  final String title;
  final String type;
  final ApiService apiService;
  final String currency;
  final DateTime startDate;
  final DateTime endDate;
  final String branchId; // 🔥 ADD THIS LINE

  const DetailedListScreen(
      {super.key,
      required this.title,
      required this.type,
      required this.apiService,
      required this.currency,
      required this.startDate,
      required this.endDate,
      required this.branchId}); // 🔥 ADD THIS LINE

  @override
  State<DetailedListScreen> createState() => _DetailedListScreenState();
}

class _DetailedListScreenState extends State<DetailedListScreen> {
  List<dynamic> _items = [];
  bool _isLoading = true;
  bool _hasMore = true;
  int _page = 1;
  final int _limit = 13;

  @override
  void initState() {
    super.initState();
    _fetchItems();
  }

  // 🔥 ADDED: Resets the page and refreshes data
  Future<void> _handleRefresh() async {
    setState(() {
      _page = 1;
      _isLoading = true;
    });
    await _fetchItems();
  }

  Future<void> _fetchItems() async {
    try {
      List<dynamic> fetchedData = [];

      if (widget.type == 'product') {
        fetchedData = [];
      } else if (widget.type == 'income') {
        final data = await widget.apiService.getFinanceIncomeData(
            widget.startDate, widget.endDate, widget.currency,
            limit: _limit * _page,
            branchId: widget.branchId); // 🔥 ADDED BRANCH ID
        fetchedData = data.recentIncomes;
      } else if (widget.type == 'expense') {
        final data = await widget.apiService.getFinanceExpensesData(
            widget.startDate, widget.endDate, widget.currency,
            limit: _limit * _page,
            branchId: widget.branchId); // 🔥 ADDED BRANCH ID
        fetchedData = data.recentExpenses;
      }

      if (mounted) {
        setState(() {
          _items = fetchedData;
          _isLoading = false;
          _hasMore = fetchedData.length >= (_limit * _page);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        child: _isLoading && _page == 1 // Only show main loader on first load
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
                ? ListView(
                    // 🔥 FIX: Using ListView so it can still be swiped when empty
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 200),
                      Center(child: Text("No data available")),
                    ],
                  )
                : ListView.separated(
                    physics:
                        const AlwaysScrollableScrollPhysics(), // 🔥 Allows swiping to refresh
                    itemCount: _items.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      if (index == _items.length) {
                        return TextButton(
                            onPressed: () {
                              setState(() {
                                _page++;
                                _isLoading = true;
                              });
                              _fetchItems();
                            },
                            child: const Text("Load More"));
                      }
                      final item = _items[index];
                      return ListTile(
                        title: Text(item.description ?? "N/A"),
                        subtitle: Text(DateFormat('dd MMM yyyy')
                            .format(item.createdAt.toDate())),
                        trailing: Text(
                            "${widget.currency} ${item.amount.toStringAsFixed(2)}",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                color: widget.type == 'income'
                                    ? Colors.green
                                    : Colors.red)),
                      );
                    },
                  ),
      ), // 🔥 FIX: This closes the RefreshIndicator
    ); // This closes the Scaffold
  }
}
