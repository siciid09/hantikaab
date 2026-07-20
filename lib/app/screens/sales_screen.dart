// File: lib/app/screens/sales_screen.dart

import 'dart:async';
// Hantikaab Imports
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED THIS TO FIX THE ERROR
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'dart:typed_data';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

// Hantikaab Imports
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/services/pdf/pdf_templates.dart';
import 'package:hantikaab/app/widgets/api_error_widget.dart';
import 'package:hantikaab/helpers/localization_helper.dart';

// =========================================================================
// == DATA MODELS (UI-Specific)
// =========================================================================

class SalesMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isAlert;
  SalesMetric(this.title, this.value, this.icon, this.color,
      {this.isAlert = false});
}

class AlertItem {
  final String message;
  final IconData icon;
  final Color color;
  AlertItem(this.message, this.icon, this.color);
}

// =========================================================================
// == MAIN SALES SCREEN WIDGET
// =========================================================================

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen>
    with SingleTickerProviderStateMixin {
  String _selectedDateFilter = "Maanta";
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  late ApiService _apiService;
  late Future<SalesPageData> _pageDataFuture;
  late Stream<StoreSettings> _settingsStream;

  DateTime _startDate =
      DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
  DateTime _endDate = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);

  StoreSettings _storeSettings = StoreSettings();
  LocalizationHelper _localizationHelper =
      LocalizationHelper('so'); // Default to Somali

  final TextEditingController _salesSearchController = TextEditingController();
  String _salesSortBy = 'Ugu dambeeyay'; // Latest
  int _salesCurrentPage = 1;

  String _selectedCurrency = 'USD';
  bool _dataInitialized = false;
  Map<String, dynamic> _storeDetails = {};
  String _currentBranchId = ''; // 🔥 ADDED: Track active location

  pw.ImageProvider? _cachedLogo;
  bool _hasAttemptedLogoLoad = false;

  String _formatNumber(double amount, String currency) {
    final formatPattern = currency == 'USD' ? '#,##0.00' : '#,##0';
    final formatter = NumberFormat(formatPattern, 'en_US');
    return formatter.format(amount);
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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apiService = Provider.of<ApiService>(context, listen: false);

    // 🔥 ISOLATED HISTORY: Listen to active branch!
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (!_dataInitialized) {
      _currentBranchId = activeBranchId;
      _settingsStream = _apiService.getSettingsStream();
      _fetchStoreDetails();
      _setInitialDateFilter();
      _fetchData();
      _dataInitialized = true;
    } else if (_currentBranchId != activeBranchId) {
      // Refresh instantly if Admin switches locations
      _currentBranchId = activeBranchId;
      _handleRefresh();
    }
  }

  Future<void> _fetchStoreDetails() async {
    try {
      _storeDetails = await _apiService.getStoreDetails();
    } catch (_) {}
  }

  Future<void> _loadLogoCache(String? url) async {
    if (url == null || url.isEmpty || _hasAttemptedLogoLoad) return;
    _hasAttemptedLogoLoad = true;
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            _cachedLogo = pw.MemoryImage(response.bodyBytes);
          });
        }
      }
    } catch (e) {
      debugPrint("Failed to preload logo: $e");
    }
  }

  void _fetchData() {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final userRole = authProvider.user?.role ?? 'user';
    final userId = authProvider.userId;

    String? filterUserId;
    if (userRole != 'admin') {
      filterUserId = userId;
    }

    setState(() {
      _pageDataFuture = _apiService.getSalesPageData(
        currency: _selectedCurrency,
        startDate: _startDate,
        endDate: _endDate,
        page: _salesCurrentPage,
        status: 'all',
        searchQuery: _salesSearchController.text.trim(),
        view: 'dashboard',
        userId: filterUserId,
        branchId: _currentBranchId, // 🔥 ISOLATED HISTORY
      );
    });
  }

  Future<void> _handleRefresh() async {
    _fetchData();
    await Future.delayed(const Duration(milliseconds: 500));
  }

  void _setInitialDateFilter() {
    _startDate =
        DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
    _endDate = DateTime.now()
        .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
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
              primary: Colors.indigo,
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
        _startDate = picked.start;
        _endDate = picked.end
            .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
        _salesCurrentPage = 1;
        _fetchData();
      });
    }
  }

  void _nextSalesPage(PaginationData pagination) {
    if (!pagination.hasMore) return;
    setState(() {
      _salesCurrentPage++;
    });
    _fetchData();
  }

  void _previousSalesPage() {
    if (_salesCurrentPage == 1) return;
    setState(() {
      _salesCurrentPage--;
    });
    _fetchData();
  }

  void _onSalesSearchChanged(String query) {
    setState(() {
      _salesCurrentPage = 1;
    });
    _fetchData();
  }

  void _onSalesSortChanged(String? newSort) {
    if (newSort != null && newSort != _salesSortBy) {
      setState(() {
        _salesSortBy = newSort;
        _salesCurrentPage = 1;
      });
      _fetchData();
    }
  }

  bool _canManage(Sale sale) {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final user = authProvider.user;

    if (user == null) return false;
    if (user.role == 'admin') return true;
    if (sale.uid == user.uid) return true;

    return false;
  }

  @override
  void dispose() {
    _animationController.dispose();
    _salesSearchController.dispose();
    super.dispose();
  }

  // ===========================================================================
  // HEADER ACTIONS & REPORTS
  // ===========================================================================

  void _openReportDialog() {
    showDialog(
      context: context,
      builder: (context) => _ReportFilterDialog(
        currencies: _storeSettings.currencies,
        initialCurrency: _selectedCurrency,
        onGenerate: (startDate, endDate, status, currency) {
          Navigator.pop(context);
          _generateAndShowPdf(startDate, endDate, status, currency);
        },
      ),
    );
  }

  Future<void> _generateAndShowPdf(
      DateTime start, DateTime end, String status, String currency) async {
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (c) => const Center(child: CircularProgressIndicator()));

    try {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

      final data = await _apiService.getSalesPageData(
        currency: currency,
        startDate: start,
        endDate: end,
        page: 1,
        status: status,
        view: 'list',
        branchId: _currentBranchId, // 🔥 ISOLATED PDF
      );

      final List<Map<String, dynamic>> reportData = data.salesList.map((d) {
        return {
          'clientName': d.customerName,
          'clientPhone': d.customerPhone,
          'status': d.status,
          'amountDue': d.totalAmount,
          'currency': currency,
        };
      }).toList();

      final Map<String, dynamic> storeInfo =
          Map<String, dynamic>.from(_storeDetails);
      if (storeInfo['storeName'] == null)
        storeInfo['storeName'] = authProvider.user?.name ?? "My Store";
      if (_storeSettings.logoUrl != null)
        storeInfo['logoUrl'] = _storeSettings.logoUrl;

      final Uint8List pdfBytes = await PdfTemplates.generateDebtsReport(
        debts: reportData,
        store: storeInfo,
        planId: authProvider.subscriptionPlanId ?? 'trial',
        templatePreference: _storeSettings.invoiceTemplate,
        title: "Sales Report",
      );

      Navigator.pop(context);

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: 'Sales_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Report Error: $e")));
    }
  }

  void _openBulkDeleteScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BulkDeleteScreen(
          apiService: _apiService,
          currency: _selectedCurrency,
          branchId: _currentBranchId, // 🔥 ADDED
          onDeleted: () {
            _handleRefresh();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryBlue = const Color(0xFF0b65dd);
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return StreamBuilder<StoreSettings>(
      stream: _settingsStream,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final newSettings = snapshot.data!;
          if (!_hasAttemptedLogoLoad && newSettings.logoUrl != null) {
            _loadLogoCache(newSettings.logoUrl);
          }
          bool currencyChanged = newSettings.currencies.join(',') !=
              _storeSettings.currencies.join(',');

          if (!_dataInitialized || currencyChanged) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _storeSettings = newSettings;
                  if (!newSettings.currencies.contains(_selectedCurrency)) {
                    _selectedCurrency = newSettings.currencies.isNotEmpty
                        ? newSettings.currencies.first
                        : 'USD';
                  }
                  _localizationHelper =
                      LocalizationHelper(newSettings.language);
                  _dataInitialized = true;
                  if (currencyChanged) _fetchData();
                });
              }
            });
          }
        }

        final showSkeleton = !_dataInitialized || !snapshot.hasData;

        return Scaffold(
          backgroundColor:
              isDarkMode ? const Color(0xFF0A0A0A) : const Color(0xFFF7F8FC),
          body: FadeTransition(
            opacity: _fadeAnimation,
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    // =========================================================
                    // 1. SCROLLABLE HEADER
                    // =========================================================
                    _buildHeader(primaryBlue, isDarkMode),

                    // =========================================================
                    // 2. BODY CONTENT OR SKELETON
                    // =========================================================
                    if (showSkeleton)
                      _buildSkeletonView(isDarkMode)
                    else
                      FutureBuilder<SalesPageData>(
                        // 🔥 FIX: Forces UI to wipe old data on branch switch
                        key: ValueKey(_currentBranchId),
                        future: _pageDataFuture,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return _buildSkeletonView(isDarkMode);
                          }
                          if (snapshot.hasError) {
                            return SizedBox(
                              height: 400,
                              child: Center(
                                child: ApiErrorWidget(
                                  error: snapshot.error!,
                                  onRetry: _fetchData,
                                ),
                              ),
                            );
                          }
                          if (!snapshot.hasData) {
                            return const SizedBox(
                                height: 200,
                                child: Center(
                                    child: Text("Wax xog ah lama helin.")));
                          }

                          final pageData = snapshot.data!;
                          final kpis = pageData.kpis;
                          final charts = pageData.charts;
                          final salesList = pageData.salesList;
                          final pagination = pageData.pagination;

                          return Column(
                            children: [
                              // --- MODERN DATE FILTER ---
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: _DateFilterBar(
                                  selectedIndex: _selectedDateFilter,
                                  onSelect: (filter) {
                                    if (filter == "Doorasho") {
                                      _selectDateRange(context);
                                    } else {
                                      setState(() {
                                        _selectedDateFilter = filter;
                                        final now = DateTime.now();
                                        if (filter == "Maanta") {
                                          _startDate = now.copyWith(
                                              hour: 0, minute: 0, second: 0);
                                          _endDate = now.copyWith(
                                              hour: 23, minute: 59, second: 59);
                                        } else if (filter == "Shalay") {
                                          _startDate = now
                                              .subtract(const Duration(days: 1))
                                              .copyWith(
                                                  hour: 0,
                                                  minute: 0,
                                                  second: 0);
                                          _endDate = _startDate.copyWith(
                                              hour: 23, minute: 59, second: 59);
                                        } else if (filter == "Toddobaadkan") {
                                          _startDate = now
                                              .subtract(Duration(
                                                  days: now.weekday - 1))
                                              .copyWith(
                                                  hour: 0,
                                                  minute: 0,
                                                  second: 0);
                                          _endDate = now.copyWith(
                                              hour: 23, minute: 59, second: 59);
                                        } else if (filter == "Bishan") {
                                          _startDate =
                                              DateTime(now.year, now.month, 1);
                                          _endDate = now.copyWith(
                                              hour: 23, minute: 59, second: 59);
                                        } else if (filter == "Sanadkan") {
                                          _startDate = DateTime(now.year, 1, 1);
                                          _endDate = now.copyWith(
                                              hour: 23, minute: 59, second: 59);
                                        }
                                        _salesCurrentPage = 1;
                                        _fetchData();
                                      });
                                    }
                                  },
                                ),
                              ),

                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SectionHeader(title: "Warbixinta Guud"),
                                    const SizedBox(height: 16),
                                    // --- 2x2 GRID METRICS ---
                                    _build2x2MetricsGrid(
                                        totalSales: kpis.totalSales,
                                        numTransactions: kpis.totalTransactions,
                                        totalDebt: kpis.totalDebts,
                                        salesList:
                                            salesList), // 🔥 Pass list to auto-calculate profit

                                    const SizedBox(height: 24),
                                    _SectionHeader(title: "Falanqaynta Iibka"),
                                    const SizedBox(height: 16),
                                    _SalesAnalyticsCharts(
                                      salesOverTime: charts.salesTrend,
                                      salesByPaymentMethod:
                                          charts.paymentBreakdown,
                                      isDarkMode: isDarkMode,
                                      startDate: _startDate,
                                      endDate: _endDate,
                                    ),
                                    const SizedBox(height: 24),
                                    _SectionHeader(
                                        title: "Digniino & Feejignaan"),
                                    const SizedBox(height: 16),
                                    _buildSmartAlerts(
                                        kpis.totalSales,
                                        kpis.totalTransactions,
                                        kpis.totalDebts),
                                    const SizedBox(height: 24),
                                    _PaginatedSalesSection(
                                      salesList: salesList,
                                      pagination: pagination,
                                      localizationHelper: _localizationHelper,
                                      canManage: _canManage,
                                      onDelete: (saleId) =>
                                          _confirmVoid(saleId),
                                      onRefund: (sale) => _handleRefund(sale),
                                      onPrint: (sale) => _printInvoice(sale),
                                      onEdit: (sale) => _editSale(sale),
                                      onView: (sale) => _viewSale(sale),
                                      onNextPage: () =>
                                          _nextSalesPage(pagination),
                                      onPrevPage: _previousSalesPage,
                                    ),
                                    const SizedBox(
                                        height: 50), // Bottom padding
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // UI HELPERS (Header)
  // ===========================================================================

  Widget _buildHeader(Color primaryBlue, bool isDarkMode) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 50, 16, 20),
      decoration: BoxDecoration(
        color: isDarkMode ? Colors.black26 : primaryBlue,
        borderRadius: const BorderRadius.only(bottomRight: Radius.circular(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Boga Iibka", // "Sales Page" in Somali
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold)),
              Row(
                children: [
                  IconButton(
                      icon: const Icon(Ionicons.document_text_outline,
                          color: Colors.white),
                      onPressed: _openReportDialog,
                      tooltip: "Report"),
                  IconButton(
                      icon: const Icon(Ionicons.trash_outline,
                          color: Colors.white),
                      onPressed: _openBulkDeleteScreen,
                      tooltip: "Bulk Delete (Void)"),
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle),
                    child: IconButton(
                      icon: const Icon(Ionicons.add, color: Colors.white),
                      onPressed: () {
                        Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) => const AddSalePage()))
                            .then((_) {
                          _handleRefresh();
                        });
                      },
                    ),
                  ),
                ],
              )
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _salesSearchController,
                  onSubmitted: _onSalesSearchChanged,
                  decoration: InputDecoration(
                    hintText: "Raadi iib...", // Search hint in Somali
                    hintStyle: GoogleFonts.poppins(color: Colors.white70),
                    prefixIcon:
                        const Icon(Ionicons.search, color: Colors.white70),
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.2),
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: BorderSide.none),
                  ),
                  style: GoogleFonts.poppins(color: Colors.white),
                ),
              ),
              const SizedBox(width: 10),
              if (_storeSettings.currencies.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedCurrency,
                      icon: const Icon(Ionicons.chevron_down,
                          size: 18, color: Colors.white),
                      dropdownColor: Colors.grey[800],
                      items: _storeSettings.currencies.map((String currency) {
                        return DropdownMenuItem<String>(
                          value: currency,
                          child: Text(currency,
                              style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedCurrency = val;
                            _salesCurrentPage = 1;
                          });
                          _fetchData();
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MODERN SKELETON LOADING
  // ===========================================================================

  Widget _buildSkeletonView(bool isDarkMode) {
    final baseColor = isDarkMode ? Colors.grey[800]! : Colors.grey[300]!;
    final highlightColor = isDarkMode ? Colors.grey[700]! : Colors.grey[100]!;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Filter Bar Skeleton
          _buildSkeletonBox(
              height: 40, width: double.infinity, color: baseColor),
          const SizedBox(height: 16),
          // Section Title
          _buildSkeletonBox(height: 24, width: 150, color: baseColor),
          const SizedBox(height: 16),
          // 2x2 Grid Skeleton - MATCHES NEW THICK CARDS
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.45,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: List.generate(
                4,
                (index) => Container(
                      decoration: BoxDecoration(
                          color: baseColor.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(20)),
                    )),
          ),
          const SizedBox(height: 24),
          // Chart Skeleton
          _buildSkeletonBox(
              height: 200, width: double.infinity, color: baseColor),
          const SizedBox(height: 24),
          // List Skeleton
          _buildSkeletonBox(height: 24, width: 150, color: baseColor),
          const SizedBox(height: 16),
          _buildSkeletonBox(
              height: 80, width: double.infinity, color: baseColor),
          const SizedBox(height: 12),
          _buildSkeletonBox(
              height: 80, width: double.infinity, color: baseColor),
          const SizedBox(height: 12),
          _buildSkeletonBox(
              height: 80, width: double.infinity, color: baseColor),
        ],
      ),
    );
  }

  Widget _buildSkeletonBox(
      {required double height, required double width, required Color color}) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: color.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  // ===========================================================================
  // 4 CARDS 2x2 GRID LOGIC (THICK BG COLORS + SOMALI)
  // ===========================================================================
  Widget _build2x2MetricsGrid({
    required double totalSales,
    required int numTransactions,
    required double totalDebt,
    required List<Sale> salesList,
  }) {
    // 🔥 LOW-COST PROFIT CALCULATION: Calculate instantly on the frontend
    // 🔥 FIX: Calculate Profit and check for missing costs
    bool hasMissingCosts = false;
    double totalProfit = salesList.fold(0.0, (sum, sale) {
      double saleCost = sale.items.fold(0.0, (iSum, item) {
        try {
          double cost = item.costPrice ?? 0.0;
          if (cost <= 0.0) hasMissingCosts = true;
          return iSum + (cost * item.quantity);
        } catch (e) {
          hasMissingCosts = true;
          return iSum;
        }
      });
      return sum + (sale.totalAmount - saleCost);
    });

    final metrics = [
      SalesMetric(
        "Wadarta Iibka", // Total Sales
        "$_selectedCurrency ${_formatNumber(totalSales, _selectedCurrency)}",
        Ionicons.cash_outline,
        const Color(0xFF4CAF50), // Green
      ),
      SalesMetric(
        "Macaashka (Profit)",
        // 🔥 Show warning if costs are missing!
        hasMissingCosts
            ? "Costs Missing"
            : "$_selectedCurrency ${_formatNumber(totalProfit, _selectedCurrency)}",
        Ionicons.trending_up_outline,
        hasMissingCosts ? Colors.orange : const Color(0xFF0b65dd),
      ),
      SalesMetric(
        "Tirada Iibka", // Transactions
        "$numTransactions",
        Ionicons.receipt_outline,
        const Color(0xFF9C27B0), // Purple
      ),
      SalesMetric(
        "Wadarta Deynta", // Debts
        "$_selectedCurrency ${_formatNumber(totalDebt, _selectedCurrency)}",
        Ionicons.warning_outline,
        const Color(0xFFFF9800), // Orange
        isAlert: totalDebt > 0,
      ),
    ];
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.45,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: metrics.map((m) => _ModernMetricCard2x2(metric: m)).toList(),
    );
  }

  Widget _buildSmartAlerts(
      double totalSales, int numTransactions, double debtSales) {
    final alerts = <AlertItem>[];
    final currencySymbol = _selectedCurrency;
    final highSalesThreshold = _selectedCurrency == 'USD' ? 5000 : 4250000;
    final lowSalesThreshold = _selectedCurrency == 'USD' ? 100 : 85000;

    if (totalSales > highSalesThreshold) {
      alerts.add(AlertItem(
          "Hambalyo! Iibkaagu wuxuu dhaafay $currencySymbol${_formatNumber(totalSales, _selectedCurrency)}.",
          Ionicons.trophy_outline,
          Colors.amber.shade700));
    }
    if (numTransactions > 20) {
      alerts.add(AlertItem(
          "Maalin mashquul badan! Waxaad samaysay $numTransactions iib.",
          Ionicons.rocket_outline,
          Colors.green));
    }

    if (numTransactions > 0 && (debtSales / numTransactions) > 0.5) {
      alerts.add(AlertItem("Digniin! In ka badan 50% iibkaagu waa deyn.",
          Ionicons.alert_circle_outline, Colors.orange.shade800));
    }
    if (numTransactions > 5 && totalSales < lowSalesThreshold) {
      alerts.add(AlertItem(
          "Iibkaagu wuu hooseeyaa inkastoo macaamiil ay yimaadeen.",
          Ionicons.trending_down,
          Colors.red));
    }

    if (alerts.isEmpty) {
      if (numTransactions > 0) {
        alerts.add(AlertItem(
            "Iibku si caadi ah ayuu u socdaa. Sii wad shaqada wanaagsan!",
            Ionicons.checkmark_circle_outline,
            Colors.teal));
      } else {
        alerts.add(AlertItem(
            "Weli wax iib ah ma jiro muddadan. Ku dhiiri geli macaamiisha!",
            Ionicons.information_circle_outline,
            Colors.blueGrey));
      }
    }

    return Column(
      children: alerts.map((alert) => _AlertCard(alert: alert)).toList(),
    );
  }

  // --- ACTIONS ---

  Future<void> _confirmVoid(String saleId) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_localizationHelper.translate('confirm_delete')),
        content: const Text("Ma hubtaa inaad tirtirto/buriso iibkan?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_localizationHelper.translate('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Haa, Buri", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      try {
        await _apiService.voidSale(saleId);
        _fetchData();
      } on ApiException catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: ${e.message}'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _handleRefund(Sale sale) async {
    // Open the Custom Return Dialog instead of a simple confirm
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReturnSaleDialog(
        sale: sale,
        settings: _storeSettings, // Pass your store settings here
        apiService: _apiService,
      ),
    );

    // If the dialog returned true (success), refresh the data
    if (result == true) {
      _fetchData();
    }
  }

  Future<void> _editSale(Sale sale) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditSalePage(sale: sale, apiService: _apiService),
      ),
    );
    if (result == true) {
      _fetchData();
    }
  }

  void _viewSale(Sale sale) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ViewSaleDetailsPage(
          sale: sale,
          localizationHelper: _localizationHelper,
          onPrint: () => _printInvoice(sale),
        ),
      ),
    );
  }

  Future<void> _printInvoice(Sale sale) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeDetails = await _apiService.getStoreDetails();

      final Map<String, dynamic> saleDataMap = {
        'invoiceId': sale.id.substring(0, 8).toUpperCase(),
        'createdAt': sale.createdAt.toDate().toIso8601String(),
        'customerName': sale.customerName,
        'customerPhone': sale.customerPhone,
        'customerAddress': '',
        'invoiceCurrency': sale.currency,
        'totalAmount': sale.totalAmount,
        'totalPaid': sale.amountPaid,
        'debtAmount': sale.debtAmount,
        'items': sale.items
            .map((item) => {
                  'productName': item.productName,
                  'quantity': item.quantity,
                  'pricePerUnit': item.pricePerUnit,
                  'subtotal': item.itemTotal,
                })
            .toList(),
      };

      final Map<String, dynamic> pdfStoreData =
          Map<String, dynamic>.from(storeDetails);
      if (_storeSettings.logoUrl != null) {
        pdfStoreData['logoUrl'] = _storeSettings.logoUrl;
      }

      final Uint8List pdfBytes = await PdfTemplates.generateInvoice(
        saleData: saleDataMap,
        store: pdfStoreData,
        planId: authProvider.subscriptionPlanId ?? 'trial',
        templatePreference: _storeSettings.invoiceTemplate,
        preloadedLogo: _cachedLogo,
      );

      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error generating PDF: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }
}

