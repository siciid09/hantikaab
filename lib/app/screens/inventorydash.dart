import 'dart:convert';
import 'dart:async';
import 'package:hantikaab/app/pages/edit/editpro.dart'; // Ensure this import exists for the Cart feature
import 'package:hantikaab/app/pages/add_sale.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Localized Stock View
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:gal/gal.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
// --- API Services & Models ---
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/pages/addpro.dart';
import 'package:hantikaab/app/pages/edit/editpro.dart'; // Ensure this import exists for the Cart feature
import 'package:hantikaab/app/pages/add_sale.dart';

// =============================================================================
// 1. SAFE PARSER HELPER
// =============================================================================
class SafeParser {
  static String str(dynamic value, [String fallback = 'Unknown']) {
    if (value == null) return fallback;
    if (value is String && value.trim().isEmpty) return fallback;
    return value.toString();
  }

  static double numVal(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      String clean = value.replaceAll(RegExp(r'[^0-9.]'), '');
      return double.tryParse(clean) ?? 0.0;
    }
    return 0.0;
  }
}

// --- Public SectionHeader ---
class SectionHeader extends StatelessWidget {
  final String title;
  const SectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
      child: Text(title,
          style:
              GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }
}

// --- Main Inventory Screen ---
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late ApiService _apiService;

  // --- Unified State (Fix #1) ---
  List<Product> _products = [];
  final Set<String> _selectedIds = {}; // Tracks bulk selection

  bool _isLoading = true;
  String _sortBy = 'createdAt';
  bool _sortDesc = true;
  String? _categoryFilter = 'Dhammaan';
  final TextEditingController _searchController = TextEditingController();

  // Pagination
  int _page = 1;
  final int _limit = 20; // Increased limit for list view
  bool _hasMore = true;

  // Cache for Dashboard widgets
  List<Product> _dashboardCache = [];

  // Currency
  String _selectedCurrency = 'USD';

  // Futures
  late Future<dynamic> _statsFuture;
  late Future<ProductStockKPIs> _kpisFuture;
  late Future<List<String>> _categoriesFuture;

  bool _isDataLoaded = false;

  @override
  void initState() {
    super.initState();
    // Fix #5: Initialize debounced search listener
    _searchController.addListener(() {
      _debounceSearch();
    });
  }

  Timer? _debounce;
  void _debounceSearch() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _fetchProducts(isInitial: true);
    });
  }

  // 🔥 ADDED: Track the active location ID
  String _currentBranchId = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apiService = Provider.of<ApiService>(context, listen: false);

    // 🔥 LOCALIZED STOCK: Listen to the warehouse dropdown!
    final activeBranchId =
        Provider.of<BranchProvider>(context).currentBranch?.id ?? 'all';

    if (!_isDataLoaded) {
      _currentBranchId = activeBranchId;
      _categoriesFuture = _apiService.getCategories();
      _loadSettings();
      _refreshAllData();
      _isDataLoaded = true;
    } else if (_currentBranchId != activeBranchId) {
      // If an Admin switches warehouses, refresh the inventory instantly!
      _currentBranchId = activeBranchId;
      _refreshAllData();
    }
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _apiService.getSettings();
      if (mounted) {
        setState(() {
          if (settings.currencies.isNotEmpty) {
            _selectedCurrency = settings.currencies.first;
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green));
  }

  Future<void> _refreshAllData() async {
    _fetchProducts(isInitial: true);
    _fetchDashboardCache();

    setState(() {
      _kpisFuture = _apiService.getProductsKPIs(
          branchId: _currentBranchId); // 🔥 Passed Location
      _categoriesFuture = _apiService.getCategories();

      // Analytics for Smart Card
      final statsResult = _apiService.getAnalyticsPageData(
        DateTime.now().subtract(const Duration(days: 30)),
        DateTime.now(),
        _selectedCurrency,
        branchId: _currentBranchId, // 🔥 Passed Location
      );
      _statsFuture = Future.value(statsResult);
    });
  }

  // Fetch data specifically for the expiring/expired widgets
  Future<void> _fetchDashboardCache() async {
    try {
      final result = await _apiService.getPaginatedProducts(
          limit: 50,
          page: 1,
          currency: '',
          branchId: _currentBranchId); // 🔥 Passed Location
      if (mounted) {
        setState(() => _dashboardCache = result.products);
      }
    } catch (_) {}
  }

  Future<void> _fetchProducts(
      {bool isInitial = false, bool nextPage = false}) async {
    if (isInitial) {
      setState(() {
        _isLoading = true;
        _page = 1;
        _products.clear();
        _selectedIds.clear(); // Clear selections on refresh
      });
    } else if (nextPage) {
      setState(() {
        _isLoading = true;
        _page++;
      });
    } else {
      // Previous page
      if (_page > 1) {
        setState(() {
          _isLoading = true;
          _page--;
        });
      } else {
        return;
      }
    }

    try {
      final result = await _apiService.getPaginatedProducts(
        currency: _selectedCurrency,
        limit: _limit,
        page: _page,
        sortBy: _sortBy,
        descending: _sortDesc,
        category: _categoryFilter == 'Dhammaan' ? null : _categoryFilter,
        searchQuery: _searchController.text,
        branchId: _currentBranchId, // 🔥 Passed Location
      );

      if (mounted) {
        setState(() {
          _products = result.products;
          _hasMore = result.pagination.hasMore;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showSnackbar("Khalad ku yimid helitaanka alaabta.", isError: true);
    }
  }

  // --- Selection Logic ---
  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (_selectedIds.length == _products.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.addAll(_products.map((p) => p.id));
      }
    });
  }

  // --- Bulk Actions (Fix #3) ---
  void _bulkDelete() async {
    if (_selectedIds.isEmpty) return;

    bool confirm = await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: const Text("Tirtir Alaabta?"),
                  content: Text(
                      "Ma hubtaa inaad tirtirto ${_selectedIds.length} alaab?"),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text("Maya")),
                    ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text("Haa",
                            style: TextStyle(color: Colors.white)))
                  ],
                )) ??
        false;

    if (confirm) {
      try {
        await _apiService.bulkDeleteProducts(_selectedIds.toList());
        _showSnackbar("${_selectedIds.length} alaab ayaa la tirtiray.");
        _refreshAllData();
      } catch (e) {
        _showSnackbar("Error: $e", isError: true);
      }
    }
  }

