// File: lib/app/screens/reports_screen.dart
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// --- Data Models ---

class StoreSettings {
  final List<String> currencies;

  StoreSettings({
    this.currencies = const ['USD', 'SLSH'],
  });

  factory StoreSettings.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSettings(
      currencies: List<String>.from(data['currencies'] ?? ['USD', 'SLSH']),
    );
  }
}

class AnalyticsMetric {
  final String title;
  final String value;
  final String change;
  final IconData icon;
  final Color color;
  final bool isGrowth;
  final String type;

  AnalyticsMetric({
    required this.title,
    required this.value,
    required this.change,
    required this.icon,
    required this.color,
    required this.isGrowth,
    required this.type,
  });
}

class StaffPerformance {
  final String userName;
  final int salesCount;
  final double totalSales;
  double get averageSale => salesCount > 0 ? totalSales / salesCount : 0.0;

  StaffPerformance({
    required this.userName,
    required this.salesCount,
    required this.totalSales,
  });
}

class ProductInsight {
  final String name;
  final num value;

  ProductInsight({required this.name, required this.value});
}

class TransactionDetail {
  final String description;
  final double amount;
  final Timestamp timestamp;

  TransactionDetail(
      {required this.description,
      required this.amount,
      required this.timestamp});

  factory TransactionDetail.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return TransactionDetail(
      description: data['description'] ?? data['reason'] ?? 'No Description',
      amount: (data['amount'] as num?)?.toDouble() ??
          (data['amountDue'] as num?)?.toDouble() ??
          0.0,
      timestamp: data['createdAt'] ?? data['timestamp'] ?? Timestamp.now(),
    );
  }
}

// --- Firebase Service ---

class AnalyticsFirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;
  AnalyticsFirebaseService({required this.storeId});

  Stream<StoreSettings> get settingsStream {
    if (storeId.isEmpty) return Stream.value(StoreSettings());
    return _firestore
        .collection('settings')
        .where('storeId', isEqualTo: storeId)
        .limit(1)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        return StoreSettings.fromFirestore(snapshot.docs.first);
      }
      return StoreSettings();
    });
  }

  Future<double> _getTotalAmount(
      String collection, DateTime start, DateTime end, String currency,
      {String amountField = 'amount'}) async {
    if (storeId.isEmpty) return 0.0;
    var query = _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(end));

    final snapshot = await query.get();
    double total = 0.0;
    for (var doc in snapshot.docs) {
      total += (doc.data()[amountField] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<Map<String, double>> getExecutiveOverviewData(
      DateTime startDate, DateTime endDate, String currency) async {
    if (storeId.isEmpty) return {};
    final duration = endDate.difference(startDate);
    final prevEndDate = startDate.subtract(const Duration(milliseconds: 1));
    final prevStartDate = prevEndDate.subtract(duration);

    final results = await Future.wait([
      _getTotalAmount('incomes', startDate, endDate, currency,
          amountField: 'amount'),
      _getTotalAmount('expenses', startDate, endDate, currency),
      _getTotalAmount('incomes', prevStartDate, prevEndDate, currency,
          amountField: 'amount'),
      getOutstandingDebts(currency),
    ]);

    final totalRevenue = results[0];
    final totalExpenses = results[1];
    final prevPeriodRevenue = results[2];
    final outstandingDebits = results[3];
    final netProfit = totalRevenue - totalExpenses;

    final salesGrowth = prevPeriodRevenue > 0
        ? ((totalRevenue - prevPeriodRevenue) / prevPeriodRevenue) * 100
        : (totalRevenue > 0 ? 100.0 : 0.0);

    return {
      'totalRevenue': totalRevenue,
      'totalExpenses': totalExpenses,
      'netProfit': netProfit,
      'salesGrowth': salesGrowth,
      'outstandingDebits': outstandingDebits,
    };
  }

  Future<double> getOutstandingDebts(String currency) async {
    if (storeId.isEmpty) return 0.0;
    final snapshot = await _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('isPaid', isEqualTo: false)
        .get();
    double total = 0.0;
    for (var doc in snapshot.docs) {
      total += (doc.data()['amountDue'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<List<StaffPerformance>> getStaffPerformance(
      DateTime startDate, DateTime endDate, String currency) async {
    if (storeId.isEmpty) return [];
    Map<String, StaffPerformance> staffData = {};

    final salesSnapshot = await _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    for (var doc in salesSnapshot.docs) {
      final data = doc.data();
      final userName = data['userName'] as String? ?? 'Unknown';
      final totalAmount = (data['totalAmount'] as num?)?.toDouble() ?? 0.0;

      staffData.update(
        userName,
        (value) => StaffPerformance(
          userName: value.userName,
          salesCount: value.salesCount + 1,
          totalSales: value.totalSales + totalAmount,
        ),
        ifAbsent: () => StaffPerformance(
          userName: userName,
          salesCount: 1,
          totalSales: totalAmount,
        ),
      );
    }
    final performanceList = staffData.values.toList();
    performanceList.sort((a, b) => b.totalSales.compareTo(a.totalSales));
    return performanceList;
  }

  Future<List<TransactionDetail>> getDetailedTransactions(String type,
      DateTime startDate, DateTime endDate, String currency) async {
    if (storeId.isEmpty) return [];

    String collection;
    switch (type) {
      case 'revenue':
        collection = 'incomes';
        break;
      case 'expenses':
        collection = 'expenses';
        break;
      case 'debits':
        collection = 'debits';
        break;
      default:
        return [];
    }

    Query query = _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .orderBy('createdAt', descending: true);

    final snapshot = await query.get();
    return snapshot.docs
        .map((doc) => TransactionDetail.fromFirestore(doc))
        .toList();
  }

  Future<Map<int, double>> getRevenueByMonth(String currency) async {
    if (storeId.isEmpty) return {};
    Map<int, double> monthlyRevenue = {for (var i = 1; i <= 12; i++) i: 0.0};
    final now = DateTime.now();
    final startOfYear = DateTime(now.year, 1, 1);
    final endOfYear = DateTime(now.year, 12, 31, 23, 59, 59);

    final salesSnapshot = await _firestore
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfYear))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endOfYear))
        .get();

    for (var doc in salesSnapshot.docs) {
      final data = doc.data();
      final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
      final date = (data['createdAt'] as Timestamp).toDate();
      monthlyRevenue.update(date.month, (value) => value + amount,
          ifAbsent: () => amount);
    }
    return monthlyRevenue;
  }

  Future<Map<String, dynamic>> getInventoryInsights() async {
    if (storeId.isEmpty)
      return {'leastSelling': [], 'lowStock': [], 'mostSelling': []};

    final productsSnapshot = await _firestore
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .get();

    final products = productsSnapshot.docs.map((doc) {
      final data = doc.data();
      return {
        'name': data['name'] ?? 'Unknown',
        'quantity': (data['quantity'] as num?)?.toDouble() ?? 0.0,
        'lowStockThreshold':
            (data['lowStockThreshold'] as num?)?.toDouble() ?? 5.0,
        'salesCount': (data['salesCount'] as num?)?.toInt() ?? 0
      };
    }).toList();

    final lowStock = products
        .where((p) => (p['quantity'] as num) <= (p['lowStockThreshold'] as num))
        .map((p) => ProductInsight(
            name: p['name'] as String, value: p['quantity'] as num))
        .toList();

    products.sort(
        (a, b) => (a['salesCount'] as int).compareTo(b['salesCount'] as int));
    final leastSelling = products
        .take(5)
        .map((p) => ProductInsight(
            name: p['name'] as String, value: p['salesCount'] as int))
        .toList();

    products.sort(
        (a, b) => (b['salesCount'] as int).compareTo(a['salesCount'] as int));
    final mostSelling = products
        .take(5)
        .map((p) => ProductInsight(
            name: p['name'] as String, value: p['salesCount'] as int))
        .toList();

    return {
      'leastSelling': leastSelling,
      'lowStock': lowStock,
      'mostSelling': mostSelling
    };
  }

  Future<Map<String, dynamic>> getTimeBasedTrends(
      DateTime startDate, DateTime endDate, String currency) async {
    if (storeId.isEmpty) return {'byDay': {}, 'byHour': {}};

    final salesSnapshot = await _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    Map<int, double> byDay = {for (var i = 1; i <= 7; i++) i: 0.0};
    Map<int, double> byHour = {for (var i = 0; i < 24; i++) i: 0.0};

    for (var doc in salesSnapshot.docs) {
      final data = doc.data();
      final amount = (data['totalAmount'] as num?)?.toDouble() ?? 0.0;
      final date = (data['createdAt'] as Timestamp).toDate();

      byDay.update(date.weekday, (value) => value + amount,
          ifAbsent: () => amount);
      byHour.update(date.hour, (value) => value + amount,
          ifAbsent: () => amount);
    }

    return {'byDay': byDay, 'byHour': byHour};
  }
}

// --- Main Analytics Screen Widget ---
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late AnalyticsFirebaseService _firebaseService;
  String _selectedDateFilter = "Bishan";
  String _selectedCurrency = 'USD';
  final Color _primaryBlue = const Color(0xFF0b65dd);

  late DateTime _startDate;
  late DateTime _endDate;

  late Future<Map<String, dynamic>> _analyticsDataFuture;
  late Stream<StoreSettings> _settingsStream;
  StoreSettings _storeSettings = StoreSettings();
  bool _dataInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dataInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeId = authProvider.storeId ?? '';
      _firebaseService = AnalyticsFirebaseService(storeId: storeId);
      _settingsStream = _firebaseService.settingsStream;
      _updateDateRangeAndFetchData();
      _dataInitialized = true;
    }
  }

  void _updateDateRangeAndFetchData() {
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
    _fetchAnalyticsData();
  }

  Future<void> _handleRefresh() async {
    _fetchAnalyticsData();
  }

  void _fetchAnalyticsData() {
    setState(() {
      _analyticsDataFuture = _fetchAllData(_selectedCurrency);
    });
  }

  Future<Map<String, dynamic>> _fetchAllData(String currency) async {
    final results = await Future.wait([
      _firebaseService.getExecutiveOverviewData(_startDate, _endDate, currency),
      _firebaseService.getStaffPerformance(_startDate, _endDate, currency),
      _firebaseService.getRevenueByMonth(currency),
      _firebaseService.getInventoryInsights(),
      _firebaseService.getTimeBasedTrends(_startDate, _endDate, currency),
    ]);
    return {
      'overview': results[0],
      'staffPerformance': results[1],
      'performance': results[2],
      'inventory': results[3],
      'trends': results[4],
    };
  }

  String _formatNumber(double amount, {bool isCompact = false}) {
    final symbol = _selectedCurrency == 'USD' ? '\$' : '$_selectedCurrency ';
    final decimalDigits = _selectedCurrency == 'USD' ? 2 : 0;

    if (isCompact && amount.abs() >= 1000) {
      return NumberFormat.compactCurrency(
              decimalDigits: 1, symbol: symbol, locale: 'en_US')
          .format(amount);
    }
    return NumberFormat.currency(
            locale: 'en_US', symbol: symbol, decimalDigits: decimalDigits)
        .format(amount);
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
              final newSettings = settingsSnapshot.data!;
              if (newSettings.currencies.join(',') !=
                  _storeSettings.currencies.join(',')) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  setState(() {
                    _storeSettings = newSettings;
                    if (!newSettings.currencies.contains(_selectedCurrency)) {
                      _selectedCurrency = newSettings.currencies.isNotEmpty
                          ? newSettings.currencies.first
                          : 'USD';
                    }
                    _fetchAnalyticsData();
                  });
                });
              }
              _storeSettings = newSettings;
            }

            return RefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _buildHeader(isDarkMode),
                  FutureBuilder<Map<String, dynamic>>(
                    future: _analyticsDataFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const SizedBox(
                            height: 500,
                            child: Center(child: CircularProgressIndicator()));
                      }
                      if (snapshot.hasError) {
                        return Center(
                            child: Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Text('Error loading data: ${snapshot.error}'),
                        ));
                      }
                      if (!snapshot.hasData || snapshot.data == null) {
                        return const Center(child: Text("No data available."));
                      }

                      final overviewData =
                          snapshot.data!['overview'] as Map<String, double>;
                      final staffPerformanceData = snapshot
                          .data!['staffPerformance'] as List<StaffPerformance>;
                      final performanceData =
                          snapshot.data!['performance'] as Map<int, double>;
                      final inventoryData =
                          snapshot.data!['inventory'] as Map<String, dynamic>;
                      final trendsData =
                          snapshot.data!['trends'] as Map<String, dynamic>;

                      return Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildDateFilterBar(),
                            const SizedBox(height: 24),
                            _SectionHeader(title: "Dulmar Guud"),
                            const SizedBox(height: 16),
                            _buildExecutiveOverview(overviewData),
                            const SizedBox(height: 24),
                            _SectionHeader(title: "Koboca Dakhliga"),
                            const SizedBox(height: 16),
                            _buildPerformanceChart(performanceData),
                            const SizedBox(height: 24),
                            _RevenueExpensePieCard(
                                overviewData: overviewData,
                                formatNumber: _formatNumber),
                            const SizedBox(height: 24),
                            _SectionHeader(
                                title: "Isbedelka Waqtiga Ku Salaysan"),
                            const SizedBox(height: 16),
                            _buildTimeBasedTrends(trendsData),
                            const SizedBox(height: 24),
                            _SectionHeader(title: "Waxqabadka Shaqaalaha"),
                            const SizedBox(height: 16),
                            _buildStaffPerformance(staffPerformanceData),
                            const SizedBox(height: 24),
                            _SectionHeader(title: "Xogta Alaabta"),
                            const SizedBox(height: 16),
                            _buildInventoryInsights(inventoryData),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            );
          }),
    );
  }

  Widget _buildHeader(bool isDarkMode) {
    final headerColor = isDarkMode ? const Color(0xFF121212) : _primaryBlue;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
      decoration: BoxDecoration(
          color: headerColor,
          borderRadius:
              const BorderRadius.only(bottomLeft: Radius.circular(30))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Falanqayn",
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold)),
              IconButton(
                  onPressed: _showDownloadOptions,
                  icon: const Icon(Icons.download, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 12),
          if (_storeSettings.currencies.isNotEmpty)
            CupertinoSlidingSegmentedControl<String>(
              groupValue: _selectedCurrency,
              backgroundColor:
                  isDarkMode ? Colors.black54 : Colors.white.withOpacity(0.2),
              thumbColor: Colors.white,
              onValueChanged: (value) {
                if (value != null) {
                  setState(() => _selectedCurrency = value);
                  _fetchAnalyticsData();
                }
              },
              children: {
                for (var currency in _storeSettings.currencies)
                  currency: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      currency,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        color: _selectedCurrency == currency
                            ? headerColor
                            : Colors.white,
                      ),
                    ),
                  ),
              },
            ),
        ],
      ),
    );
  }

  Widget _buildDateFilterBar() {
    final filters = ["Maanta", "Toddobaadkan", "Bishan", "Sanadkan"];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedDateFilter == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: isSelected,
            onSelected: (_) {
              setState(() {
                _selectedDateFilter = filter;
                _updateDateRangeAndFetchData();
              });
            },
            labelStyle: GoogleFonts.poppins(
                color: isSelected
                    ? Colors.white
                    : Theme.of(context).textTheme.bodyLarge?.color,
                fontWeight: FontWeight.w600),
            selectedColor: _primaryBlue,
            backgroundColor: Theme.of(context).cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            side: BorderSide.none,
          );
        },
      ),
    );
  }

  Widget _buildExecutiveOverview(Map<String, double> data) {
    final metrics = [
      AnalyticsMetric(
          title: "Dakhliga",
          value: _formatNumber(data['totalRevenue'] ?? 0.0, isCompact: true),
          change: "${(data['salesGrowth'] ?? 0.0).toStringAsFixed(1)}%",
          icon: Ionicons.cash_outline,
          color: Colors.green,
          isGrowth: (data['salesGrowth'] ?? 0.0) >= 0,
          type: 'revenue'),
      AnalyticsMetric(
          title: "Kharashka",
          value: _formatNumber(data['totalExpenses'] ?? 0.0, isCompact: true),
          change: "",
          icon: Ionicons.wallet_outline,
          color: Colors.red,
          isGrowth: false,
          type: 'expenses'),
      AnalyticsMetric(
          title: "Faa'iidada",
          value: _formatNumber(data['netProfit'] ?? 0.0, isCompact: true),
          change: "",
          icon: Ionicons.trending_up_outline,
          color: (data['netProfit'] ?? 0.0) >= 0 ? _primaryBlue : Colors.orange,
          isGrowth: (data['netProfit'] ?? 0.0) >= 0,
          type: 'profit'),
      AnalyticsMetric(
          title: "Deymaha Maqan",
          value:
              _formatNumber(data['outstandingDebits'] ?? 0.0, isCompact: true),
          change: "",
          icon: Ionicons.document_text_outline,
          color: Colors.purple,
          isGrowth: false,
          type: 'debits'),
    ];
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 1.6),
      itemCount: metrics.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) => _AnalyticsMetricCard(
          metric: metrics[index],
          onTap: () => _navigateToDetail(metrics[index])),
    );
  }

  Widget _buildPerformanceChart(Map<int, double> data) {
    if (data.isEmpty) {
      return const SizedBox(
          height: 250,
          child: Center(child: Text("Xog waxqabad ah lama helin.")));
    }
    return _PerformanceChartWidget(data: data, formatNumber: _formatNumber);
  }

  Widget _buildStaffPerformance(List<StaffPerformance> staffData) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (staffData.isEmpty)
              const Center(
                  child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: Text("Xog shaqaale looma helin xilligan."),
              ))
            else
              ...staffData.map((p) => ListTile(
                    title: Text(p.userName,
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        "${p.salesCount} iib | Celcelis: ${_formatNumber(p.averageSale)}"),
                    trailing: Text(_formatNumber(p.totalSales),
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, color: Colors.green)),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeBasedTrends(Map<String, dynamic> trendsData) {
    final Map<int, double> byDay = trendsData['byDay'];
    final Map<int, double> byHour = trendsData['byHour'];

    return Column(
      children: [
        _TimeTrendChart(
          title: "Iibka Maalmaha",
          data: byDay,
          isDayOfWeek: true,
        ),
        const SizedBox(height: 16),
        _TimeTrendChart(
          title: "Iibka Saacadaha",
          data: byHour,
          isDayOfWeek: false,
        ),
      ],
    );
  }

  Widget _buildInventoryInsights(Map<String, dynamic> inventoryData) {
    final List<ProductInsight> mostSelling = inventoryData['mostSelling'] ?? [];
    final List<ProductInsight> leastSelling =
        inventoryData['leastSelling'] ?? [];
    final List<ProductInsight> lowStock = inventoryData['lowStock'] ?? [];

    return Column(
      children: [
        _InventoryInsightCard(
          title: "Alaabta Ugu Iibka Badan",
          products: mostSelling,
          valueLabel: "Iib",
        ),
        const SizedBox(height: 16),
        _InventoryInsightCard(
          title: "Alaabta Hoos u Dhacday",
          products: lowStock,
          valueLabel: "Hadhay",
        ),
        const SizedBox(height: 16),
        _InventoryInsightCard(
          title: "Alaabta Ugu Iibka Yar",
          products: leastSelling,
          valueLabel: "Iib",
        ),
      ],
    );
  }

  void _navigateToDetail(AnalyticsMetric metric) {
    if (metric.type == 'profit') return;

    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (context) => ReportDetailScreen(
                  title: metric.title,
                  currency: _selectedCurrency,
                  startDate: _startDate,
                  endDate: _endDate,
                  type: metric.type,
                  firebaseService: _firebaseService,
                )));
  }

  void _showDownloadOptions() {
    showDialog(
        context: context,
        builder: (context) => SimpleDialog(
              title: const Text("Download Report"),
              children: [
                SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(context);
                      _downloadReport('7 Days');
                    },
                    child: const Text("Last 7 Days")),
                SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(context);
                      _downloadReport('Last Month');
                    },
                    child: const Text("Last Month")),
                SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(context);
                      _downloadReport('3 Months');
                    },
                    child: const Text("Last 3 Months")),
                SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(context);
                      _downloadReport('1 Year');
                    },
                    child: const Text("Last Year")),
                SimpleDialogOption(
                    onPressed: () async {
                      Navigator.pop(context);
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate:
                            DateTime.now().subtract(const Duration(days: 365)),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        _downloadReport('Custom', customRange: picked);
                      }
                    },
                    child: const Text("Custom Range")),
              ],
            ));
  }

  Future<void> _downloadReport(String period,
      {DateTimeRange? customRange}) async {
    DateTime endDate = DateTime.now();
    DateTime startDate;

    if (period == 'Custom' && customRange != null) {
      startDate = customRange.start;
      endDate = customRange.end;
    } else {
      switch (period) {
        case '7 Days':
          startDate = endDate.subtract(const Duration(days: 7));
          break;
        case 'Last Month':
          startDate = DateTime(endDate.year, endDate.month - 1, endDate.day);
          break;
        case '3 Months':
          startDate = DateTime(endDate.year, endDate.month - 3, endDate.day);
          break;
        case '1 Year':
          startDate = DateTime(endDate.year - 1, endDate.month, endDate.day);
          break;
        default:
          startDate = endDate.subtract(const Duration(days: 7));
      }
    }

    final overviewData = await _firebaseService.getExecutiveOverviewData(
        startDate, endDate, _selectedCurrency);
    final staffData = await _firebaseService.getStaffPerformance(
        startDate, endDate, _selectedCurrency);

    final pdfBytes = await _generateReportPdf(
        overviewData, staffData, startDate, endDate, _selectedCurrency);

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text("Report Preview")),
          body: PdfPreview(
            build: (format) => pdfBytes,
          ),
        ),
      ),
    );
  }

  Future<Uint8List> _generateReportPdf(
      Map<String, double> overviewData,
      List<StaffPerformance> staffData,
      DateTime startDate,
      DateTime endDate,
      String currency) async {
    final pdf = pw.Document();
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);

    pdf.addPage(pw.MultiPage(
        build: (context) => [
              pw.Header(
                  level: 0,
                  child: pw.Text("Financial Report",
                      style: boldStyle.copyWith(fontSize: 24))),
              pw.Paragraph(
                  text:
                      "Period: ${DateFormat.yMMMd().format(startDate)} - ${DateFormat.yMMMd().format(endDate)}"),
              pw.Paragraph(text: "Currency: $currency"),
              pw.SizedBox(height: 20),
              pw.Header(level: 1, text: "Executive Summary"),
              pw.Table.fromTextArray(headers: [
                'Metric',
                'Value'
              ], data: [
                [
                  'Total Revenue',
                  _formatNumber(overviewData['totalRevenue'] ?? 0.0)
                ],
                [
                  'Total Expenses',
                  _formatNumber(overviewData['totalExpenses'] ?? 0.0)
                ],
                ['Net Profit', _formatNumber(overviewData['netProfit'] ?? 0.0)],
                [
                  'Outstanding Debts',
                  _formatNumber(overviewData['outstandingDebits'] ?? 0.0)
                ],
              ]),
              pw.SizedBox(height: 20),
              pw.Header(level: 1, text: "Staff Performance"),
              pw.Table.fromTextArray(
                headers: [
                  'Staff Member',
                  'Sales Count',
                  'Total Sales',
                  'Average Sale'
                ],
                data: staffData
                    .map((staff) => [
                          staff.userName,
                          staff.salesCount.toString(),
                          _formatNumber(staff.totalSales),
                          _formatNumber(staff.averageSale),
                        ])
                    .toList(),
              ),
            ]));

    return pdf.save();
  }
}

