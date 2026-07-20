// lib/app/screens/inc_exp.dart
// --- FINAL FIXED VERSION: Colored KPI Cards & Correct Payment Methods per Currency ---

import 'dart:async';
import 'dart:ui'; // Required for ImageFilter
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return "";
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}

class IncomeExpensesScreen extends StatefulWidget {
  const IncomeExpensesScreen({super.key});

  @override
  State<IncomeExpensesScreen> createState() => _IncomeExpensesScreenState();
}

class _IncomeExpensesScreenState extends State<IncomeExpensesScreen> {
  late ApiService _apiService;
  bool _isInit = true;

  // --- Currency & Settings ---
  String _selectedCurrency = 'USD';
  StoreSettings _storeSettings = StoreSettings();
  bool _dataInitialized = false;
  Stream<StoreSettings>? _settingsStream;

  // --- Date Filter ---
  String _selectedDateFilterKey = "this_month";
  late DateTime _startDate;
  late DateTime _endDate;

  // --- Pagination Logic (Limited to 10) ---
  int _transactionLimit = 10;
  bool _isLoadingMore = false;
  bool _hasMoreData = true;

  String _currentBranchId = ''; // 🔥 ADDED: Track active location

  late Future<IncomeExpensePageData> _pageDataFuture;

  final Map<String, String> _dateFilterMap = {
    "today": "Today",
    "this_week": "This Week",
    "this_month": "This Month",
    "this_year": "This Year",
    "custom": "Custom",
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // 🔥 ISOLATED HISTORY: Listen to active branch!
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (_isInit) {
      _currentBranchId = activeBranchId;
      _apiService = Provider.of<ApiService>(context, listen: false);
      _settingsStream = _apiService.getSettingsStream();
      _updateDateRange();
      _isInit = false;
    } else if (_currentBranchId != activeBranchId) {
      // 🔥 Refresh instantly if Admin switches locations
      _currentBranchId = activeBranchId;
      _transactionLimit = 10;
      _fetchData();
    }
  }