// inside inventorydash.dart

  void _bulkEdit() {
    // Check if only 1 is selected
    if (_selectedIds.length != 1) {
      _showSnackbar("Fadlan dooro 1 alaab si aad u bedesho.", isError: true);
      return;
    }

    final id = _selectedIds.first;

    // 🔥 FIX: Find the actual product object from the list
    final productToEdit = _products.firstWhere((p) => p.id == id,
        orElse: () => Product(
              id: id,
              name: '',
              quantity: 0,
              salePrices: {},
              costPrices: {},
              options: [],
              storeId: '',
              createdAt: Timestamp.now(), // 👈 CHANGED FROM DateTime.now()
            ));

    // 🔥 FIX: Pass the 'product' object to the screen
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => EditProductScreen(
                productId: id, product: productToEdit // <--- PASS DATA HERE
                ))).then((_) => _refreshAllData());
  }

  void _bulkAddToCart() {
    if (_selectedIds.isEmpty) return;

    final selectedProducts =
        _products.where((p) => _selectedIds.contains(p.id)).toList();

    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                AddSalePage(preSelectedProducts: selectedProducts)));

    // Optional: Clear selection after returning
    setState(() => _selectedIds.clear());
  }

  // ===========================================================================
  // 🖨️ QR CODE LOGIC
  // ===========================================================================
  static Future<Uint8List> generateQRImageBytes(
      String productId, String productName) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        build: (pw.Context context) {
          return pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(productName,
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold, fontSize: 10),
                    textAlign: pw.TextAlign.center),
                pw.SizedBox(height: 5),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: productId,
                  width: 100,
                  height: 100,
                ),
                pw.SizedBox(height: 5),
                pw.Text(productId, style: const pw.TextStyle(fontSize: 8)),
              ],
            ),
          );
        },
      ),
    );
    await for (final page
        in Printing.raster(await pdf.save(), pages: [0], dpi: 200)) {
      return await page.toPng();
    }
    throw Exception("Failed to generate QR");
  }

  Future<void> _showQRDialog(String productId, String productName) async {
    // Implementation same as before...
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final Uint8List imageBytes =
          await generateQRImageBytes(productId, productName);
      if (mounted) Navigator.pop(context);
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => _QRPreviewDialog(
            initialBytes: imageBytes,
            productId: productId,
            productName: productName,
            onRegenerate: () async =>
                await generateQRImageBytes(productId, productName),
          ),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _showSnackbar("Error generating QR: $e", isError: true);
    }
  }

  // ===========================================================================
  // 📄 EXPORT LOGIC
  // ===========================================================================
  void _showExportOptions() {
    String? selectedCategory = 'Dhammaan';
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              padding: const EdgeInsets.all(16.0),
              child: Wrap(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Ionicons.document_text_outline),
                    title: Text('Dhoofi Warbixinta Alaabta',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                  ),
                  const Divider(),
                  FutureBuilder<List<String>>(
                    future: _categoriesFuture,
                    builder: (context, snapshot) {
                      final categories = ['Dhammaan', ...?snapshot.data];
                      return DropdownButtonFormField<String>(
                        value: selectedCategory,
                        decoration: InputDecoration(
                            labelText: 'Dooro Qayb',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8))),
                        items: categories
                            .map((cat) => DropdownMenuItem(
                                value: cat,
                                child:
                                    Text(cat, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (value) =>
                            setModalState(() => selectedCategory = value),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    leading: const Icon(Ionicons.file_tray_full_outline),
                    title: const Text('Download PDF'),
                    onTap: () {
                      Navigator.pop(context);
                      _generateAndShowPdf(
                          category: selectedCategory,
                          reportTitle: "Warbixinta Guud ee Alaabta",
                          currency: _selectedCurrency);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _generateAndShowPdf(
      {DateTimeRange? dateRange,
      String? category,
      required String reportTitle,
      required String currency}) async {
    _showSnackbar("Waan diyaarinayaa warbixintaada...");
    try {
      final Uint8List pdfBytes = await _apiService.getProductReportPdf(
        format: 'pdf',
        currency: currency,
        category: category == 'Dhammaan' ? null : category,
        startDate: dateRange?.start,
        endDate: dateRange?.end,
      );

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => Scaffold(
            appBar: AppBar(title: Text(reportTitle)),
            body: PdfPreview(
                build: (format) => pdfBytes,
                allowSharing: true,
                allowPrinting: true,
                canChangePageFormat: false),
          ),
        ),
      );
    } catch (e) {
      _showSnackbar("Error generating report", isError: true);
    }
  }

  // ===========================================================================
  // 🧩 MAIN BUILD
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Ionicons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Maamulka Bakhaarka',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold, color: Colors.black)),
        centerTitle: true,
        actions: [
          IconButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(
                      builder: (_) => const AddProductScreen()))
                  .then((_) => _refreshAllData()),
              icon:
                  const Icon(Ionicons.add_circle_outline, color: Colors.black)),
          IconButton(
              onPressed: _showExportOptions,
              icon: const Icon(Ionicons.download_outline, color: Colors.black)),
        ],
      ),
      // Use Stack to overlay the Bulk Action Bar (Fix #3)
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshAllData,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildSmartAlerts()),

                SliverToBoxAdapter(
                    child: SectionHeader(title: "Dulmar (Overview)")),
                SliverToBoxAdapter(
                    child: _buildSummarySection()), // Fix #4 applied inside

                // Fix #6: Removed _buildInventoryHealth() entirely

                // NEW: Dashboard Special Lists (Expiring/Expired)
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
                SliverToBoxAdapter(child: _buildDashboardSpecialLists()),

                // Smart Analytics
                SliverToBoxAdapter(
                    child: SectionHeader(title: "Falanqayn Casri ah")),
                SliverToBoxAdapter(child: _buildSmartAnalyticsCard()),

                const SliverToBoxAdapter(
                    child:
                        Divider(height: 40, thickness: 5, color: Colors.white)),

                // Unified Filter Section
                SliverToBoxAdapter(
                    child: SectionHeader(title: "Dhammaan Alaabta")),
                SliverToBoxAdapter(child: _buildFilters()),

                // Fix #2: Compact List View
                _buildProductList(),

                SliverToBoxAdapter(child: _buildPaginationControls()),

                // Extra space for bottom bar
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
          ),

          // Fix #3: Floating Bulk Action Bar
          if (_selectedIds.isNotEmpty)
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: _buildBulkActionBar(),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 🧩 WIDGETS
  // ===========================================================================

  // Fix #3: Bulk Action Bar Implementation
  Widget _buildBulkActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 10,
                offset: const Offset(0, 5))
          ]),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Text("${_selectedIds.length} Selected",
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(width: 10),
          Container(height: 24, width: 1, color: Colors.grey),
          const SizedBox(width: 10),

          // Delete
          IconButton(
            icon: const Icon(Ionicons.trash, color: Colors.redAccent),
            onPressed: _bulkDelete,
            tooltip: "Delete",
          ),

          // Edit (Only if 1 selected)
          IconButton(
            icon: Icon(Ionicons.pencil,
                color:
                    _selectedIds.length == 1 ? Colors.blueAccent : Colors.grey),
            onPressed: _selectedIds.length == 1 ? _bulkEdit : null,
            tooltip: "Edit",
          ),

          // Cart (New Feature)
          IconButton(
            icon: const Icon(Ionicons.cart, color: Colors.greenAccent),
            onPressed: _bulkAddToCart,
            tooltip: "Add to Sale",
          ),

          // Deselect All
          IconButton(
            icon: const Icon(Ionicons.close_circle, color: Colors.white),
            onPressed: () => setState(() => _selectedIds.clear()),
            tooltip: "Cancel",
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
                hintText: 'Ka raadi alaab halkan...',
                prefixIcon: const Icon(Ionicons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: '$_sortBy.${_sortDesc ? 'desc' : 'asc'}',
                  decoration: InputDecoration(
                      labelText: 'U Kala Horraysii',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4)),
                  items: const [
                    DropdownMenuItem(
                        value: 'createdAt.desc', child: Text('Kuwa Cusub')),
                    DropdownMenuItem(
                        value: 'name.asc', child: Text('Magaca (A-Z)')),
                    DropdownMenuItem(
                        value: 'salePrices.USD.desc',
                        child: Text('Qiimaha (Sare)')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    final parts = value.split('.');
                    setState(() {
                      _sortBy = parts.sublist(0, parts.length - 1).join('.');
                      _sortDesc = parts.last == 'desc';
                    });
                    _fetchProducts(isInitial: true);
                  },
                ),
              ),
              const SizedBox(width: 12),
              // Fix #5: Dropdown uses future builder correctly
              Expanded(
                child: FutureBuilder<List<String>>(
                  future: _categoriesFuture,
                  builder: (context, snapshot) {
                    final categories = ['Dhammaan', ...?snapshot.data];
                    return DropdownButtonFormField<String>(
                      value: _categoryFilter,
                      decoration: InputDecoration(
                          labelText: 'Qaybta',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4)),
                      items: categories
                          .map((cat) => DropdownMenuItem(
                              value: cat,
                              child:
                                  Text(cat, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (value) {
                        setState(() => _categoryFilter = value);
                        _fetchProducts(isInitial: true);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          // Select All Helper
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: Icon(_selectedIds.length == _products.length &&
                      _products.isNotEmpty
                  ? Icons.check_box
                  : Icons.check_box_outline_blank),
              label: const Text("Select All on Page"),
              onPressed: _selectAll,
            ),
          )
        ],
      ),
    );
  }

  // Fix #2: Compact List Implementation
  Widget _buildProductList() {
    if (_isLoading && _products.isEmpty) {
      return const SliverToBoxAdapter(
          child: Center(
              child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator())));
    }
    if (_products.isEmpty) {
      return const SliverToBoxAdapter(
          child: Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text("Lama helin alaab."))));
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final product = _products[index];
          final isSelected = _selectedIds.contains(product.id);

          return _buildProductListItem(product, isSelected);
        },
        childCount: _products.length,
      ),
    );
  }

  Widget _buildProductListItem(Product product, bool isSelected) {
    Color statusColor = Colors.green;
    if (product.quantity <= 0)
      statusColor = Colors.red;
    else if (product.quantity < 10) statusColor = Colors.orange;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: isSelected ? Colors.blue : Colors.grey.shade200,
              width: isSelected ? 2 : 1),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 5)
          ]),
      child: InkWell(
        onTap: () => _toggleSelection(product.id),
        // Fix #7: Long press to navigate to details (simulate instant access)
        onLongPress: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => ProductDetailScreen(product: product))),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              // 1. Image
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 60,
                  height: 60,
                  color: Colors.grey.shade100,
                  child:
                      product.imageUrl != null && product.imageUrl!.isNotEmpty
                          ? Image.network(product.imageUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.image, color: Colors.grey))
                          : const Icon(Icons.image, color: Colors.grey),
                ),
              ),
              const SizedBox(width: 12),

              // 2. Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4)),
                          child: Text("Qty: ${product.quantity}",
                              style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 8),
                        Text(product.category ?? '',
                            style: GoogleFonts.poppins(
                                color: Colors.grey, fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                        "$_selectedCurrency ${(product.salePrices[_selectedCurrency] ?? 0).toStringAsFixed(2)}",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.black87)),
                  ],
                ),
              ),

              // 3. Actions / Checkbox
              Column(
                children: [
                  Checkbox(
                    value: isSelected,
                    onChanged: (v) => _toggleSelection(product.id),
                    activeColor: Colors.blue,
                  ),
                  InkWell(
                    onTap: () => _showQRDialog(product.id, product.name),
                    child: const Icon(Ionicons.qr_code_outline,
                        size: 20, color: Colors.black54),
                  )
                ],
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ElevatedButton(
            onPressed: _page > 1 ? () => _fetchProducts(nextPage: false) : null,
            child: const Text('<< Hore'),
          ),
          Text('Bogga $_page',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          ElevatedButton(
            onPressed: _hasMore ? () => _fetchProducts(nextPage: true) : null,
            child: const Text('Xiga >>'),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // === SUMMARY SECTION (Fix #4: 3 Columns) ===
  // ===========================================================================
  Widget _buildSummarySection() {
    return FutureBuilder<ProductStockKPIs>(
      future: _kpisFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Padding(
              padding: EdgeInsets.all(16), child: LinearProgressIndicator());

        final summary = snapshot.data!;
        final productsToPass =
            _dashboardCache.isNotEmpty ? _dashboardCache : _products;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: GridView.count(
            crossAxisCount: 3, // Fix #4: 3 Columns
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.0, // Square shape for 3 cols
            children: [
              _SummaryCard(
                  title: 'Alaabta',
                  value: "${summary.totalProducts}",
                  icon: Ionicons.cube_outline,
                  color: Colors.blue,
                  bgColor: Colors.blue.withOpacity(0.1)),
              _SummaryCard(
                  title: 'Qiimaha',
                  value: NumberFormat.compact()
                      .format(summary.stockValueMap[_selectedCurrency] ?? 0),
                  icon: Ionicons.wallet_outline,
                  color: Colors.green,
                  bgColor: Colors.green.withOpacity(0.1)),
              InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SmartListScreen(
                            title: "Alaabta Yaratay",
                            type: "low",
                            products: productsToPass))),
                child: _SummaryCard(
                    title: 'Yaratay',
                    value: "${summary.lowStock}",
                    icon: Ionicons.warning_outline,
                    color: Colors.orange,
                    bgColor: Colors.orange.withOpacity(0.1)),
              ),
              InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SmartListScreen(
                            title: "Dhamaatay",
                            type: "out",
                            products: productsToPass))),
                child: _SummaryCard(
                    title: 'Dhamaatay',
                    value: "${summary.outOfStock}",
                    icon: Ionicons.close_circle_outline,
                    color: Colors.red,
                    bgColor: Colors.red.withOpacity(0.1)),
              ),
              InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SmartListScreen(
                            title: "Dhici Rabta",
                            type: "expiring",
                            products: productsToPass))),
                child: _SummaryCard(
                    title: 'Dhici Rabta',
                    value: "${summary.expiringSoon}",
                    icon: Ionicons.timer_outline,
                    color: Colors.amber.shade800,
                    bgColor: Colors.amber.withOpacity(0.1)),
              ),
              InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SmartListScreen(
                            title: "Dhacday",
                            type: "expired",
                            products: productsToPass))),
                child: _SummaryCard(
                    title: 'Dhacday',
                    value: "${summary.expired}",
                    icon: Ionicons.trash_outline,
                    color: Colors.red.shade900,
                    bgColor: Colors.red.withOpacity(0.1)),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // === SMART ALERTS & ANALYTICS
  // ===========================================================================
  Widget _buildSmartAlerts() {
    return FutureBuilder<ProductStockKPIs>(
        future: _kpisFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          final kpis = snapshot.data!;
          // Only show top priority alert
          if (kpis.expired > 0) {
            return Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red)),
              child: Row(children: [
                const Icon(Ionicons.alert_circle, color: Colors.red),
                const SizedBox(width: 8),
                Text("DIGTOONIS: ${kpis.expired} alaabood ayaa dhacday!",
                    style: const TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold))
              ]),
            );
          }
          return const SizedBox.shrink();
        });
  }

  Widget _buildSmartAnalyticsCard() {
    return FutureBuilder<dynamic>(
      future: _statsFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();

        // Extract data safely
        final data = snapshot.data as AnalyticsPageData;
        final rawTables = data.inventoryData['tables'] is Map
            ? data.inventoryData['tables']
            : {};
        final fastMoving = (rawTables['fastMoving'] as List? ?? []);

        String msg = "Weli xog ku filan ma hayno.";
        if (fastMoving.isNotEmpty) {
          msg =
              "Alaabta ugu iibka badan waa '${fastMoving[0]['name']}' (${fastMoving[0]['quantitySold'] ?? 0} sold).";
        }

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [Colors.indigo.shade900, Colors.blue.shade900]),
              borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(children: [
                Icon(Ionicons.home, color: Colors.amber, size: 16),
                SizedBox(width: 8),
                Text("Falanqayn Caqli ah",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold))
              ]),
              const SizedBox(height: 8),
              Text(msg, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDashboardSpecialLists() {
    final source = _dashboardCache.isNotEmpty ? _dashboardCache : _products;
    return Column(
      children: [
        SectionHeader(title: "Alaabta Dhacaysa (Expiring Soon)"),
        _SpecialDashboardListWidget(
            type: 'expiring',
            allProducts: source,
            themeColor: Colors.orange,
            emptyMessage: "Hambalyo! Ma jirto alaab dhici rabta bishaan."),
        const SizedBox(height: 20),
        SectionHeader(title: "Alaabta Dhacday (Expired)"),
        _SpecialDashboardListWidget(
            type: 'expired',
            allProducts: source,
            themeColor: Colors.red,
            emptyMessage: "Waa hagaag! Ma jirto alaab dhacday."),
      ],
    );
  }
}