// --- Reusable UI Components ---

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});
  @override
  Widget build(BuildContext context) {
    return Text(title,
        style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).textTheme.bodyLarge?.color));
  }
}

class _AnalyticsMetricCard extends StatelessWidget {
  final AnalyticsMetric metric;
  final VoidCallback onTap;
  const _AnalyticsMetricCard({required this.metric, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)
            ]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(metric.title,
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Theme.of(context).textTheme.bodySmall?.color),
                    overflow: TextOverflow.ellipsis),
                Icon(metric.icon, color: metric.color, size: 24),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(metric.value,
                    style: GoogleFonts.poppins(
                        fontSize: 22, fontWeight: FontWeight.bold)),
                if (metric.change.isNotEmpty)
                  Text(metric.change,
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: metric.isGrowth ? Colors.green : Colors.red)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PerformanceChartWidget extends StatelessWidget {
  final Map<int, double> data;
  final Function(double, {bool isCompact}) formatNumber;

  const _PerformanceChartWidget(
      {required this.data, required this.formatNumber});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SizedBox(
          height: 250,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.grey.withOpacity(0.2), strokeWidth: 1)),
              titlesData: FlTitlesData(
                bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: _bottomTitles,
                        reservedSize: 30)),
                leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: _leftTitles,
                        reservedSize: 60)),
                topTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                _makeLineData(Colors.blue, data),
              ],
            ),
          ),
        ),
      ),
    );
  }

  LineChartBarData _makeLineData(Color color, Map<int, double> data) {
    final spots =
        data.entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList();
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      gradient: LinearGradient(colors: [color.withOpacity(0.8), color]),
      barWidth: 3,
      dotData: FlDotData(show: false),
      belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
              colors: [color.withOpacity(0.2), color.withOpacity(0)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter)),
    );
  }

  Widget _bottomTitles(double value, TitleMeta meta) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final monthIndex = value.toInt() - 1;
    if (monthIndex < 0 || monthIndex >= months.length) return const SizedBox();
    return SideTitleWidget(
        axisSide: meta.axisSide,
        space: 8,
        child:
            Text(months[monthIndex], style: GoogleFonts.poppins(fontSize: 10)));
  }

  Widget _leftTitles(double value, TitleMeta meta) {
    return Text(formatNumber(value, isCompact: true),
        style: GoogleFonts.poppins(fontSize: 10));
  }
}

