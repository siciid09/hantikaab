// File: lib/app/screens/debtscr.dart
//
// --- FIXED VERSION ---
// 1. Fetches ALL data first, then filters locally (Sky/Earth fix).
// 2. Includes debug prints to console to show WHY a record is shown/hidden.
// 3. Status logic updated: 'Partial' works correctly now.

import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

// --- INTERNAL IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/adddebit.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;
import 'package:hantikaab/app/services/pdf/pdf_templates.dart';
// --- INTERNAL IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 THIS FIXES THE ERROR
import 'package:hantikaab/app/pages/adddebit.dart';

class DebitsScreen extends StatefulWidget {
  const DebitsScreen({super.key});

  @override
  State<DebitsScreen> createState() => _DebitsScreenState();
}

class _DebitsScreenState extends State<DebitsScreen>
    with SingleTickerProviderStateMixin {
  // --- SERVICES ---
  late ApiService _apiService;
  late AppAuthProvider _authProvider;
  late Stream<StoreSettings> _settingsStream;

  // --- STATE ---
  StoreSettings _storeSettings = StoreSettings();
  Map<String, dynamic> _storeDetails = {};
  bool _dataInitialized = false;
  String _currentBranchId = ''; // 🔥 ADDED: Track active location

  // --- FILTERS ---
  String _selectedCurrency = 'USD';
  String _selectedDateFilter = "Dhamaan";
  String _selectedStatusFilter = "all";

  // --- SEARCH ---
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  // Dates
  DateTime _startDate = DateTime(2020);
  DateTime _endDate = DateTime.now();

  // --- DATA & PAGINATION ---
  List<DebtRecord> _allFetchedRecords = []; // Store ALL fetched data here
  List<DebtRecord> _displayedRecords = []; // Store FILTERED data here
  DebtsKPIs _kpis = DebtsKPIs();
  List<SmartAlert> _alerts = [];

  int _currentPage = 1;
  final int _limit = 500; // Fetch large batch to allow local filtering
  bool _hasMore = true;

  // --- LOADING STATES ---
  bool _isLoadingList = false;
  bool _isLoadingPage = true;

  // --- ANIMATION ---
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  // --- PAYMENT METHODS ---
  String _selectedPaymentMethod = 'CASH';
  final Map<String, String> _paymentProviders = {
    'CASH': 'Cash',
    'BANK': 'Bank Transfer',
    'ZAAD': 'ZAAD',
    'EDAHAB': 'E-Dahab',
    'EVC_PLUS': 'EVC Plus',
    'SAHAL': 'Sahal (Golis)',
    'SOMNET': 'Somnet',
    'OTHER': 'Other',
  };

  final Map<String, List<String>> _paymentMethodsByCurrency = {
    'USD': [
      'CASH',
      'BANK',
      'ZAAD',
      'EDAHAB',
      'SOMNET',
      'EVC_PLUS',
      'SAHAL',
      'OTHER'
    ],
    'SOS': ['CASH', 'BANK', 'OTHER'],
    'SLSH': ['CASH', 'BANK', 'EDAHAB', 'ZAAD', 'OTHER'],
  };

  // Maps UI Text to Internal Status ID
  final Map<String, String> _statusMap = {
    'Dhamaan': 'all',
    'Aan Bixin': 'unpaid',
    'Badh': 'partial',
    'Bixiyay': 'paid',
  };

  @override
  void initState() {
    super.initState();
    _endDate = DateTime.now().copyWith(hour: 23, minute: 59, second: 59);

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation =
        CurvedAnimation(parent: _animationController, curve: Curves.easeOut);
    _animationController.forward();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) {
        setState(() {
          _searchQuery = query;
          _isLoadingPage = true;
        });
        _fetchData();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apiService = Provider.of<ApiService>(context, listen: false);

    // 🔥 ISOLATED LEDGER: Listen to the active branch!
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (!_dataInitialized) {
      _currentBranchId = activeBranchId;
      _authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _settingsStream = _apiService.getSettingsStream();
      _fetchStoreDetails();
      _fetchData();
      _dataInitialized = true;
    } else if (_currentBranchId != activeBranchId) {
      // 🔥 FIX: Refresh instantly safely without causing "setState during build" errors
      _currentBranchId = activeBranchId;
      Future.microtask(() => _handleRefresh());
    }
  }

  Future<void> _fetchStoreDetails() async {
    try {
      _storeDetails = await _apiService.getStoreDetails();
    } catch (_) {}
  }

  // ===========================================================================
  // 🚀 CORE FIX: CLIENT-SIDE FILTERING + DEBUG PRINTS
  // ===========================================================================
  Future<void> _fetchData({bool isLoadMore = false}) async {
    if (isLoadMore) {
      if (!_hasMore || _isLoadingList) return;
      setState(() => _isLoadingList = true);
    } else {
      setState(() => _isLoadingPage = true);
    }

    try {
      // 1. REQUEST 'ALL' DATA FROM API to bypass backend filtering issues
      print("---- FETCHING DATA FOR $_selectedCurrency ----");
      final data = await _apiService.getDebtsPageData(
        currency: _selectedCurrency,
        startDate: _startDate,
        endDate: _endDate,
        statusFilter: 'all', // ALWAYS fetch all, filter locally
        searchQuery: _searchQuery,
        page: _currentPage,
        limit: _limit,
        branchId: _currentBranchId, // 🔥 ISOLATED LEDGER
      );

      if (mounted) {
        setState(() {
          _kpis = data.kpis;
          _alerts = data.smartAlerts;

          if (isLoadMore) {
            _allFetchedRecords.addAll(data.debtRecords);
          } else {
            _allFetchedRecords = data.debtRecords;
          }

          print("📥 API RETURNED ${_allFetchedRecords.length} RECORDS");

          // 2. APPLY LOCAL FILTER
          _applyLocalFilters();

          _hasMore = data.pagination.hasMore;
          _isLoadingList = false;
          _isLoadingPage = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingList = false;
          _isLoadingPage = false;
        });
      }
      debugPrint("Error fetching debts: $e");
    }
  }

  void _applyLocalFilters() {
    print("---- APPLYING FILTER: $_selectedStatusFilter ----");
    try {
      if (_selectedStatusFilter == 'all') {
        _displayedRecords = List.from(_allFetchedRecords);
      } else {
        _displayedRecords = _allFetchedRecords.where((debt) {
          // SAFE DATA EXTRACTION
          final double due = debt.amountDue;
          // Use 'amountPaid' getter we added to datamodel.dart
          final double paid = debt.amountPaid;

          // 1. Calculate Status Dynamically (Same logic as Web)
          final bool isPaid = debt.isPaid || due <= 0.01;
          final bool isPartial = !isPaid && (paid > 0.01);

          String calculatedStatus = 'unpaid';
          if (isPaid) {
            calculatedStatus = 'paid';
          } else if (isPartial) {
            calculatedStatus = 'partial';
          }

          // DEBUG PRINT TO HELP YOU SEE PROBLEMS
          // print("PRINT: ${debt.clientName} | Due: $due | Paid: $paid | CalcStatus: $calculatedStatus");

          // 2. Match with Filter
          return calculatedStatus == _selectedStatusFilter;
        }).toList();
      }
      print("---- FILTER RESULT: ${_displayedRecords.length} items shown ----");
    } catch (e) {
      debugPrint("❌ Filter Error: $e");
      // Fallback: Show all data if filter crashes
      _displayedRecords = List.from(_allFetchedRecords);
    }
  }

  void _onLoadMore() {
    _currentPage++;
    _fetchData(isLoadMore: true);
  }

  String _formatCurrency(double amount) {
    final fmt = NumberFormat.currency(
        symbol: _selectedCurrency == 'USD' ? '\$' : '$_selectedCurrency ',
        decimalDigits: 2);
    return fmt.format(amount);
  }

  Future<void> _handleRefresh() async {
    setState(() {
      _currentPage = 1;
      _isLoadingPage = true;
    });
    await _fetchData();
  }

  // ===========================================================================
  // UI BUILD
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    final primaryBlue = const Color(0xFF0b65dd);
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return StreamBuilder<StoreSettings>(
      stream: _settingsStream,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final newSettings = snapshot.data!;
          if (!_storeSettings.currencies.contains(_selectedCurrency) &&
              newSettings.currencies.isNotEmpty) {
            _storeSettings = newSettings;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted)
                setState(
                    () => _selectedCurrency = newSettings.currencies.first);
            });
          }
          _storeSettings = newSettings;
        }

        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          body: FadeTransition(
            opacity: _fadeAnimation,
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    // --- HEADER ---
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 50, 16, 20),
                      decoration: BoxDecoration(
                        color: isDarkMode ? Colors.black26 : primaryBlue,
                        borderRadius: const BorderRadius.only(
                            bottomRight: Radius.circular(30)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Boga Daymaha",
                                  style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold)),
                              Row(
                                children: [
                                  IconButton(
                                      icon: const Icon(
                                          Ionicons.document_text_outline,
                                          color: Colors.white),
                                      onPressed: _openReportDialog,
                                      tooltip: "Report"),
                                  IconButton(
                                      icon: const Icon(Ionicons.trash_outline,
                                          color: Colors.white),
                                      onPressed: _openBulkDeleteScreen,
                                      tooltip: "Bulk Delete"),
                                  Container(
                                    margin: const EdgeInsets.only(left: 8),
                                    decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.2),
                                        shape: BoxShape.circle),
                                    child: IconButton(
                                      icon: const Icon(Ionicons.add,
                                          color: Colors.white),
                                      onPressed: () {
                                        Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                    builder: (context) =>
                                                        const DebitPage()))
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
                                  controller: _searchController,
                                  onChanged: _onSearchChanged,
                                  decoration: InputDecoration(
                                    hintText: "Raadi magac...",
                                    hintStyle: GoogleFonts.poppins(
                                        color: Colors.white70),
                                    prefixIcon: const Icon(Ionicons.search,
                                        color: Colors.white70),
                                    filled: true,
                                    fillColor: Colors.white.withOpacity(0.2),
                                    contentPadding: const EdgeInsets.symmetric(
                                        vertical: 0, horizontal: 20),
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(30),
                                        borderSide: BorderSide.none),
                                  ),
                                  style:
                                      GoogleFonts.poppins(color: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 10),
                              if (_storeSettings.currencies.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.2),
                                      borderRadius: BorderRadius.circular(20)),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: _selectedCurrency,
                                      icon: const Icon(Ionicons.chevron_down,
                                          size: 18, color: Colors.white),
                                      dropdownColor: Colors.grey[800],
                                      items: _storeSettings.currencies
                                          .map((String currency) {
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
                                            _currentPage = 1;
                                            _isLoadingPage = true;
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
                    ),

                    // --- BODY ---
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. DATE FILTERS
                          _FilterBar(
                            selectedFilter: _selectedDateFilter,
                            onSelect: (filter) {
                              setState(() => _isLoadingPage = true);
                              final now = DateTime.now();
                              if (filter == "Custom") {
                                showDateRangePicker(
                                        context: context,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime.now())
                                    .then((p) {
                                  if (p != null) {
                                    setState(() {
                                      _selectedDateFilter = filter;
                                      _startDate = p.start;
                                      _endDate = p.end;
                                      _currentPage = 1;
                                    });
                                    _fetchData();
                                  } else {
                                    setState(() => _isLoadingPage = false);
                                  }
                                });
                              } else {
                                setState(() {
                                  _selectedDateFilter = filter;
                                  if (filter == "Maanta") {
                                    _startDate =
                                        DateTime(now.year, now.month, now.day);
                                    _endDate = _startDate.copyWith(
                                        hour: 23, minute: 59, second: 59);
                                  } else if (filter == "Bishan") {
                                    _startDate =
                                        DateTime(now.year, now.month, 1);
                                    _endDate = DateTime(
                                        now.year, now.month + 1, 0, 23, 59, 59);
                                  } else if (filter == "Dhamaan") {
                                    _startDate = DateTime(2020);
                                    _endDate = DateTime.now().copyWith(
                                        hour: 23, minute: 59, second: 59);
                                  }
                                  _currentPage = 1;
                                });
                                _fetchData();
                              }
                            },
                          ),
                          const SizedBox(height: 16),

                          // 2. KPI CARDS
                          _SectionHeader(title: "Xaalada Deymaha"),
                          const SizedBox(height: 16),
                          GridView.count(
                            crossAxisCount: 2,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            childAspectRatio: 1.3,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedStatusFilter = 'unpaid';
                                    _isLoadingPage = true;
                                  });
                                  // Use Future to allow UI to update to loading state first
                                  Future.delayed(Duration(milliseconds: 100),
                                      () {
                                    _applyLocalFilters();
                                    setState(() => _isLoadingPage = false);
                                  });
                                },
                                child: _DebtMetricCard(
                                    metric: DebtMetric(
                                        "Deymaha Maqan",
                                        _formatCurrency(_kpis.totalUnpaid),
                                        Colors.orange,
                                        Ionicons.alert_circle_outline),
                                    isSelected:
                                        _selectedStatusFilter == 'unpaid' ||
                                            _selectedStatusFilter == 'partial'),
                              ),
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedStatusFilter = 'paid';
                                    _isLoadingPage = true;
                                  });
                                  Future.delayed(Duration(milliseconds: 100),
                                      () {
                                    _applyLocalFilters();
                                    setState(() => _isLoadingPage = false);
                                  });
                                },
                                child: _DebtMetricCard(
                                    metric: DebtMetric(
                                        "Deymaha La Bixiyay",
                                        _formatCurrency(_kpis.totalPaid),
                                        Colors.green,
                                        Ionicons.checkmark_circle_outline),
                                    isSelected:
                                        _selectedStatusFilter == 'paid'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          // 3. STATUS FILTERS
                          _SectionHeader(title: "Liiska Deymaha"),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: _statusMap.keys.map((displayFilter) {
                                final apiValue = _statusMap[displayFilter]!;
                                final isSel = _selectedStatusFilter == apiValue;

                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(displayFilter),
                                    selected: isSel,
                                    onSelected: (v) {
                                      setState(() {
                                        _selectedStatusFilter = apiValue;
                                        _isLoadingPage = true;
                                      });

                                      Future.delayed(
                                          const Duration(milliseconds: 100),
                                          () {
                                        try {
                                          _applyLocalFilters();
                                        } finally {
                                          if (mounted)
                                            setState(
                                                () => _isLoadingPage = false);
                                        }
                                      });
                                    },
                                    selectedColor: primaryBlue,
                                    labelStyle: GoogleFonts.poppins(
                                        color: isSel
                                            ? Colors.white
                                            : theme.textTheme.bodyLarge?.color,
                                        fontWeight: FontWeight.w500),
                                    shape: const StadiumBorder(
                                        side: BorderSide(
                                            color: Colors.transparent)),
                                    backgroundColor: theme.cardColor,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 4. LIST (Logic: Loading -> Data -> Empty)
                          if (_isLoadingPage)
                            _buildSkeletonList()
                          else if (_displayedRecords.isEmpty)
                            Center(
                                child: Padding(
                                    padding: const EdgeInsets.all(40),
                                    child: Column(
                                      children: [
                                        Icon(Ionicons.documents_outline,
                                            size: 50,
                                            color:
                                                Colors.grey.withOpacity(0.5)),
                                        const SizedBox(height: 10),
                                        Text("Lama helin wax dayn ah.",
                                            style: GoogleFonts.poppins(
                                                color: Colors.grey,
                                                fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 5),
                                        Text(
                                            "Filterka: ${getDisplayStatus(_selectedStatusFilter)}",
                                            style: GoogleFonts.poppins(
                                                color: Colors.grey,
                                                fontSize: 12)),
                                        const SizedBox(height: 10),
                                        TextButton(
                                            onPressed: () {
                                              setState(() {
                                                _selectedStatusFilter = 'all';
                                                _selectedDateFilter = 'Dhamaan';
                                                _startDate = DateTime(2020);
                                                _currentPage = 1;
                                                _isLoadingPage = true;
                                              });
                                              _fetchData();
                                            },
                                            child: Text("Muuji Dhamaan (Reset)",
                                                style: GoogleFonts.poppins(
                                                    color: primaryBlue)))
                                      ],
                                    )))
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _displayedRecords.length,
                              separatorBuilder: (c, i) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                // 🛡️ SAFETY WRAPPER: PREVENTS WHITE SCREEN CRASHES 🛡️
                                try {
                                  return _ModernDebtCard(
                                    debt: _displayedRecords[index],
                                    currencySymbol: _selectedCurrency == 'USD'
                                        ? '\$'
                                        : '$_selectedCurrency ',
                                    onPay: () => _showPaymentModal(
                                        _displayedRecords[index]),
                                    onMessage: () => _launchWhatsApp(
                                        _displayedRecords[index]),
                                    onCall: () =>
                                        _makeCall(_displayedRecords[index]),
                                    onDelete: () => _deleteDebtSingle(
                                        _displayedRecords[index].id),
                                    onViewProfile: () => _showUserProfile(
                                        _displayedRecords[index]),
                                  );
                                } catch (e) {
                                  return Card(
                                    color: Colors.red[50],
                                    child: Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Text(
                                          "Error loading item index $index: $e",
                                          style: TextStyle(color: Colors.red)),
                                    ),
                                  );
                                }
                              },
                            ),

                          if (_hasMore && !_isLoadingPage)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: _isLoadingList
                                    ? const CircularProgressIndicator()
                                    : OutlinedButton(
                                        onPressed: _onLoadMore,
                                        child: Text("Load More",
                                            style: GoogleFonts.poppins())),
                              ),
                            ),
                          const SizedBox(height: 24),

                          // 6. ALERTS
                          if (_alerts.isNotEmpty) ...[
                            _SectionHeader(title: "Digniinaha"),
                            const SizedBox(height: 12),
                            Column(
                              children: _alerts
                                  .map((alert) => Card(
                                        elevation: 2,
                                        margin:
                                            const EdgeInsets.only(bottom: 12),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            side: BorderSide(
                                                color: alert.color,
                                                width: 1.5)),
                                        child: ListTile(
                                          leading: Icon(alert.icon,
                                              color: alert.color),
                                          title: Text(alert.message,
                                              style: GoogleFonts.poppins(
                                                  fontSize: 13)),
                                        ),
                                      ))
                                  .toList(),
                            ),
                            const SizedBox(height: 40),
                          ]
                        ],
                      ),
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

  // Helper for empty state display
  String getDisplayStatus(String apiVal) {
    return _statusMap.entries
        .firstWhere((e) => e.value == apiVal,
            orElse: () => const MapEntry('Unknown', ''))
        .key;
  }

  // --- SKELETON LOADER (Modern) ---
  Widget _buildSkeletonList() {
    return Column(
      children: List.generate(
          5,
          (index) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.02), blurRadius: 4)
                    ]),
                child: Row(
                  children: [
                    Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            color: Colors.grey.withOpacity(0.1),
                            shape: BoxShape.circle)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                              width: 150,
                              height: 16,
                              decoration: BoxDecoration(
                                  color: Colors.grey.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(4))),
                          const SizedBox(height: 8),
                          Container(
                              width: 80,
                              height: 12,
                              decoration: BoxDecoration(
                                  color: Colors.grey.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(4))),
                        ],
                      ),
                    ),
                    Container(
                        width: 60,
                        height: 20,
                        decoration: BoxDecoration(
                            color: Colors.grey.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4))),
                  ],
                ),
              )),
    );
  }

  // ===========================================================================
  // HELPERS
  // ===========================================================================

  void _showUserProfile(DebtRecord debt) {
    final theme = Theme.of(context);
    final isPaid = debt.isPaid || debt.amountDue <= 0.01;
    final paidAmt = debt.amountPaid;
    final isPartial = !isPaid && (paidAmt > 0);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: theme.cardColor,
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: const Color(0xFF0b65dd).withOpacity(0.1),
                    child: Text(
                      debt.clientName.isNotEmpty
                          ? debt.clientName[0].toUpperCase()
                          : "?",
                      style: GoogleFonts.poppins(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0b65dd)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(debt.clientName,
                            style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: theme.textTheme.bodyLarge?.color),
                            overflow: TextOverflow.ellipsis),
                        Text(debt.clientPhone,
                            style: GoogleFonts.poppins(color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Ionicons.close, color: Colors.grey),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
              const Divider(height: 30),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Status",
                          style: GoogleFonts.poppins(
                              color: Colors.grey, fontSize: 12)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                            color: (isPaid
                                    ? Colors.green
                                    : (isPartial ? Colors.blue : Colors.orange))
                                .withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4)),
                        child: Text(
                            isPaid
                                ? "La Bixiyay"
                                : (isPartial ? "Badh" : "Aan Bixin"),
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                color: isPaid
                                    ? Colors.green
                                    : (isPartial ? Colors.blue : Colors.orange),
                                fontSize: 12)),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text("Wadarta (Total Due)",
                          style: GoogleFonts.poppins(
                              color: Colors.grey, fontSize: 12)),
                      Text(_formatCurrency(debt.amountDue),
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                              color: Colors.red)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text("Faahfaahin",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          color: theme.textTheme.bodyLarge?.color))),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? Colors.grey[800]
                        : Colors.grey[50],
                    borderRadius: BorderRadius.circular(12)),
                child: Column(
                  children: [
                    _buildProfileRow(
                        "Taariikhda",
                        DateFormat('dd MMM yyyy')
                            .format(debt.createdAt.toDate())),
                    _buildProfileRow("Sababta", debt.reason),
                    _buildProfileRow(
                        "Inta la bixiyay", _formatCurrency(debt.amountPaid)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _launchWhatsApp(debt),
                      style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.green),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      icon: const Icon(Ionicons.logo_whatsapp,
                          size: 18, color: Colors.green),
                      label: Text("WhatsApp",
                          style: GoogleFonts.poppins(
                              color: Colors.green,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _showPaymentModal(debt);
                      },
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0b65dd),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      icon: const Icon(Ionicons.wallet_outline,
                          size: 18, color: Colors.white),
                      label: Text("Bixi Hadda",
                          style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey)),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).textTheme.bodyLarge?.color))),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. PAYMENT POPUP
  // ===========================================================================
  void _showPaymentModal(DebtRecord debt) {
    final TextEditingController amountController = TextEditingController();
    final allowedMethods =
        _paymentMethodsByCurrency[_selectedCurrency] ?? ['CASH'];
    _selectedPaymentMethod = allowedMethods.first;
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                  top: 20,
                  left: 20,
                  right: 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                        child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                                color: Colors.grey[300],
                                borderRadius: BorderRadius.circular(2)))),
                    const SizedBox(height: 20),
                    Text("Bixi Dayn (Pay Debt)",
                        style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color:
                                Theme.of(context).textTheme.bodyLarge?.color)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: Colors.grey.withOpacity(0.3))),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(debt.clientName,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600)),
                          Text(_formatCurrency(debt.amountDue),
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text("Habka Bixinta:",
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allowedMethods.map((methodKey) {
                        final label = _paymentProviders[methodKey] ?? methodKey;
                        final isSelected = _selectedPaymentMethod == methodKey;
                        return ChoiceChip(
                          label: Text(label),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected)
                              setModalState(
                                  () => _selectedPaymentMethod = methodKey);
                          },
                          selectedColor: const Color(0xFF0b65dd),
                          labelStyle: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color),
                          backgroundColor: Theme.of(context).cardColor,
                          shape: RoundedRectangleBorder(
                              side: BorderSide(
                                  color: Colors.grey.withOpacity(0.3)),
                              borderRadius: BorderRadius.circular(8)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(
                          color: Theme.of(context).textTheme.bodyLarge?.color),
                      decoration: InputDecoration(
                        labelText: "Cadadka la bixinayo",
                        prefixText: _selectedCurrency == 'USD' ? '\$ ' : '',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: Theme.of(context).cardColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final amount =
                                    double.tryParse(amountController.text);
                                if (amount == null || amount <= 0) return;
                                if (amount > debt.amountDue) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              "Cadadku wuu ka badan yahay deynta!")));
                                  return;
                                }

                                setModalState(() => isSaving = true);

                                try {
                                  await _apiService.payDebt(
                                      debt.id, amount, _selectedPaymentMethod);
                                  if (!mounted) return;
                                  Navigator.pop(context);
                                  _handleRefresh();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text("Waa la bixiyay!"),
                                          backgroundColor: Colors.green));
                                } catch (e) {
                                  setModalState(() => isSaving = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text("Error: $e"),
                                          backgroundColor: Colors.red));
                                }
                              },
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12))),
                        child: isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : Text("XAQIIJI (CONFIRM)",
                                style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // 3. REPORT DOWNLOAD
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
      final data = await _apiService.getDebtsPageData(
        currency: currency,
        startDate: start,
        endDate: end,
        statusFilter: status,
        page: 1,
        limit: 1000,
        branchId: _currentBranchId, // 🔥 ISOLATED LEDGER
      );

      final List<Map<String, dynamic>> reportData = data.debtRecords.map((d) {
        final amtPaid = d.amountPaid;
        final isPartial = !d.isPaid && (amtPaid > 0);

        return {
          'clientName': d.clientName,
          'clientPhone': d.clientPhone,
          'status': d.isPaid ? 'Bixiyay' : (isPartial ? 'Badh' : 'Aan Bixin'),
          'amountDue': d.amountDue,
          'currency': currency,
        };
      }).toList();

      final Map<String, dynamic> storeInfo =
          Map<String, dynamic>.from(_storeDetails);
      if (storeInfo['storeName'] == null)
        storeInfo['storeName'] = _authProvider.user?.name ?? "My Store";
      if (_storeSettings.logoUrl != null)
        storeInfo['logoUrl'] = _storeSettings.logoUrl;

      final Uint8List pdfBytes = await PdfTemplates.generateDebtsReport(
        debts: reportData,
        store: storeInfo,
        planId: _authProvider.subscriptionPlanId ?? 'trial',
        templatePreference: _storeSettings.invoiceTemplate,
        title: '',
      );

      Navigator.pop(context);

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: 'Debts_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Report Error: $e")));
    }
  }

  // ===========================================================================
  // 4. UTILITIES
  // ===========================================================================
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

  Future<void> _launchWhatsApp(DebtRecord debt) async {
    final message =
        "Asc ${debt.clientName}, fadlan soo bixi deynta laguugu leeyahay oo ah ${_formatCurrency(debt.amountDue)}. Mahadsanid.";
    String number = (debt.clientWhatsapp ?? debt.clientPhone)
        .replaceAll(RegExp(r'\s+|-|\(|\)'), '')
        .replaceAll('+', '');
    final url =
        Uri.parse("https://wa.me/$number?text=${Uri.encodeComponent(message)}");
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open WhatsApp")));
    }
  }

  Future<void> _makeCall(DebtRecord debt) async {
    final Uri launchUri = Uri(scheme: 'tel', path: debt.clientPhone);
    try {
      await launchUrl(launchUri);
    } catch (_) {}
  }

  Future<void> _deleteDebtSingle(String id) async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text("Xaqiijin"),
              content: const Text("Ma hubtaa inaad tirtirto dayntan?"),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text("Maya")),
                TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child:
                        const Text("Haa", style: TextStyle(color: Colors.red))),
              ],
            ));

    if (confirm == true) {
      await _apiService.deleteDebt(id);
      _handleRefresh();
    }
  }
}

