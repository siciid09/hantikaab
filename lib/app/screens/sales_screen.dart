// File: lib/app/screens/sales_screen.dart
// FINAL CORRECTED VERSION: Fixed LateInitializationError by ensuring streams are initialized before use.
// All previous features like live settings updates, total sales card, and UI improvements are preserved.

import 'dart:async';
import 'dart:typed_data'; // Required for Uint8List

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/helpers/localization_helper.dart'; // Assuming this exists
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

// =========================================================================
// == DATA MODELS (PRESERVED)
// =========================================================================

class SalesMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  SalesMetric(this.title, this.value, this.icon, this.color);
}

class OriginalSalesTransaction {
  final String productName;
  final double amount;
  final String paymentType;
  final Timestamp createdAt;
  final String? customerName;
  final String currency;

  OriginalSalesTransaction({
    required this.productName,
    required this.amount,
    required this.paymentType,
    required this.createdAt,
    required this.currency,
    this.customerName,
  });

  factory OriginalSalesTransaction.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    String pName = 'Unknown Product';
    if (data['items'] != null && (data['items'] as List).isNotEmpty) {
      pName = data['items'][0]['productName'] ?? 'Unknown Product';
    }

    return OriginalSalesTransaction(
      productName: pName,
      amount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      paymentType: data['paymentType'] ?? 'N/A',
      createdAt: data['createdAt'] ?? Timestamp.now(),
      customerName: data['customerName'],
      currency: data['currency'] ?? 'USD',
    );
  }
}

class TopSoldProduct {
  final String name;
  final int unitsSold;
  final double totalRevenue;

  TopSoldProduct({
    required this.name,
    required this.unitsSold,
    required this.totalRevenue,
  });