  Future<void> _updateDateRange() async {
    final now = DateTime.now();
    if (_selectedDateFilterKey == "custom") return;

    switch (_selectedDateFilterKey) {
      case "today":
        _startDate = DateTime(now.year, now.month, now.day);
        _endDate = _startDate.add(const Duration(days: 1, milliseconds: -1));
        break;
      case "this_week":
        _startDate = now.subtract(Duration(days: now.weekday - 1));
        _endDate = _startDate.add(const Duration(days: 7, milliseconds: -1));
        break;
      case "this_year":
        _startDate = DateTime(now.year, 1, 1);
        _endDate = DateTime(now.year + 1, 1, 1)
            .subtract(const Duration(milliseconds: 1));
        break;
      case "this_month":
      default:
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 1)
            .subtract(const Duration(milliseconds: 1));
    }
  }

  Future<void> _handleDateFilterSelect(String key) async {
    if (key == "custom") {
      final DateTimeRange? picked = await showDateRangePicker(
        context: context,
        initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.light(
                primary: Theme.of(context).primaryColor,
                onPrimary: Colors.white,
                surface: Theme.of(context).scaffoldBackgroundColor,
                onSurface: Theme.of(context).textTheme.bodyLarge!.color!,
              ),
            ),
            child: child!,
          );
        },
      );

      if (picked != null) {
        setState(() {
          _selectedDateFilterKey = key;
          _startDate = picked.start;
          _endDate = picked.end
              .add(const Duration(hours: 23, minutes: 59, seconds: 59));
          _transactionLimit = 10;
          _hasMoreData = true;
          _fetchData();
        });
      }
    } else {
      setState(() {
        _selectedDateFilterKey = key;
        _updateDateRange();
        _transactionLimit = 10;
        _hasMoreData = true;
        _fetchData();
      });
    }
  }

  void _loadMoreTransactions() {
    setState(() {
      _isLoadingMore = true;
      _transactionLimit += 10;
      _fetchData();
    });
  }

  void _fetchData() {
    setState(() {
      _pageDataFuture = _loadDataForPage();
    });
  }

  Future<IncomeExpensePageData> _loadDataForPage() async {
    final currency = _selectedCurrency;

    final List<dynamic> results = await Future.wait<dynamic>([
      // 🔥 Passed branchId to all API calls to isolate data
      _apiService.getFinanceOverview(_startDate, _endDate, currency,
          branchId: _currentBranchId),
      _apiService.getFinanceIncomeData(_startDate, _endDate, currency,
          limit: _transactionLimit, branchId: _currentBranchId),
      _apiService.getFinanceExpensesData(_startDate, _endDate, currency,
          limit: _transactionLimit, branchId: _currentBranchId),
    ]);

    final incomeData = results[1] as FinanceIncomeData;
    final expenseData = results[2] as FinanceExpensesData;

    bool moreIncome = incomeData.recentIncomes.length >= _transactionLimit;
    bool moreExpenses = expenseData.recentExpenses.length >= _transactionLimit;

    if (mounted) {
      setState(() {
        _hasMoreData = moreIncome || moreExpenses;
        _isLoadingMore = false;
      });
    }

    return IncomeExpensePageData(
      overview: results[0] as FinanceOverviewData,
      incomeData: incomeData,
      expenseData: expenseData,
    );
  }

  // --- SMART FORMATTER (K/M) ---
  String _formatNumber(double amount, {bool compact = false}) {
    if (compact) {
      return NumberFormat.compactCurrency(symbol: '').format(amount);
    }
    final formatPattern = _selectedCurrency == 'USD' ? '#,##0.00' : '#,##0';
    final formatter = NumberFormat(formatPattern, 'en_US');
    return formatter.format(amount);
  }

  String _getCurrencyPrefix(String currency) {
    switch (currency) {
      case 'USD':
        return '\$';
      case 'SLSH':
        return 'Sh ';
      case 'BIRR':
        return 'Br ';
      case 'KES':
        return 'Ksh ';
      default:
        return '$currency ';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final authProvider = Provider.of<AppAuthProvider>(context);
    final userRole = authProvider.user?.role ?? 'user';
    final isAllowed = ['admin', 'manager', 'cashier'].contains(userRole);
    final isAdminOrManager =
        userRole == 'admin' || userRole == 'manager'; // 🔥 ADDED THIS

    return Scaffold(
      backgroundColor:
          isDarkMode ? const Color(0xFF121212) : const Color(0xFFF7F8FC),
      body: Stack(
        children: [
          IgnorePointer(
            ignoring: !isAllowed,
            child: ImageFiltered(
              imageFilter: isAllowed
                  ? ImageFilter.blur(sigmaX: 0, sigmaY: 0)
                  : ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: StreamBuilder<StoreSettings>(
                stream: _settingsStream,
                builder: (context, settingsSnapshot) {
                  if (_settingsStream == null ||
                      (!_dataInitialized &&
                          settingsSnapshot.connectionState ==
                              ConnectionState.waiting)) {
                    return const _SkeletonView();
                  }

                  if (settingsSnapshot.hasData) {
                    final newSettings = settingsSnapshot.data!;
                    final settingsHaveChanged =
                        _storeSettings.currencies.isEmpty ||
                            (newSettings.currencies.join(',') !=
                                _storeSettings.currencies.join(','));

                    if (!_dataInitialized || settingsHaveChanged) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() {
                            _storeSettings = newSettings;
                            if (!newSettings.currencies
                                .contains(_selectedCurrency)) {
                              _selectedCurrency =
                                  newSettings.currencies.isNotEmpty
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

                  if (!_dataInitialized) return const _SkeletonView();

                  return RefreshIndicator(
                    onRefresh: () async {
                      _transactionLimit = 10;
                      _fetchData();
                    },
                    child: FutureBuilder<IncomeExpensePageData>(
                      future: _pageDataFuture,
                      builder: (context, snapshot) {
                        return CustomScrollView(
                          slivers: [
                            SliverAppBar(
                              title: Text("Income and Expenses",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white)),
                              backgroundColor: primaryColor,
                              pinned: true,
                              floating: true,
                              elevation: 2,
                              expandedHeight: 120.0,
                              iconTheme:
                                  const IconThemeData(color: Colors.white),
                              flexibleSpace: FlexibleSpaceBar(
                                background: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        primaryColor,
                                        primaryColor.withOpacity(0.7)
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                        bottom: 16.0, left: 16.0, right: 16.0),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (_storeSettings
                                            .currencies.isNotEmpty)
                                          _CurrencyFilterDropdown(
                                            selectedCurrency: _selectedCurrency,
                                            availableCurrencies:
                                                _storeSettings.currencies,
                                            onChanged: (value) {
                                              if (value != null) {
                                                setState(() {
                                                  _selectedCurrency = value;
                                                  _transactionLimit = 10;
                                                  _fetchData();
                                                });
                                              }
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SliverToBoxAdapter(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8.0, horizontal: 12.0),
                                color: isDarkMode
                                    ? const Color(0xFF1F1F1F)
                                    : Colors.white,
                                child: SizedBox(
                                  height: 40,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _dateFilterMap.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 8),
                                    itemBuilder: (context, index) {
                                      final key =
                                          _dateFilterMap.keys.elementAt(index);
                                      final value = _dateFilterMap[key]!;
                                      final isSelected =
                                          _selectedDateFilterKey == key;
                                      return ChoiceChip(
                                        label: Text(value,
                                            style: GoogleFonts.poppins(
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.normal)),
                                        selected: isSelected,
                                        onSelected: (selected) {
                                          if (selected)
                                            _handleDateFilterSelect(key);
                                        },
                                        selectedColor:
                                            primaryColor.withOpacity(0.2),
                                        backgroundColor: isDarkMode
                                            ? Colors.grey[800]
                                            : Colors.grey[200],
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          side: BorderSide(
                                              color: isSelected
                                                  ? primaryColor
                                                  : Colors.transparent),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                            _buildSliverBody(snapshot, isDarkMode,
                                isAdminOrManager), // 🔥 Passed it down
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ),
          if (!isAllowed)
            Center(
              child: Container(
                margin: const EdgeInsets.all(32),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: isDarkMode
                      ? const Color(0xFF1E1E1E).withOpacity(0.95)
                      : Colors.white.withOpacity(0.95),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 10))
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.1),
                            shape: BoxShape.circle),
                        child: Icon(Ionicons.lock_closed,
                            size: 48, color: Colors.red.shade700)),
                    const SizedBox(height: 16),
                    Text("Access Denied",
                        style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : Colors.black87)),
                    const SizedBox(height: 8),
                    Text(
                        "You are not allowed to view this page.\nPlease change your role.",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                            fontSize: 14, color: Colors.grey)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSliverBody(AsyncSnapshot<IncomeExpensePageData> snapshot,
      bool isDarkMode, bool isAdminOrManager) {
    // 🔥 Added parameter
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const SliverToBoxAdapter(child: _SkeletonView());
    }
    if (snapshot.hasError) {
      return SliverFillRemaining(
          child: Center(
              child: Text('Error: ${snapshot.error}',
                  style: GoogleFonts.poppins(color: Colors.red))));
    }
    if (!snapshot.hasData) {
      return const SliverFillRemaining(
          child: Center(child: Text('No data available.')));
    }

    final pageData = snapshot.data!;
    final kpis = pageData.overview.kpis;
    final allTransactions = [
      ...pageData.incomeData.recentIncomes,
      ...pageData.expenseData.recentExpenses
    ];
    allTransactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return SliverPadding(
      padding: const EdgeInsets.all(16.0),
      sliver: SliverList(
        delegate: SliverChildListDelegate(
          [
            _QuickActions(),
            const SizedBox(height: 24),
            _SectionHeader(title: "Overview"),
            const SizedBox(height: 12),
            _buildKpiGrid(kpis, isDarkMode, isAdminOrManager), // 🔥 PASSED FLAG
            const SizedBox(height: 24),
            _SectionHeader(title: "Analytics"),
            const SizedBox(height: 12),
            _IncomeExpenseLineChart(
                trendData: pageData.overview.incomeExpenseTrend,
                isDarkMode: isDarkMode),
            const SizedBox(height: 24),
            _SectionHeader(title: "Income Breakdown"),
            const SizedBox(height: 12),
            _CategoryBreakdownPieChart(
                data: pageData.incomeData.incomeByCategory,
                formatNumber: _formatNumber,
                total: pageData.incomeData.totalIncome,
                selectedCurrency: _selectedCurrency,
                getCurrencyPrefix: _getCurrencyPrefix),
            const SizedBox(height: 24),
            _SectionHeader(title: "Expense Breakdown"),
            const SizedBox(height: 12),
            _CategoryBreakdownPieChart(
                data: pageData.expenseData.expensesByCategory,
                formatNumber: _formatNumber,
                total: pageData.expenseData.totalExpenses,
                selectedCurrency: _selectedCurrency,
                getCurrencyPrefix: _getCurrencyPrefix),
            const SizedBox(height: 24),
            _SectionHeader(title: "Recent Transactions"),
            const SizedBox(height: 12),
            _RecentTransactionsList(
              transactions: allTransactions,
              formatNumber: _formatNumber,
              selectedCurrency: _selectedCurrency,
              getCurrencyPrefix: _getCurrencyPrefix,
              onLoadMore: _loadMoreTransactions,
              isLoadingMore: _isLoadingMore,
              hasMore: _hasMoreData,
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // --- HELPER: Get Expected Payment Methods per Currency ---
// --- UPDATED: Matches add_income.dart & add_sale.dart exactly ---
  List<String> _getExpectedMethods(String currency) {
    switch (currency) {
      case 'USD':
        return [
          'CASH',
          'BANK',
          'ZAAD',
          'EDAHAB',
          'EVC_PLUS',
          'SAHAL',
          'SOMNET',
          'OTHER'
        ];
      case 'SLSH':
        return ['CASH', 'BANK', 'ZAAD', 'EDAHAB', 'OTHER'];
      case 'SOS':
        return ['CASH', 'BANK', 'EVC_PLUS', 'OTHER'];
      case 'BIRR':
      case 'ETB': // Handle both codes just in case
        return ['CASH', 'BANK', 'E_BIRR', 'OTHER'];
      case 'KES':
      case 'KSH':
        return ['CASH', 'BANK', 'M_PESA', 'AIRTEL_MONEY', 'OTHER'];
      case 'EUR':
        return ['CASH', 'BANK', 'OTHER'];
      default:
        return ['CASH', 'BANK', 'OTHER'];
    }
  }

  // 🔥 UPDATED TO ACCEPT FLAG
  Widget _buildKpiGrid(
      FinanceKPIs kpis, bool isDarkMode, bool isAdminOrManager) {
    final netColor = kpis.netProfit >= 0 ? Colors.green : Colors.red;
    final prefix = _getCurrencyPrefix(_selectedCurrency);

    // 1. Static KPIs (Income, Expense, Profit) -> Colored BG
    final List<_MetricCardData> metrics = [
      _MetricCardData(
          "Total Income",
          "$prefix${_formatNumber(kpis.totalIncome, compact: true)}",
          kpis.totalIncome,
          Ionicons.arrow_up_circle,
          Colors.green,
          isHighlight: true // Flag to enable colored BG
          ),
    ];

    // 🔥 HIDE EXPENSES AND PROFIT FROM STANDARD USERS
    if (isAdminOrManager) {
      metrics.addAll([
        _MetricCardData(
            "Total Expenses",
            "$prefix${_formatNumber(kpis.totalExpenses, compact: true)}",
            kpis.totalExpenses,
            Ionicons.arrow_down_circle,
            Colors.red,
            isHighlight: true),
        _MetricCardData(
            "Net Profit",
            "$prefix${_formatNumber(kpis.netProfit, compact: true)}",
            kpis.netProfit,
            Ionicons.wallet,
            netColor,
            isHighlight: true),
      ]);
    }

    // 2. Dynamic Accounts (Merge API data with Expected methods)
    final expectedMethods = _getExpectedMethods(_selectedCurrency);

    for (var methodKey in expectedMethods) {
      // 1. Get the balance
      final apiAccount = kpis.accounts.firstWhere(
          (a) => a.method.replaceAll(' ', '_').toUpperCase() == methodKey,
          orElse: () => BalanceItem(method: methodKey, amount: 0.0));

      // 2. Format the Name Nicely
      String displayTitle = methodKey.replaceAll('_', ' ').capitalize();
      String lower = displayTitle.toLowerCase(); // Helper for safe checks

      if (lower.contains("zaad"))
        displayTitle = "ZAAD";
      else if (lower.contains("edahab"))
        displayTitle = "eDahab";
      else if (lower.contains("evc"))
        displayTitle = "EVC Plus";
      else if (lower.contains("e birr"))
        displayTitle = "E-Birr";
      else if (lower.contains("m pesa"))
        displayTitle = "M-Pesa";
      else if (lower.contains("airtel"))
        displayTitle = "Airtel Money";
      else if (lower.contains("sahal"))
        displayTitle = "Sahal";
      else if (lower.contains("somnet")) displayTitle = "Somnet";

      // 3. Pick the Icon (Using lowercase 'lower' variable is safer)
      IconData icon = Ionicons.card;
      if (lower.contains('cash')) {
        icon = Ionicons.cash;
      } else if (lower.contains('bank')) {
        icon = Ionicons.business;
      } else if (lower.contains('zaad') ||
          lower.contains('edahab') ||
          lower.contains('evc') ||
          lower.contains('m-pesa') ||
          lower.contains('sahal') ||
          lower.contains('somnet') ||
          lower.contains('airtel')) {
        icon = Ionicons.phone_portrait;
      }

      metrics.add(_MetricCardData(
          displayTitle,
          "$prefix${_formatNumber(apiAccount.amount, compact: true)}",
          apiAccount.amount,
          icon,
          Colors.blueAccent,
          isHighlight: false));
    }
    // 3. Debts (Standard)
    metrics.add(_MetricCardData(
        "Receivables",
        "$prefix${_formatNumber(kpis.outstandingInvoices, compact: true)}",
        kpis.outstandingInvoices,
        Ionicons.alert_circle,
        Colors.amber[800]!,
        isHighlight: false));
    metrics.add(_MetricCardData(
        "Payables",
        "$prefix${_formatNumber(kpis.payables, compact: true)}",
        kpis.payables,
        Ionicons.reader,
        Colors.cyan,
        isHighlight: false));

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.85,
      ),
      itemCount: metrics.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) => _MetricCard(
          metric: metrics[index],
          currencyPrefix: prefix,
          formatFull: _formatNumber),
    );
  }
}

class _MetricCardData {
  final String title;
  final String formattedValue;
  final double fullValue; // Stored for the click popup
  final IconData icon;
  final Color color;
  final bool isHighlight; // New flag for colored background
  _MetricCardData(
      this.title, this.formattedValue, this.fullValue, this.icon, this.color,
      {this.isHighlight = false});
}

class _MetricCard extends StatelessWidget {
  final _MetricCardData metric;
  final String currencyPrefix;
  final Function(double) formatFull;

  const _MetricCard(
      {required this.metric,
      required this.currencyPrefix,
      required this.formatFull});

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    // Determine Background Color
    Color bgColor = isDarkMode ? const Color(0xFF1F1F1F) : Colors.white;
    if (metric.isHighlight) {
      // Use low opacity of the metric's main color
      bgColor = metric.color.withOpacity(isDarkMode ? 0.15 : 0.1);
    }

    return GestureDetector(
      onTap: () {
        // --- CLICK TO SHOW FULL DATA ---
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(metric.title),
            content: Text(
              "$currencyPrefix${formatFull(metric.fullValue)}",
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text("OK"))
            ],
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor, // <--- CHANGED
          borderRadius: BorderRadius.circular(16),
          // Only show shadow if it's NOT a highlight card, or make shadow subtle
          boxShadow: [
            if (!metric.isHighlight)
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
          ],
          border: metric.isHighlight
              ? Border.all(color: metric.color.withOpacity(0.2))
              : null, // Optional border for highlighted
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            CircleAvatar(
                radius: 18,
                backgroundColor: metric.isHighlight
                    ? Colors.white.withOpacity(0.5)
                    : metric.color.withOpacity(0.15),
                child: Icon(metric.icon, color: metric.color, size: 20)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(metric.title,
                    style: GoogleFonts.poppins(
                        color: isDarkMode ? Colors.grey[400] : Colors.grey[700],
                        fontSize: 12,
                        fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(metric.formattedValue,
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : Colors.black),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonView extends StatelessWidget {
  const _SkeletonView();
  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final color = isDarkMode ? Colors.grey[800]! : Colors.grey[300]!;
    Widget box(double height, {double width = double.infinity}) {
      return Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(12)));
    }

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: box(80)),
              const SizedBox(width: 16),
              Expanded(child: box(80))
            ]),
            const SizedBox(height: 24),
            box(24, width: 100),
            const SizedBox(height: 12),
            GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.85),
                itemCount: 9,
                itemBuilder: (context, index) => box(100)),
            const SizedBox(height: 24),
            box(24, width: 100),
            const SizedBox(height: 12),
            box(200),
            const SizedBox(height: 24),
            box(24, width: 150),
            const SizedBox(height: 12),
            box(150),
          ],
        ),
      ),
    );
  }
}

// ... (Rest of your standard widgets like _CurrencyFilterDropdown, _QuickActions etc. remain the same) ...
class _CurrencyFilterDropdown extends StatelessWidget {
  final String selectedCurrency;
  final List<String> availableCurrencies;
  final ValueChanged<String?> onChanged;
  const _CurrencyFilterDropdown(
      {required this.selectedCurrency,
      required this.availableCurrencies,
      required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedCurrency,
          onChanged: onChanged,
          isDense: true,
          icon: const Icon(Ionicons.chevron_down,
              size: 18, color: Colors.black87),
          items: availableCurrencies.map((String currency) {
            return DropdownMenuItem<String>(
                value: currency,
                child: Text(currency,
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87)));
          }).toList(),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});
  @override
  Widget build(BuildContext context) {
    return Padding(
        padding: const EdgeInsets.only(bottom: 4.0),
        child: Text(title,
            style: GoogleFonts.poppins(
                fontSize: 20, fontWeight: FontWeight.w600)));
  }
}

class _QuickActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _ActionButton(
            icon: Ionicons.add_circle_outline,
            label: "Add Income",
            color: Colors.green,
            onTap: () {
              Navigator.push(context,
                  MaterialPageRoute(builder: (context) => const IncomePage()));
            }),
        const SizedBox(width: 16),
        _ActionButton(
            icon: Ionicons.remove_circle_outline,
            label: "Add Expense",
            color: Colors.red,
            onTap: () {
              Navigator.push(context,
                  MaterialPageRoute(builder: (context) => const ExpensePage()));
            }),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionButton(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});
  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Card(
        elevation: 0,
        color: isDarkMode ? const Color(0xFF1F1F1F) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(children: [
              Icon(icon, size: 32, color: color),
              const SizedBox(height: 8),
              Text(label,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w500))
            ]),
          ),
        ),
      ),
    );
  }
}

class _IncomeExpenseLineChart extends StatelessWidget {
  final List<SalesTrendItem> trendData;
  final bool isDarkMode;
  const _IncomeExpenseLineChart(
      {required this.trendData, required this.isDarkMode});
  @override
  Widget build(BuildContext context) {
    final List<FlSpot> incomeSpots = [];
    final List<FlSpot> expenseSpots = [];
    double maxAmount = 0;
    for (int i = 0; i < trendData.length; i++) {
      final item = trendData[i];
      incomeSpots.add(FlSpot(i.toDouble(), item.income));
      expenseSpots.add(FlSpot(i.toDouble(), item.expense));
      if (item.income > maxAmount) maxAmount = item.income;
      if (item.expense > maxAmount) maxAmount = item.expense;
    }
    if (trendData.isEmpty)
      return _EmptyChartCard(message: "No trend data for this period");
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: isDarkMode ? const Color(0xFF1F1F1F) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(show: false),
              titlesData: FlTitlesData(
                show: true,
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, meta) {
                      final int index = value.toInt();
                      if (index < 0 || index >= trendData.length)
                        return const Text('');
                      if (trendData.length > 7 &&
                          index % (trendData.length / 5).ceil() != 0)
                        return const Text('');
                      final dateVal = trendData[index].date;
                      String label = DateFormat.MMMd().format(dateVal);
                      return Text(label,
                          style: GoogleFonts.poppins(
                              color: Colors.grey, fontSize: 10));
                    },
                    reservedSize: 22,
                  ),
                ),
                leftTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              minY: 0,
              maxY: maxAmount * 1.2,
              lineBarsData: [
                _makeLineData(Colors.green, incomeSpots),
                _makeLineData(Colors.red, expenseSpots),
              ],
            ),
          ),
        ),
      ),
    );
  }

  LineChartBarData _makeLineData(Color color, List<FlSpot> spots) {
    return LineChartBarData(
      spots: spots.isEmpty ? [FlSpot(0, 0)] : spots,
      isCurved: true,
      gradient: LinearGradient(colors: [color.withOpacity(0.8), color]),
      barWidth: 4,
      isStrokeCapRound: true,
      dotData: FlDotData(show: false),
      belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
              colors: [color.withOpacity(0.3), color.withOpacity(0)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter)),
    );
  }
}

