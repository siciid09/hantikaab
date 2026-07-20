// File: lib/app/screens/reports_screen.dart

import 'dart:async';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Localized View
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/pdf/pdf_templates.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'; // Needed for Sale/Customer
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// =============================================================================
// 1. ULTIMATE SAFE PARSER (FIXES 0.00 & UNKNOWN ISSUES)
// =============================================================================

class SafeParser {
  static String str(dynamic value, [String fallback = 'Unknown']) {
    if (value == null) return fallback;
    if (value is String) {
      return value.trim().isEmpty ? fallback : value;
    }
    if (value is Map) {
      // Prioritize explicit name keys
      return value['clientName'] ??
          value['customerName'] ??
          value['name'] ??
          value['userName'] ??
          value['title'] ??
          fallback;
    }
    return value.toString();
  }

  static double numVal(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      // Remove currency symbols, commas, whitespace
      String clean = value.replaceAll(RegExp(r'[^0-9.-]'), '');
      return double.tryParse(clean) ?? 0.0;
    }
    if (value is Map) {
      // If it's a map like {"USD": 50}, take the first value
      if (value.values.isNotEmpty) {
        return numVal(value.values.first);
      }
    }
    return 0.0;
  }
}

// =============================================================================
// 2. SKELETON WIDGET
// =============================================================================

class Skeleton extends StatefulWidget {
  final double height;
  final double width;
  final double borderRadius;

  const Skeleton(
      {super.key,
      required this.height,
      this.width = double.infinity,
      this.borderRadius = 8});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 1000), vsync: this)
      ..repeat(reverse: true);
    _colorAnimation =
        ColorTween(begin: Colors.grey.shade300, end: Colors.grey.shade100)
            .animate(_controller);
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
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