// =========================================================================
// == REUSABLE WIDGETS
// =========================================================================

class _ModernMetricCard2x2 extends StatelessWidget {
  final SalesMetric metric;
  const _ModernMetricCard2x2({required this.metric});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Soft background for the card itself
    final cardBgColor = metric.color.withOpacity(isDark ? 0.15 : 0.1);
    final textColor = isDark ? Colors.white : Colors.black87;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // THICK BG ICON STYLING
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: metric.color, // Solid, thick color
                  borderRadius:
                      BorderRadius.circular(12), // Rounded square look
                  boxShadow: [
                    BoxShadow(
                      color: metric.color.withOpacity(0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: Icon(metric.icon,
                    color: Colors.white, size: 20), // White icon
              ),
              if (metric.isAlert)
                const Icon(Ionicons.alert_circle, color: Colors.red, size: 18)
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(metric.value,
                  style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(metric.title,
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: textColor.withOpacity(0.7),
                      fontWeight: FontWeight.w500)),
            ],
          )
        ],
      ),
    );
  }
}

class _DateFilterBar extends StatelessWidget {
  final String selectedIndex;
  final ValueChanged<String> onSelect;
  const _DateFilterBar({required this.selectedIndex, required this.onSelect});
  @override
  Widget build(BuildContext context) {
    final filters = [
      "Maanta",
      "Shalay",
      "Toddobaadkan",
      "Bishan",
      "Sanadkan",
      "Doorasho"
    ];
    // Modern "Pill" styled filter bar
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = selectedIndex == filter;
          return InkWell(
            onTap: () => onSelect(filter),
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF0b65dd)
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: isSelected
                          ? Colors.transparent
                          : Colors.grey.withOpacity(0.3),
                      width: 1),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                              color: const Color(0xFF0b65dd).withOpacity(0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 3))
                        ]
                      : null),
              child: Center(
                child: Text(
                  filter,
                  style: GoogleFonts.poppins(
                      color: isSelected ? Colors.white : Colors.grey[700],
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 12),
                ),
              ),
            ),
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