class _CategoryBreakdownPieChart extends StatelessWidget {
  final List<BreakdownItem> data;
  final String Function(double, {bool compact}) formatNumber;
  final double total;
  final String selectedCurrency;
  final String Function(String) getCurrencyPrefix;
  const _CategoryBreakdownPieChart(
      {required this.data,
      required this.formatNumber,
      required this.total,
      required this.selectedCurrency,
      required this.getCurrencyPrefix});
  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    if (data.isEmpty)
      return _EmptyChartCard(message: "No data for this period");
    final List<Color> colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.red,
      Colors.teal,
      Colors.pink,
      Colors.amber
    ];
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: isDarkMode ? const Color(0xFF1F1F1F) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              height: 120,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 40,
                  sections: data.asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;
                    final percentage =
                        total == 0 ? 0 : (item.value / total * 100);
                    return PieChartSectionData(
                        color: colors[index % colors.length],
                        value: item.value,
                        title: '${percentage.toStringAsFixed(0)}%',
                        radius: 25,
                        titleStyle: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, color: Colors.white));
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: data.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final prefix = getCurrencyPrefix(selectedCurrency);
                  return _Indicator(
                      color: colors[index % colors.length],
                      text:
                          "${item.name}: $prefix${formatNumber(item.value, compact: true)}");
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentTransactionsList extends StatelessWidget {
  final List<FinancialTransaction> transactions;
  final String Function(double, {bool compact}) formatNumber;
  final String selectedCurrency;
  final String Function(String) getCurrencyPrefix;
  final VoidCallback onLoadMore;
  final bool isLoadingMore;
  final bool hasMore;

  const _RecentTransactionsList(
      {required this.transactions,
      required this.formatNumber,
      required this.selectedCurrency,
      required this.getCurrencyPrefix,
      required this.onLoadMore,
      required this.isLoadingMore,
      required this.hasMore});

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    if (transactions.isEmpty) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0),
              child:
                  Text("No transactions found", style: GoogleFonts.poppins())));
    }
    final prefix = getCurrencyPrefix(selectedCurrency);
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: isDarkMode ? const Color(0xFF1F1F1F) : Colors.white,
      child: Column(
        children: [
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: transactions.length,
            separatorBuilder: (context, index) =>
                const Divider(height: 1, indent: 16, endIndent: 16),
            itemBuilder: (context, index) {
              final tx = transactions[index];
              final isIncome = tx.type == 'income';
              final color = isIncome ? Colors.green : Colors.red;
              final icon = isIncome
                  ? Ionicons.arrow_up_circle_outline
                  : Ionicons.arrow_down_circle_outline;
              return ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
                leading: Icon(icon, color: color, size: 32),
                title: Text(tx.description.capitalize(),
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
                subtitle: Text(
                    "${tx.category.capitalize()} • ${DateFormat.yMMMd().format(tx.createdAt.toDate())}",
                    style: GoogleFonts.poppins(color: Colors.grey.shade600)),
                trailing: Text("$prefix${formatNumber(tx.amount)}",
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        color: color)),
              );
            },
          ),
          if (hasMore)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: isLoadingMore ? null : onLoadMore,
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      side: BorderSide(color: Theme.of(context).primaryColor)),
                  icon: isLoadingMore
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Ionicons.chevron_down_outline,
                          color: Theme.of(context).primaryColor),
                  label: Text(isLoadingMore ? "Loading..." : "Load More",
                      style: GoogleFonts.poppins(
                          color: Theme.of(context).primaryColor)),
                ),
              ),
            )
        ],
      ),
    );
  }
}

class _EmptyChartCard extends StatelessWidget {
  final String message;
  const _EmptyChartCard({required this.message});
  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: isDarkMode ? const Color(0xFF1F1F1F) : Colors.white,
        child: SizedBox(
            height: 150,
            child: Center(
                child: Text(message,
                    style: GoogleFonts.poppins(color: Colors.grey)))));
  }
}

class _Indicator extends StatelessWidget {
  final Color color;
  final String text;
  final bool isSquare;
  const _Indicator(
      {required this.color, required this.text, this.isSquare = true});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(children: <Widget>[
        Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
                shape: isSquare ? BoxShape.rectangle : BoxShape.circle,
                color: color)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(text.capitalize(),
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}
