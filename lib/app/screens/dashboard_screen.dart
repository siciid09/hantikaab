// lib/app/screens/dashboard_screen.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Import Pages for Quick Actions
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';
import 'package:hantikaab/app/pages/adddebit.dart';
import 'package:hantikaab/app/pages/addpro.dart';

// Import the service and the single, centralized data model file
import 'package:hantikaab/app/services/dashboard_service.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';

// Import the new search results page
import 'package:hantikaab/app/screens/search_results_page.dart';

// --- Main Dashboard Widget ---
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  String _selectedDateFilter = "Toddobaadkan";
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  late DashboardService _dashboardService;
  String _storeId = '';

  // State management for currency
  String _selectedCurrency = 'USD';
  StoreSettings _storeSettings = StoreSettings();
  bool _dataInitialized = false;

  // Futures for date-filtered data
  Future<double> _totalIncomesFuture = Future.value(0.0);
  Future<double> _totalExpensesFuture = Future.value(0.0);
  late Future<double> _newDebtsFuture;
  late Future<double> _previousTotalIncomesFuture;
  late Future<double> _previousTotalExpensesFuture;
  late Future<double> _previousNewDebtsFuture;

  Future<double> _lifetimeIncomesFuture = Future.value(0.0);
  Future<double> _lifetimeExpensesFuture = Future.value(0.0);

  // Streams and other futures
  late Stream<List<PendingDebt>> _pendingDebtsStream;
  late Stream<List<TopSellingProduct>> _lowStockProductsStream;
  late Future<List<RecentTransaction>> _recentTransactionsFuture;
  late Stream<List<TopSellingProduct>> _topSellingProductsStream;
  late Future<Map<DateTime, double>> _incomeChartDataFuture;
  late Future<Map<DateTime, double>> _expenseChartDataFuture;
  late Future<Map<String, double>> _expenseCategorySumsFuture;

  // Stream for settings
  late Stream<StoreSettings> _settingsStream;

  DateTime _startDate =
      DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
  DateTime _endDate = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);

  late final List<ActionItem> actions;

  String _formatNumber(double amount) {
    final formatPattern = _selectedCurrency == 'USD' ? '#,##0.00' : '#,##0';
    final formatter = NumberFormat(formatPattern, 'en_US');
    return formatter.format(amount);
  }

  String _getCurrencyPrefix(String currency) {
    switch (currency) {
      case 'USD':
        return '\$';
      default:
        return '$currency ';
    }
  }

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );
    _animationController.forward();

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dataInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _storeId = authProvider.storeId ?? '';
      _dashboardService = DashboardService(storeId: _storeId);
      _settingsStream = _dashboardService.settingsStream();
      _setInitialDateFilter();
    }
  }

  Future<void> _handleRefresh() async {
    setState(() {
      _dataInitialized = false;
    });
    await Future.delayed(const Duration(milliseconds: 50));
    didChangeDependencies();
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

  void _initializeDataStreams() {
    _lifetimeIncomesFuture =
        _dashboardService.getLifetimeTotalIncomes(currency: _selectedCurrency);
    _lifetimeExpensesFuture =
        _dashboardService.getLifetimeTotalExpenses(currency: _selectedCurrency);

    _fetchMetrics();
    _lowStockProductsStream = _dashboardService.getLowStockProducts();
    _topSellingProductsStream = _dashboardService.getTopSellingProducts();
  }

  void _fetchMetrics() {
    final String currency = _selectedCurrency;
    DateTime prevStartDate;
    DateTime prevEndDate;
    final now = DateTime.now();

    switch (_selectedDateFilter) {
      case "Maanta":
        prevStartDate = _startDate.subtract(const Duration(days: 1));
        prevEndDate = _endDate.subtract(const Duration(days: 1));
        break;
      case "Toddobaadkan":
        prevStartDate = _startDate.subtract(const Duration(days: 7));
        prevEndDate = _endDate.subtract(const Duration(days: 7));
        break;
      case "Bishan":
        prevStartDate = DateTime(now.year, now.month - 1, 1);
        prevEndDate =
            DateTime(now.year, now.month, 1).subtract(const Duration(days: 1));
        break;
      case "Sanadkan":
        prevStartDate = DateTime(now.year - 1, 1, 1);
        prevEndDate = DateTime(now.year - 1, 12, 31);
        break;
      default:
        final duration = _endDate.difference(_startDate);
        prevStartDate = _startDate.subtract(duration + const Duration(days: 1));
        prevEndDate = _endDate.subtract(duration + const Duration(days: 1));
    }

    setState(() {
      _totalIncomesFuture = _dashboardService
          .getTotalIncomes(_startDate, _endDate, currency: currency);
      _totalExpensesFuture = _dashboardService
          .getTotalExpenses(_startDate, _endDate, currency: currency);
      _newDebtsFuture = _dashboardService
          .getNewDebtsInPeriod(_startDate, _endDate, currency: currency);

      _previousTotalIncomesFuture = _dashboardService
          .getTotalIncomes(prevStartDate, prevEndDate, currency: currency);
      _previousTotalExpensesFuture = _dashboardService
          .getTotalExpenses(prevStartDate, prevEndDate, currency: currency);
      _previousNewDebtsFuture = _dashboardService
          .getNewDebtsInPeriod(prevStartDate, prevEndDate, currency: currency);

      _recentTransactionsFuture =
          _dashboardService.getRecentTransactions(currency: currency);

      _incomeChartDataFuture = _dashboardService
          .getIncomeDataForChart(_startDate, _endDate, currency: currency);
      _expenseChartDataFuture = _dashboardService
          .getExpenseDataForChart(_startDate, _endDate, currency: currency);
      _expenseCategorySumsFuture = _dashboardService
          .getExpenseCategorySums(_startDate, _endDate, currency: currency);

      _pendingDebtsStream =
          _dashboardService.getPendingDebts(currency: currency);
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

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
        _fetchMetrics();
      });
    }
  }

  void _showMetricDetailsDialog(
      BuildContext context, Metric metric, bool isDarkMode) async {
    Widget content;
    String title = "Faahfaahin: ${metric.title}";

    switch (metric.title) {
      case "Dakhliga":
      case "Kharashka":
        final transactions = await _dashboardService.getRecentTransactions(
            currency: _selectedCurrency);
        content = _buildTransactionsList(transactions, isDarkMode,
            type: metric.title == "Dakhliga" ? "income" : "expense");
        break;
      case "Alaabta Yar":
        final lowStock = await _lowStockProductsStream.first;
        content = _buildLowStockList(lowStock, isDarkMode);
        break;
      case "Faa'iido":
        content = Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            "Faa'iidada waxaa lagu xisaabiyaa wadarta guud ee dakhliga oo laga jaray wadarta guud ee kharashka muddada la doortay.",
            style: GoogleFonts.poppins(fontSize: 16),
          ),
        );
        break;
      default:
        content = const Text("Macluumaad dheeri ah lama hayo.");
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
          title: Text(title,
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: double.maxFinite,
            child: content,
          ),
          actions: [
            TextButton(
              child: Text("Xidh",
                  style: GoogleFonts.poppins(color: const Color(0xFF0955BA))),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        );
      },
    );
  }

  Widget _buildTransactionsList(
      List<RecentTransaction> transactions, bool isDarkMode,
      {required String type}) {
    final filteredList =
        transactions.where((tx) => tx.type == type).take(5).toList();
    if (filteredList.isEmpty) {
      return Center(
          child: Text("Lama helin wax dhaqdhaqaaq ah.",
              style: GoogleFonts.poppins()));
    }

    return ListView.builder(
      shrinkWrap: true,
      itemCount: filteredList.length,
      itemBuilder: (context, index) {
        final tx = filteredList[index];
        final isIncome = tx.type == 'income';
        final color = isIncome ? Colors.green : Colors.red;
        final formattedAmount =
            "${isIncome ? '+' : '-'}${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(tx.amount)}";
        return ListTile(
          leading: Icon(
              isIncome ? Ionicons.arrow_up_circle : Ionicons.arrow_down_circle,
              color: color),
          title: Text(tx.title, style: GoogleFonts.poppins()),
          trailing: Text(
            formattedAmount,
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.bold, color: color),
          ),
        );
      },
    );
  }

  Widget _buildLowStockList(List<TopSellingProduct> products, bool isDarkMode) {
    if (products.isEmpty) {
      return Center(
          child: Text("Ma jirto alaab yar.", style: GoogleFonts.poppins()));
    }
    return ListView.builder(
      shrinkWrap: true,
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        return ListTile(
          leading: const Icon(Ionicons.cube_outline, color: Colors.orange),
          title: Text(product.name, style: GoogleFonts.poppins()),
          trailing: Text("${product.unitsSold} Xabo",
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    const mainColor = Color(0xFF0955BA);
    final headerColor = isDarkMode ? Colors.grey[900]! : mainColor;

    return StreamBuilder<StoreSettings>(
      stream: _settingsStream,
      builder: (context, settingsSnapshot) {
        if (settingsSnapshot.connectionState == ConnectionState.waiting &&
            !_dataInitialized) {
          return Scaffold(
            body: Center(child: CircularProgressIndicator(color: mainColor)),
          );
        }

        if (settingsSnapshot.hasError) {
          return Scaffold(
              body: Center(child: Text("Error loading store settings.")));
        }

        if (!settingsSnapshot.hasData && !_dataInitialized) {
          return Scaffold(
            body:
                Center(child: Text("Could not load settings. Please restart.")),
          );
        }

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
                _initializeDataStreams();
                _dataInitialized = true;
              });
            }
          });
        }

        return Scaffold(
          backgroundColor:
              isDarkMode ? const Color(0xFF121212) : const Color(0xFFF7F8FC),
          body: FadeTransition(
            opacity: _fadeAnimation,
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                    decoration: BoxDecoration(
                      color: headerColor,
                      borderRadius: const BorderRadius.only(
                        bottomRight: Radius.circular(40),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Wadarta Guud ee Hadhaaga",
                          style: GoogleFonts.poppins(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _LifetimeBalanceDisplay(
                          lifetimeIncomesFuture: _lifetimeIncomesFuture,
                          lifetimeExpensesFuture: _lifetimeExpensesFuture,
                          getCurrencyPrefix: _getCurrencyPrefix,
                          formatNumber: _formatNumber,
                          selectedCurrency: _selectedCurrency,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _SearchBar(storeId: _storeId),
                            ),
                            const SizedBox(width: 16),
                            if (_storeSettings.currencies.isNotEmpty)
                              CupertinoSlidingSegmentedControl<String>(
                                groupValue: _selectedCurrency,
                                backgroundColor: Colors.white24,
                                thumbColor: Colors.white,
                                onValueChanged: (value) {
                                  if (value != null) {
                                    setState(() {
                                      _selectedCurrency = value;
                                      _initializeDataStreams();
                                    });
                                  }
                                },
                                children: {
                                  for (var currency
                                      in _storeSettings.currencies)
                                    currency: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                      child: Text(
                                        currency,
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w600,
                                          color: _selectedCurrency == currency
                                              ? Colors.black
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _DateFilterBar(
                    selectedIndex: _selectedDateFilter,
                    mainColor: mainColor,
                    onSelect: (filter) {
                      if (filter == "Custom") {
                        _selectDateRange(context);
                      } else {
                        setState(() {
                          _selectedDateFilter = filter;
                          final now = DateTime.now();
                          if (filter == "Maanta") {
                            _startDate = now.copyWith(
                                hour: 0, minute: 0, second: 0, millisecond: 0);
                            _endDate = now.copyWith(
                                hour: 23,
                                minute: 59,
                                second: 59,
                                millisecond: 999);
                          } else if (filter == "Shalay") {
                            final yesterday =
                                now.subtract(const Duration(days: 1));
                            _startDate = yesterday.copyWith(
                                hour: 0, minute: 0, second: 0, millisecond: 0);
                            _endDate = yesterday.copyWith(
                                hour: 23,
                                minute: 59,
                                second: 59,
                                millisecond: 999);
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
                          _fetchMetrics();
                        });
                      }
                    },
                  ),
                  if (_dataInitialized)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionHeader(title: "Xaalada Bakhaarka"),
                          const SizedBox(height: 16),
                          FutureBuilder<List<double>>(
                            future: Future.wait(
                                [_totalIncomesFuture, _totalExpensesFuture]),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              } else if (snapshot.hasError) {
                                return Center(
                                    child: Text('Error: ${snapshot.error}'));
                              } else if (snapshot.hasData) {
                                final totalIncomes = snapshot.data![0];
                                final totalExpenses = snapshot.data![1];
                                final profit = totalIncomes - totalExpenses;

                                return StreamBuilder<List<TopSellingProduct>>(
                                  stream: _lowStockProductsStream,
                                  builder: (context, lowStockSnapshot) {
                                    final List<Metric> dynamicMetrics = [
                                      Metric(
                                        "Dakhliga",
                                        "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(totalIncomes)}",
                                        Ionicons.arrow_up_circle,
                                        Colors.green,
                                      ),
                                      Metric(
                                        "Kharashka",
                                        "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(totalExpenses)}",
                                        Ionicons.arrow_down_circle,
                                        Colors.red,
                                      ),
                                      Metric(
                                        "Faa'iido",
                                        "${_getCurrencyPrefix(_selectedCurrency)}${_formatNumber(profit)}",
                                        Ionicons.wallet_outline,
                                        profit >= 0 ? mainColor : Colors.red,
                                      ),
                                    ];

                                    if (lowStockSnapshot.connectionState ==
                                        ConnectionState.waiting) {
                                      return GridView.builder(
                                        gridDelegate:
                                            const SliverGridDelegateWithFixedCrossAxisCount(
                                                crossAxisCount: 2,
                                                crossAxisSpacing: 16,
                                                mainAxisSpacing: 16,
                                                childAspectRatio: 1.6),
                                        itemCount: 4,
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemBuilder: (context, index) =>
                                            Container(
                                                decoration: BoxDecoration(
                                                    color: Colors.grey
                                                        .withOpacity(0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20))),
                                      );
                                    } else {
                                      final lowStockCount =
                                          lowStockSnapshot.data?.length ?? 0;
                                      dynamicMetrics.add(
                                        Metric(
                                          "Alaabta Yar",
                                          "$lowStockCount Shay",
                                          Ionicons.cube_outline,
                                          Colors.orange,
                                        ),
                                      );

                                      return GridView.builder(
                                        gridDelegate:
                                            const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 2,
                                          crossAxisSpacing: 16,
                                          mainAxisSpacing: 16,
                                          childAspectRatio: 1.6,
                                        ),
                                        itemCount: dynamicMetrics.length,
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        itemBuilder: (context, index) =>
                                            GestureDetector(
                                          onTap: () => _showMetricDetailsDialog(
                                              context,
                                              dynamicMetrics[index],
                                              isDarkMode),
                                          child: _MetricCard(
                                              metric: dynamicMetrics[index]),
                                        ),
                                      );
                                    }
                                  },
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(title: "Is barbardhig"),
                          const SizedBox(height: 16),
                          FutureBuilder<List<double>>(
                            future: Future.wait([
                              _totalIncomesFuture,
                              _totalExpensesFuture,
                              _newDebtsFuture,
                              _previousTotalIncomesFuture,
                              _previousTotalExpensesFuture,
                              _previousNewDebtsFuture,
                            ]),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const SizedBox(
                                    height: 120,
                                    child: Center(
                                        child: CircularProgressIndicator()));
                              }
                              if (snapshot.hasError ||
                                  !snapshot.hasData ||
                                  snapshot.data!.length < 6) {
                                return const Center(
                                    child:
                                        Text("Xogta isbarbardhiga lama helin"));
                              }

                              final currentIncomes = snapshot.data![0];
                              final currentExpenses = snapshot.data![1];
                              final currentDebts = snapshot.data![2];
                              final previousIncomes = snapshot.data![3];
                              final previousExpenses = snapshot.data![4];
                              final previousDebts = snapshot.data![5];

                              final profitCurrent =
                                  currentIncomes - currentExpenses;
                              final profitPrevious =
                                  previousIncomes - previousExpenses;

                              return Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceAround,
                                    children: [
                                      Expanded(
                                        child: _ComparisonCircle(
                                          label: "Faa'iido",
                                          currentValue: profitCurrent,
                                          previousValue: profitPrevious,
                                          color: Colors.green,
                                          selectedCurrency: _selectedCurrency,
                                          formatNumber: _formatNumber,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _ComparisonCircle(
                                          label: "Iibka",
                                          currentValue: currentIncomes,
                                          previousValue: previousIncomes,
                                          color: Colors.amber,
                                          selectedCurrency: _selectedCurrency,
                                          formatNumber: _formatNumber,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _ComparisonCircle(
                                          label: "Dayn",
                                          currentValue: currentDebts,
                                          previousValue: previousDebts,
                                          color: Colors.cyan,
                                          selectedCurrency: _selectedCurrency,
                                          formatNumber: _formatNumber,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 24),
                                  _SectionHeader(title: "Warbixin & Digniino"),
                                  const SizedBox(height: 16),
                                  _SmartAlertsSection(
                                    currentIncomes: currentIncomes,
                                    previousIncomes: previousIncomes,
                                    currentExpenses: currentExpenses,
                                    previousExpenses: previousExpenses,
                                    selectedDateFilter: _selectedDateFilter,
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(title: "Analytics"),
                          const SizedBox(height: 16),
                          _AnalyticsCharts(
                            isDarkMode: isDarkMode,
                            mainColor: mainColor,
                            startDate: _startDate,
                            endDate: _endDate,
                            selectedCurrency: _selectedCurrency,
                            incomeDataFuture: _incomeChartDataFuture,
                            expenseDataFuture: _expenseChartDataFuture,
                            expenseCategorySumsFuture:
                                _expenseCategorySumsFuture,
                            formatNumber: _formatNumber,
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(title: "Hawlaha Degdega ah"),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 90,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: actions.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) =>
                                  _ActionCard(action: actions[index]),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(title: "Alaabta Ugu Iibsiga Badan"),
                          const SizedBox(height: 16),
                          StreamBuilder<List<TopSellingProduct>>(
                            stream: _topSellingProductsStream,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              } else if (snapshot.hasError) {
                                return Center(
                                    child: Text('Error: ${snapshot.error}'));
                              } else if (!snapshot.hasData ||
                                  snapshot.data!.isEmpty) {
                                return Center(
                                    child: Text(
                                        'No top selling products found.',
                                        style: GoogleFonts.poppins()));
                              }
                              return _TopProductsList(products: snapshot.data!);
                            },
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(title: "Deymaha Maqan"),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 120,
                            child: StreamBuilder<List<PendingDebt>>(
                              stream: _pendingDebtsStream,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return const Center(
                                      child: CircularProgressIndicator());
                                } else if (snapshot.hasError) {
                                  return Center(
                                      child: Text('Error: ${snapshot.error}'));
                                } else if (!snapshot.hasData ||
                                    snapshot.data!.isEmpty) {
                                  return Center(
                                      child: Text('No pending debts found.',
                                          style: GoogleFonts.poppins()));
                                }
                                return ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: snapshot.data!.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (context, index) => _DebtCard(
                                      debt: snapshot.data![index],
                                      index: index,
                                      selectedCurrency: _selectedCurrency,
                                      formatNumber: _formatNumber),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionHeader(
                              title: "Dhaqdhaqaaqyadii Ugu Dambeeyay"),
                          const SizedBox(height: 16),
                          FutureBuilder<List<RecentTransaction>>(
                            future: _recentTransactionsFuture,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              } else if (snapshot.hasError) {
                                return Center(
                                    child: Text('Error: ${snapshot.error}'));
                              } else if (!snapshot.hasData ||
                                  snapshot.data!.isEmpty) {
                                return Center(
                                    child: Text('No recent transactions found.',
                                        style: GoogleFonts.poppins()));
                              }
                              return _TransactionList(
                                  transactions: snapshot.data!,
                                  selectedCurrency: _selectedCurrency,
                                  formatNumber: _formatNumber);
                            },
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 100.0),
                      child: Center(
                          child: CircularProgressIndicator(color: mainColor)),
                    )
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// --- Helper Widgets ---

class _LifetimeBalanceDisplay extends StatefulWidget {
  final Future<double> lifetimeIncomesFuture;
  final Future<double> lifetimeExpensesFuture;
  final String Function(String) getCurrencyPrefix;
  final String Function(double) formatNumber;
  final String selectedCurrency;

  const _LifetimeBalanceDisplay({
    required this.lifetimeIncomesFuture,
    required this.lifetimeExpensesFuture,
    required this.getCurrencyPrefix,
    required this.formatNumber,
    required this.selectedCurrency,
  });

  @override
  State<_LifetimeBalanceDisplay> createState() =>
      _LifetimeBalanceDisplayState();
}

class _LifetimeBalanceDisplayState extends State<_LifetimeBalanceDisplay> {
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
    return FutureBuilder<List<double>>(
      future: Future.wait(
          [widget.lifetimeIncomesFuture, widget.lifetimeExpensesFuture]),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 48,
            child: Row(
              children: [
                SizedBox(
                  height: 38,
                  width: 38,
                  child: CircularProgressIndicator(
                      strokeWidth: 3, color: Colors.white),
                ),
              ],
            ),
          );
        } else if (snapshot.hasError) {
          return Text('Error', style: GoogleFonts.poppins(color: Colors.red));
        } else if (snapshot.hasData) {
          final lifetimeIncomes = snapshot.data![0];
          final lifetimeExpenses = snapshot.data![1];
          final lifetimeBalance = lifetimeIncomes - lifetimeExpenses;
          final formattedAmount =
              "${widget.getCurrencyPrefix(widget.selectedCurrency)}${widget.formatNumber(lifetimeBalance)}";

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
                  _isBalanceVisible
                      ? Ionicons.eye_outline
                      : Ionicons.eye_off_outline,
                  color: Colors.white70,
                ),
                onPressed: _toggleVisibility,
              ),
            ],
          );
        }
        return Text(
          "${widget.getCurrencyPrefix(widget.selectedCurrency)}${widget.formatNumber(0)}",
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.bold,
          ),
        );
      },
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
    return TextField(
      controller: _searchController,
      style: GoogleFonts.poppins(color: Colors.black),
      decoration: InputDecoration(
        hintText: "Baadh...",
        hintStyle: GoogleFonts.poppins(color: Colors.grey[400]),
        prefixIcon: const Icon(Ionicons.search, color: Colors.grey),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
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
  const _DateFilterBar(
      {required this.selectedIndex,
      required this.onSelect,
      required this.mainColor});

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
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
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
                  : Theme.of(context).textTheme.bodyLarge?.color,
              fontWeight: FontWeight.w600,
            ),
            selectedColor: mainColor,
            backgroundColor: Theme.of(context).cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            side: BorderSide.none,
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).textTheme.bodyLarge?.color,
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final Metric metric;
  const _MetricCard({required this.metric});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(0.15),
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
                  color: Theme.of(context).textTheme.bodyLarge?.color,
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
  const _ActionCard({required this.action});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => action.page),
        );
      },
      child: Container(
        width: 80,
        decoration: BoxDecoration(
          color: action.color.withOpacity(0.1), // BACKGROUND COLOR
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: action.color.withOpacity(0.3)), // Optional border
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, color: action.color, size: 30), // ICON
            const SizedBox(height: 8),
            Text(
              action.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComparisonCircle extends StatelessWidget {
  final String label;
  final double currentValue;
  final double previousValue;
  final Color color;
  final String selectedCurrency;
  final Function(double) formatNumber;

  const _ComparisonCircle({
    required this.label,
    required this.currentValue,
    required this.previousValue,
    required this.color,
    required this.selectedCurrency,
    required this.formatNumber,
  });

  @override
  Widget build(BuildContext context) {
    double percentageChange = 0;
    if (previousValue != 0) {
      percentageChange =
          ((currentValue - previousValue) / previousValue.abs()) * 100;
    } else if (currentValue > 0) {
      percentageChange = 100;
    }

    final isGrowth = percentageChange >= 0;
    final progress = (percentageChange.abs() / 100).clamp(0.0, 1.0);

    final formattedValue = selectedCurrency == 'USD'
        ? '\$${formatNumber(currentValue)}'
        : '${selectedCurrency} ${formatNumber(currentValue)}';

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            width: 70,
            height: 70,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  backgroundColor: color.withOpacity(0.2),
                  color: color,
                ),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isGrowth ? Ionicons.arrow_up : Ionicons.arrow_down,
                        color: isGrowth ? Colors.green : Colors.red,
                        size: 16,
                      ),
                      Text(
                        '${percentageChange.toStringAsFixed(0)}%',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            formattedValue,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsCharts extends StatefulWidget {
  final bool isDarkMode;
  final Color mainColor;
  final DateTime startDate;
  final DateTime endDate;
  final String selectedCurrency;
  final Future<Map<DateTime, double>> incomeDataFuture;
  final Future<Map<DateTime, double>> expenseDataFuture;
  final Future<Map<String, double>> expenseCategorySumsFuture;
  final Function(double) formatNumber;

  const _AnalyticsCharts({
    required this.isDarkMode,
    required this.mainColor,
    required this.startDate,
    required this.endDate,
    required this.selectedCurrency,
    required this.incomeDataFuture,
    required this.expenseDataFuture,
    required this.expenseCategorySumsFuture,
    required this.formatNumber,
  });

  @override
  State<_AnalyticsCharts> createState() => _AnalyticsChartsState();
}

class _AnalyticsChartsState extends State<_AnalyticsCharts> {
  LineChartBarData _makeLineData(Color color, Map<DateTime, double> data) {
    List<FlSpot> spots = data.entries
        .map((entry) =>
            FlSpot(entry.key.millisecondsSinceEpoch.toDouble(), entry.value))
        .toList()
      ..sort((a, b) => a.x.compareTo(b.x));

    if (spots.length == 1) {
      spots.add(spots.first);
    }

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
    final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    final duration = widget.endDate.difference(widget.startDate).inDays;
    String titleText;
    if (duration <= 2) {
      titleText = DateFormat.jm().format(date);
    } else if (duration <= 31) {
      titleText = DateFormat('dd MMM').format(date);
    } else {
      titleText = DateFormat('MMM yy').format(date);
    }

    return SideTitleWidget(
      axisSide: meta.axisSide,
      space: 10,
      child: Text(
        titleText,
        style: GoogleFonts.poppins(color: Colors.grey, fontSize: 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          shadowColor: Colors.black.withOpacity(0.1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Dakhliga vs Kharashka",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: FutureBuilder<List<Map<DateTime, double>>>(
                    future: Future.wait(
                        [widget.incomeDataFuture, widget.expenseDataFuture]),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.poppins(color: Colors.red)));
                      } else if (!snapshot.hasData ||
                          (snapshot.data![0].isEmpty &&
                              snapshot.data![1].isEmpty)) {
                        return Center(
                          child: Text("Xog shaxan lama helin.",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, color: Colors.grey)),
                        );
                      }

                      final incomeData = snapshot.data![0];
                      final expenseData = snapshot.data![1];

                      return LineChart(
                        LineChartData(
                          gridData: FlGridData(show: false),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: _bottomTitles,
                                reservedSize: 30,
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
                            _makeLineData(Colors.green.shade400, incomeData),
                            _makeLineData(Colors.red.shade400, expenseData),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          shadowColor: Colors.black.withOpacity(0.1),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Faahfaahinta Kharashka",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: FutureBuilder<Map<String, double>>(
                    future: widget.expenseCategorySumsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.poppins(color: Colors.red)));
                      } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return Center(
                          child: Text("Xog kharash lama helin.",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, color: Colors.grey)),
                        );
                      }
                      final categorySums = snapshot.data!;
                      final barGroups = categorySums.entries
                          .toList()
                          .asMap()
                          .entries
                          .map((entry) {
                        int index = entry.key;
                        MapEntry<String, double> data = entry.value;
                        return BarChartGroupData(
                          x: index,
                          barRods: [
                            BarChartRodData(
                              toY: data.value,
                              gradient: LinearGradient(
                                colors: [
                                  widget.mainColor.withOpacity(0.8),
                                  widget.mainColor
                                ],
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                              ),
                              width: 16,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(4),
                                topRight: Radius.circular(4),
                              ),
                            ),
                          ],
                        );
                      }).toList();

                      return BarChart(BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        barGroups: barGroups,
                        gridData: FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          leftTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          topTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          rightTitles: AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                final text =
                                    categorySums.keys.elementAt(value.toInt());
                                return SideTitleWidget(
                                  axisSide: meta.axisSide,
                                  space: 4,
                                  child: Text(text,
                                      style: GoogleFonts.poppins(fontSize: 10)),
                                );
                              },
                              reservedSize: 20,
                            ),
                          ),
                        ),
                      ));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TopProductsList extends StatelessWidget {
  final List<TopSellingProduct> products;
  const _TopProductsList({required this.products});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: products
            .map((product) => ListTile(
                  leading:
                      const CircleAvatar(child: Icon(Ionicons.cube_outline)),
                  title: Text(product.name,
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                  trailing: Text("${product.unitsSold} Xabo",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600, fontSize: 16)),
                ))
            .toList(),
      ),
    );
  }
}