// ===========================================================================
// HELPER WIDGETS
// ===========================================================================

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
          color: Theme.of(context).textTheme.bodyLarge?.color),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final String selectedFilter;
  final ValueChanged<String> onSelect;
  const _FilterBar({required this.selectedFilter, required this.onSelect});
  @override
  Widget build(BuildContext context) {
    final filters = [
      "Dhamaan",
      "Maanta",
      "Shalay",
      "Toddobaadkan",
      "Bishan",
      "Custom"
    ];
    return SizedBox(
      height: 45,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = selectedFilter == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: isSelected,
            onSelected: (selected) => onSelect(filter),
            labelStyle: GoogleFonts.poppins(
                color: isSelected
                    ? Colors.white
                    : Theme.of(context).textTheme.bodyLarge?.color,
                fontWeight: FontWeight.w600),
            selectedColor: const Color(0xFF0b65dd),
            backgroundColor: Theme.of(context).cardColor,
            shape: const StadiumBorder(
                side: BorderSide(color: Colors.transparent)),
          );
        },
      ),
    );
  }
}

class _DebtMetricCard extends StatelessWidget {
  final DebtMetric metric;
  final bool isSelected;
  const _DebtMetricCard({required this.metric, this.isSelected = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isSelected ? metric.color : metric.color.withOpacity(0.3),
            width: isSelected ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
              backgroundColor: metric.color,
              radius: 20,
              child: Icon(metric.icon, color: Colors.white, size: 20)),
          const SizedBox(height: 12),
          Text(metric.title,
              style: GoogleFonts.poppins(
                  color: metric.color.withOpacity(0.8),
                  fontSize: 13,
                  fontWeight: FontWeight.w500),
              maxLines: 2),
          const Spacer(),
          Text(metric.value,
              style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).textTheme.bodyLarge?.color),
              maxLines: 1),
        ],
      ),
    );
  }
}