class _SalesAnalyticsCharts extends StatelessWidget {
  final List<SalesTrendItem> salesOverTime;
  final List<BreakdownItem> salesByPaymentMethod;
  final bool isDarkMode;
  final DateTime startDate;
  final DateTime endDate;

  const _SalesAnalyticsCharts({
    required this.salesOverTime,
    required this.salesByPaymentMethod,
    required this.isDarkMode,
    required this.startDate,
    required this.endDate,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Isbedelka Iibka", // Sales Trend
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      barGroups: _getTimeSeriesBarGroups(
                          salesOverTime, Colors.amber.shade700, isDarkMode),
                      gridData: FlGridData(show: false),
                      titlesData: FlTitlesData(
                        show: true,
                        bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, meta) =>
                                    _getBottomTitleWidgets(
                                        val, meta, salesOverTime),
                                reservedSize: 30)),
                        leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 50,
                                getTitlesWidget: (value, meta) {
                                  if (value == 0)
                                    return const SizedBox.shrink();
                                  String text = value >= 1000
                                      ? '${(value / 1000).toStringAsFixed(0)}k'
                                      : value.toStringAsFixed(0);
                                  return Text(text,
                                      style: GoogleFonts.poppins(
                                          color: Colors.grey, fontSize: 10));
                                })),
                        topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: false),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Qaabka Lacag-bixinta", // Payment Methods
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: Row(
                    children: [
                      Expanded(
                        child: PieChart(
                          PieChartData(
                            sections: _getPieSections(
                                salesByPaymentMethod, isDarkMode),
                            centerSpaceRadius: 40,
                            sectionsSpace: 2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: salesByPaymentMethod.map((item) {
                          final color = Colors.primaries[
                              salesByPaymentMethod.indexOf(item) %
                                  Colors.primaries.length];
                          return Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 2.0),
                              child: _Indicator(color: color, text: item.name));
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<BarChartGroupData> _getTimeSeriesBarGroups(
      List<SalesTrendItem> data, Color barColor, bool isDarkMode) {
    if (data.isEmpty) return [];
    final maxValue =
        data.fold(0.0, (max, v) => v.income > max ? v.income : max);

    return data.asMap().entries.map((entry) {
      final index = entry.key;
      final item = entry.value;
      return BarChartGroupData(
        x: index,
        barRods: [
          BarChartRodData(
              toY: item.income,
              color: barColor,
              width: 12,
              borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4), topRight: Radius.circular(4)),
              backDrawRodData: BackgroundBarChartRodData(
                  show: true,
                  toY: maxValue * 1.2,
                  color:
                      isDarkMode ? Colors.grey.shade800 : Colors.grey.shade200))
        ],
      );
    }).toList();
  }

  List<PieChartSectionData> _getPieSections(
      List<BreakdownItem> data, bool isDarkMode) {
    if (data.isEmpty) {
      return [
        PieChartSectionData(
            color: Colors.grey.withOpacity(0.3),
            value: 100,
            title: 'No Data',
            radius: 50,
            titleStyle: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white70 : Colors.black54))
      ];
    }
    double total = data.fold(0, (sum, item) => sum + item.value);
    List<Color> colors = [
      Colors.blue,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.pink,
      Colors.brown,
      Colors.cyan,
      Colors.lime
    ];
    int colorIndex = 0;
    return data.map((entry) {
      final color = colors[colorIndex % colors.length];
      colorIndex++;
      final percentage = (entry.value / total * 100).toStringAsFixed(0);
      return PieChartSectionData(
          color: color,
          value: entry.value,
          title: '$percentage%',
          radius: 50,
          titleStyle: GoogleFonts.poppins(
              fontWeight: FontWeight.bold, color: Colors.white));
    }).toList();
  }

  Widget _getBottomTitleWidgets(
      double value, TitleMeta meta, List<SalesTrendItem> data) {
    final int index = value.toInt();
    if (index < 0 || index >= data.length) {
      return Container();
    }
    final date = data[index].date;
    String titleText;

    if (data.length <= 1) {
      titleText = DateFormat('ha').format(date);
    } else if (data.length <= 7) {
      titleText = DateFormat('E').format(date);
    } else if (data.length <= 31) {
      titleText = DateFormat('d').format(date);
    } else {
      titleText = DateFormat('MMM').format(date);
    }

    return SideTitleWidget(
        axisSide: meta.axisSide,
        space: 10,
        child: Text(titleText,
            style: GoogleFonts.poppins(color: Colors.grey, fontSize: 10)));
  }
}

class _Indicator extends StatelessWidget {
  final Color color;
  final String text;
  const _Indicator({required this.color, required this.text});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(width: 16, height: 16, color: color),
        const SizedBox(width: 8),
        Text(text, style: GoogleFonts.poppins(fontSize: 12)),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  final AlertItem alert;
  const _AlertCard({required this.alert});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: alert.color, width: 1.5)),
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(alert.icon, color: alert.color, size: 28),
        title: Text(alert.message, style: GoogleFonts.poppins(fontSize: 14)),
      ),
    );
  }
}