class _DebtCard extends StatelessWidget {
  final PendingDebt debt;
  final int index;
  final String selectedCurrency;
  final Function(double) formatNumber;

  const _DebtCard(
      {required this.debt,
      required this.index,
      required this.selectedCurrency,
      required this.formatNumber});

  @override
  Widget build(BuildContext context) {
    final colors = [Colors.red, Colors.orange, Colors.blue, Colors.teal];
    final cardColor = colors[index % colors.length];

    final formattedAmount = selectedCurrency == 'USD'
        ? "\$${formatNumber(debt.amount)}"
        : "$selectedCurrency ${formatNumber(debt.amount)}";

    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  debt.name,
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  debt.phone,
                  style: GoogleFonts.poppins(
                      color: Theme.of(context).textTheme.bodySmall?.color,
                      fontSize: 14),
                ),
                const SizedBox(height: 8),
                Text(
                  formattedAmount,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: cardColor,
                    fontSize: 20,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Ionicons.call_outline, color: cardColor),
            onPressed: () async {
              final Uri launchUri = Uri(scheme: 'tel', path: debt.phone);
              if (await canLaunchUrl(launchUri)) {
                await launchUrl(launchUri);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Could not launch phone dialer.')),
                );
              }
            },
            tooltip: "Wac ${debt.name}",
          ),
        ],
      ),
    );
  }
}