class _ModernDebtCard extends StatelessWidget {
  final DebtRecord debt;
  final String currencySymbol;
  final VoidCallback onPay, onMessage, onCall, onDelete, onViewProfile;

  const _ModernDebtCard({
    required this.debt,
    required this.currencySymbol,
    required this.onPay,
    required this.onMessage,
    required this.onCall,
    required this.onDelete,
    required this.onViewProfile,
  });

  @override
  Widget build(BuildContext context) {
    bool isPaid = debt.isPaid || debt.amountDue <= 0.01;
    final paidAmt = debt.amountPaid;
    bool isPartial = !isPaid && (paidAmt > 0);

    Color statusColor =
        isPaid ? Colors.green : (isPartial ? Colors.blue : Colors.orange);
    String statusText =
        isPaid ? "La Bixiyay" : (isPartial ? "Badh" : "Aan Bixin");

    return GestureDetector(
      onTap: onViewProfile,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
            ]),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.grey[100],
                      child: const Icon(Ionicons.person,
                          color: Colors.grey, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(debt.clientName,
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.color)),
                        Text(debt.clientPhone,
                            style: GoogleFonts.poppins(
                                color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(statusText,
                      style: GoogleFonts.poppins(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 10)),
                )
              ],
            ),
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 12.0),
                child: Divider(height: 1)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Haraaga",
                      style: GoogleFonts.poppins(
                          color: Colors.grey, fontSize: 10)),
                  Text(
                      "$currencySymbol${NumberFormat("#,##0.##").format(debt.amountDue)}",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Theme.of(context).textTheme.bodyLarge?.color)),
                ]),
                Row(
                  children: [
                    _CircleIconBtn(
                        icon: Ionicons.call_outline,
                        color: Colors.blue,
                        onTap: onCall),
                    const SizedBox(width: 8),
                    _CircleIconBtn(
                        icon: Ionicons.logo_whatsapp,
                        color: Colors.green,
                        onTap: onMessage),
                    const SizedBox(width: 8),
                    _CircleIconBtn(
                        icon: Ionicons.trash_outline,
                        color: Colors.red,
                        onTap: onDelete),
                    const SizedBox(width: 8),
                    if (!isPaid)
                      ElevatedButton(
                        onPressed: onPay,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0b65dd),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10)),
                        child: Text("Bixi Hadda",
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                  ],
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _CircleIconBtn(
      {required this.icon, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }
}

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
  List<DebtRecord> _debts = [];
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
      final data = await widget.apiService.getDebtsPageData(
        currency: widget.currency,
        startDate: DateTime(2020),
        endDate: DateTime.now(),
        page: 1,
        limit: 100,
        statusFilter: 'all',
        branchId: widget.branchId, // 🔥 ISOLATED LEDGER
      );
      setState(() {
        _debts = data.debtRecords;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Masax Daymaha"), actions: [
        TextButton(
            onPressed: () => setState(() => _selectedIds.length == _debts.length
                ? _selectedIds.clear()
                : _selectedIds.addAll(_debts.map((d) => d.id))),
            child: Text(_selectedIds.length == _debts.length ? "None" : "All"))
      ]),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                    child: ListView.builder(
                        itemCount: _debts.length,
                        itemBuilder: (c, i) {
                          final d = _debts[i];
                          return CheckboxListTile(
                              value: _selectedIds.contains(d.id),
                              onChanged: (v) => setState(() => v!
                                  ? _selectedIds.add(d.id)
                                  : _selectedIds.remove(d.id)),
                              title: Text(d.clientName),
                              subtitle: Text(d.amountDue.toString()));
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
                                    for (var id in _selectedIds)
                                      await widget.apiService.deleteDebt(id);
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
                                : Text("MASAX (${_selectedIds.length})",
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
