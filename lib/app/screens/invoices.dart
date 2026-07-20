// File: lib/app/screens/invoices.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'dart:async';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'dart:typed_data';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:file_saver/file_saver.dart';
import 'package:hantikaab/app/widgets/api_error_widget.dart';
import 'package:hantikaab/helpers/localization_helper.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Localized View
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/api_service.dart';
// --- Local PDF Generation Import ---
import 'package:hantikaab/app/services/pdf/pdf_templates.dart';

// Re-use widgets from sales_screen
import 'package:hantikaab/app/screens/sales_screen.dart'
    show SaleCard, ViewSaleDetailsPage, EditSalePage;

class InvoiceScreen extends StatefulWidget {
  final bool startWithAddInvoice;
  const InvoiceScreen({super.key, this.startWithAddInvoice = false});
  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen>
    with SingleTickerProviderStateMixin {
  // --- API & State Management ---
  late ApiService _apiService;

  // Cache variables for Speed Optimization
  StoreSettings _storeSettings = StoreSettings();
  Map<String, dynamic> _storeDetails = {};
  LocalizationHelper _localizationHelper = LocalizationHelper('en');
  bool _isInit = true;

  late bool _isAddingNewInvoice;

  // --- Data Storage (Client-Side Filtering) ---
  List<Sale> _allInvoices = []; // Raw data from API
  List<Sale> _displayedInvoices = []; // Filtered data for UI
  PaginationData _pagination = PaginationData();

  Future<SalesPageData>? _salesListData; // For the "Add New" list

  // --- Filters ---
  String _listDateFilter = "This Month";

  // Maps UI Text to Internal Status ID
  final Map<String, String> _statusMap = {
    'Dhamaan': 'all',
    'Aan Bixin': 'unpaid',
    'Badh': 'partial',
    'Bixiyay': 'paid',
  };

  String _listStatusFilter = "all"; // internal value (e.g. 'unpaid')

  DateTime _listStartDate = DateTime.now();
  DateTime _listEndDate = DateTime.now();
  final TextEditingController _listSearchController = TextEditingController();
  int _listCurrentPage = 1;

  // Add Mode Filters
  String _addDateFilter = "This Year";
  DateTime _addStartDate = DateTime.now();
  DateTime _addEndDate = DateTime.now();
  final TextEditingController _addSearchController = TextEditingController();
  int _addCurrentPage = 1;

  // --- Loading States ---
  bool _isLoadingPage = true; // Shows Skeleton
  String _currentBranchId = ''; // 🔥 ADDED: Track active location

  @override
  void initState() {
    super.initState();
    _isAddingNewInvoice = widget.startWithAddInvoice;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apiService = Provider.of<ApiService>(context, listen: false);

    // 🔥 ISOLATED HISTORY: Listen to active branch!
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (_isInit) {
      _currentBranchId = activeBranchId;

      // Initial load for UI (Language/Currency) and Caching for PDF
      _fetchSettingsAndDetails();

      _setInitialDateFilters();

      // Fetch Data
      _fetchInvoiceList();
      if (_isAddingNewInvoice) _fetchAddList();

      _listSearchController
          .addListener(() => _onFilterChanged(isInvoiceList: true));
      _addSearchController
          .addListener(() => _onFilterChanged(isInvoiceList: false));
      _isInit = false;
    } else if (_currentBranchId != activeBranchId) {
      // 🔥 FIX: Refresh instantly safely without causing "setState during build" errors
      _currentBranchId = activeBranchId;
      Future.microtask(() {
        _fetchInvoiceList(page: 1, isRefresh: true);
        if (_isAddingNewInvoice) _fetchAddList(page: 1);
      });
    }
  }

  Future<void> _fetchSettingsAndDetails() async {
    try {
      final settings = await _apiService.getSettings();
      final details = await _apiService.getStoreDetails();
      if (mounted) {
        setState(() {
          _storeSettings = settings;
          _storeDetails = details;
          _localizationHelper = LocalizationHelper(settings.language);
        });
      }
    } catch (e) {
      debugPrint("Error loading initial settings: $e");
    }
  }

  @override
  void dispose() {
    _listSearchController.dispose();
    _addSearchController.dispose();
    super.dispose();
  }

  void _setInitialDateFilters() {
    final now = DateTime.now();
    // Default Invoice List to This Month
    _listStartDate = DateTime(now.year, now.month, 1);
    _listEndDate =
        DateTime(now.year, now.month + 1, 0).copyWith(hour: 23, minute: 59);
    _listDateFilter = "This Month";

    // Default Add List to This Year
    _addStartDate = DateTime(now.year, 1, 1);
    _addEndDate = DateTime(now.year, 12, 31).copyWith(hour: 23, minute: 59);
    _addDateFilter = "This Year";
  }

  // ===========================================================================
  // 🚀 CORE FIX: CLIENT-SIDE FILTERING STRATEGY
  // ===========================================================================

  Future<void> _fetchInvoiceList({int page = 1, bool isRefresh = false}) async {
    if (!isRefresh && page == 1) {
      setState(() => _isLoadingPage = true);
    }

    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final userRole = authProvider.user?.role ?? 'user';
    final userId = authProvider.userId;
    String? filterUserId = (userRole != 'admin') ? userId : null;

    try {
      // 1. REQUEST 'ALL' DATA from API (Ignore status filter here)
      final data = await _apiService.getSalesPageData(
        view: 'invoices',
        currency: _storeSettings.currencies.isNotEmpty
            ? _storeSettings.currencies.first
            : 'USD',
        startDate: _listStartDate,
        endDate: _listEndDate,
        page: page,
        searchQuery: _listSearchController.text,
        status: 'all', // ALWAYS fetch all, filter locally
        userId: filterUserId,
        branchId: _currentBranchId, // 🔥 ISOLATED INVOICE HISTORY
      );

      if (mounted) {
        setState(() {
          _listCurrentPage = page;
          if (page == 1) {
            _allInvoices = data.salesList;
          } else {
            _allInvoices.addAll(data.salesList);
          }
          _pagination = data.pagination;

          // 2. APPLY LOCAL FILTER (Robust Case-Insensitive Check)
          _applyLocalFilters();

          _isLoadingPage = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching invoices: $e");
      if (mounted) setState(() => _isLoadingPage = false);
    }
  }

  void _applyLocalFilters() {
    if (_listStatusFilter == 'all') {
      _displayedInvoices = List.from(_allInvoices);
    } else {
      // FIX: Filter strictly by lowercase comparison to handle "Unpaid" vs "unpaid"
      _displayedInvoices = _allInvoices.where((inv) {
        // Map sale status to invoice status if needed,
        // usually sale.status is 'paid', 'unpaid', 'partial'
        final status = (inv.status)?.toLowerCase();
        return status == _listStatusFilter.toLowerCase();
      }).toList();
    }
  }

  Future<void> _fetchAddList({int page = 1}) async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final userId =
        (authProvider.user?.role != 'admin') ? authProvider.userId : null;

    setState(() {
      _addCurrentPage = page;
      _salesListData = _apiService.getSalesPageData(
        view: 'invoices',
        currency: 'USD',
        startDate: _addStartDate,
        endDate: _addEndDate,
        page: _addCurrentPage,
        searchQuery: _addSearchController.text,
        status: 'all',
        userId: userId,
        branchId: _currentBranchId, // 🔥 ISOLATED ADD LIST
      );
    });
  }

  void _onFilterChanged({required bool isInvoiceList}) {
    // Debounce slightly
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (isInvoiceList) {
        _fetchInvoiceList(page: 1);
      } else {
        _fetchAddList(page: 1);
      }
    });
  }

  // ===========================================================================
  // === UI BUILD ===
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
            _isAddingNewInvoice ? 'Create Invoice from Sale' : 'Invoices',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                fontSize: 22,
                color: Colors.white)),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        leading: _isAddingNewInvoice
            ? IconButton(
                icon: const Icon(Ionicons.close_outline),
                onPressed: () => setState(() => _isAddingNewInvoice = false))
            : null,
      ),
      body: _isAddingNewInvoice
          ? _buildAddNewInvoiceView()
          : _buildInvoiceListView(),
      floatingActionButton: _isAddingNewInvoice
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                setState(() {
                  _isAddingNewInvoice = true;
                  _onFilterChanged(isInvoiceList: false);
                });
              },
              icon: const Icon(Ionicons.add_outline, color: Colors.white),
              label: Text('New Invoice',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, color: Colors.white)),
              backgroundColor: primaryColor,
            ),
    );
  }

  // --- INVOICE LIST VIEW (With Skeleton) ---
  Widget _buildInvoiceListView() {
    return Column(
      children: [
        _buildControlsHeader(isInvoiceList: true),
        Expanded(
          child: _isLoadingPage && _displayedInvoices.isEmpty
              ? _buildSkeletonList()
              : RefreshIndicator(
                  onRefresh: () => _fetchInvoiceList(page: 1, isRefresh: true),
                  child: _displayedInvoices.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Ionicons.document_text_outline,
                                  size: 60,
                                  color: Colors.grey.withOpacity(0.5)),
                              const SizedBox(height: 16),
                              Text('No invoices found.',
                                  style:
                                      GoogleFonts.poppins(color: Colors.grey)),
                              TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _listStatusFilter = 'all';
                                      _listDateFilter = 'This Month';
                                      _setInitialDateFilters();
                                    });
                                    _fetchInvoiceList();
                                  },
                                  child: const Text("Reset Filters"))
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8.0),
                          itemCount: _displayedInvoices.length + 1,
                          itemBuilder: (context, index) {
                            if (index == _displayedInvoices.length) {
                              return _buildLoadMoreButton(
                                hasMore: _pagination.hasMore,
                                onPressed: () => _fetchInvoiceList(
                                    page: _listCurrentPage + 1),
                              );
                            }
                            return _buildCard(sale: _displayedInvoices[index]);
                          },
                        ),
                ),
        ),
      ],
    );
  }

  // --- ADD NEW INVOICE VIEW ---
  Widget _buildAddNewInvoiceView() {
    return Column(
      children: [
        _buildControlsHeader(isInvoiceList: false),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text('Select a sale to create an invoice from.',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        ),
        Expanded(
          child: FutureBuilder<SalesPageData>(
            // 🔥 FIX: Forces UI to wipe old data on branch switch
            key: ValueKey(_currentBranchId),
            future: _salesListData,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  snapshot.data == null) {
                return _buildSkeletonList();
              }
              if (snapshot.hasError) {
                return ApiErrorWidget(
                  error: snapshot.error!,
                  onRetry: () => _onFilterChanged(isInvoiceList: false),
                );
              }
              if (!snapshot.hasData || snapshot.data!.salesList.isEmpty) {
                return Center(
                  child: Text(
                    'No sales found for the selected filters.',
                    style: GoogleFonts.poppins(),
                    textAlign: TextAlign.center,
                  ),
                );
              }

              final sales = snapshot.data!.salesList;
              final pagination = snapshot.data!.pagination;

              return RefreshIndicator(
                onRefresh: () => _fetchAddList(page: 1),
                child: ListView.builder(
                  padding: const EdgeInsets.all(8.0),
                  itemCount: sales.length + 1,
                  itemBuilder: (context, index) {
                    if (index == sales.length) {
                      return _buildLoadMoreButton(
                        hasMore: pagination.hasMore,
                        onPressed: () =>
                            _fetchAddList(page: _addCurrentPage + 1),
                      );
                    }
                    return _buildCard(sale: sales[index], isCreateMode: true);
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // --- SKELETON LOADER ---
  Widget _buildSkeletonList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 6,
      itemBuilder: (context, index) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
          ),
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
                        width: 140,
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
        );
      },
    );
  }

  // ===========================================================================
  // === COMPONENTS & HELPERS ===
  // ===========================================================================

  Widget _buildCard({required Sale sale, bool isCreateMode = false}) {
    if (isCreateMode) {
      return SaleCard(
        sale: sale,
        localizationHelper: _localizationHelper,
        onDelete: () {},
        onPrint: () {},
        onEdit: () {},
        onView: () => _handleInvoiceAction('create', sale),
      );
    }

    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final canManage = _canManage(sale);

    return Stack(
      children: [
        SaleCard(
          sale: sale,
          localizationHelper: _localizationHelper,
          onDelete: canManage ? () => _handleRefund(sale) : () {},
          onPrint: () => _showPdfActionSheet(context, sale),
          onEdit: canManage ? () => _handleEdit(sale) : () {},
          onView: () => _handleView(sale),
        ),
        if (canManage)
          Positioned(
            right: 12,
            top: 12,
            child: InkWell(
              onTap: () => _handleRefund(sale),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1), shape: BoxShape.circle),
                child: const Icon(Ionicons.return_up_back,
                    size: 18, color: Colors.red),
              ),
            ),
          )
      ],
    );
  }

  Widget _buildLoadMoreButton(
      {required bool hasMore, required VoidCallback onPressed}) {
    if (hasMore) {
      return Center(
        child: TextButton(onPressed: onPressed, child: const Text('Load More')),
      );
    }
    return const SizedBox(height: 80);
  }

  Widget _buildControlsHeader({required bool isInvoiceList}) {
    final List<String> dateFilters = [
      "This Month",
      "Today",
      "Yesterday",
      "7 Days",
      "This Year",
      "Custom",
      "All"
    ];

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(color: Theme.of(context).cardColor, boxShadow: [
        BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 5))
      ]),
      child: Column(
        children: [
          TextField(
              controller:
                  isInvoiceList ? _listSearchController : _addSearchController,
              decoration: InputDecoration(
                  hintText: isInvoiceList
                      ? 'Search by name, phone, or invoice #'
                      : 'Search sales by name or phone',
                  hintStyle: GoogleFonts.poppins(color: Colors.grey),
                  prefixIcon: const Icon(Ionicons.search, color: Colors.grey),
                  filled: true,
                  fillColor: Theme.of(context).scaffoldBackgroundColor,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide.none))),
          const SizedBox(height: 12),
          _buildFilterBar(
              title: "Date:",
              filters: dateFilters,
              selectedFilter: isInvoiceList ? _listDateFilter : _addDateFilter,
              onSelected: (filter) {
                if (filter == "Custom") {
                  _selectDateRange(context, isInvoiceList);
                } else {
                  _updateDateFilters(filter, isInvoiceList);
                  _onFilterChanged(isInvoiceList: isInvoiceList);
                }
              }),
          if (isInvoiceList) ...[
            const SizedBox(height: 8),
            // FIX: Using mapped keys for status filter
            _buildFilterBar(
                title: "Status:",
                filters: _statusMap.keys.toList(),
                selectedFilter: _getDisplayStatus(_listStatusFilter),
                onSelected: (displayFilter) {
                  setState(() {
                    // Convert Display Name (Aan Bixin) -> API Value (unpaid)
                    _listStatusFilter = _statusMap[displayFilter]!;
                    _isLoadingPage = true; // Trigger Skeleton
                  });
                  // Apply Local Filter
                  _applyLocalFilters();
                  Future.delayed(Duration(milliseconds: 300), () {
                    if (mounted) setState(() => _isLoadingPage = false);
                  });
                }),
          ]
        ],
      ),
    );
  }

  String _getDisplayStatus(String apiVal) {
    return _statusMap.entries
        .firstWhere((e) => e.value == apiVal,
            orElse: () => const MapEntry('Dhamaan', 'all'))
        .key;
  }

  Widget _buildFilterBar(
      {required String title,
      required List<String> filters,
      required String selectedFilter,
      required ValueChanged<String> onSelected}) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Text(title, style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
          const SizedBox(width: 8),
          Expanded(
              child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = filters[index];
              return ChoiceChip(
                label: Text(filter, style: GoogleFonts.poppins(fontSize: 13)),
                selected: selectedFilter == filter,
                onSelected: (selected) => onSelected(filter),
                labelStyle: GoogleFonts.poppins(
                    color: selectedFilter == filter
                        ? Colors.white
                        : Theme.of(context).textTheme.bodyLarge?.color,
                    fontWeight: FontWeight.w500),
                selectedColor: Theme.of(context).primaryColor,
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                side: BorderSide(color: Colors.grey.shade300),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              );
            },
          )),
        ],
      ),
    );
  }

  void _updateDateFilters(String filter, bool isInvoiceList) {
    final now = DateTime.now();
    DateTime startDate = now;
    DateTime endDate = now;

    switch (filter) {
      case "Today":
        startDate = DateTime(now.year, now.month, now.day);
        endDate = startDate.copyWith(hour: 23, minute: 59);
        break;
      case "Yesterday":
        final yesterday = now.subtract(const Duration(days: 1));
        startDate = DateTime(yesterday.year, yesterday.month, yesterday.day);
        endDate = startDate.copyWith(hour: 23, minute: 59);
        break;
      case "7 Days":
        startDate = now.subtract(const Duration(days: 7));
        endDate = now.copyWith(hour: 23, minute: 59);
        break;
      case "This Month":
        startDate = DateTime(now.year, now.month, 1);
        endDate =
            DateTime(now.year, now.month + 1, 0).copyWith(hour: 23, minute: 59);
        break;
      case "This Year":
        startDate = DateTime(now.year, 1, 1);
        endDate = DateTime(now.year, 12, 31).copyWith(hour: 23, minute: 59);
        break;
      case "All":
      default:
        startDate = DateTime(now.year - 5, 1, 1);
        endDate = DateTime(now.year, 12, 31).copyWith(hour: 23, minute: 59);
        filter = "All";
        break;
    }

    setState(() {
      if (isInvoiceList) {
        _listDateFilter = filter;
        _listStartDate = startDate;
        _listEndDate = endDate;
      } else {
        _addDateFilter = filter;
        _addStartDate = startDate;
        _addEndDate = endDate;
      }
    });
  }

  Future<void> _selectDateRange(
      BuildContext context, bool isInvoiceList) async {
    final initialStart = isInvoiceList ? _listStartDate : _addStartDate;
    final initialEnd = isInvoiceList ? _listEndDate : _addEndDate;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Theme.of(context).primaryColor,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isInvoiceList) {
          _listStartDate = picked.start;
          _listEndDate = picked.end;
          _listDateFilter = "Custom";
        } else {
          _addStartDate = picked.start;
          _addEndDate = picked.end;
          _addDateFilter = "Custom";
        }
      });
      _onFilterChanged(isInvoiceList: isInvoiceList);
    }
  }

  bool _canManage(Sale sale) {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final user = authProvider.user;
    if (user == null) return false;
    if (user.role == 'admin') return true;
    return true;
  }

  Future<void> _handleEdit(Sale sale) async {
    if (!_canManage(sale)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Access Denied: You cannot edit this sale."),
          backgroundColor: Colors.red));
      return;
    }
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditSalePage(sale: sale, apiService: _apiService),
      ),
    );
    if (result == true) {
      _fetchInvoiceList(page: 1, isRefresh: true);
    }
  }

  Future<void> _handleRefund(Sale sale) async {
    if (!_canManage(sale)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Access Denied: You cannot refund this sale."),
          backgroundColor: Colors.red));
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Refund"),
        content: const Text(
            "Are you sure you want to refund this sale? This will void the invoice and adjust stocks if configured."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("Refund Sale"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _apiService.voidSale(sale.id);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Sale refunded successfully."),
            backgroundColor: Colors.green));
        _fetchInvoiceList(page: 1, isRefresh: true);
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Error refunding sale: $e"),
            backgroundColor: Colors.red));
      }
    }
  }

  void _handleView(Sale sale) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ViewSaleDetailsPage(
          sale: sale,
          localizationHelper: _localizationHelper,
          onPrint: () => _showPdfActionSheet(context, sale),
        ),
      ),
    );
  }

  void _showPdfActionSheet(BuildContext context, Sale sale) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("Invoice Options",
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 10),
              ListTile(
                leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child:
                        const Icon(Ionicons.eye_outline, color: Colors.blue)),
                title: Text("View PDF", style: GoogleFonts.poppins()),
                onTap: () {
                  Navigator.pop(ctx);
                  _handleInvoiceAction('view', sale);
                },
              ),
              ListTile(
                leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Ionicons.download_outline,
                        color: Colors.green)),
                title: Text("Download PDF", style: GoogleFonts.poppins()),
                onTap: () {
                  Navigator.pop(ctx);
                  _handleInvoiceAction('download', sale);
                },
              ),
              ListTile(
                leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Ionicons.share_social_outline,
                        color: Colors.orange)),
                title: Text("Share PDF", style: GoogleFonts.poppins()),
                onTap: () {
                  Navigator.pop(ctx);
                  _handleInvoiceAction('share', sale);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleInvoiceAction(String action, Sale sale) async {
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) =>
            const Center(child: CircularProgressIndicator()));
    try {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      if (_storeDetails.isEmpty || _storeSettings.currencies.isEmpty)
        await _fetchSettingsAndDetails();
      final Map<String, dynamic> pdfStoreData =
          Map<String, dynamic>.from(_storeDetails);
      if (_storeSettings.logoUrl != null)
        pdfStoreData['logoUrl'] = _storeSettings.logoUrl;
      String storeName =
          pdfStoreData['storeName'] ?? pdfStoreData['name'] ?? '';
      if (storeName.isEmpty) storeName = authProvider.user?.name ?? 'My Store';
      pdfStoreData['storeName'] = storeName;
      String custPhone = sale.customerPhone ?? '';
      String custAddr = '';
      if (sale.customerId != null && sale.customerId!.isNotEmpty) {
        try {
          final custDoc = await FirebaseFirestore.instance
              .collection('customers')
              .doc(sale.customerId)
              .get();
          if (custDoc.exists) {
            final data = custDoc.data();
            if (custPhone.isEmpty || custPhone == 'N/A')
              custPhone = data?['phone'] ?? '';
            custAddr = data?['address'] ?? '';
          }
        } catch (e) {
          print("Could not fetch customer details: $e");
        }
      }
      final Map<String, dynamic> saleDataMap = {
        'invoiceId': sale.id.substring(0, 8).toUpperCase(),
        'createdAt': sale.createdAt.toDate().toIso8601String(),
        'customerName': sale.customerName,
        'customerPhone': custPhone,
        'customerAddress': custAddr,
        'invoiceCurrency': sale.currency,
        'totalAmount': sale.totalAmount,
        'totalPaid': sale.amountPaid,
        'debtAmount': sale.debtAmount,
        'items': sale.items
            .map((item) => {
                  'productName': item.productName,
                  'quantity': item.quantity,
                  'pricePerUnit': item.pricePerUnit,
                  'subtotal': item.itemTotal
                })
            .toList(),
      };
      final Uint8List pdfBytes = await PdfTemplates.generateInvoice(
        saleData: saleDataMap,
        store: pdfStoreData,
        planId: authProvider.subscriptionPlanId ?? 'trial',
        templatePreference: _storeSettings.invoiceTemplate,
      );
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      switch (action) {
        case 'view':
        case 'create':
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (context) => Scaffold(
                  appBar: AppBar(
                      title: Text('Invoice Preview',
                          style: GoogleFonts.poppins(color: Colors.white)),
                      foregroundColor: Colors.white,
                      backgroundColor: Theme.of(context).primaryColor),
                  body: PdfPreview(
                      build: (format) => pdfBytes,
                      allowSharing: true,
                      allowPrinting: true,
                      canChangePageFormat: false,
                      canDebug: false))));
          if (action == 'create') {
            setState(() => _isAddingNewInvoice = false);
            _onFilterChanged(isInvoiceList: true);
          }
          break;
        case 'share':
          await Printing.sharePdf(
              bytes: pdfBytes,
              filename: 'invoice_${sale.id.substring(0, 6)}.pdf');
          break;
        case 'download':
          await FileSaver.instance.saveFile(
              name: 'invoice_${sale.id.substring(0, 6)}.pdf',
              bytes: pdfBytes,
              mimeType: MimeType.pdf);
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Invoice downloaded successfully.'),
                backgroundColor: Colors.green));
          break;
      }
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error generating PDF: ${e.toString()}'),
            backgroundColor: Colors.red));
    }
  }
}