class _PaginatedSalesSection extends StatelessWidget {
  final List<Sale> salesList;
  final PaginationData pagination;
  final LocalizationHelper localizationHelper;
  final Function(String) onDelete;
  final Function(Sale) onRefund;
  final Function(Sale) onPrint;
  final Function(Sale) onEdit;
  final Function(Sale) onView;
  final VoidCallback onNextPage;
  final VoidCallback onPrevPage;
  final bool Function(Sale) canManage;

  const _PaginatedSalesSection({
    required this.salesList,
    required this.pagination,
    required this.localizationHelper,
    required this.onDelete,
    required this.onRefund,
    required this.onPrint,
    required this.onEdit,
    required this.onView,
    required this.onNextPage,
    required this.onPrevPage,
    required this.canManage,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_SalesScreenState>()!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        _SectionHeader(title: "Dhaqdhaqaaqii ugu dambeeyay"),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: state._salesSearchController,
                  onSubmitted: state._onSalesSearchChanged,
                  decoration: InputDecoration(
                    hintText: "Raadi...",
                    prefixIcon: const Icon(Ionicons.search,
                        size: 20, color: Colors.grey),
                    border: InputBorder.none,
                    hintStyle: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ),
              ),
              Container(
                height: 30,
                width: 1,
                color: Colors.grey.shade300,
                margin: const EdgeInsets.symmetric(horizontal: 8),
              ),
              DropdownButton<String>(
                value: state._salesSortBy,
                onChanged: state._onSalesSortChanged,
                underline: const SizedBox(),
                icon: const Icon(Ionicons.filter_outline, size: 20),
                items: [
                  DropdownMenuItem(
                    value: 'Ugu dambeeyay',
                    child: Text("Ugu dambeeyay", style: GoogleFonts.poppins()),
                  ),
                  DropdownMenuItem(
                    value: 'Ugu horeeyay',
                    child: Text("Ugu horeeyay", style: GoogleFonts.poppins()),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        salesList.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Ionicons.receipt_outline,
                        size: 64,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        "Wax xog ah lama helin",
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      Text(
                        "Fadlan bedel filterka ama raadintaada.",
                        style: GoogleFonts.poppins(
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: salesList.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final sale = salesList[index];
                  final isAllowed = canManage(sale);

                  return Stack(
                    children: [
                      SaleCard(
                        sale: sale,
                        localizationHelper: localizationHelper,
                        onDelete: isAllowed
                            ? () => onDelete(sale.id)
                            : () {}, // Void/Delete
                        onPrint: () => onPrint(sale),
                        onEdit: isAllowed ? () => onEdit(sale) : () {},
                        onView: () => onView(sale),
                      ),
                      if (isAllowed)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: InkWell(
                            onTap: () => onRefund(sale),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.1),
                                  shape: BoxShape.circle),
                              child: const Icon(Ionicons.return_up_back,
                                  color: Colors.red, size: 18),
                            ),
                          ),
                        )
                    ],
                  );
                },
              ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ElevatedButton.icon(
              onPressed: pagination.currentPage > 1 ? onPrevPage : null,
              icon: const Icon(Ionicons.arrow_back),
              label: Text(localizationHelper.translate('previous')),
            ),
            Text(
              '${localizationHelper.translate('page')} ${pagination.currentPage}',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            ElevatedButton.icon(
              onPressed: pagination.hasMore ? onNextPage : null,
              icon: const Icon(Ionicons.arrow_forward),
              label: Text(localizationHelper.translate('next')),
            ),
          ],
        ),
      ],
    );
  }
}