// =============================================================================
// 3. MAIN UI
// =============================================================================

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late ApiService _apiService;

  String _selectedDateFilter = "Bishan";
  String _selectedCurrency = 'USD';
  String _currentSectionFilter = "All"; // Filter State
  String _currentBranchId = ''; // 🔥 FIX: Added Branch Tracking Variable
  final Color _primaryBlue = const Color(0xFF0b65dd);

  late DateTime _startDate;
  late DateTime _endDate;

  late Future<AnalyticsPageData> _analyticsDataFuture;
  late Stream<StoreSettings> _settingsStream;
  StoreSettings _storeSettings = StoreSettings();
  bool _dataInitialized = false;

  // Cache current data for PDF generation
  AnalyticsPageData? _currentData;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // 🔥 FIX: Listen to active branch changes
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (!_dataInitialized) {
      _currentBranchId = activeBranchId;
      _apiService = Provider.of<ApiService>(context, listen: false);
      _settingsStream = _apiService.getSettingsStream();
      _updateDateRangeLocal();
      _fetchAnalyticsData();
      _dataInitialized = true;
    } else if (_currentBranchId != activeBranchId) {
      // 🔥 FIX: Refresh instantly if Admin switches locations in the dropdown
      _currentBranchId = activeBranchId;
      _fetchAnalyticsData();
    }
  }

  void _updateDateRangeLocal() {
    final now = DateTime.now();
    switch (_selectedDateFilter) {
      case "Maanta":
        _startDate = DateTime(now.year, now.month, now.day);
        _endDate = _startDate.add(const Duration(days: 1, milliseconds: -1));
        break;
      case "Toddobaadkan":
        _startDate = now.subtract(const Duration(days: 7));
        _endDate = now;
        break;
      case "Bishii Hore":
        _startDate = DateTime(now.year, now.month - 1, 1);
        _endDate = DateTime(now.year, now.month, 0)
            .add(const Duration(hours: 23, minutes: 59, seconds: 59));
        break;
      case "Sanadkan":
        _startDate = DateTime(now.year, 1, 1);
        _endDate = DateTime(now.year + 1, 1, 1)
            .subtract(const Duration(milliseconds: 1));
        break;
      case "Bishan":
      default:
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 1)
            .subtract(const Duration(milliseconds: 1));
    }
  }

  void _updateDateRangeAndFetchData() {
    if (_selectedDateFilter != "Custom") {
      _updateDateRangeLocal();
    }
    _fetchAnalyticsData();
  }

  // --- SMART CUSTOMER POPUP (Fetches Data Live) ---
  void _showCustomerPreview(BuildContext context, dynamic customerSummary) {
    final name = SafeParser.str(customerSummary['name']);
    final api = Provider.of<ApiService>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(name,
                        style: GoogleFonts.poppins(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(),

              // LIVE DATA FETCH
              Expanded(
                child: FutureBuilder<SalesPageData>(
                  // Fetch sales specifically for this customer name to get history & phone
                  future: api.getSalesPageData(
                      currency: _selectedCurrency,
                      startDate: DateTime(2020),
                      endDate: DateTime.now(),
                      searchQuery: name, // Filter by name
                      page: 1),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(
                          child: Text("Failed to load customer details."));
                    }

                    final sales = snapshot.data?.salesList ?? [];

                    // Extract phone/address from the most recent sale if available
                    String phone = "Lama helin";
                    if (sales.isNotEmpty) phone = sales.first.customerPhone;

                    double totalSpent = 0;
                    for (var s in sales) totalSpent += s.totalAmount;

                    return ListView(
                      controller: controller,
                      children: [
                        const SizedBox(height: 10),
                        _infoRow(Icons.phone, "Phone: $phone"),
                        const SizedBox(height: 8),
                        _infoRow(Icons.monetization_on,
                            "Wadarta Iibka: ${_formatNumber(totalSpent)}"),
                        const SizedBox(height: 8),
                        _infoRow(Icons.shopping_bag,
                            "Iibkii ugu dambeeyay: ${sales.length} times"),
                        const SizedBox(height: 24),
                        Text("Taariikhda Iibka (Recent History)",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 12),
                        if (sales.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(20),
                              child: Text("No history found.")),
                        ...sales
                            .take(10)
                            .map((sale) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.receipt_long,
                                      color: Colors.blueGrey),
                                  title: Text(_formatNumber(sale.totalAmount),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  subtitle: Text(DateFormat('dd MMM yyyy')
                                      .format(sale.createdAt.toDate())),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: sale.debtAmount > 0
                                            ? Colors.red.withOpacity(0.1)
                                            : Colors.green.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(8)),
                                    child: Text(
                                        sale.debtAmount > 0
                                            ? "Deyn"
                                            : "Bixiyay",
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: sale.debtAmount > 0
                                                ? Colors.red
                                                : Colors.green)),
                                  ),
                                ))
                            .toList()
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 20, color: _primaryBlue),
        const SizedBox(width: 12),
        Text(text,
            style: GoogleFonts.poppins(fontSize: 15, color: Colors.grey[800])),
      ],
    );
  }

  Future<void> _selectCustomDate(BuildContext context) async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            primaryColor: _primaryBlue,
            colorScheme: ColorScheme.light(primary: _primaryBlue),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end.copyWith(hour: 23, minute: 59, second: 59);
        _selectedDateFilter = "Custom";
      });
      _fetchAnalyticsData();
    }
  }

  Future<void> _handleRefresh() async {
    _fetchAnalyticsData();
  }

  void _fetchAnalyticsData() {
    setState(() {
      _analyticsDataFuture = _apiService
          .getAnalyticsPageData(_startDate, _endDate, _selectedCurrency,
              branchId: _currentBranchId) // 🔥 FIX: Passed Location Here
          .then((data) {
        _currentData = data;
        return data;
      });
    });
  }

  String _formatNumber(double amount, {bool isCompact = false}) {
    final symbol = _selectedCurrency == 'USD' ? '\$' : '$_selectedCurrency ';
    if (isCompact && amount.abs() >= 1000) {
      return NumberFormat.compactCurrency(
              decimalDigits: 1, symbol: symbol, locale: 'en_US')
          .format(amount);
    }
    return NumberFormat.currency(
            locale: 'en_US', symbol: symbol, decimalDigits: 2)
        .format(amount);
  }

  void _showReportDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(context).padding.bottom + 40,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Download Report",
                      style: GoogleFonts.poppins(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Ionicons.close)),
                ],
              ),
              const Divider(),
              const SizedBox(height: 16),
              Text("Select Period:",
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _reportButton("Maanta", () => _generateLocalPdf("Maanta")),
                  _reportButton(
                      "Toddobaadkan", () => _generateLocalPdf("Toddobaadkan")),
                  _reportButton("Bishan", () => _generateLocalPdf("Bishan")),
                  _reportButton(
                      "Bishii Hore", () => _generateLocalPdf("Bishii Hore")),
                  _reportButton(
                      "Sanadkan", () => _generateLocalPdf("Sanadkan")),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _selectCustomDate(context).then((_) {
                      Future.delayed(const Duration(seconds: 1), () {
                        _generateLocalPdf("Custom");
                      });
                    });
                  },
                  icon: const Icon(Ionicons.calendar_outline,
                      color: Colors.white),
                  label: const Text("Custom Range",
                      style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                ),
              )
            ],
          ),
        );
      },
    );
  }

  Widget _reportButton(String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: () {
        Navigator.pop(context);
        onTap();
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: _primaryBlue,
        side: BorderSide(color: _primaryBlue),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  Future<void> _generateLocalPdf(String period) async {
    if (_currentData == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Xogta wali ma dhamaan")));
      return;
    }
    final storeDetails = await _apiService.getStoreDetails();
    final auth = Provider.of<AppAuthProvider>(context, listen: false);

    final financeKpis = _currentData!.financeData['kpis'] as List? ?? [];
    final reportSummary = {
      'totalSales': SafeParser.numVal(
          financeKpis.isNotEmpty ? financeKpis[0]['value'] : 0),
      'totalExpenses': SafeParser.numVal(
          financeKpis.length > 1 ? financeKpis[1]['value'] : 0),
      'netProfit': SafeParser.numVal(
          financeKpis.length > 2 ? financeKpis[2]['value'] : 0),
      'totalDebts': SafeParser.numVal(
          (_currentData!.debtsData['kpis'] as List).isNotEmpty
              ? _currentData!.debtsData['kpis'][0]['value']
              : 0),
    };

    final Uint8List pdfBytes = await PdfTemplates.generateBusinessSummary(
      kpis: reportSummary,
      store: storeDetails,
      planId: auth.subscriptionPlanId ?? 'trial',
      templatePreference: _storeSettings.invoiceTemplate,
    );

    await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes, name: 'Warbixinta_${period}.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDarkMode ? const Color(0xFF121212) : const Color(0xFFF7F8FC),
      body: StreamBuilder<StoreSettings>(
        stream: _settingsStream,
        builder: (context, settingsSnapshot) {
          if (settingsSnapshot.hasData) {
            _storeSettings = settingsSnapshot.data!;
            if (!_storeSettings.currencies.contains(_selectedCurrency) &&
                _storeSettings.currencies.isNotEmpty) {
              _selectedCurrency = _storeSettings.currencies.first;
            }
          }

          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 120.0),
              children: [
                _buildHeader(isDarkMode),
                if (_endDate.difference(_startDate).inDays > 90)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            Colors.blue.shade900,
                            Colors.blue.shade700
                          ]),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.blue.withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 5))
                          ]),
                      child: Column(
                        children: [
                          const Icon(Ionicons.desktop_outline,
                              color: Colors.white, size: 50),
                          const SizedBox(height: 16),
                          Text("Warbixin Ballaadhan (90+ Days)",
                              style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                              "Si aad u aragto falanqaynta ka badan 3 bilood, fadlan isticmaal web-ka.",
                              style: GoogleFonts.poppins(
                                  color: Colors.white70, fontSize: 13),
                              textAlign: TextAlign.center),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => launchUrl(
                                  Uri.parse(
                                      "https://hantikaab.online/dashboard"),
                                  mode: LaunchMode.externalApplication),
                              icon: const Icon(Ionicons.globe_outline,
                                  color: Colors.blue),
                              label: const Text("Visit Web Version",
                                  style: TextStyle(
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12))),
                            ),
                          )
                        ],
                      ),
                    ),
                  )
                else
                  FutureBuilder<AnalyticsPageData>(
                    // 🔥 FIX: Forces UI to wipe old data on branch switch
                    key: ValueKey(_currentBranchId),
                    future: _analyticsDataFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return _buildCompleteSkeleton();
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(30),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Ionicons.server_outline,
                                    color: Colors.red, size: 60),
                                const SizedBox(height: 16),
                                Text("Server Error",
                                    style: GoogleFonts.poppins(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text(
                                    "Khadka internet-ka ama server-ka cillad ayaa ku timid. Fadlan isku day mar kale.",
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                        color: Colors.grey, fontSize: 13)),
                                const SizedBox(height: 24),
                                ElevatedButton.icon(
                                  onPressed: _fetchAnalyticsData,
                                  icon: const Icon(Ionicons.refresh,
                                      color: Colors.white),
                                  label: const Text("Retry Connection",
                                      style: TextStyle(color: Colors.white)),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.black,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12))),
                                )
                              ],
                            ),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: Text("No Data"));
                      }

                      final data = snapshot.data!;
                      _currentData = data;

                      // -- Data Extraction (Using SafeParser) --
                      // Finance
                      final financeKpis =
                          data.financeData['kpis'] as List? ?? [];
                      final totalRevenue = financeKpis.isNotEmpty
                          ? SafeParser.numVal(financeKpis[0]['value'])
                          : 0.0;
                      final totalExpenses = financeKpis.length > 1
                          ? SafeParser.numVal(financeKpis[1]['value'])
                          : 0.0;
                      final netProfit = financeKpis.length > 2
                          ? SafeParser.numVal(financeKpis[2]['value'])
                          : 0.0;
                      final expenseBreakdown = (data.financeData['tables']
                              ?['expenseBreakdown'] as List? ??
                          []);

                      // Sales
                      final salesTrend =
                          (data.salesData['charts']?['salesTrend'] as List? ??
                              []);
                      final paymentMethods = (data.salesData['charts']
                              ?['paymentMethods'] as List? ??
                          []);
                      final salesByCategory = (data.salesData['tables']
                              ?['salesByCategory'] as List? ??
                          []);
                      final salesKPIs = data.salesData['kpis'] as List? ?? [];
                      final totalTxns = salesKPIs.length > 2
                          ? SafeParser.numVal(salesKPIs[2]['value'])
                          : 0;

                      // Inventory
                      final fastMoving = (data.inventoryData['tables']
                              ?['fastMoving'] as List? ??
                          []);
                      final slowMoving = (data.inventoryData['tables']
                              ?['slowMoving'] as List? ??
                          []);
                      final lowStock =
                          (data.inventoryData['tables']?['lowStock'] as List? ??
                              []);
                      final stockValuation = (data.inventoryData['tables']
                              ?['stockValuation'] as List? ??
                          []);
                      final stockValueByCategory = (data.inventoryData['charts']
                              ?['stockValueByCategory'] as List? ??
                          []);

                      // Calculate Stock Total Value correctly
                      double totalStockValue = 0;
                      for (var v in stockValuation) {
                        totalStockValue += SafeParser.numVal(v['value']);
                      }

                      // HR
                      final staffIncomes =
                          (data.hrData['tables']?['staffIncomes'] as List? ??
                              []);
                      final staffExpenses =
                          (data.hrData['tables']?['staffExpenses'] as List? ??
                              []);

                      // Customers & Suppliers
                      final topCustomers = (data.customersData['tables']
                              ?['topCustomers'] as List? ??
                          []);
                      final topSuppliers = (data.customersData['tables']
                              ?['topSuppliers'] as List? ??
                          []);

                      // Debts
                      final debtsKpis = (data.debtsData['kpis'] as List? ?? []);
                      final totalOutstanding = debtsKpis.isNotEmpty
                          ? SafeParser.numVal(debtsKpis[0]['value'])
                          : 0.0;
                      final totalCollected = debtsKpis.length > 1
                          ? SafeParser.numVal(debtsKpis[1]['value'])
                          : 0.0;
                      final topDebtors =
                          (data.debtsData['tables']?['topDebtors'] as List? ??
                              []);

                      return Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildDateFilterBar(),
                            const SizedBox(height: 24),
                            _SectionHeader(title: "Dulmar Guud (Overview)"),
                            const SizedBox(height: 16),
                            _buildExecutiveOverview(totalRevenue, totalExpenses,
                                netProfit, totalOutstanding),
                            const SizedBox(height: 30),
                            _SectionHeader(title: "Isbedelka Iibka (Trends)"),
                            const SizedBox(height: 16),
                            _ModernChartCard(
                                data: salesTrend, color: _primaryBlue),
                            const SizedBox(height: 30),
                            _buildSectionFilter(),
                            const SizedBox(height: 24),
                            ..._buildFilteredContent(
                              filter: _currentSectionFilter,
                              revenue: totalRevenue,
                              expenses: totalExpenses,
                              profit: netProfit,
                              outstanding: totalOutstanding,
                              collected: totalCollected,
                              stockValue: totalStockValue,
                              salesTrend: salesTrend,
                              staffIncomes: staffIncomes,
                              staffExpenses: staffExpenses,
                              fastMoving: fastMoving,
                              slowMoving: slowMoving,
                              lowStock: lowStock,
                              topCustomers: topCustomers,
                              topSuppliers: topSuppliers,
                              paymentMethods: paymentMethods,
                              salesByCategory: salesByCategory,
                              expenseBreakdown: expenseBreakdown,
                              stockValuation: stockValuation,
                              stockValueByCategory: stockValueByCategory,
                              topDebtors: topDebtors,
                              totalTxns: totalTxns.toInt(),
                            ),
                            const SizedBox(height: 50),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // FILTER LOGIC
  // ===========================================================================

  Widget _buildSectionFilter() {
    final sections = [
      "All",
      "Sales",
      "Inventory",
      "Finance",
      "Staff",
      "Customers"
    ];
    return SizedBox(
      height: 45,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: sections.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final section = sections[index];
          final isSelected = _currentSectionFilter == section;
          return ChoiceChip(
            label: Text(section),
            selected: isSelected,
            onSelected: (_) => setState(() => _currentSectionFilter = section),
            selectedColor: _primaryBlue,
            labelStyle: GoogleFonts.poppins(
                fontSize: 14,
                color: isSelected ? Colors.white : Colors.grey[700],
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500),
            backgroundColor: Theme.of(context).cardColor,
            elevation: isSelected ? 4 : 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                    color: isSelected
                        ? Colors.transparent
                        : Colors.grey.withOpacity(0.2))),
          );
        },
      ),
    );
  }

  List<Widget> _buildFilteredContent({
    required String filter,
    required double revenue,
    required double expenses,
    required double profit,
    required double outstanding,
    required double collected,
    required double stockValue,
    required List salesTrend,
    required List staffIncomes,
    required List staffExpenses,
    required List fastMoving,
    required List slowMoving,
    required List lowStock,
    required List topCustomers,
    required List topSuppliers,
    required List paymentMethods,
    required List salesByCategory,
    required List expenseBreakdown,
    required List stockValuation,
    required List stockValueByCategory,
    required List topDebtors,
    required int totalTxns,
  }) {
    List<Widget> widgets = [];
    double margin = revenue > 0 ? (profit / revenue) * 100 : 0;
    int newCustomers = topCustomers.length;

    if (filter == "All" || filter == "Finance") {
      widgets.addAll([
        _SectionHeader(title: "3. Dakhliga vs Kharashka (Pie)"),
        const SizedBox(height: 16),
        _RevenueExpensePieCard(totalRevenue: revenue, totalExpenses: expenses),
        const SizedBox(height: 30),
        _SectionHeader(title: "4. Xisaab Xir (Financial Summary)"),
        const SizedBox(height: 16),
        _buildFinanceSummaryCard(revenue, expenses, profit),
        const SizedBox(height: 30),
        _SectionHeader(title: "5. Kala-baxa Kharashyada"),
        const SizedBox(height: 16),
        _buildExpenseBreakdownList(expenseBreakdown),
        const SizedBox(height: 30),
        _SectionHeader(title: "6. Qiyaasta Zakada (Zakat)"),
        const SizedBox(height: 16),
        _buildZakatCalculator(revenue, profit, stockValue, outstanding),
        const SizedBox(height: 30),
        _SectionHeader(title: "7. Profit Margin"),
        const SizedBox(height: 16),
        _buildProfitMarginCard(margin),
      ]);
    }

    if (filter == "All" || filter == "Sales") {
      widgets.addAll([
        const SizedBox(height: 30),
        _SectionHeader(title: "8. Qaababka Lacag-bixinta"),
        const SizedBox(height: 16),
        _buildPaymentMethodsList(paymentMethods),
        const SizedBox(height: 30),
        _SectionHeader(title: "9. Iibka Qaybaha (Categories)"),
        const SizedBox(height: 16),
        _buildSalesByCategoryModern(salesByCategory),
        const SizedBox(height: 30),
        _SectionHeader(title: "10. Celceliska Macmiilka (Avg Spend)"),
        const SizedBox(height: 16),
        _buildAvgCustomerSpend(
            revenue, topCustomers.isNotEmpty ? topCustomers.length : 1),
        const SizedBox(height: 30),
        _SectionHeader(title: "11. Wadarta Iibka (Transactions)"),
        const SizedBox(height: 16),
        _buildSimpleStatCard(
            "Transactions", "$totalTxns", Ionicons.receipt, Colors.blue),
      ]);
    }

    if (filter == "All" || filter == "Inventory") {
      widgets.addAll([
        const SizedBox(height: 30),
        _SectionHeader(title: "12. Ugu Iibka Badan (Best Selling)"),
        const SizedBox(height: 16),
        _buildBestSellingListModern(fastMoving),
        const SizedBox(height: 30),
        _SectionHeader(title: "13. Alaabta Yaraatay (Low Stock)"),
        const SizedBox(height: 16),
        _buildLowStockGridModern(lowStock),
        const SizedBox(height: 30),
        _SectionHeader(title: "14. Qiimaynta Bakhaarka (Valuation)"),
        const SizedBox(height: 16),
        _buildInventoryValuationCard(stockValuation),
        const SizedBox(height: 30),
        _SectionHeader(title: "15. Stock Value by Category"),
        const SizedBox(height: 16),
        _buildCategoryStockValueList(stockValueByCategory),
        const SizedBox(height: 30),
        _SectionHeader(title: "16. Alaabta Socon Weyday (Slow Moving)"),
        const SizedBox(height: 16),
        _buildSlowMovingTile(slowMoving),
      ]);
    }

    if (filter == "All" || filter == "Staff") {
      widgets.addAll([
        const SizedBox(height: 30),
        _SectionHeader(title: "17. Waxqabadka Shaqaalaha (Income)"),
        const SizedBox(height: 16),
        _buildModernStaffList(staffIncomes, isIncome: true),
        const SizedBox(height: 30),
        _SectionHeader(title: "18. Kharashka Shaqaalaha (Expenses)"),
        const SizedBox(height: 16),
        _buildModernStaffList(staffExpenses, isIncome: false),
      ]);
    }

    if (filter == "All" || filter == "Customers") {
      widgets.addAll([
        const SizedBox(height: 30),
        _SectionHeader(title: "19. Macaamiisha Ugu Fiican"),
        const SizedBox(height: 16),
        _buildTopCustomersList(topCustomers),
        const SizedBox(height: 30),
        _SectionHeader(title: "20. Alaab-qeybiyeyaasha (Suppliers)"),
        const SizedBox(height: 16),
        _buildTopSuppliersList(topSuppliers),
        const SizedBox(height: 30),
        _SectionHeader(title: "21. Xaaladda Deynta (Debt Health)"),
        const SizedBox(height: 16),
        _buildDebtHealthCardModern(collected, outstanding),
        const SizedBox(height: 30),
        _SectionHeader(title: "22. Dadka Deynta Lagu Leeyahay (Debtors)"),
        const SizedBox(height: 16),
        _buildTopDebtorsList(topDebtors),
        const SizedBox(height: 30),
        _SectionHeader(title: "23. Macaamiil Cusub"),
        const SizedBox(height: 16),
        _buildSimpleStatCard("New Customers", "$newCustomers",
            Ionicons.person_add, Colors.purple),
      ]);
    }

    if (filter == "All") {
      widgets.addAll([
        const SizedBox(height: 30),
        _SectionHeader(title: "24. Talooyin Caqli ah (Smart Insights)"),
        const SizedBox(height: 16),
        _buildSmartInsights(
            profit, revenue, expenses, lowStock.length, slowMoving.length),
        const SizedBox(height: 30),
        _SectionHeader(title: "25. Visit Web Version"),
        const SizedBox(height: 16),
        _buildWebLinkButton(),
      ]);
    }

    return widgets;
  }

  // ===========================================================================
  // WIDGETS
  // ===========================================================================

  Widget _buildHeader(bool isDarkMode) {
    // Get the top safe area dynamically
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      // INCREASED HEIGHT:
      // - Top: topPadding + 20 (was +10)
      // - Bottom: 24 (was 16)
      padding: EdgeInsets.fromLTRB(20, topPadding + 20, 20, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDarkMode
              ? [const Color(0xFF1F1F1F), const Color(0xFF121212)]
              : [_primaryBlue, _primaryBlue.withBlue(200)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        // ROUNDED EDGE ON LEFT SIDE NOW
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: _primaryBlue.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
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
                  Text("Reports & Analytics",
                      style: GoogleFonts.poppins(
                          color: Colors.white70,
                          fontSize: 14, // Restored font size slightly
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text("Falanqayn",
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 28, // Made text bigger again
                          fontWeight: FontWeight.bold)),
                ],
              ),
              GestureDetector(
                onTap: () => _showReportDialog(context),
                child: Container(
                  padding: const EdgeInsets.all(10), // Bigger button area
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Ionicons.document_text_outline,
                      color: Colors.white, size: 24),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16), // More breathing room

          if (_storeSettings.currencies.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6), // Taller dropdown
              decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCurrency,
                  dropdownColor: const Color(0xFF1E293B),
                  icon: const Icon(Ionicons.chevron_down,
                      size: 16, color: Colors.white),
                  isDense: true,
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600),
                  items: _storeSettings.currencies.map((String currency) {
                    return DropdownMenuItem<String>(
                      value: currency,
                      child: Text(currency),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCurrency = value);
                      _fetchAnalyticsData();
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDateFilterBar() {
    final filters = [
      "Maanta",
      "Toddobaadkan",
      "Bishan",
      "Bishii Hore",
      "Sanadkan",
      "Custom"
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedDateFilter == filter;
          return ChoiceChip(
            label: Text(filter, style: const TextStyle(fontSize: 12)),
            selected: isSelected,
            onSelected: (_) {
              if (filter == "Custom") {
                _selectCustomDate(context);
              } else {
                setState(() {
                  _selectedDateFilter = filter;
                  _updateDateRangeAndFetchData();
                });
              }
            },
            labelStyle: GoogleFonts.poppins(
                color: isSelected
                    ? Colors.white
                    : Theme.of(context).textTheme.bodyLarge?.color,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500),
            selectedColor: _primaryBlue,
            backgroundColor: Theme.of(context).cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            side: BorderSide(
                color: isSelected
                    ? Colors.transparent
                    : Colors.grey.withOpacity(0.2)),
          );
        },
      ),
    );
  }

  Widget _buildSalesByCategoryModern(List<dynamic> cats) {
    if (cats.isEmpty) return _emptyState("No Data");
    final sorted = List.from(cats);
    sorted.sort((a, b) => SafeParser.numVal(b['revenue'])
        .compareTo(SafeParser.numVal(a['revenue'])));
    final topCats = sorted.take(10).toList();
    final maxVal =
        topCats.isNotEmpty ? SafeParser.numVal(topCats[0]['revenue']) : 1.0;

    return Column(
      children: topCats.map((c) {
        final val = SafeParser.numVal(c['revenue']);
        final pct = maxVal > 0 ? val / maxVal : 0.0;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(SafeParser.str(c['name']),
                      style: GoogleFonts.poppins(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  Text(_formatNumber(val, isCompact: true),
                      style: GoogleFonts.poppins(
                          fontSize: 13, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 8,
                  backgroundColor: Colors.grey.shade100,
                  color: Colors.blueAccent,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // --- FIXED: Best Selling ($0.00 Fix) ---
  Widget _buildBestSellingListModern(List<dynamic> products) {
    if (products.isEmpty) return _emptyState("Lama helin alaab.");
    final topProducts = products.take(10).toList();

    return Column(
      children: topProducts.asMap().entries.map((entry) {
        final index = entry.key;
        final p = entry.value;
        // 🔥 FIX 1: Aggressive fallback for Revenue
        double val = SafeParser.numVal(p['revenue']);
        if (val == 0) val = SafeParser.numVal(p['totalAmount']);
        if (val == 0) val = SafeParser.numVal(p['total']);
        if (val == 0) val = SafeParser.numVal(p['value']);

        final qty = SafeParser.numVal(
            p['unitsSold'] ?? p['count'] ?? p['quantity'] ?? p['qty']);

        // 🔥 FIX 2: If still 0, try price * qty
        if (val == 0 && qty > 0) {
          val = (SafeParser.numVal(p['price']) * qty);
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.withOpacity(0.1)),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      index < 3 ? Colors.amber.shade100 : Colors.grey.shade100,
                  shape: BoxShape.circle,
                ),
                child: Text("${index + 1}",
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: index < 3
                            ? Colors.amber.shade800
                            : Colors.grey.shade700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(SafeParser.str(p['name']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600, fontSize: 13)),
                    Text("${qty.toInt()} Sold",
                        style: GoogleFonts.poppins(
                            fontSize: 11, color: Colors.grey)),
                  ],
                ),
              ),
              Text(_formatNumber(val),
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.green)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLowStockGridModern(List<dynamic> products) {
    if (products.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            const Icon(Ionicons.checkmark_circle, color: Colors.green),
            const SizedBox(width: 12),
            Expanded(
                child: Text("Dhamaan alaabtu way ku filan tahay.",
                    style: GoogleFonts.poppins(color: Colors.green.shade800))),
          ],
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 2.5,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12),
      itemCount: products.take(10).length,
      itemBuilder: (c, i) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withOpacity(0.2))),
        child: Row(
          children: [
            Icon(Ionicons.alert_circle, color: Colors.red.shade400, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(SafeParser.str(products[i]['name']),
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600, fontSize: 12)),
                  Text("Qty: ${products[i]['qty']}",
                      style: GoogleFonts.poppins(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDebtHealthCardModern(double collected, double outstanding) {
    double total = collected + outstanding;
    double cPct = total > 0 ? collected / total : 0.0;
    double oPct = total > 0 ? outstanding / total : 0.0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Collected",
                  style: GoogleFonts.poppins(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
              Text(_formatNumber(collected),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold))
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text("Outstanding",
                  style: GoogleFonts.poppins(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
              Text(_formatNumber(outstanding),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold))
            ]),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  if (cPct > 0)
                    Expanded(
                        flex: (cPct * 100).toInt(),
                        child: Container(color: Colors.green)),
                  if (oPct > 0)
                    Expanded(
                        flex: (oPct * 100).toInt(),
                        child: Container(color: Colors.red)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text("Total Debt Volume: ${_formatNumber(total, isCompact: true)}",
              style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildSlowMovingTile(List items) {
    return InkWell(
      onTap: () {
        showModalBottomSheet(
          context: context,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (ctx) => Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Slow Moving Items (Lowest 10)",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const Divider(),
                Expanded(
                  child: items.isEmpty
                      ? const Center(child: Text("No slow items found."))
                      : ListView.separated(
                          itemCount: items.take(10).length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (c, i) {
                            final item = items[i];
                            final sold = SafeParser.numVal(item['unitsSold'] ??
                                item['sold'] ??
                                item['count']);

                            return ListTile(
                              title: Text(SafeParser.str(item['name']),
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold)),
                              trailing: Text("${sold.toInt()} Sold",
                                  style:
                                      GoogleFonts.poppins(color: Colors.red)),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.blueGrey.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blueGrey.withOpacity(0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Ionicons.hourglass_outline, color: Colors.blueGrey),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Slow Moving Items",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600, fontSize: 14)),
                    Text("${items.length} items found",
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ],
            ),
            const Icon(Ionicons.chevron_forward, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildExecutiveOverview(
      double revenue, double expenses, double profit, double debt) {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.35,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _MetricCard("Dakhliga", _formatNumber(revenue, isCompact: true),
            Ionicons.arrow_up_circle, Colors.green),
        _MetricCard("Kharashka", _formatNumber(expenses, isCompact: true),
            Ionicons.arrow_down_circle, Colors.red),
        _MetricCard("Faa'iidada", _formatNumber(profit, isCompact: true),
            Ionicons.wallet, profit >= 0 ? _primaryBlue : Colors.orange),
        _MetricCard("Deymaha", _formatNumber(debt, isCompact: true),
            Ionicons.alert_circle, Colors.purple),
      ],
    );
  }

  Widget _MetricCard(String title, String value, IconData icon, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          // 🔥 COLORS FIX: Gives each of the 4 cards their own unique tinted background
          color: isDark ? color.withOpacity(0.15) : color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.3)),
          boxShadow: [
            BoxShadow(
                color: color.withOpacity(0.08),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).textTheme.bodyLarge?.color)),
              Text(title,
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey)),
            ],
          )
        ],
      ),
    );
  }

  Widget _RevenueExpensePieCard(
      {required double totalRevenue, required double totalExpenses}) {
    final total = totalRevenue + totalExpenses;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 20,
                offset: const Offset(0, 4))
          ]),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: SizedBox(
              height: 140,
              child: PieChart(
                PieChartData(
                  sections: [
                    PieChartSectionData(
                        value: totalRevenue,
                        color: Colors.green,
                        radius: 45,
                        showTitle: false),
                    PieChartSectionData(
                        value: totalExpenses,
                        color: Colors.red,
                        radius: 45,
                        showTitle: false),
                  ],
                  centerSpaceRadius: 35,
                  sectionsSpace: 4,
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            flex: 1,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _LegendItem(Colors.green, "Dakhli",
                    "${(total > 0 ? (totalRevenue / total * 100) : 0).toStringAsFixed(0)}%"),
                const SizedBox(height: 16),
                _LegendItem(Colors.red, "Kharash",
                    "${(total > 0 ? (totalExpenses / total * 100) : 0).toStringAsFixed(0)}%"),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _LegendItem(Color color, String title, String pct) {
    return Row(
      children: [
        Container(
            width: 4,
            height: 40,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.w500)),
            Text(pct,
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).textTheme.bodyLarge?.color)),
          ],
        )
      ],
    );
  }

  Widget _ModernChartCard({required List<dynamic> data, required Color color}) {
    final List<FlSpot> spots = [];
    if (data.isNotEmpty) {
      for (int i = 0; i < data.length; i++) {
        final val = SafeParser.numVal(
            data[i]['amount'] ?? data[i]['total'] ?? data[i]['value']);
        spots.add(FlSpot(i.toDouble(), val));
      }
    }

    return Container(
      height: 220,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.withOpacity(0.05)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 15,
              offset: const Offset(0, 6))
        ],
      ),
      child: spots.isEmpty
          ? Center(
              child: Text("Xog kuma filna shaxdan",
                  style: GoogleFonts.poppins(color: Colors.grey)))
          : LineChart(
              LineChartData(
                gridData: FlGridData(show: false),
                titlesData: FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        return LineTooltipItem(_formatNumber(spot.y),
                            const TextStyle(color: Colors.white));
                      }).toList();
                    },
                    tooltipRoundedRadius: 8,
                    tooltipPadding: const EdgeInsets.all(8),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: color,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          color.withOpacity(0.2),
                          color.withOpacity(0.0)
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildZakatCalculator(
      double revenue, double profit, double stockValue, double outstanding) {
    double totalWealth = (profit > 0 ? profit : 0) +
        stockValue +
        (outstanding * 0.5); // Conservative
    double zakat = totalWealth * 0.025;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.teal.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.teal.withOpacity(0.1), shape: BoxShape.circle),
            child:
                const Icon(Ionicons.calculator, color: Colors.teal, size: 28),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Qiyaasta Zakada (2.5%)",
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: Colors.teal.shade900,
                        fontWeight: FontWeight.w500)),
                Text(_formatNumber(zakat),
                    style: GoogleFonts.poppins(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal.shade800)),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildPaymentMethodsList(List<dynamic> methods) {
    if (methods.isEmpty) return _emptyState("No Data");
    return Column(
      children: methods.take(10).map((m) {
        final val = SafeParser.numVal(m['value']);
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withOpacity(0.1)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Ionicons.card, size: 18),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(SafeParser.str(m['name']),
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600, fontSize: 15)),
              ),
              Text(_formatNumber(val),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildModernStaffList(List<dynamic> staffList,
      {required bool isIncome}) {
    if (staffList.isEmpty) return _emptyState("Lama helin xog shaqaale.");
    return Column(
      children: staffList.take(10).toList().asMap().entries.map((entry) {
        final index = entry.key;
        final staff = entry.value;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withOpacity(0.1)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: isIncome
                    ? Colors.green.withOpacity(0.1)
                    : Colors.red.withOpacity(0.1),
                child: Text("${index + 1}",
                    style: TextStyle(
                        color: isIncome ? Colors.green : Colors.red,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(SafeParser.str(staff['name']),
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                  ],
                ),
              ),
              Text(_formatNumber(SafeParser.numVal(staff['total'])),
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTopCustomersList(List<dynamic> customers) {
    if (customers.isEmpty) return _emptyState("No Data");
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: customers.take(10).length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (c, i) => GestureDetector(
          onTap: () =>
              _showCustomerPreview(context, customers[i]), // Triggers popup
          child: Container(
            width: 110,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1))),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: _primaryBlue.withOpacity(0.1),
                  child: Text(SafeParser.str(customers[i]['name'])[0],
                      style: TextStyle(
                          color: _primaryBlue, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 8),
                Text(SafeParser.str(customers[i]['name']),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                    _formatNumber(SafeParser.numVal(customers[i]['total']),
                        isCompact: true),
                    style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.green)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopSuppliersList(List<dynamic> suppliers) {
    if (suppliers.isEmpty) return _emptyState("No Suppliers");
    return Column(
      children: suppliers.take(5).map((s) {
        return ListTile(
          leading: const Icon(Ionicons.cube),
          title: Text(SafeParser.str(s['name'])),
          trailing: Text(_formatNumber(SafeParser.numVal(s['total'])),
              style: const TextStyle(fontWeight: FontWeight.bold)),
        );
      }).toList(),
    );
  }

  // --- FIXED: Debts Unknown Issue ---
  Widget _buildTopDebtorsList(List<dynamic> debtors) {
    if (debtors.isEmpty) return _emptyState("No Debtors");
    return Column(
      children: debtors.take(10).map((d) {
        // 🔥 FIX: Prioritize names in SafeParser
        final name = SafeParser.str(d);
        final amount = SafeParser.numVal(
            d['totalOwed'] ?? d['amountDue'] ?? d['total'] ?? d['value']);

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            tileColor: Colors.red.withOpacity(0.05),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title:
                Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: Text(_formatNumber(amount),
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFinanceSummaryCard(double r, double e, double p) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border.all(color: Colors.grey.withOpacity(0.2)),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ]),
      child: Column(children: [
        _financeRow("Dakhliga Guud (Revenue)", r, Colors.green),
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: Colors.grey.withOpacity(0.1))),
        _financeRow("Kharashka Guud (Expenses)", e, Colors.red),
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: Colors.grey.withOpacity(0.1))),
        _financeRow("Faa'iidada (Net Profit)", p, _primaryBlue, isBold: true),
      ]),
    );
  }

  Widget _financeRow(String t, double v, Color c, {bool isBold = false}) {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(t,
          style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: isBold ? FontWeight.w600 : FontWeight.normal)),
      Text(_formatNumber(v),
          style: GoogleFonts.poppins(
              fontSize: 16,
              color: c,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600))
    ]);
  }

  Widget _buildExpenseBreakdownList(List<dynamic> exps) {
    if (exps.isEmpty) return _emptyState("No Expenses");
    return Column(
      children: exps.take(10).map((e) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(SafeParser.str(e['name']),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
              Text(_formatNumber(SafeParser.numVal(e['value'])),
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, color: Colors.red)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildInventoryValuationCard(List<dynamic> vals) {
    double total = 0;
    for (var v in vals) {
      total += SafeParser.numVal(v['value']);
    }
    return Container(
      padding: const EdgeInsets.all(24),
      width: double.infinity,
      decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 15,
                offset: const Offset(0, 8))
          ]),
      child: Column(
        children: [
          const Icon(Ionicons.wallet_outline, color: Colors.white, size: 32),
          const SizedBox(height: 12),
          Text("Total Stock Value",
              style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 4),
          Text(_formatNumber(total),
              style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // --- FIXED: Stock Value By Category ($0.00 Fix) ---
  Widget _buildCategoryStockValueList(List<dynamic> cats) {
    if (cats.isEmpty) return _emptyState("No Data");
    return Column(
      children: cats.take(10).map((c) {
        // 🔥 FIX: Aggressive key search for value
        double val = SafeParser.numVal(c['stockValue']);
        if (val == 0) val = SafeParser.numVal(c['totalValue']);
        if (val == 0) val = SafeParser.numVal(c['value']);
        if (val == 0) val = SafeParser.numVal(c['amount']);

        return ListTile(
          title: Text(SafeParser.str(c['name'])),
          trailing: Text(_formatNumber(val)),
        );
      }).toList(),
    );
  }

  Widget _buildAvgCustomerSpend(double rev, int count) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [Colors.purple.shade50, Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.purple.withOpacity(0.1))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.purple.withOpacity(0.1),
                  shape: BoxShape.circle),
              child: const Icon(Ionicons.basket, color: Colors.purple),
            ),
            const SizedBox(width: 16),
            Text("Avg. Basket Size",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: Colors.purple)),
          ]),
          Text(_formatNumber(count > 0 ? rev / count : 0),
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, fontSize: 18))
        ],
      ),
    );
  }

  Widget _buildProfitMarginCard(double margin) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.blue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text("Net Profit Margin",
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          Text("${margin.toStringAsFixed(2)}%",
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, fontSize: 20)),
        ],
      ),
    );
  }

  Widget _buildSimpleStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.2))),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: Colors.grey)),
              Text(value,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildSmartInsights(
      double profit, double rev, double exp, int lowStock, int slow) {
    List<Widget> tips = [];
    if (profit < 0) {
      tips.add(_insightTile(
          "Warning: Loss", "You are spending more than you earn.", Colors.red));
    } else {
      tips.add(_insightTile("Good Health",
          "Your business is profitable this period.", Colors.green));
    }
    if (lowStock > 0) {
      tips.add(_insightTile("Restock Needed",
          "$lowStock items are running low on stock.", Colors.orange));
    }
    if (slow > 0) {
      tips.add(_insightTile("Slow Moving",
          "$slow items haven't sold in a while.", Colors.blueGrey));
    }
    if (tips.isEmpty) {
      tips.add(_insightTile(
          "All Good", "Everything looks normal for this period.", Colors.blue));
    }
    return Column(children: tips);
  }

  Widget _insightTile(String t, String s, Color c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: c.withOpacity(0.08),
          border: Border.all(color: c.withOpacity(0.2))),
      child: Row(children: [
        Icon(Ionicons.bulb, color: c, size: 24),
        const SizedBox(width: 16),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t,
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, color: Colors.black87)),
          Text(s,
              style: GoogleFonts.poppins(fontSize: 13, color: Colors.black54))
        ]))
      ]),
    );
  }

  Widget _buildWebLinkButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () async {
          final url = Uri.parse("https://hantikaab.hiigsitech.com/login");
          if (await canLaunchUrl(url)) {
            await launchUrl(url, mode: LaunchMode.externalApplication);
          }
        },
        icon: const Icon(Ionicons.globe_outline),
        label: const Text("Go to Web Portal"),
        style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16)),
      ),
    );
  }

  Widget _emptyState(String msg) => Center(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(msg,
              style: GoogleFonts.poppins(color: Colors.grey, fontSize: 13))));

  Widget _SectionHeader({required String title}) => Text(title,
      style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold));

  Widget _buildCompleteSkeleton() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _skelRow(),
        const SizedBox(height: 30),
        const Skeleton(height: 120, borderRadius: 20),
        const SizedBox(height: 30),
        const Skeleton(height: 220, borderRadius: 20),
        const SizedBox(height: 30),
        _skelRow(),
        const SizedBox(height: 20),
        const Skeleton(height: 150, borderRadius: 16),
      ]),
    );
  }

  Widget _skelRow() => Row(children: const [
        Expanded(child: Skeleton(height: 40, borderRadius: 20)),
        SizedBox(width: 16),
        Expanded(child: Skeleton(height: 40, borderRadius: 20))
      ]);
}