// =========================================================================
// == HELPER WIDGETS
// =========================================================================

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final Color bgColor;
  const _SummaryCard(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color,
      required this.bgColor});

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.5))),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 24, color: color),
        const SizedBox(height: 4),
        Text(value,
            style: GoogleFonts.poppins(
                fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        Text(title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 10, color: Colors.black87),
            maxLines: 1,
            overflow: TextOverflow.ellipsis)
      ]));
}

class _SpecialDashboardListWidget extends StatelessWidget {
  final String type;
  final List<Product> allProducts;
  final Color themeColor;
  final String emptyMessage;

  const _SpecialDashboardListWidget(
      {required this.type,
      required this.allProducts,
      required this.themeColor,
      required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final nextMonth = now.add(const Duration(days: 31));

    final filtered = allProducts
        .where((p) {
          if (p.expiryDate == null) return false;
          final d = p.expiryDate!.toDate();
          if (type == 'expired') return d.isBefore(now);
          return d.isAfter(now) && d.isBefore(nextMonth);
        })
        .take(5)
        .toList();

    if (filtered.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: themeColor.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: themeColor.withOpacity(0.2))),
        child: Center(
            child: Text(emptyMessage,
                style: GoogleFonts.poppins(
                    fontSize: 12, color: Colors.grey[700]))),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 4)]),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: filtered.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (ctx, i) {
          final p = filtered[i];
          final days = p.expiryDate!.toDate().difference(now).inDays;
          return ListTile(
            dense: true,
            leading: Icon(Ionicons.alert_circle, color: themeColor, size: 18),
            title: Text(p.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: Text(
                type == 'expired'
                    ? "${days.abs()} cisho ka hor"
                    : "$days cisho",
                style: TextStyle(
                    color: themeColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 11)),
            onTap: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(product: p))),
          );
        },
      ),
    );
  }
}