class SaleCard extends StatelessWidget {
  final Sale sale;
  final LocalizationHelper localizationHelper;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
  final VoidCallback onEdit;
  final VoidCallback onView;

  const SaleCard({
    super.key,
    required this.sale,
    required this.localizationHelper,
    required this.onDelete,
    required this.onPrint,
    required this.onEdit,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencySymbol = sale.currency == 'USD' ? '\$' : '';
    final currencyCode = sale.currency != 'USD' ? sale.currency : '';
    final totalAmountFormatted =
        '$currencySymbol${NumberFormat('#,##0.00').format(sale.totalAmount)} $currencyCode';
    final debtAmountFormatted =
        '$currencySymbol${NumberFormat('#,##0.00').format(sale.debtAmount)} $currencyCode';

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
      ),
      elevation: 0.5,
      child: InkWell(
        onTap: onView,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sale.customerName,
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Ionicons.calendar_outline,
                                size: 14, color: Colors.grey[600]),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat('dd MMM, yyyy')
                                  .format(sale.createdAt.toDate()),
                              style: GoogleFonts.poppins(
                                  color: Colors.grey[600], fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    totalAmountFormatted,
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: theme.primaryColor),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildInfoChip(
                    icon: Ionicons.list_outline,
                    label:
                        '${sale.items.length} ${localizationHelper.translate('items')}',
                    color: Colors.blueGrey,
                  ),
                  if (sale.debtAmount > 0)
                    _buildInfoChip(
                      icon: Ionicons.alert_circle_outline,
                      label:
                          '${localizationHelper.translate('debt')}: $debtAmountFormatted',
                      color: Colors.redAccent,
                    )
                  else
                    _buildInfoChip(
                      icon: Ionicons.checkmark_circle_outline,
                      label: localizationHelper.translate('paid in full'),
                      color: Colors.green,
                    ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _actionButton(
                      icon: Ionicons.print_outline,
                      tooltip: localizationHelper.translate('print_invoice'),
                      onPressed: onPrint),
                  _actionButton(
                      icon: Ionicons.eye_outline,
                      tooltip: localizationHelper.translate('view_details'),
                      onPressed: onView),
                  _actionButton(
                      icon: Ionicons.create_outline,
                      tooltip: localizationHelper.translate('edit_sale'),
                      onPressed: onEdit),
                  _actionButton(
                      icon: Ionicons.trash_outline,
                      color: Colors.red,
                      tooltip: localizationHelper.translate('delete_sale'),
                      onPressed: onDelete),
                ],
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color? color,
  }) {
    return IconButton(
      icon: Icon(icon, color: color),
      onPressed: onPressed,
      tooltip: tooltip,
      splashRadius: 20,
    );
  }

  Widget _buildInfoChip(
      {required IconData icon, required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class EditSalePage extends StatefulWidget {
  final Sale sale;
  final ApiService apiService;

  const EditSalePage({super.key, required this.sale, required this.apiService});

  @override
  _EditSalePageState createState() => _EditSalePageState();
}

class _EditSalePageState extends State<EditSalePage> {
  final _formKey = GlobalKey<FormState>();
  late Sale _editableSale;
  bool _isLoading = false;

  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _amountPaidController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _editableSale = widget.sale;
    _customerNameController.text = _editableSale.customerName;
    _customerPhoneController.text = _editableSale.customerPhone;
    _amountPaidController.text = _editableSale.amountPaid.toStringAsFixed(2);
  }

  void _recalculateTotals() {
    setState(() {
      final total = _editableSale.items
          .fold<double>(0, (sum, item) => sum + item.itemTotal);
      final paid = double.tryParse(_amountPaidController.text) ?? 0.0;

      _editableSale = Sale(
        id: _editableSale.id,
        items: _editableSale.items,
        totalAmount: total,
        paymentType: _editableSale.paymentType,
        createdAt: _editableSale.createdAt,
        customerName: _customerNameController.text,
        customerPhone: _customerPhoneController.text,
        currency: _editableSale.currency,
        debtAmount: total - paid,
        amountPaid: paid,
        storeId: _editableSale.storeId,
        status: _editableSale.status,
        paymentLines: _editableSale.paymentLines,
        productIds: _editableSale.productIds,
        customerWhatsapp: _editableSale.customerWhatsapp,
        notes: _editableSale.notes,
        description: _editableSale.description,
        uid: _editableSale.uid, // Added UID
      );
    });
  }

  void _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    _recalculateTotals();

    try {
      await widget.apiService.updateSale(_editableSale.id, {
        'notes': "Updated via app",
        'customerName': _editableSale.customerName,
        'customerPhone': _editableSale.customerPhone,
        'amountPaid': _editableSale.amountPaid,
        'items': _editableSale.items.map((item) => item.toMap()).toList(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Sale updated successfully!'),
              backgroundColor: Colors.green),
        );
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to update sale: ${e.message}'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Edit Sale #${widget.sale.id.substring(0, 6)}'),
        actions: [
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white))
                : const Icon(Icons.save),
            onPressed: _isLoading ? null : _saveChanges,
          )
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text("Customer Details",
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextFormField(
              controller: _customerNameController,
              decoration: const InputDecoration(
                  labelText: 'Magaca macmiilka', border: OutlineInputBorder()),
              validator: (v) => v!.isEmpty ? 'Name cannot be empty' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _customerPhoneController,
              decoration: const InputDecoration(
                  labelText: 'Customer Phone', border: OutlineInputBorder()),
              validator: (v) => v!.isEmpty ? 'Phone cannot be empty' : null,
            ),
            const Divider(height: 32),
            Text("Items", style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ..._editableSale.items.asMap().entries.map((entry) {
              LineItem item = entry.value;
              return ListTile(
                title: Text(item.productName),
                subtitle: Text(
                    '${item.quantity} x ${NumberFormat.simpleCurrency(name: _editableSale.currency).format(item.pricePerUnit)}'),
                trailing: Text(
                    NumberFormat.simpleCurrency(name: _editableSale.currency)
                        .format(item.itemTotal)),
              );
            }),
            const Divider(height: 32),
            Text("Payment", style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountPaidController,
              decoration: const InputDecoration(
                  labelText: 'Amount Paid', border: OutlineInputBorder()),
              keyboardType: TextInputType.number,
              onChanged: (_) => _recalculateTotals(),
            ),
            const SizedBox(height: 16),
            ListTile(
              title: const Text("Total Amount"),
              trailing: Text(
                  NumberFormat.simpleCurrency(name: _editableSale.currency)
                      .format(_editableSale.totalAmount),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              title: const Text("Debt Remaining"),
              trailing: Text(
                  NumberFormat.simpleCurrency(name: _editableSale.currency)
                      .format(_editableSale.debtAmount),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }
}

class ViewSaleDetailsPage extends StatelessWidget {
  final Sale sale;
  final LocalizationHelper localizationHelper;
  final VoidCallback onPrint;

  const ViewSaleDetailsPage({
    super.key,
    required this.sale,
    required this.localizationHelper,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
            '${localizationHelper.translate('Faahfaahinta iibka')} #${sale.id.substring(0, 6)}'),
        actions: [
          IconButton(
            icon: const Icon(Ionicons.print_outline),
            onPressed: onPrint,
            tooltip: localizationHelper.translate('print_invoice'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(localizationHelper.translate('Macmiil'),
                      style: theme.textTheme.titleLarge),
                  const Divider(),
                  _buildDetailRow(
                      localizationHelper.translate('name'), sale.customerName),
                  _buildDetailRow(localizationHelper.translate('phone'),
                      sale.customerPhone),
                  _buildDetailRow(
                      localizationHelper.translate('date'),
                      DateFormat('dd MMMM, yyyy - hh:mm a')
                          .format(sale.createdAt.toDate())),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(localizationHelper.translate('alaabta'),
                      style: theme.textTheme.titleLarge),
                  const Divider(),
                  for (var item in sale.items)
                    ListTile(
                      title: Text(item.productName),
                      subtitle: Text(
                          '${item.quantity.toInt()} x ${NumberFormat.simpleCurrency(name: sale.currency).format(item.pricePerUnit)}'),
                      trailing: Text(
                          NumberFormat.simpleCurrency(name: sale.currency)
                              .format(item.itemTotal)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(localizationHelper.translate('Soo koobida bixinta'),
                      style: theme.textTheme.titleLarge),
                  const Divider(),
                  _buildDetailRow(
                      localizationHelper.translate('total amount'),
                      NumberFormat.simpleCurrency(name: sale.currency)
                          .format(sale.totalAmount)),
                  _buildDetailRow(
                      localizationHelper.translate('amount_paid'),
                      NumberFormat.simpleCurrency(name: sale.currency)
                          .format(sale.amountPaid)),
                  _buildDetailRow(
                      localizationHelper.translate('remaining_debt'),
                      NumberFormat.simpleCurrency(name: sale.currency)
                          .format(sale.debtAmount),
                      valueColor: Colors.red),
                  const Divider(),
                  // 🔥 NEW PROFIT ROW
                  // 🔥 NEW PROFIT ROW WITH MISSING COST WARNING
                  Builder(builder: (context) {
                    bool missingCost = false;
                    double totalCost = sale.items.fold(0.0, (sum, item) {
                      try {
                        double cost = item.costPrice ?? 0.0;
                        if (cost <= 0.0) missingCost = true;
                        return sum + (cost * item.quantity);
                      } catch (e) {
                        missingCost = true;
                        return sum;
                      }
                    });

                    double profit = sale.totalAmount - totalCost;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDetailRow(
                          "Macaashka (Net Profit)",
                          missingCost
                              ? "Missing Costs"
                              : NumberFormat.simpleCurrency(name: sale.currency)
                                  .format(profit),
                          valueColor: missingCost
                              ? Colors.orange
                              : Colors.blue.shade700,
                        ),
                        if (missingCost)
                          const Padding(
                            padding: EdgeInsets.only(top: 4.0),
                            child: Text(
                              "Qaar ka mid ah alaabta cost-kooda lama gelin.",
                              style: TextStyle(
                                  color: Colors.orange,
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic),
                            ),
                          )
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 16, color: Colors.grey)),
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: valueColor)),
        ],
      ),
    );
  }
}

// =========================================================================
// == 4. ADDED CLASSES FOR FUNCTIONING BUTTONS
// =========================================================================

class BulkDeleteScreen extends StatefulWidget {
  final ApiService apiService;
  final String currency;
  final String branchId; // 🔥 ADDED
  final VoidCallback onDeleted;
  const BulkDeleteScreen(
      {super.key,
      required this.apiService,
      required this.currency,
      required this.branchId, // 🔥 ADDED
      required this.onDeleted});
  @override
  State<BulkDeleteScreen> createState() => _BulkDeleteScreenState();
}

class _BulkDeleteScreenState extends State<BulkDeleteScreen> {
  List<Sale> _sales = [];
  final Set<String> _selectedIds = {};
  bool _isLoading = true;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.apiService.getSalesPageData(
        currency: widget.currency,
        startDate: DateTime(2020),
        endDate: DateTime.now(),
        page: 1,
        status: 'all',
        view: 'list',
        branchId: widget.branchId, // 🔥 ISOLATED BULK DELETE
      );
      setState(() {
        _sales = data.salesList;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Bulk Void Sales"), actions: [
        TextButton(
            onPressed: () => setState(() => _selectedIds.length == _sales.length
                ? _selectedIds.clear()
                : _selectedIds.addAll(_sales.map((d) => d.id))),
            child: Text(_selectedIds.length == _sales.length ? "None" : "All"))
      ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                    child: ListView.builder(
                        itemCount: _sales.length,
                        itemBuilder: (c, i) {
                          final s = _sales[i];
                          return CheckboxListTile(
                              value: _selectedIds.contains(s.id),
                              onChanged: (v) => setState(() => v!
                                  ? _selectedIds.add(s.id)
                                  : _selectedIds.remove(s.id)),
                              title: Text(s.customerName),
                              subtitle: Text(
                                  "${s.currency} ${s.totalAmount.toStringAsFixed(2)} - ${DateFormat('dd/MM/yy').format(s.createdAt.toDate())}"));
                        })),
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                            onPressed: (_isDeleting || _selectedIds.isEmpty)
                                ? null
                                : () async {
                                    setState(() => _isDeleting = true);
                                    for (var id in _selectedIds) {
                                      try {
                                        await widget.apiService.voidSale(id);
                                      } catch (e) {
                                        print("Error voiding $id: $e");
                                      }
                                    }
                                    widget.onDeleted();
                                    Navigator.pop(context);
                                  },
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 15)),
                            child: _isDeleting
                                ? const CircularProgressIndicator(
                                    color: Colors.white)
                                : Text("VOID (${_selectedIds.length})",
                                    style:
                                        const TextStyle(color: Colors.white)))))
              ],
            ),
    );
  }
}