class _TransactionList extends StatelessWidget {
  final List<RecentTransaction> transactions;
  final String selectedCurrency;
  final Function(double) formatNumber;

  const _TransactionList(
      {required this.transactions,
      required this.selectedCurrency,
      required this.formatNumber});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: transactions.map((tx) {
          final isIncome = tx.type == 'income';
          final color = isIncome ? Colors.green : Colors.red;
          final formattedAmount =
              "${isIncome ? '+' : '-'}${selectedCurrency == 'USD' ? '\$' : '$selectedCurrency '}${formatNumber(tx.amount)}";
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withOpacity(0.1),
              child: Icon(isIncome ? Ionicons.arrow_up : Ionicons.arrow_down,
                  color: color),
            ),
            title: Text(tx.title,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
            subtitle: Text(tx.category, style: GoogleFonts.poppins()),
            trailing: Text(
              formattedAmount,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                color: color,
                fontSize: 16,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SmartAlertsSection extends StatelessWidget {
  final double currentIncomes;
  final double previousIncomes;
  final double currentExpenses;
  final double previousExpenses;
  final String selectedDateFilter;

  const _SmartAlertsSection({
    required this.currentIncomes,
    required this.previousIncomes,
    required this.currentExpenses,
    required this.previousExpenses,
    required this.selectedDateFilter,
  });

  String _getPeriodName() {
    switch (selectedDateFilter) {
      case "Maanta":
        return "shalay";
      case "Toddobaadkan":
        return "toddobaadkii hore";
      case "Bishan":
        return "bishii hore";
      case "Sanadkan":
        return "sanadkii hore";
      default:
        return "muddadii hore";
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> alerts = [];
    final periodName = _getPeriodName();

    if (previousIncomes > 0) {
      final incomeChange =
          ((currentIncomes - previousIncomes) / previousIncomes) * 100;
      if (incomeChange < -10) {
        alerts.add(_AlertCard(
          icon: Ionicons.trending_down,
          color: Colors.orange.shade700,
          message:
              "Dakhligaagu wuxuu hoos u dhacay ${incomeChange.abs().toStringAsFixed(0)}% marka loo eego $periodName.",
        ));
      } else if (incomeChange > 20) {
        alerts.add(_AlertCard(
          icon: Ionicons.rocket_outline,
          color: Colors.green.shade600,
          message:
              "Hambalyo! Dakhligaagu wuxuu kordhay ${incomeChange.toStringAsFixed(0)}% marka loo eego $periodName.",
        ));
      }
    }

    if (previousExpenses > 0) {
      final expenseChange =
          ((currentExpenses - previousExpenses) / previousExpenses) * 100;
      if (expenseChange > 25) {
        alerts.add(_AlertCard(
          icon: Ionicons.alert_circle_outline,
          color: Colors.red.shade600,
          message:
              "Digniin! Kharashkaagu wuxuu kordhay ${expenseChange.toStringAsFixed(0)}% marka loo eego $periodName.",
        ));
      }
    }

    if (currentIncomes > 0 && currentExpenses > currentIncomes) {
      alerts.add(_AlertCard(
        icon: Ionicons.warning_outline,
        color: Colors.red.shade800,
        message:
            "Khasaarahaagu wuu ka badan yahay dakhligaaga muddadan. Fadlan dib u eeg kharashyadaada.",
      ));
    }

    if (alerts.isEmpty) {
      return _AlertCard(
        icon: Ionicons.checkmark_circle_outline,
        color: Colors.teal,
        message: "Wax walba si caadi ah ayey u socdaan. Shaqo wanaagsan!",
      );
    }

    return Column(children: alerts);
  }
}

class _AlertCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String message;

  const _AlertCard(
      {required this.icon, required this.color, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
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
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