// =========================================================================
// == SMART LIST SCREEN
// =========================================================================
class SmartListScreen extends StatefulWidget {
  final String title;
  final String type;
  final List<Product> products;
  const SmartListScreen(
      {super.key,
      required this.title,
      required this.type,
      required this.products});
  @override
  State<SmartListScreen> createState() => _SmartListScreenState();
}

class _SmartListScreenState extends State<SmartListScreen> {
  List<Product> _list = [];
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final nextMonth = now.add(const Duration(days: 31));
    _list = widget.products.where((p) {
      if (widget.type == 'out') return p.quantity <= 0;
      if (widget.type == 'low') return p.quantity > 0 && p.quantity <= 10;
      if (p.expiryDate == null) return false;
      final d = p.expiryDate!.toDate();
      if (widget.type == 'expired') return d.isBefore(now);
      if (widget.type == 'expiring')
        return d.isAfter(now) && d.isBefore(nextMonth);
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.title),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _list.length,
        separatorBuilder: (_, __) => const Divider(),
        itemBuilder: (ctx, i) {
          final p = _list[i];
          return ListTile(
            title: Text(p.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("Qty: ${p.quantity}"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            onTap: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(product: p))),
          );
        },
      ),
    );
  }
}

// =========================================================================
// == PRODUCT DETAIL SCREEN
// =========================================================================
class ProductDetailScreen extends StatelessWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(product.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            // 🔥 FIX: Pass the 'product' object here too
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => EditProductScreen(
                        productId: product.id,
                        product: product // <--- PASS DATA HERE
                        ))),
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 200,
              width: double.infinity,
              decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12)),
              child: product.imageUrl != null
                  ? Image.network(product.imageUrl!, fit: BoxFit.cover)
                  : const Icon(Icons.image, size: 50, color: Colors.grey),
            ),
            const SizedBox(height: 20),
            Text(product.name,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(product.category ?? 'No Category',
                style: const TextStyle(color: Colors.grey)),
            const Divider(height: 30),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text("Quantity"),
              Text("${product.quantity}",
                  style: const TextStyle(fontWeight: FontWeight.bold))
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text("Price"),
              Text("\$${product.salePrices.values.firstOrNull ?? 0}",
                  style: const TextStyle(fontWeight: FontWeight.bold))
            ]),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 🖼️ QR PREVIEW DIALOG