class _ReportFilterDialog extends StatefulWidget {
  final List<String> currencies;
  final String initialCurrency;
  final Function(DateTime, DateTime, String, String) onGenerate;
  const _ReportFilterDialog(
      {required this.currencies,
      required this.initialCurrency,
      required this.onGenerate});
  @override
  State<_ReportFilterDialog> createState() => _ReportFilterDialogState();
}

class _ReportFilterDialogState extends State<_ReportFilterDialog> {
  late String _currency;
  String _status = 'all';
  DateTime _start = DateTime.now().subtract(const Duration(days: 30));
  DateTime _end = DateTime.now();

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text("Download Report",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(
            value: _currency,
            decoration: const InputDecoration(labelText: "Currency"),
            items: widget.currencies
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => setState(() => _currency = v!)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
            value: _status,
            decoration: const InputDecoration(labelText: "Status"),
            items: const [
              DropdownMenuItem(value: 'all', child: Text("Dhamaan")),
              DropdownMenuItem(value: 'paid', child: Text("Bixiyay")),
              DropdownMenuItem(value: 'unpaid', child: Text("Aan Bixin")),
            ],
            onChanged: (v) => setState(() => _status = v!)),
        const SizedBox(height: 12),
        InkWell(
            onTap: () async {
              final p = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                  initialDateRange: DateTimeRange(start: _start, end: _end));
              if (p != null)
                setState(() {
                  _start = p.start;
                  _end = p.end;
                });
            },
            child: InputDecorator(
                decoration: const InputDecoration(labelText: "Date Range"),
                child: Text(
                    "${DateFormat('MM/dd').format(_start)} - ${DateFormat('MM/dd').format(_end)}"))),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel")),
        ElevatedButton(
            onPressed: () =>
                widget.onGenerate(_start, _end, _status, _currency),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0b65dd)),
            child:
                const Text("Download", style: TextStyle(color: Colors.white)))
      ],
    );
  }
}