  factory TopSoldProduct.fromMap(Map<String, dynamic> data) {
    return TopSoldProduct(
      name: data['name'] ?? 'Unknown Product',
      unitsSold: (data['unitsSold'] as num?)?.toInt() ?? 0,
      totalRevenue: (data['totalRevenue'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AlertItem {
  final String message;
  final IconData icon;
  final Color color;
  AlertItem(this.message, this.icon, this.color);
}

class LineItem {
  String productName;
  double quantity;
  double pricePerUnit;
  double get itemTotal => quantity * pricePerUnit;

  LineItem({
    this.productName = '',
    this.quantity = 1.0,
    this.pricePerUnit = 0.0,
  });

  factory LineItem.fromMap(Map<String, dynamic> map) {
    return LineItem(
      productName: map['productName'] ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0.0,
      pricePerUnit: (map['pricePerUnit'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productName': productName,
      'quantity': quantity,
      'pricePerUnit': pricePerUnit,
    };
  }
}

class Sale {
  final String id;
  final List<LineItem> items;
  final double totalAmount;
  final String paymentType;
  final Timestamp createdAt;
  final String customerName;
  final String customerPhone;
  final String currency;
  final double debtAmount;
  final double amountPaid;

  Sale({
    required this.id,
    required this.items,
    required this.totalAmount,
    required this.paymentType,
    required this.createdAt,
    required this.customerName,
    required this.customerPhone,
    required this.currency,
    required this.debtAmount,
    required this.amountPaid,
  });

  factory Sale.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Sale(
      id: doc.id,
      items: (data['items'] as List<dynamic>?)
              ?.map((item) => LineItem.fromMap(item))
              .toList() ??
          [],
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      paymentType: data['paymentType'] ?? 'N/A',
      createdAt: data['createdAt'] ?? Timestamp.now(),
      customerName: data['customerName'] ?? 'N/A',
      customerPhone: data['customerPhone'] ?? 'N/A',
      currency: data['currency'] ?? 'USD',
      debtAmount: (data['debtAmount'] as num?)?.toDouble() ?? 0.0,
      amountPaid: (data['amountPaid'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class StoreSettings {
  final List<String> currencies;
  final String language;
  final String? logoUrl;

  StoreSettings({
    this.currencies = const ['USD', 'SLSH'],
    this.language = 'English',
    this.logoUrl,
  });

  factory StoreSettings.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSettings(
      currencies: List<String>.from(data['currencies'] ?? ['USD', 'SLSH']),
      language: data['language'] ?? 'English',
      logoUrl: data['logoUrl'],
    );
  }
}

// =========================================================================
// == FIREBASE SERVICES
// =========================================================================

class SalesFirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;
  SalesFirebaseService({required this.storeId});

  // **MODIFIED**: This stream now fetches all sales regardless of currency for the date range
  Stream<QuerySnapshot> getSalesStreamAllCurrencies(
      DateTime startDate, DateTime endDate) {
    if (storeId.isEmpty) return Stream.empty();
    return _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .snapshots();
  }

  Stream<List<OriginalSalesTransaction>> getRecentSales(
      {required String currency}) {
    if (storeId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(5)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => OriginalSalesTransaction.fromFirestore(doc))
            .toList());
  }
}

class PaginatedSalesFirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  PaginatedSalesFirebaseService({required this.storeId});

  Future<void> deleteSale(String saleId) async {
    if (storeId.isEmpty) return;
    await _firestore.collection('sales').doc(saleId).delete();
  }

  Future<void> updateSale(Sale updatedSale) async {
    if (storeId.isEmpty) return;
    await _firestore.collection('sales').doc(updatedSale.id).update({
      'customerName': updatedSale.customerName,
      'customerPhone': updatedSale.customerPhone,
      'totalAmount': updatedSale.totalAmount,
      'amountPaid': updatedSale.amountPaid,
      'debtAmount': updatedSale.debtAmount,
      'items': updatedSale.items.map((item) => item.toMap()).toList(),
    });
  }

  Future<Map<String, dynamic>> getSales({
    required String currency,
    required String sortBy,
    required String searchQuery,
    DocumentSnapshot? startAfter,
    int limit = 7,
  }) async {
    if (storeId.isEmpty) return {'sales': [], 'lastDocument': null};

    Query query = _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency);

    if (searchQuery.isNotEmpty) {
      query = query
          .where('customerName', isGreaterThanOrEqualTo: searchQuery)
          .where('customerName', isLessThanOrEqualTo: '$searchQuery\uf8ff');
    }

    query = query.orderBy('createdAt', descending: sortBy == 'Latest');

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    query = query.limit(limit);

    final snapshot = await query.get();
    final sales = snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList();

    return {
      'sales': sales,
      'lastDocument': snapshot.docs.isNotEmpty ? snapshot.docs.last : null,
    };
  }
}

class SettingsService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String? storeId;
  final String? userId;

  SettingsService({required this.storeId, required this.userId});

  Stream<StoreSettings> get settingsStream {
    if (storeId == null || storeId!.isEmpty) {
      return Stream.value(StoreSettings());
    }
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
  // === ORIGINAL STATE (PRESERVED) ===
  String _selectedDateFilter = "Maanta";
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late SalesFirebaseService _firebaseService;
  // **FIXED**: Made streams nullable to prevent LateInitializationError
  Stream<QuerySnapshot>? _salesStream;
  Stream<List<OriginalSalesTransaction>>? _recentSalesStream;
  DateTime _startDate =
      DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
  DateTime _endDate = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);

  // === NEW & MODIFIED STATE ===
  late PaginatedSalesFirebaseService _paginatedSalesService;
  late SettingsService _settingsService;
  late Stream<StoreSettings> _settingsStream;
  late String _storeId;
  late String _userId;

  StoreSettings _storeSettings = StoreSettings();
  LocalizationHelper _localizationHelper = LocalizationHelper('en');
  List<Sale> _paginatedSales = [];
  bool _isSalesListLoading = true;
  String _salesSortBy = 'Latest';
  final TextEditingController _salesSearchController = TextEditingController();
  int _salesCurrentPage = 0;
  bool _salesHasMore = true;
  DocumentSnapshot? _salesLastDocument;
  final List<DocumentSnapshot?> _salesPageStartSnapshots = [null];

  String _selectedCurrency = 'USD';
  bool _dataInitialized = false;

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
    // Initialize services and streams only once
    if (!_dataInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _storeId = authProvider.storeId ?? '';
      _userId = authProvider.userId ?? '';

      _firebaseService = SalesFirebaseService(storeId: _storeId);
      _paginatedSalesService = PaginatedSalesFirebaseService(storeId: _storeId);
      _settingsService = SettingsService(storeId: _storeId, userId: _userId);
      _settingsStream = _settingsService.settingsStream;

      _setInitialDateFilter();
      // Data streams are now initialized inside the StreamBuilder's first successful data event
      _dataInitialized = true;
    }
  }

  Future<void> _handleRefresh() async {
    _fetchSalesData();
    _resetAndFetchPaginatedSales();
    await Future.delayed(const Duration(seconds: 1));
  }

  void _setInitialDateFilter() {
    _startDate =
        DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
    _endDate = DateTime.now()
        .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
  }

  void _fetchSalesData() {
    setState(() {
      // **MODIFIED**: Use the new unfiltered stream for the main analytics data
      _salesStream =
          _firebaseService.getSalesStreamAllCurrencies(_startDate, _endDate);
      _recentSalesStream =
          _firebaseService.getRecentSales(currency: _selectedCurrency);
    });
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
        _fetchSalesData();
      });
    }
  }

  Future<void> _fetchPaginatedSales() async {
    if (_storeId.isEmpty) return;
    setState(() => _isSalesListLoading = true);
    final result = await _paginatedSalesService.getSales(
      currency: _selectedCurrency,
      sortBy: _salesSortBy,
      searchQuery: _salesSearchController.text.trim(),
      startAfter: _salesPageStartSnapshots[_salesCurrentPage],
    );

    if (mounted) {
      setState(() {
        _paginatedSales = result['sales'] as List<Sale>;
        _salesLastDocument = result['lastDocument'];
        _salesHasMore = _paginatedSales.length == 7;
        _isSalesListLoading = false;
      });
    }
  }

  void _resetAndFetchPaginatedSales() {
    setState(() {
      _paginatedSales.clear();
      _salesPageStartSnapshots.clear();
      _salesPageStartSnapshots.add(null);
      _salesCurrentPage = 0;
      _salesLastDocument = null;
      _salesHasMore = true;
    });
    _fetchPaginatedSales();
  }

  void _nextSalesPage() {
    if (!_salesHasMore) return;
    setState(() {
      _salesPageStartSnapshots.add(_salesLastDocument);
      _salesCurrentPage++;
    });
    _fetchPaginatedSales();
  }

  void _previousSalesPage() {
    if (_salesCurrentPage == 0) return;
    setState(() {
      _salesPageStartSnapshots.removeLast();
      _salesCurrentPage--;
    });
    _fetchPaginatedSales();
  }

  void _onSalesSearchChanged(String query) {
    _resetAndFetchPaginatedSales();
  }

  void _onSalesSortChanged(String? newSort) {
    if (newSort != null && newSort != _salesSortBy) {
      setState(() => _salesSortBy = newSort);
      _resetAndFetchPaginatedSales();
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _salesSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StoreSettings>(
      stream: _settingsStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final newSettings = snapshot.data!;

        // This is the core logic for reacting to settings changes.
        bool settingsHaveChanged = newSettings.currencies.join(',') !=
            _storeSettings.currencies.join(',');

        // This check ensures that the initial data fetch happens only once after settings are loaded.
        if (_salesStream == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            setState(() {
              _storeSettings = newSettings;
              _selectedCurrency = newSettings.currencies.isNotEmpty
                  ? newSettings.currencies.first
                  : 'USD';
              _fetchSalesData();
              _resetAndFetchPaginatedSales();
            });
          });
        } else if (settingsHaveChanged) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            setState(() {
              _storeSettings = newSettings;
              if (!newSettings.currencies.contains(_selectedCurrency)) {
                _selectedCurrency = newSettings.currencies.isNotEmpty
                    ? newSettings.currencies.first
                    : 'USD';
              }
              _fetchSalesData();
              _resetAndFetchPaginatedSales();
            });
          });
        }

        _storeSettings = newSettings;
        _localizationHelper = LocalizationHelper(newSettings.language);

        final Color primaryBlue = const Color(0xFF0b65dd);
        final theme = Theme.of(context);
        final isDarkMode = theme.brightness == Brightness.dark;
        final headerColor = isDarkMode ? const Color(0xFF121212) : primaryBlue;

        return Scaffold(
          backgroundColor:
              isDarkMode ? const Color(0xFF0A0A0A) : const Color(0xFFF7F8FC),
          body: FadeTransition(
            opacity: _fadeAnimation,
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  // Header section
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                    decoration: BoxDecoration(
                      color: headerColor,
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(30),
                        bottomRight: Radius.circular(30),
                      ),
                    ),
                    child: Column(
                      // **MODIFIED**: Align header content to the start (left)
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Boga Iibka',
                          style: GoogleFonts.poppins(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                decoration: InputDecoration(
                                  hintText: "Baadh iib...",
                                  hintStyle: GoogleFonts.poppins(
                                      color: Colors.grey[600]),
                                  prefixIcon: const Icon(Ionicons.search,
                                      color: Colors.grey),
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                      vertical: 0, horizontal: 20),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                style: GoogleFonts.poppins(color: Colors.black),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // **MODIFIED**: Dynamic Currency Toggle
                            if (_storeSettings.currencies.isNotEmpty)
                              CupertinoSlidingSegmentedControl<String>(
                                groupValue: _selectedCurrency,
                                backgroundColor: isDarkMode
                                    ? Colors.black54
                                    : Colors.white24,
                                thumbColor: Colors.white,
                                onValueChanged: (value) {
                                  if (value != null) {
                                    setState(() {
                                      _selectedCurrency = value;
                                      _fetchSalesData();
                                      _resetAndFetchPaginatedSales();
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
                                              ? headerColor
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
                  // Main Content Body
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DateFilterBar(
                          selectedIndex: _selectedDateFilter,
                          onSelect: (filter) {
                            if (filter == "Custom") {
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
                                      .copyWith(hour: 0, minute: 0, second: 0);
                                  _endDate = _startDate.copyWith(
                                      hour: 23, minute: 59, second: 59);
                                } else if (filter == "Toddobaadkan") {
                                  _startDate = now
                                      .subtract(Duration(days: now.weekday - 1))
                                      .copyWith(hour: 0, minute: 0, second: 0);
                                  _endDate = now.copyWith(
                                      hour: 23, minute: 59, second: 59);
                                } else if (filter == "Bishan") {
                                  _startDate = DateTime(now.year, now.month, 1);
                                  _endDate = now.copyWith(
                                      hour: 23, minute: 59, second: 59);
                                } else if (filter == "Sanadkan") {
                                  _startDate = DateTime(now.year, 1, 1);
                                  _endDate = now.copyWith(
                                      hour: 23, minute: 59, second: 59);
                                }
                                _fetchSalesData();
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 24),

                        // This StreamBuilder drives all the original analytics sections
                        StreamBuilder<QuerySnapshot>(
                          stream: _salesStream,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting ||
                                _salesStream == null) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (snapshot.hasError) {
                              return Center(
                                  child: Text('Error: ${snapshot.error}'));
                            }
                            if (!snapshot.hasData ||
                                snapshot.data!.docs.isEmpty) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _SectionHeader(title: "Xogta Iibka"),
                                  const SizedBox(height: 16),
                                  const Center(
                                      child: Text(
                                          "No sales data for this period.")),
                                  const SizedBox(height: 24),
                                  _SectionHeader(
                                      title: "Digniino & Feejignaan"),
                                  const SizedBox(height: 16),
                                  _buildSmartAlerts(
                                      0, 0, 0), // Show default "no sales" alert
                                ],
                              );
                            }

                            // --- DATA PROCESSING (DONE ONCE) ---
                            final allDocs = snapshot.data!.docs;

                            // **MODIFIED**: Calculate total number of sales across all currencies
                            final int totalSalesAllCurrencies = allDocs.length;

                            // **MODIFIED**: Filter docs for the currently selected currency for existing analytics
                            final docsForSelectedCurrency =
                                allDocs.where((doc) {
                              final data = doc.data() as Map<String, dynamic>;
                              return data['currency'] == _selectedCurrency;
                            }).toList();

                            double totalSales = 0.0;
                            int debtSalesCount = 0;
                            final salesOverTime = <DateTime, double>{};
                            final salesByPaymentMethod = <String, double>{};
                            final aggregatedProducts =
                                <String, Map<String, dynamic>>{};

                            for (var doc in docsForSelectedCurrency) {
                              final data = doc.data() as Map<String, dynamic>;
                              final totalAmount =
                                  (data['totalAmount'] as num?)?.toDouble() ??
                                      0.0;
                              final paymentType = data['paymentType'] ?? 'N/A';

                              totalSales += totalAmount;
                              if (paymentType == 'waxba' ||
                                  paymentType == 'badh') {
                                debtSalesCount++;
                              }

                              final date =
                                  (data['createdAt'] as Timestamp).toDate();
                              final normalizedDate =
                                  DateTime(date.year, date.month, date.day);
                              salesOverTime.update(normalizedDate,
                                  (value) => value + totalAmount,
                                  ifAbsent: () => totalAmount);

                              if (paymentType == 'waxba') {
                                salesByPaymentMethod.update(
                                    'Deyn', (value) => value + totalAmount,
                                    ifAbsent: () => totalAmount);
                              } else if (data['paymentDetails'] != null &&
                                  (data['paymentDetails'] as List).isNotEmpty) {
                                for (var detail in data['paymentDetails']) {
                                  if (detail is Map<String, dynamic>) {
                                    detail.forEach((method, amount) {
                                      salesByPaymentMethod.update(
                                          StringExtension(method).capitalize(),
                                          (value) =>
                                              value +
                                              (amount as num).toDouble(),
                                          ifAbsent: () =>
                                              (amount as num).toDouble());
                                    });
                                  }
                                }
                              } else {
                                salesByPaymentMethod.update(
                                    'Cash', (value) => value + totalAmount,
                                    ifAbsent: () => totalAmount);
                              }

                              if (data['items'] != null) {
                                for (var item in (data['items'] as List)) {
                                  final productName =
                                      item['productName'] ?? 'Unknown';
                                  final quantity =
                                      (item['quantity'] as num?)?.toInt() ?? 0;
                                  final price = (item['pricePerUnit'] as num?)
                                          ?.toDouble() ??
                                      0.0;
                                  final itemTotal = quantity * price;

                                  aggregatedProducts.update(productName,
                                      (value) {
                                    value['unitsSold'] =
                                        (value['unitsSold'] ?? 0) + quantity;
                                    value['totalRevenue'] =
                                        (value['totalRevenue'] ?? 0.0) +
                                            itemTotal;
                                    return value;
                                  },
                                      ifAbsent: () => {
                                            'name': productName,
                                            'unitsSold': quantity,
                                            'totalRevenue': itemTotal
                                          });
                                }
                              }
                            }

                            final numTransactions =
                                docsForSelectedCurrency.length;
                            final avgSale = numTransactions > 0
                                ? totalSales / numTransactions
                                : 0.0;

                            List<TopSoldProduct> topProducts =
                                aggregatedProducts.values
                                    .map((data) => TopSoldProduct.fromMap(data))
                                    .toList();
                            topProducts.sort(
                                (a, b) => b.unitsSold.compareTo(a.unitsSold));

                            // --- UI BUILDING (PASSING PROCESSED DATA) ---
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _SectionHeader(title: "Sales Summary"),
                                const SizedBox(height: 16),
                                _buildSalesMetrics(totalSales, numTransactions,
                                    avgSale, totalSalesAllCurrencies),
                                const SizedBox(height: 24),
                                _SectionHeader(title: "Sales Analytics"),
                                const SizedBox(height: 16),
                                // THIS IS THE MODIFIED WIDGET
                                _SalesAnalyticsCharts(
                                  salesOverTime: salesOverTime,
                                  salesByPaymentMethod: salesByPaymentMethod,
                                  isDarkMode: isDarkMode,
                                  startDate: _startDate,
                                  endDate: _endDate,
                                ),
                                const SizedBox(height: 24),
                                _SectionHeader(title: "Digniino & Feejignaan"),
                                const SizedBox(height: 16),
                                _buildSmartAlerts(totalSales, numTransactions,
                                    debtSalesCount),
                                const SizedBox(height: 24),

                                // THIS IS THE NEW PERFORMANCE SECTION HEADER
                                _SectionHeader(
                                    title: "Staff & Product Performance"),
                                const SizedBox(height: 16),
                                _UniqueTopProductsList(
                                    products: topProducts.take(5).toList(),
                                    isUsdSelected: _selectedCurrency == 'USD',
                                    formatNumber: (val) =>
                                        _formatNumber(val, _selectedCurrency)),
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 24),
                        _SectionHeader(title: "Hawlaha Degdega ah"),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 90,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: 1,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) => _UniqueActionCard(
                              title: "Ku Dar Iib",
                              icon: Ionicons.add_circle_outline,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const AddSalePage()),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _SectionHeader(title: "Iibkii Ugu Dambeeyay"),
                        const SizedBox(height: 16),
                        StreamBuilder<List<OriginalSalesTransaction>>(
                          stream: _recentSalesStream,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting ||
                                _recentSalesStream == null) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (snapshot.hasError) {
                              return Center(
                                  child: Text('Error: ${snapshot.error}'));
                            }
                            if (!snapshot.hasData || snapshot.data!.isEmpty) {
                              return Center(
                                  child: Text('lama helin wax xog oo iib ah.',
                                      style: GoogleFonts.poppins()));
                            }
                            return _UniqueRecentSalesList(
                                transactions: snapshot.data!,
                                isUsdSelected: _selectedCurrency == 'USD',
                                formatNumber: (val) =>
                                    _formatNumber(val, _selectedCurrency));
                          },
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSalesMetrics(double totalSales, int numTransactions,
      double avgSale, int totalSalesAllCurrencies) {
    final List<Widget> metricCards = [];

    // **MODIFIED**: Create the list of original metric cards first
    final List<SalesMetric> metrics = [
      SalesMetric(
        "Wadarta Iibka (${_selectedCurrency})",
        "${_selectedCurrency} ${_formatNumber(totalSales, _selectedCurrency)}",
        Ionicons.cash_outline,
        Colors.green,
      ),
      SalesMetric(
        "Tirooyinka Iibka",
        "$numTransactions",
        Ionicons.receipt_outline,
        Colors.blue,
      ),
      SalesMetric(
        "Celceliska Iibka",
        "$_selectedCurrency ${_formatNumber(avgSale, _selectedCurrency)}",
        Ionicons.stats_chart_outline,
        Colors.purple,
      ),
    ];

    // **MODIFIED**: Build the list of cards in the desired order
    metricCards.add(_UniqueSalesMetricCard(metric: metrics[0]));
    metricCards.add(_TotalSalesMetricCard(totalCount: totalSalesAllCurrencies));
    metricCards.add(_UniqueSalesMetricCard(metric: metrics[1]));
    metricCards.add(_UniqueSalesMetricCard(metric: metrics[2]));

    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: metricCards.length,
        separatorBuilder: (context, index) => const SizedBox(width: 16),
        itemBuilder: (context, index) => metricCards[index],
      ),
    );
  }

  Widget _buildSmartAlerts(
      double totalSales, int numTransactions, int debtSales) {
    final alerts = <AlertItem>[];
    final currencySymbol = _selectedCurrency;

    // Logic to determine thresholds can be more dynamic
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

  // === NEW WIDGET FOR PAGINATED SALES SECTION ===
  Widget _buildPaginatedSalesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        _SectionHeader(title: "Recent Sales Transactions"),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _salesSearchController,
                onSubmitted: _onSalesSearchChanged,
                decoration: InputDecoration(
                  hintText: _localizationHelper.translate('search_sales'),
                  prefixIcon: const Icon(Ionicons.search, size: 20),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                ),
              ),
            ),
            const SizedBox(width: 10),
            DropdownButton<String>(
              value: _salesSortBy,
              onChanged: _onSalesSortChanged,
              underline: const SizedBox(),
              items: [
                DropdownMenuItem(
                  value: 'Latest',
                  child: Text(_localizationHelper.translate('latest')),
                ),
                DropdownMenuItem(
                  value: 'Oldest',
                  child: Text(_localizationHelper.translate('oldest')),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        _isSalesListLoading
            ? const Center(
                child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(),
              ))
            : _paginatedSales.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child:
                          Text(_localizationHelper.translate('no_sales_found')),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _paginatedSales.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final sale = _paginatedSales[index];
                      return SaleCard(
                        sale: sale,
                        localizationHelper: _localizationHelper,
                        onDelete: () => _confirmDelete(sale.id),
                        onPrint: () => _printInvoice(sale),
                        onEdit: () => _editSale(sale),
                        onView: () => _viewSale(sale),
                      );
                    },
                  ),
        const SizedBox(height: 16),
        _buildSalesPaginationControls(),
      ],
    );
  }

  Widget _buildSalesPaginationControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ElevatedButton.icon(
          onPressed: _salesCurrentPage > 0 ? _previousSalesPage : null,
          icon: const Icon(Ionicons.arrow_back),
          label: Text(_localizationHelper.translate('Hore')),
        ),
        Text(
          '${_localizationHelper.translate('page')} ${_salesCurrentPage + 1}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        ElevatedButton.icon(
          onPressed: _salesHasMore ? _nextSalesPage : null,
          icon: const Icon(Ionicons.arrow_forward),
          label: Text(_localizationHelper.translate('Xiga')),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(String saleId) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_localizationHelper.translate('confirm_delete')),
        content: Text(_localizationHelper.translate('confirm_delete_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_localizationHelper.translate('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_localizationHelper.translate('delete'),
                style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      await _paginatedSalesService.deleteSale(saleId);
      _resetAndFetchPaginatedSales();
    }
  }

  Future<void> _editSale(Sale sale) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditSalePage(sale: sale),
      ),
    );
    if (result == true) {
      _resetAndFetchPaginatedSales();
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
    final storeDetails = await FirebaseFirestore.instance
        .collection('stores')
        .doc(_storeId)
        .get();
    final pdfBytes = await _generatePdfBytes(sale, storeDetails.data() ?? {});
    await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes);
  }

  Future<Uint8List> _generatePdfBytes(
      Sale sale, Map<String, dynamic> storeDetails) async {
    final pdf = pw.Document();
    final String companyName = storeDetails['name'] ?? 'Hanti-kaab Business';
    final String companyPhone = storeDetails['phone'] ?? 'N/A';
    final String companyAddress =
        storeDetails['address'] ?? 'Hargeisa, Somalia';

    final theme = pw.ThemeData.withFont(
      base: await PdfGoogleFonts.poppinsRegular(),
      bold: await PdfGoogleFonts.poppinsBold(),
    );

    pw.ImageProvider? logoImage;
    if (_storeSettings.logoUrl != null) {
      try {
        final response = await http.get(Uri.parse(_storeSettings.logoUrl!));
        if (response.statusCode == 200) {
          logoImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        print("Error fetching logo for PDF: $e");
      }
    }

    pw.Widget _buildLogo() {
      if (logoImage != null) {
        return pw.Image(logoImage,
            width: 50, height: 50, fit: pw.BoxFit.contain);
      }
      final String letter =
          companyName.isNotEmpty ? companyName[0].toUpperCase() : 'B';
      return pw.Container(
        width: 50,
        height: 50,
        decoration: const pw.BoxDecoration(
          color: PdfColors.blue700,
          shape: pw.BoxShape.circle,
        ),
        child: pw.Center(
          child: pw.Text(
            letter,
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      );
    }

    pdf.addPage(
      pw.Page(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildLogo(),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        companyName,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 16),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(companyAddress),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'INVOICE',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 32,
                            color: PdfColors.black),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text(companyName,
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text(companyPhone),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        'Invoice No: #${sale.id.substring(0, 8)}',
                        style: const pw.TextStyle(color: PdfColors.grey700),
                      ),
                      pw.Text(
                        'Date: ${DateFormat('dd MMMM, yyyy').format(sale.createdAt.toDate())}',
                        style: const pw.TextStyle(color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 40),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('INVOICE TO:',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700)),
                  pw.SizedBox(height: 8),
                  pw.Text(sale.customerName,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(sale.customerPhone),
                ],
              ),
              pw.SizedBox(height: 30),
              pw.Table.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.blue700),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                },
                cellPadding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                headers: ['DESCRIPTION', 'QTY', 'PRICE', 'TOTAL'],
                data: sale.items
                    .map((item) => [
                          item.productName,
                          item.quantity.toStringAsFixed(0),
                          NumberFormat.currency(
                                  symbol: sale.currency == 'USD'
                                      ? '\$'
                                      : '${sale.currency} ')
                              .format(item.pricePerUnit),
                          NumberFormat.currency(
                                  symbol: sale.currency == 'USD'
                                      ? '\$'
                                      : '${sale.currency} ')
                              .format(item.itemTotal),
                        ])
                    .toList(),
              ),
              pw.Divider(color: PdfColors.grey400, height: 1),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.SizedBox(
                    width: 250,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('SUBTOTAL:',
                                style: const pw.TextStyle(
                                    color: PdfColors.grey700)),
                            pw.Text(NumberFormat.currency(
                                    symbol: sale.currency == 'USD'
                                        ? '\$'
                                        : '${sale.currency} ')
                                .format(sale.totalAmount)),
                          ],
                        ),
                        pw.Divider(),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('AMOUNT PAID:',
                                style: const pw.TextStyle(
                                    color: PdfColors.grey700)),
                            pw.Text(NumberFormat.currency(
                                    symbol: sale.currency == 'USD'
                                        ? '\$'
                                        : '${sale.currency} ')
                                .format(sale.amountPaid)),
                          ],
                        ),
                        pw.SizedBox(height: 10),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(8),
                          color: PdfColors.blue700,
                          child: pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('AMOUNT DUE:',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      color: PdfColors.white)),
                              pw.Text(
                                  NumberFormat.currency(
                                          symbol: sale.currency == 'USD'
                                              ? '\$'
                                              : '${sale.currency} ')
                                      .format(sale.debtAmount),
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      color: PdfColors.white)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.Spacer(),
              pw.Center(
                child: pw.Text('Thank you for your business!',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }
}