class _RevenueExpensePieCard extends StatelessWidget {
  final Map<String, double> overviewData;
  final Function(double, {bool isCompact}) formatNumber;

  const _RevenueExpensePieCard(
      {required this.overviewData, required this.formatNumber});

  @override
  Widget build(BuildContext context) {
    final totalRevenue = overviewData['totalRevenue'] ?? 0;
    final totalExpenses = overviewData['totalExpenses'] ?? 0;
    final total = totalRevenue + totalExpenses;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Dakhliga vs Kharashka",
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 150,
                    child: PieChart(
                      PieChartData(
                        sections: [
                          PieChartSectionData(
                            value: totalRevenue,
                            title:
                                '${(total > 0 ? (totalRevenue / total * 100) : 0).toStringAsFixed(0)}%',
                            color: Colors.green,
                            radius: 50,
                            titleStyle: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                          PieChartSectionData(
                            value: totalExpenses,
                            title:
                                '${(total > 0 ? (totalExpenses / total * 100) : 0).toStringAsFixed(0)}%',
                            color: Colors.red,
                            radius: 50,
                            titleStyle: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                        ],
                        sectionsSpace: 2,
                        centerSpaceRadius: 40,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLegendItem(Colors.green, "Dakhli"),
                      const SizedBox(height: 8),
                      _buildLegendItem(Colors.red, "Kharash"),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String text) {
    return Row(
      children: [
        Container(width: 16, height: 16, color: color),
        const SizedBox(width: 8),
        Text(text, style: GoogleFonts.poppins()),
      ],
    );
  }
}

class _TimeTrendChart extends StatelessWidget {
  final String title;
  final Map<int, double> data;
  final bool isDayOfWeek;

  const _TimeTrendChart(
      {required this.title, required this.data, required this.isDayOfWeek});

  @override
  Widget build(BuildContext context) {
    final barGroups = data.entries.map((entry) {
      return BarChartGroupData(
        x: entry.key,
        barRods: [BarChartRodData(toY: entry.value, color: Colors.teal)],
      );
    }).toList();

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            SizedBox(
              height: 150,
              child: BarChart(
                BarChartData(
                  barGroups: barGroups,
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: _getBottomTitles)),
                    leftTitles:
                        AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles:
                        AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles:
                        AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _getBottomTitles(double value, TitleMeta meta) {
    String text;
    if (isDayOfWeek) {
      const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
      text = days[value.toInt() - 1];
    } else {
      text = value.toInt().toString();
    }
    return SideTitleWidget(axisSide: meta.axisSide, child: Text(text));
  }
}

class _InventoryInsightCard extends StatelessWidget {
  final String title;
  final List<ProductInsight> products;
  final String valueLabel;

  const _InventoryInsightCard(
      {required this.title, required this.products, required this.valueLabel});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (products.isEmpty)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 16.0),
                      child: Text("Xog looma helin.")))
            else
              ...products.map((p) => ListTile(
                    title: Text(p.name,
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    trailing: Text('${p.value.toInt()} $valueLabel',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                  )),
          ],
        ),
      ),
    );
  }
}

// --- Detail Screen ---
class ReportDetailScreen extends StatelessWidget {
  final String title;
  final String currency;
  final DateTime startDate;
  final DateTime endDate;
  final String type;
  final AnalyticsFirebaseService firebaseService;

  const ReportDetailScreen({
    super.key,
    required this.title,
    required this.currency,
    required this.startDate,
    required this.endDate,
    required this.type,
    required this.firebaseService,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<List<TransactionDetail>>(
        future: firebaseService.getDetailedTransactions(
            type, startDate, endDate, currency),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text("No transactions found."));
          }

          final transactions = snapshot.data!;
          return ListView.builder(
            itemCount: transactions.length,
            itemBuilder: (context, index) {
              final tx = transactions[index];
              return ListTile(
                title: Text(tx.description),
                subtitle: Text(
                    DateFormat.yMMMd().add_jm().format(tx.timestamp.toDate())),
                trailing: Text(
                  NumberFormat.currency(
                          symbol: currency == 'USD' ? '\$' : '$currency ')
                      .format(tx.amount),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