class ReturnSaleDialog extends StatefulWidget {
  final Sale sale;
  final StoreSettings settings;
  final ApiService apiService;

  const ReturnSaleDialog({
    super.key,
    required this.sale,
    required this.settings,
    required this.apiService,
  });

  @override
  State<ReturnSaleDialog> createState() => _ReturnSaleDialogState();
}

class _ReturnSaleDialogState extends State<ReturnSaleDialog> {
  final _reasonController = TextEditingController();
  final _amountController = TextEditingController();

  // State for inputs
  late String _selectedCurrency;
  String _selectedMethod = 'CASH';
  Map<String, double> _returnQuantities = {};
  bool _isLoading = false;

  // Payment methods matching your web app
  final Map<String, String> _paymentMethods = {
    'CASH': 'Cash',
    'BANK': 'Bank Transfer',
    'ZAAD': 'ZAAD',
    'EDAHAB': 'E-Dahab',
    'EVC_PLUS': 'EVC Plus',
    'SAHAL': 'Sahal',
    'SOMNET': 'Somnet',
    'E_BIRR': 'E-Birr',
    'M_PESA': 'M-Pesa',
    'OTHER': 'Other',
  };

  @override
  void initState() {
    super.initState();
    // 1. READ CURRENCY SETTINGS: Default to sale currency, fallback to first setting, or USD
    if (widget.settings.currencies.contains(widget.sale.currency)) {
      _selectedCurrency = widget.sale.currency;
    } else if (widget.settings.currencies.isNotEmpty) {
      _selectedCurrency = widget.settings.currencies.first;
    } else {
      _selectedCurrency = 'USD';
    }

    // Default amount to full amount paid
    _amountController.text = widget.sale.amountPaid.toStringAsFixed(2);
  }