// =========================================================================
// == ORIGINAL REUSABLE WIDGETS (PRESERVED & MODIFIED)
// =========================================================================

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
      "Custom"
    ];
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 0),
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
            selectedColor: Theme.of(context).primaryColor,
            backgroundColor: Theme.of(context).cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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

class _UniqueSalesMetricCard extends StatelessWidget {
  final SalesMetric metric;
  const _UniqueSalesMetricCard({required this.metric});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: metric.color.withOpacity(0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: metric.color.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CircleAvatar(
            backgroundColor: metric.color,
            radius: 20,
            child: Icon(metric.icon, color: Colors.white, size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(metric.title,
                  style: GoogleFonts.poppins(
                      color: metric.color.withOpacity(0.9),
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(metric.value,
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).textTheme.bodyLarge?.color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ],
      ),
    );
  }
}

// **MODIFIED WIDGET**: Card to display total transaction count
class _TotalSalesMetricCard extends StatelessWidget {
  final int totalCount;

  const _TotalSalesMetricCard({required this.totalCount});

  @override
  Widget build(BuildContext context) {
    final metric = SalesMetric(
      "Iibka Guud", // "Total Sales"
      "$totalCount Sales",
      Ionicons.globe_outline,
      Colors.indigo,
    );

    return Container(
      width: 160,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: metric.color.withOpacity(0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: metric.color.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          CircleAvatar(
            backgroundColor: metric.color,
            radius: 20,
            child: Icon(metric.icon, color: Colors.white, size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                metric.title,
                style: GoogleFonts.poppins(
                  color: metric.color.withOpacity(0.9),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                metric.value,
                style: GoogleFonts.poppins(
                  fontSize: 18,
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

class _UniqueActionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const _UniqueActionCard(
      {required this.title, required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      splashFactory: InkRipple.splashFactory,
      child: Container(
        width: 100,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 6,
                offset: const Offset(0, 3)),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Theme.of(context).primaryColor, size: 32),
            const SizedBox(height: 8),
            Text(title,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodyLarge?.color)),
          ],
        ),
      ),
    );
  }
}

class _SalesAnalyticsCharts extends StatelessWidget {
  final Map<DateTime, double> salesOverTime;
  final Map<String, double> salesByPaymentMethod;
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
    // THIS IS THE MODIFIED WIDGET. The new section is inserted here.
    return Column(
      children: [
        // --- CARD 1: IIBKA WAQTIGA (Sales Over Time) ---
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
                Text("Iibka Waqtiga",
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
                                        val, meta, startDate, endDate),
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

        // --- NEW SECTION INSERTED HERE ---
        // This is a stateful wrapper to contain the logic for the new section
        _PaginatedSalesSection(),

        // --- CARD 2: HABKA BIXINTA IIBKA (Payment Method) ---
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
                Text("Habka Bixinta Iibka",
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
                        children: salesByPaymentMethod.entries.map((entry) {
                          final color = Colors.primaries[salesByPaymentMethod
                                  .keys
                                  .toList()
                                  .indexOf(entry.key) %
                              Colors.primaries.length];
                          return Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 2.0),
                              child: _Indicator(color: color, text: entry.key));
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

class _UniqueRecentSalesList extends StatelessWidget {
  final List<OriginalSalesTransaction> transactions;
  final bool isUsdSelected;
  final Function(double) formatNumber;

  const _UniqueRecentSalesList(
      {required this.transactions,
      required this.isUsdSelected,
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
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: transactions.map((tx) {
          final isDebt = tx.paymentType == 'waxba';
          final icon = isDebt ? Ionicons.arrow_down : Ionicons.arrow_up;
          final color = isDebt ? Colors.red.shade600 : Colors.green.shade600;

          return Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 0),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: CircleAvatar(
                  backgroundColor: color.withOpacity(0.15),
                  child: Icon(icon, color: color)),
              title: Text(tx.productName,
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 15)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      tx.customerName != null && tx.customerName!.isNotEmpty
                          ? 'Macmiil: ${tx.customerName}'
                          : 'Macmiil: N/A',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.grey[600])),
                  Text(
                      'Qaabka: ${StringExtension(tx.paymentType).capitalize()} - ${DateFormat('MMM dd, hh:mm a').format(tx.createdAt.toDate())}',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.grey[600])),
                ],
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                      "${isUsdSelected ? '\$' : 'SLSH '}${formatNumber(tx.amount)}",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          color: color,
                          fontSize: 16)),
                  if (isDebt)
                    Text('Deyn',
                        style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: Colors.red.shade400,
                            fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _UniqueTopProductsList extends StatelessWidget {
  final List<TopSoldProduct> products;
  final bool isUsdSelected;
  final Function(double) formatNumber;

  const _UniqueTopProductsList(
      {required this.products,
      required this.isUsdSelected,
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
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: products.isEmpty
            ? [
                Center(
                    child: Text('No top selling products found.',
                        style: GoogleFonts.poppins()))
              ]
            : products
                .map((product) => Card(
                      elevation: 0,
                      margin: const EdgeInsets.symmetric(
                          vertical: 6, horizontal: 0),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: CircleAvatar(
                            backgroundColor:
                                Theme.of(context).primaryColor.withOpacity(0.1),
                            child: Icon(Ionicons.cube_outline,
                                color: Theme.of(context).primaryColor)),
                        title: Text(product.name,
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600, fontSize: 15)),
                        subtitle: Text("${product.unitsSold} Xabo la iibiyay",
                            style: GoogleFonts.poppins(
                                color: Colors.grey[600], fontSize: 12)),
                        trailing: Text(
                            "${isUsdSelected ? '\$' : 'SLSH '}${formatNumber(product.totalRevenue)}",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade600,
                                fontSize: 16)),
                      ),
                    ))
                .toList(),
      ),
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

// --- Helper Functions and Extensions ---

Widget _getBottomTitleWidgets(
    double value, TitleMeta meta, DateTime startDate, DateTime endDate) {
  final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
  String titleText;
  final totalDays = endDate.difference(startDate).inDays;

  if (totalDays <= 1) {
    titleText = DateFormat('ha').format(date); // e.g. 3pm
  } else if (totalDays <= 7) {
    titleText = DateFormat('E').format(date); // e.g. Mon
  } else if (totalDays <= 31) {
    titleText = DateFormat('d').format(date); // e.g. 1, 2, 3
  } else if (totalDays <= 365) {
    titleText = DateFormat('MMM').format(date); // e.g. Jan
  } else {
    titleText = DateFormat('yyyy').format(date); // e.g. 2023
  }
  return SideTitleWidget(
      axisSide: meta.axisSide,
      space: 10,
      child: Text(titleText,
          style: GoogleFonts.poppins(color: Colors.grey, fontSize: 10)));
}

List<BarChartGroupData> _getTimeSeriesBarGroups(
    Map<DateTime, double> data, Color barColor, bool isDarkMode) {
  if (data.isEmpty) return [];
  List<DateTime> sortedDates = data.keys.toList()..sort();
  final maxValue = data.values.fold(0.0, (max, v) => v > max ? v : max);

  return sortedDates.map((date) {
    final value = data[date] ?? 0;
    return BarChartGroupData(
      x: date.millisecondsSinceEpoch,
      barRods: [
        BarChartRodData(
            toY: value,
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
    Map<String, double> data, bool isDarkMode) {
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
  double total = data.values.fold(0, (sum, item) => sum + item);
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
  return data.entries.map((entry) {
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

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}

// =========================================================================
// == NEW WIDGETS FOR PAGINATED SECTION AND DETAIL PAGES
// =========================================================================

class _PaginatedSalesSection extends StatefulWidget {
  @override
  __PaginatedSalesSectionState createState() => __PaginatedSalesSectionState();
}

class __PaginatedSalesSectionState extends State<_PaginatedSalesSection> {
  // This state is now managed within the main _SalesScreenState
  // This widget will access it via context.
  @override
  Widget build(BuildContext context) {
    // Accessing the main state
    final state = context.findAncestorStateOfType<_SalesScreenState>()!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        _SectionHeader(
            title: "Dhaqdhaqaaqii u dambeeeyay"), // "Sales Transactions"
        const SizedBox(height: 16),
        // *** UI IMPROVEMENT: SEARCH AND FILTER ***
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
                    hintText: "Search Sales...", // Corrected Text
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
                    value: 'Latest',
                    child: Text("Latest", style: GoogleFonts.poppins()),
                  ),
                  DropdownMenuItem(
                    value: 'Oldest',
                    child: Text("Oldest", style: GoogleFonts.poppins()),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        state._isSalesListLoading
            ? const Center(
                child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(),
              ))
            : state._paginatedSales.isEmpty
                // *** UI IMPROVEMENT: "NO SALES FOUND" MESSAGE ***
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
                            "No Sales Found",
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            "Try adjusting your filters or search.",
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
                    itemCount: state._paginatedSales.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final sale = state._paginatedSales[index];
                      return SaleCard(
                        sale: sale,
                        localizationHelper: state._localizationHelper,
                        onDelete: () => state._confirmDelete(sale.id),
                        onPrint: () => state._printInvoice(sale),
                        onEdit: () => state._editSale(sale),
                        onView: () => state._viewSale(sale),
                      );
                    },
                  ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ElevatedButton.icon(
              onPressed:
                  state._salesCurrentPage > 0 ? state._previousSalesPage : null,
              icon: const Icon(Ionicons.arrow_back),
              label: Text(state._localizationHelper.translate('previous')),
            ),
            Text(
              '${state._localizationHelper.translate('page')} ${state._salesCurrentPage + 1}',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            ElevatedButton.icon(
              onPressed: state._salesHasMore ? state._nextSalesPage : null,
              icon: const Icon(Ionicons.arrow_forward),
              label: Text(state._localizationHelper.translate('next')),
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
    final isDarkMode = theme.brightness == Brightness.dark;
    final currencySymbol = sale.currency == 'USD' ? '\$' : '';
    final currencyCode = sale.currency != 'USD' ? sale.currency : '';
    final totalAmountFormatted =
        '$currencySymbol${NumberFormat('#,##0.00').format(sale.totalAmount)} $currencyCode';
    final debtAmountFormatted =
        '$currencySymbol${NumberFormat('#,##0.00').format(sale.debtAmount)} $currencyCode';

    // *** UI IMPROVEMENT: SALE CARD MODERNIZATION ***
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

  const EditSalePage({super.key, required this.sale});

  @override
  _EditSalePageState createState() => _EditSalePageState();
}

class _EditSalePageState extends State<EditSalePage> {
  final _formKey = GlobalKey<FormState>();
  late PaginatedSalesFirebaseService _firebaseService;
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _firebaseService =
        PaginatedSalesFirebaseService(storeId: authProvider.storeId ?? '');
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
      );
    });
  }

  void _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    _recalculateTotals();

    try {
      await _firebaseService.updateSale(_editableSale);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Sale updated successfully!'),
              backgroundColor: Colors.green),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to update sale: $e'),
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
                ? const CircularProgressIndicator(color: Colors.white)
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