// ===========================================================================

class _QRPreviewDialog extends StatefulWidget {
  final Uint8List initialBytes;
  final String productId;
  final String productName;
  final Future<Uint8List> Function() onRegenerate;

  const _QRPreviewDialog({
    required this.initialBytes,
    required this.productId,
    required this.productName,
    required this.onRegenerate,
  });

  @override
  State<_QRPreviewDialog> createState() => _QRPreviewDialogState();
}

class _QRPreviewDialogState extends State<_QRPreviewDialog> {
  late Uint8List _currentBytes;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _currentBytes = widget.initialBytes;
  }

  Future<void> _handleRegenerate() async {
    setState(() => _isSaving = true);
    try {
      final newBytes = await widget.onRegenerate();
      if (mounted) {
        setState(() {
          _currentBytes = newBytes;
          _isSaving = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleSaveToGallery() async {
    setState(() => _isSaving = true);
    try {
      if (!await Gal.hasAccess()) {
        await Gal.requestAccess();
      }
      await Gal.putImageBytes(
        _currentBytes,
        name: "QR_${widget.productName.replaceAll(' ', '_')}",
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Saved to Gallery Successfully!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Column(
        children: [
          const Icon(Ionicons.qr_code_outline, size: 40, color: Colors.blue),
          const SizedBox(height: 8),
          Text(widget.productName,
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white,
            ),
            child:
                Image.memory(_currentBytes, height: 180, fit: BoxFit.contain),
          ),
          const SizedBox(height: 20),
          if (_isSaving)
            const CircularProgressIndicator()
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Column(
                  children: [
                    IconButton.filledTonal(
                      onPressed: _handleRegenerate,
                      icon: const Icon(Ionicons.refresh),
                      style: IconButton.styleFrom(
                          backgroundColor: Colors.orange.shade100),
                      color: Colors.orange.shade800,
                    ),
                    const SizedBox(height: 4),
                    Text("Regenerate",
                        style: GoogleFonts.poppins(fontSize: 10)),
                  ],
                ),
                Column(
                  children: [
                    IconButton.filled(
                      onPressed: _handleSaveToGallery,
                      icon: const Icon(Ionicons.download),
                      style: IconButton.styleFrom(backgroundColor: Colors.blue),
                    ),
                    const SizedBox(height: 4),
                    Text("Download", style: GoogleFonts.poppins(fontSize: 10)),
                  ],
                ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Close", style: TextStyle(color: Colors.grey)),
        )
      ],
    );
  }
}