  Future<void> _submitReturn() async {
    if (_reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please provide a reason.")),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Filter items that have a return quantity > 0
      final itemsToReturn = widget.sale.items.where((item) {
        final qty = _returnQuantities[item.productId] ?? 0.0;
        return qty > 0;
      }).map((item) {
        return {
          "productId": item.productId,
          "productName": item.productName,
          "quantity": _returnQuantities[item.productId], // The return qty
          "pricePerUnit": item.pricePerUnit,
        };
      }).toList();

      if (itemsToReturn.isEmpty) {
        throw Exception("Select at least one item to return.");
      }

      // 2. Construct Payload (Matching Web App)
      final returnData = {
        "originalSaleId": widget.sale.id,
        "itemsToReturn": itemsToReturn,
        "reason": _reasonController.text.trim(),
        "refundAmount": double.tryParse(_amountController.text) ?? 0.0,
        "refundCurrency": _selectedCurrency,
        "refundMethod": _selectedMethod,
        "status": "processed",
      };

      // 3. Call API
      await widget.apiService.postReturn(returnData);

      if (mounted) {
        Navigator.pop(context, true); // Return success
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Return processed successfully"),
              backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text("Error: ${e.toString().replaceAll('Exception:', '')}"),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text("Create New Return",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- HEADER INFO ---
            _buildInfoRow(
                "Sale:", widget.sale.id.substring(0, 8).toUpperCase()),
            _buildInfoRow("Customer:", widget.sale.customerName),
            _buildInfoRow("Total Paid:",
                "${widget.sale.currency} ${widget.sale.amountPaid.toStringAsFixed(2)}"),
            const Divider(),

            // --- ITEMS LIST ---
            Text("Items to Return",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: Colors.blue)),
            const SizedBox(height: 8),
            ...widget.sale.items.map((item) {
              final maxQty = item.quantity;
              final currentReturnQty = _returnQuantities[item.productId] ?? 0.0;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.productName,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w500)),
                          Text("Sold: ${maxQty.toInt()} @ ${item.pricePerUnit}",
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                    // QTY Selector
                    Container(
                      height: 35,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove, size: 16),
                            onPressed: () {
                              setState(() {
                                final newQty = currentReturnQty - 1;
                                if (newQty >= 0)
                                  _returnQuantities[item.productId] = newQty;
                              });
                            },
                          ),
                          Text(currentReturnQty.toInt().toString(),
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.add, size: 16),
                            onPressed: () {
                              setState(() {
                                final newQty = currentReturnQty + 1;
                                if (newQty <= maxQty)
                                  _returnQuantities[item.productId] = newQty;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),

            const Divider(),

            // --- REFUND DETAILS ---
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: "Refund Amount",
                        border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: DropdownButtonFormField<String>(
                    value: _selectedCurrency,
                    decoration: const InputDecoration(
                        labelText: "Cur", border: OutlineInputBorder()),
                    // 2. READ CURRENCY SETTINGS HERE
                    items: widget.settings.currencies
                        .map((c) => DropdownMenuItem(
                            value: c,
                            child:
                                Text(c, style: const TextStyle(fontSize: 12))))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCurrency = v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _selectedMethod,
              decoration: const InputDecoration(
                  labelText: "Refund Method", border: OutlineInputBorder()),
              items: _paymentMethods.entries
                  .map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedMethod = v!),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _reasonController,
              decoration: const InputDecoration(
                  labelText: "Reason for Return",
                  border: OutlineInputBorder(),
                  hintText: "e.g. Damaged item"),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel")),
        ElevatedButton(
          onPressed: _isLoading ? null : _submitReturn,
          style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0b65dd),
              foregroundColor: Colors.white),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : const Text("Process Return"),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(color: Colors.grey)),
          Text(value, style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
