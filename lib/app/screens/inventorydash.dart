import 'dart:convert'; // Import for base64 decoding
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/addpro.dart';
import 'package:hantikaab/app/pages/edit/editpro.dart';
import 'package:intl/intl.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// --- Data Models (No changes) ---
class Product {
  final String id;
  final String name;
  final String? imageUrl;
  final String? category;
  final int quantity;
  // MODIFIED: Replaced single salePrice with currency-specific fields
  final double? salePriceUsd;
  final double? salePriceSlsh;
  final double?
      costPrice; // Retained for backwards compatibility if needed, but new logic uses costPriceUsd
  // NEW: Added cost price for USD for accurate stock value calculation
  final double? costPriceUsd;
  final Timestamp createdAt;
  final String? description;

  Product({
    required this.id,
    required this.name,
    this.imageUrl,
    this.category,
    required this.quantity,
    this.salePriceUsd,
    this.salePriceSlsh,
    this.costPrice,
    this.costPriceUsd,
    required this.createdAt,
    this.description,
  });

  factory Product.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return Product(
      id: doc.id,
      name: data['name'] ?? 'Magac la\'aan',
      imageUrl: data['imageUrl'],
      category: data['category'],
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      // MODIFIED: Read new currency-specific fields from Firestore
      salePriceUsd: (data['salePriceUsd'] as num?)?.toDouble(),
      salePriceSlsh: (data['salePriceSlsh'] as num?)?.toDouble(),
      costPrice: (data['costPrice'] as num?)?.toDouble(), // old field
      costPriceUsd: (data['costPriceUsd'] as num?)?.toDouble(), // new field
      createdAt: data['createdAt'] ?? Timestamp.now(),
      description: data['description'],
    );
  }
}

class InventorySummary {
  final int totalProducts;
  final int lowStock;
  final int outOfStock;
  final double stockValue;

  InventorySummary({
    required this.totalProducts,
    required this.lowStock,
    required this.outOfStock,
    required this.stockValue,
  });
}

class InventoryStats {
  final String? topCategory;
  final double highestPrice;

  InventoryStats({this.topCategory, required this.highestPrice});
}

// --- Firebase Service (No changes) ---
class InventoryService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String storeId;

  InventoryService({required this.storeId});

  Future<InventorySummary> getSummaryMetrics() async {
    if (storeId.isEmpty) {
      return InventorySummary(
          totalProducts: 0, lowStock: 0, outOfStock: 0, stockValue: 0);
    }
    final snapshot = await _db
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .get();
    int totalProducts = snapshot.docs.length;
    int lowStock = 0;
    int outOfStock = 0;
    double stockValue = 0.0;
    const int lowStockThreshold = 10;
    for (var doc in snapshot.docs) {
      final data = doc.data();
      final quantity = (data['quantity'] as num?)?.toInt() ?? 0;
      // MODIFIED: Use the new 'costPriceUsd' for accurate stock value calculation.
      final costPrice = (data['costPriceUsd'] as num?)?.toDouble() ?? 0.0;
      if (quantity <= 0) {
        outOfStock++;
      } else if (quantity < lowStockThreshold) lowStock++;
      stockValue += quantity * costPrice;
    }
    return InventorySummary(
        totalProducts: totalProducts,
        lowStock: lowStock,
        outOfStock: outOfStock,
        stockValue: stockValue);
  }

  Stream<List<String>> getCategories() {
    if (storeId.isEmpty) return Stream.value([]);
    return _db
        .collection('categories')
        .where('storeId', isEqualTo: storeId)
        .where('type', isEqualTo: 'product')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => doc['name'] as String).toList());
  }

  Future<Map<String, dynamic>> fetchProducts({
    int limit = 10,
    DocumentSnapshot? startAfter,
    String? category,
    String? sortBy,
    bool descending = true,
    DateTimeRange? dateRange,
    String? searchQuery,
    bool noLimit = false,
  }) async {
    if (storeId.isEmpty) return {'products': [], 'lastDoc': null};
    Query query =
        _db.collection('products').where('storeId', isEqualTo: storeId);
    if (category != null && category != 'Dhammaan') {
      query = query.where('category', isEqualTo: category);
    }
    if (dateRange != null) {
      query = query
          .where('createdAt', isGreaterThanOrEqualTo: dateRange.start)
          .where('createdAt', isLessThanOrEqualTo: dateRange.end);
    }
    if (sortBy != null) query = query.orderBy(sortBy, descending: descending);
    if (startAfter != null) query = query.startAfterDocument(startAfter);

    if (!noLimit) {
      query = query.limit(limit);
    }

    final snapshot = await query.get();
    List<Product> products =
        snapshot.docs.map((doc) => Product.fromFirestore(doc)).toList();
    if (searchQuery != null && searchQuery.isNotEmpty) {
      products = products
          .where(
              (p) => p.name.toLowerCase().contains(searchQuery.toLowerCase()))
          .toList();
    }
    return {
      'products': products,
      'lastDoc': snapshot.docs.isNotEmpty ? snapshot.docs.last : null
    };
  }

  Future<InventoryStats> getInventoryStats() async {
    if (storeId.isEmpty) return InventoryStats(highestPrice: 0);
    final snapshot = await _db
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .get();
    if (snapshot.docs.isEmpty) return InventoryStats(highestPrice: 0);
    Map<String, int> categoryCounts = {};
    double highestPrice = 0;
    for (var doc in snapshot.docs) {
      final data = doc.data();
      final category = data['category'] as String?;
      // MODIFIED: Check the USD price field first for stats.
      final price = (data['salePriceUsd'] as num?)?.toDouble() ?? 0.0;
      if (category != null) {
        categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
      }
      if (price > highestPrice) highestPrice = price;
    }
    String? topCategory;
    if (categoryCounts.isNotEmpty) {
      topCategory = categoryCounts.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
    }
    return InventoryStats(topCategory: topCategory, highestPrice: highestPrice);
  }

  Future<void> deleteProducts(List<String> productIds) async {
    if (storeId.isEmpty) return;
    final batch = _db.batch();
    for (final productId in productIds) {
      batch.delete(_db.collection('products').doc(productId));
    }
    await batch.commit();
  }
}

// NEW: This widget is now public so it can be used by other widgets in this file.
class SectionHeader extends StatelessWidget {
  final String title;
  const SectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 24.0, 16.0, 8.0),
      child: Text(title,
          style:
              GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold)),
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
  late InventoryService _inventoryService;

  List<Product> _homeProducts = [];
  bool _isHomeLoading = true;
  String _homeSortBy = 'createdAt';
  bool _homeSortDesc = true;
  String? _homeCategoryFilter = 'Dhammaan';
  final TextEditingController _homeSearchController = TextEditingController();

  final Set<String> _selectedProductIds = {};
  List<Product> _bulkActionProducts = [];
  bool _isBulkLoading = false;
  DocumentSnapshot? _lastBulkDoc;
  bool _hasMoreBulk = true;
  int _bulkCurrentPage = 1;
  final int _bulkItemsPerPage = 7;
  final Map<int, DocumentSnapshot?> _pageStartDocs = {1: null};
  String _bulkSortBy = 'createdAt';
  bool _bulkSortDesc = true;
  String? _bulkCategoryFilter = 'All';
  DateTimeRange? _bulkDateFilter;

  @override
  void initState() {
    super.initState();
    _homeSearchController.addListener(() {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _fetchHomeProducts();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final storeId = authProvider.storeId ?? '';
    _inventoryService = InventoryService(storeId: storeId);
    _refreshAllData();
  }

  @override
  void dispose() {
    _homeSearchController.dispose();
    super.dispose();
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green));
  }

  Future<void> _refreshAllData() async {
    _fetchHomeProducts();
    _fetchBulkActionProducts(isInitial: true);
    setState(() {});
  }

  Future<void> _fetchHomeProducts() async {
    setState(() => _isHomeLoading = true);
    try {
      final result = await _inventoryService.fetchProducts(
        limit: 6,
        sortBy: _homeSortBy,
        descending: _homeSortDesc,
        category: _homeCategoryFilter,
        searchQuery: _homeSearchController.text,
      );
      if (mounted) {
        setState(() {
          _homeProducts = result['products'];
        });
      }
    } catch (e) {
      _showSnackbar("Khalad ku yimid helitaanka alaabta: ${e.toString()}",
          isError: true);
    } finally {
      if (mounted) setState(() => _isHomeLoading = false);
    }
  }

  Future<void> _fetchBulkActionProducts(
      {bool isInitial = false, bool nextPage = false}) async {
    if (_isBulkLoading) return;
    setState(() => _isBulkLoading = true);

    if (isInitial) {
      _bulkActionProducts.clear();
      _selectedProductIds.clear();
      _lastBulkDoc = null;
      _hasMoreBulk = true;
      _bulkCurrentPage = 1;
      _pageStartDocs.clear();
      _pageStartDocs[1] = null;
    }

    DocumentSnapshot? startAfter =
        nextPage ? _lastBulkDoc : _pageStartDocs[_bulkCurrentPage];

    try {
      final result = await _inventoryService.fetchProducts(
        limit: _bulkItemsPerPage,
        startAfter: startAfter,
        sortBy: _bulkSortBy,
        descending: _bulkSortDesc,
        category: _bulkCategoryFilter,
        dateRange: _bulkDateFilter,
      );

      final List<Product> fetchedProducts = result['products'];
      final DocumentSnapshot? lastDoc = result['lastDoc'];

      if (fetchedProducts.length < _bulkItemsPerPage) _hasMoreBulk = false;

      _lastBulkDoc = lastDoc;

      if (nextPage && fetchedProducts.isNotEmpty) {
        _bulkCurrentPage++;
        _pageStartDocs[_bulkCurrentPage] = _lastBulkDoc;
      }

      setState(() {
        _bulkActionProducts = fetchedProducts;
      });
    } catch (e) {
      _showSnackbar("Error fetching product list: ${e.toString()}",
          isError: true);
    } finally {
      if (mounted) setState(() => _isBulkLoading = false);
    }
  }

  void _onProductSelected(bool? isSelected, String productId) {
    setState(() {
      if (isSelected == true) {
        _selectedProductIds.add(productId);
      } else {
        _selectedProductIds.remove(productId);
      }
    });
  }

  void _handleDelete() async {
    if (_selectedProductIds.isEmpty) {
      return _showSnackbar(
          "Fadlan dooro ugu yaraan hal alaab si aad u tirtirto.",
          isError: true);
    }
    await _inventoryService.deleteProducts(_selectedProductIds.toList());
    _showSnackbar(
        "${_selectedProductIds.length} alaab si guul leh ayaa loo tirtiray.");
    _refreshAllData();
  }

  void _handleEdit() {
    if (_selectedProductIds.length != 1) {
      return _showSnackbar("Fadlan dooro hal alaab oo kaliya si aad u bedesho.",
          isError: true);
    }
    Navigator.of(context)
        .push(MaterialPageRoute(
            builder: (_) =>
                EditProductScreen(productId: _selectedProductIds.first)))
        .then((_) => _refreshAllData());
  }

  void _showExportOptions() {
    String? selectedCategory = 'Dhammaan'; // Default value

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
                  StreamBuilder<List<String>>(
                    stream: _inventoryService.getCategories(),
                    builder: (context, snapshot) {
                      final categories = ['Dhammaan', ...?snapshot.data];
                      return DropdownButtonFormField<String>(
                        value: selectedCategory,
                        decoration: InputDecoration(
                            labelText: 'Dooro Qayb',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8)),
                        items: categories
                            .map((cat) => DropdownMenuItem(
                                value: cat,
                                child:
                                    Text(cat, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (value) {
                          setModalState(() {
                            selectedCategory = value;
                          });
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    leading: const Icon(Ionicons.calendar_outline),
                    title: const Text(
                        'Alaabtii 30-kii maalmood ee la soo dhaafay'),
                    onTap: () {
                      Navigator.pop(context);
                      final dateRange = DateTimeRange(
                        start:
                            DateTime.now().subtract(const Duration(days: 30)),
                        end: DateTime.now(),
                      );
                      _generateAndShowPdf(
                          category: selectedCategory,
                          dateRange: dateRange,
                          reportTitle:
                              "Alaabtii 30-kii Maalmood ee la soo Dhaafay");
                    },
                  ),
                  ListTile(
                    leading: const Icon(Ionicons.calendar_outline),
                    title: const Text(
                        'Alaabtii 90-kii maalmood ee la soo dhaafay'),
                    onTap: () {
                      Navigator.pop(context);
                      final dateRange = DateTimeRange(
                        start:
                            DateTime.now().subtract(const Duration(days: 90)),
                        end: DateTime.now(),
                      );
                      _generateAndShowPdf(
                          category: selectedCategory,
                          dateRange: dateRange,
                          reportTitle:
                              "Alaabtii 90-kii Maalmood ee la soo Dhaafay");
                    },
                  ),
                  ListTile(
                    leading: const Icon(Ionicons.calendar_outline),
                    title:
                        const Text('Alaabtii 6-dii bilood ee la soo dhaafay'),
                    onTap: () {
                      Navigator.pop(context);
                      final dateRange = DateTimeRange(
                        start:
                            DateTime.now().subtract(const Duration(days: 180)),
                        end: DateTime.now(),
                      );
                      _generateAndShowPdf(
                          category: selectedCategory,
                          dateRange: dateRange,
                          reportTitle:
                              "Alaabtii 6-dii Bilood ee la soo Dhaafay");
                    },
                  ),
                  ListTile(
                    leading: const Icon(Ionicons.create_outline),
                    title: const Text('Dooro Taariikh Gaar ah'),
                    onTap: () async {
                      Navigator.pop(context);
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        _generateAndShowPdf(
                            category: selectedCategory,
                            dateRange: picked,
                            reportTitle: "Warbixin Taariikh Gaar ah");
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Ionicons.file_tray_full_outline),
                    title: const Text('Dhammaan Alaabta'),
                    onTap: () {
                      Navigator.pop(context);
                      _generateAndShowPdf(
                          category: selectedCategory,
                          reportTitle: "Warbixinta Guud ee Alaabta");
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
      required String reportTitle}) async {
    _showSnackbar("Waan diyaarinayaa warbixintaada...");

    final result = await _inventoryService.fetchProducts(
      dateRange: dateRange,
      category: category,
      sortBy: 'createdAt',
      descending: true,
      noLimit: true,
    );

    final List<Product> products = result['products'];

    if (products.isEmpty) {
      _showSnackbar("Lama helin alaab ku habboon xulashadaada.", isError: true);
      return;
    }

    final pdfBytes =
        await _generateInventoryPdf(products, reportTitle, dateRange);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(reportTitle)),
          body: PdfPreview(
            build: (format) => pdfBytes,
            allowSharing: true,
            allowPrinting: true,
            canChangePageFormat: false,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('Alaab-qor',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(
                      builder: (_) => const AddProductScreen()))
                  .then((_) => _refreshAllData()),
              icon: const Icon(Ionicons.add_circle_outline)),
          IconButton(
              onPressed: _showExportOptions,
              icon: const Icon(Ionicons.download_outline)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAllData,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: SectionHeader(title: "Guudmar")),
            SliverToBoxAdapter(child: _buildSummarySection()),
            SliverToBoxAdapter(child: SectionHeader(title: "Alaabta")),
            SliverToBoxAdapter(child: _buildHomeProductFilters()),
            SliverToBoxAdapter(child: _buildViewAllButton()), // ADDED
            _isHomeLoading
                ? const SliverToBoxAdapter(
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.all(32.0),
                            child: CircularProgressIndicator())))
                : _buildProductGrid(),

            const SliverToBoxAdapter(child: Divider(height: 32)),
            SliverToBoxAdapter(child: SectionHeader(title: "Bulk Actions")),
            SliverToBoxAdapter(child: _buildBulkActionsSection()),
            const SliverToBoxAdapter(child: Divider(height: 32)),
            SliverToBoxAdapter(child: SectionHeader(title: "Istaatistikada")),
            SliverToBoxAdapter(child: _buildStatsSection()),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }

  Widget _buildSummarySection() {
    return FutureBuilder<InventorySummary>(
      future: _inventoryService.getSummaryMetrics(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(child: CircularProgressIndicator()));
        }
        final summary = snapshot.data!;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.6,
            children: [
              _SummaryCard(
                  title: 'Wadarta Alaabta',
                  value: summary.totalProducts.toString(),
                  icon: Ionicons.cube_outline,
                  color: Colors.blue,
                  bgColor: Colors.blue.withOpacity(0.1)),
              _SummaryCard(
                  title: 'Qiimaha Alaabta',
                  value:
                      '\$${NumberFormat('#,##0').format(summary.stockValue)}',
                  icon: Ionicons.wallet_outline,
                  color: Colors.green,
                  bgColor: Colors.green.withOpacity(0.1)),
              _SummaryCard(
                  title: 'Keyd Yar',
                  value: summary.lowStock.toString(),
                  icon: Ionicons.warning_outline,
                  color: Colors.orange,
                  bgColor: Colors.orange.withOpacity(0.1)),
              _SummaryCard(
                  title: 'Dhammaaday',
                  value: summary.outOfStock.toString(),
                  icon: Ionicons.close_circle_outline,
                  color: Colors.red,
                  bgColor: Colors.red.withOpacity(0.1)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHomeProductFilters() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        children: [
          TextField(
            controller: _homeSearchController,
            decoration: InputDecoration(
                hintText: 'Ka raadi alaabta boggan...',
                prefixIcon: const Icon(Ionicons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: '$_homeSortBy.${_homeSortDesc ? 'desc' : 'asc'}',
                  decoration: InputDecoration(
                      labelText: 'Kala Soco',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4)),
                  items: const [
                    DropdownMenuItem(
                      value: 'createdAt.desc',
                      child: Text('Cusub'),
                    ),
                    DropdownMenuItem(
                      value: 'name.asc',
                      child: Text('(A-Z)'),
                    ),
                    DropdownMenuItem(
                      value:
                          'salePriceUsd.desc', // MODIFIED: Sort by new price field
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Qiimaha'),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    final parts = value.split('.');
                    setState(() {
                      _homeSortBy = parts[0];
                      _homeSortDesc = parts[1] == 'desc';
                    });
                    _fetchHomeProducts();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StreamBuilder<List<String>>(
                  stream: _inventoryService.getCategories(),
                  builder: (context, snapshot) {
                    final categories = ['Dhammaan', ...?snapshot.data];
                    return DropdownButtonFormField<String>(
                      value: _homeCategoryFilter,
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
                        setState(() => _homeCategoryFilter = value);
                        _fetchHomeProducts();
                      },
                    );
                  },
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildProductGrid() {
    if (_homeProducts.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40.0),
          child: Center(
              child: Text("Lama helin alaab ku habboon shaandhayntaada.")),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.all(16.0),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 0.8),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _ProductCard(
              product: _homeProducts[index], onUpdate: _refreshAllData),
          childCount: _homeProducts.length,
        ),
      ),
    );
  }

  Widget _buildViewAllButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => FullProductListPage(
                      inventoryService: _inventoryService,
                    ))),
            icon: const Icon(Ionicons.list_outline),
            label: const Text("Eeg Dhammaan Alaabta")),
      ),
    );
  }

  Widget _buildBulkActionsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("${_selectedProductIds.length} products selected",
              style: GoogleFonts.poppins(color: Colors.grey[600])),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _BulkActionButton(
                  icon: Ionicons.trash_outline,
                  label: "Delete",
                  color: Colors.red,
                  onTap: _handleDelete),
              _BulkActionButton(
                  icon: Ionicons.pencil_outline,
                  label: "Edit",
                  color: Theme.of(context).primaryColor,
                  onTap: _handleEdit),
              _BulkActionButton(
                  icon: Ionicons.move_outline,
                  label: "Move",
                  color: Colors.orange,
                  onTap: () {}),
            ],
          ),
          const Divider(height: 32),
          _buildBulkListFilters(),
          const SizedBox(height: 16),
          _buildPaginatedListForBulkActions(),
          const SizedBox(height: 16),
          _buildPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildBulkListFilters() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                value: '$_bulkSortBy.${_bulkSortDesc ? 'desc' : 'asc'}',
                decoration: InputDecoration(
                    labelText: 'Sort By',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8)),
                items: const [
                  DropdownMenuItem(
                      value: 'createdAt.desc', child: Text('Newest')),
                  DropdownMenuItem(
                      value: 'createdAt.asc', child: Text('Oldest')),
                  DropdownMenuItem(
                      value: 'name.asc', child: Text('Name (A-Z)')),
                  DropdownMenuItem(
                      value: 'name.desc', child: Text('Name (Z-A)')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  final parts = value.split('.');
                  setState(() {
                    _bulkSortBy = parts[0];
                    _bulkSortDesc = parts[1] == 'desc';
                  });
                  _fetchBulkActionProducts(isInitial: true);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: StreamBuilder<List<String>>(
                stream: _inventoryService.getCategories(),
                builder: (context, snapshot) {
                  final categories = ['All', ...?snapshot.data];
                  return DropdownButtonFormField<String>(
                    value: _bulkCategoryFilter,
                    decoration: InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8)),
                    items: categories
                        .map((cat) =>
                            DropdownMenuItem(value: cat, child: Text(cat)))
                        .toList(),
                    onChanged: (value) {
                      setState(() => _bulkCategoryFilter = value);
                      _fetchBulkActionProducts(isInitial: true);
                    },
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(Ionicons.calendar_outline),
            label: Text(_bulkDateFilter == null
                ? 'Filter by Date'
                : '${DateFormat.yMd().format(_bulkDateFilter!.start)} - ${DateFormat.yMd().format(_bulkDateFilter!.end)}'),
            onPressed: () async {
              final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now());
              if (picked != null) {
                setState(() => _bulkDateFilter = picked);
                _fetchBulkActionProducts(isInitial: true);
              }
            },
          ),
        ),
        if (_bulkDateFilter != null)
          TextButton(
              onPressed: () {
                setState(() => _bulkDateFilter = null);
                _fetchBulkActionProducts(isInitial: true);
              },
              child: const Text('Clear Date Filter',
                  style: TextStyle(color: Colors.red)))
      ],
    );
  }

  Widget _buildPaginatedListForBulkActions() {
    if (_isBulkLoading) return const Center(child: CircularProgressIndicator());
    if (_bulkActionProducts.isEmpty) {
      return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40.0),
          child: Center(child: Text("No products match filters.")));
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _bulkActionProducts.length,
      itemBuilder: (context, index) {
        final product = _bulkActionProducts[index];
        final isSelected = _selectedProductIds.contains(product.id);
        return ListTile(
          onTap: () => _onProductSelected(!isSelected, product.id),
          leading: Checkbox(
              value: isSelected,
              onChanged: (bool? value) =>
                  _onProductSelected(value, product.id)),
          title: Text(product.name,
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          subtitle: Text("Category: ${product.category ?? 'N/A'}",
              style: GoogleFonts.poppins(fontSize: 12)),
          trailing: Text(
              "\$${(product.salePriceUsd ?? 0.0).toStringAsFixed(2)}", // MODIFIED
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        );
      },
    );
  }

  Widget _buildPaginationControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: _bulkCurrentPage > 1
              ? () {
                  setState(() => _bulkCurrentPage--);
                  _fetchBulkActionProducts();
                }
              : null,
          child: const Text('<< Hore',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        Text('Bogga $_bulkCurrentPage'),
        TextButton(
          onPressed: _hasMoreBulk
              ? () => _fetchBulkActionProducts(nextPage: true)
              : null,
          child: const Text('Xiga >>',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildStatsSection() {
    return FutureBuilder<InventoryStats>(
        future: _inventoryService.getInventoryStats(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          final stats = snapshot.data!;
          return Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatRow(
                    icon: Ionicons.pricetag_outline,
                    title: "Qaybta Ugu Saraysa",
                    value: stats.topCategory ?? 'N/A',
                    color: Colors.purple),
                const SizedBox(height: 12),
                _StatRow(
                    icon: Ionicons.trending_up_outline,
                    title: "Alaabta Ugu Qaalisan",
                    value: '\$${stats.highestPrice.toStringAsFixed(2)}',
                    color: Colors.teal),
              ],
            ),
          );
        });
  }
}

// --- Helper function to decode base64 ---
Uint8List? safeBase64Decode(String source) {
  try {
    // Remove the prefix if it exists
    final base64String = source.split(',').last;
    return base64.decode(base64String);
  } catch (e) {
    // Return null if decoding fails
    return null;
  }
}

// --- NEW: PDF Generation Logic ---
Future<Uint8List> _generateInventoryPdf(List<Product> products,
    String reportTitle, DateTimeRange? dateRange) async {
  final pdf = pw.Document();
  final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);

  // Calculate Summary
  final double totalStockValue = products.fold(
      0.0, (sum, p) => sum + (p.costPriceUsd ?? 0.0) * p.quantity);

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      header: (context) =>
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(reportTitle, style: boldStyle.copyWith(fontSize: 24)),
        pw.Text(
            'Lagu Soo Saaray: ${DateFormat.yMMMd().format(DateTime.now())}'),
        if (dateRange != null)
          pw.Text(
              'Taariikhda: ${DateFormat.yMd().format(dateRange.start)} - ${DateFormat.yMd().format(dateRange.end)}'),
        pw.SizedBox(height: 20),
        pw.Header(
          level: 1,
          text: 'Soo Koobid',
        ),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Wadarta Alaabta: ${products.length}'),
          pw.Text(
              'Qiimaha Guud ee Alaabta (Qiimaha Iibka): \$${NumberFormat('#,##0.00').format(totalStockValue)}'),
        ]),
        pw.Divider(thickness: 2),
        pw.SizedBox(height: 10),
      ]),
      build: (pw.Context context) {
        return [
          pw.Table.fromTextArray(
            headerStyle: boldStyle,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
            },
            headers: [
              'Magaca Alaabta',
              'Qiimaha Iibka (USD)', // MODIFIED
              'Taariikhda Lagu Daray',
              'Tirada Keydka',
            ],
            data: products
                .map((p) => [
                      p.name,
                      '\$${(p.salePriceUsd ?? 0.0).toStringAsFixed(2)}', // MODIFIED
                      DateFormat('dd/MM/yy').format(p.createdAt.toDate()),
                      p.quantity.toString(),
                    ])
                .toList(),
          ),
        ];
      },
    ),
  );

  return pdf.save();
}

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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.5))),
      child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 28, color: color),
            const SizedBox(height: 8),
            Text(value,
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(title,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color))
          ]));
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onUpdate;
  const _ProductCard({required this.product, required this.onUpdate});

  Widget _buildProductImage() {
    if (product.imageUrl == null || product.imageUrl!.isEmpty) {
      return const Icon(Ionicons.image_outline, size: 40, color: Colors.grey);
    }

    // Check for base64 string
    if (product.imageUrl!.startsWith('data:image/')) {
      final imageBytes = safeBase64Decode(product.imageUrl!);
      if (imageBytes != null) {
        return Image.memory(
          imageBytes,
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) =>
              const Icon(Ionicons.image_outline, size: 40, color: Colors.grey),
        );
      }
    }

    // Otherwise, assume it's a URL
    return Image.network(
      product.imageUrl!,
      fit: BoxFit.cover,
      errorBuilder: (c, e, s) =>
          const Icon(Ionicons.image_outline, size: 40, color: Colors.grey),
      loadingBuilder: (c, child, progress) => progress == null
          ? child
          : const Center(child: CircularProgressIndicator()),
    );
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    if (product.quantity <= 0) {
      statusColor = Colors.red;
    } else if (product.quantity < 10) {
      statusColor = Colors.orange;
    } else {
      statusColor = Colors.green;
    }
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(
                builder: (_) => ProductDetailScreen(product: product)))
            .then((_) => onUpdate()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
                height: 100,
                width: double.infinity,
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: statusColor, width: 2.5)),
                    color:
                        Theme.of(context).colorScheme.surface.withOpacity(0.5)),
                child: _buildProductImage()),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Text(product.name,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600, fontSize: 14),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          Text(product.category ?? 'Qayb la\'aan',
                              style: GoogleFonts.poppins(
                                  fontSize: 11, color: Colors.grey[600]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Tiro: ${product.quantity}',
                                    style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w500,
                                        fontSize: 12)),
                                Text(
                                    // MODIFIED: Display USD price by default on the card
                                    '\$${(product.salePriceUsd ?? 0.0).toStringAsFixed(2)}',
                                    style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).primaryColor))
                              ])
                        ]))),
          ],
        ),
      ),
    );
  }
}

class _BulkActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _BulkActionButton(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.color});
  @override
  Widget build(BuildContext context) => Expanded(
          child: Column(children: [
        IconButton.filledTonal(
            onPressed: onTap,
            icon: Icon(icon, color: color),
            style:
                IconButton.styleFrom(backgroundColor: color?.withOpacity(0.1))),
        const SizedBox(height: 4),
        Text(label,
            style: GoogleFonts.poppins(
                fontSize: 12, color: color, fontWeight: FontWeight.w500))
      ]));
}

class _StatRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  const _StatRow(
      {required this.icon,
      required this.title,
      required this.value,
      required this.color});
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 12),
        Text('$title:', style: GoogleFonts.poppins(color: Colors.grey[600])),
        const Spacer(),
        Text(value,
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16))
      ]);
}

// --- NEW Product Detail Screen ---
class ProductDetailScreen extends StatelessWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});

  Widget _buildProductImage() {
    if (product.imageUrl == null || product.imageUrl!.isEmpty) {
      return const Icon(Ionicons.image_outline, size: 60, color: Colors.grey);
    }
    // Check for base64 string
    if (product.imageUrl!.startsWith('data:image/')) {
      final imageBytes = safeBase64Decode(product.imageUrl!);
      if (imageBytes != null) {
        return Image.memory(
          imageBytes,
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) =>
              const Icon(Ionicons.image_outline, size: 60, color: Colors.grey),
        );
      }
    }
    // Otherwise, assume it's a URL
    return Image.network(
      product.imageUrl!,
      fit: BoxFit.cover,
      errorBuilder: (c, e, s) =>
          const Icon(Ionicons.image_outline, size: 60, color: Colors.grey),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(product.name),
        actions: [
          IconButton(
            icon: const Icon(Ionicons.pencil_outline),
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => EditProductScreen(productId: product.id)));
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 300,
              width: double.infinity,
              color: Colors.grey[200],
              child: _buildProductImage(),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name,
                      style: GoogleFonts.poppins(
                          fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Chip(label: Text(product.category ?? 'Qayb la\'aan')),
                  const SizedBox(height: 16),
                  Text(product.description ?? 'Sharaxaad la\'aan.',
                      style: GoogleFonts.poppins(fontSize: 16, height: 1.5)),
                  const Divider(height: 40),
                  _DetailRow(
                      title: 'Qiimaha Iibka (USD)', // MODIFIED
                      value:
                          '\$${(product.salePriceUsd ?? 0.0).toStringAsFixed(2)}'),
                  _DetailRow(
                      title: 'Qiimaha Gadashada (USD)', // MODIFIED
                      value: product.costPriceUsd != null
                          ? '\$${product.costPriceUsd!.toStringAsFixed(2)}'
                          : 'N/A'),
                  _DetailRow(
                      title: 'Tirada Keydka',
                      value: product.quantity.toString()),
                  _DetailRow(
                      title: 'Taariikhda lagu daray',
                      value: DateFormat.yMMMd()
                          .format(product.createdAt.toDate())),
                  // NEW: Stock History Section
                  const Divider(height: 40),
                  SectionHeader(title: "Stock History"),
                  const SizedBox(height: 10),
                  StockHistoryList(productId: product.id),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}

// NEW: Widget to display the stock history list.
class StockHistoryList extends StatefulWidget {
  final String productId;
  const StockHistoryList({super.key, required this.productId});

  @override
  State<StockHistoryList> createState() => _StockHistoryListState();
}

class _StockHistoryListState extends State<StockHistoryList> {
  late final Stream<QuerySnapshot> _historyStream;

  @override
  void initState() {
    super.initState();
    _historyStream = FirebaseFirestore.instance
        .collection('products')
        .doc(widget.productId)
        .collection('stockHistory')
        .orderBy('timestamp', descending: true)
        .limit(15) // Limit to the last 15 entries for performance
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: _historyStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
              child: Padding(
            padding: EdgeInsets.symmetric(vertical: 20.0),
            child: Text("No stock history found."),
          ));
        }

        return ListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: snapshot.data!.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final change = (data['change'] as num?)?.toInt() ?? 0;
            final isAddition = change > 0;
            final timestamp =
                (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 4),
              elevation: 1,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      (isAddition ? Colors.green : Colors.red).withOpacity(0.1),
                  child: Icon(
                    isAddition
                        ? Ionicons.arrow_up_outline
                        : Ionicons.arrow_down_outline,
                    color: isAddition ? Colors.green : Colors.red,
                  ),
                ),
                title: Text(data['reason'] ?? 'Update',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  "${data['userName'] ?? 'System'} • ${DateFormat.yMMMd().add_jm().format(timestamp)}",
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.grey.shade600),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isAddition ? "+" : ""}$change',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isAddition ? Colors.green : Colors.red,
                      ),
                    ),
                    Text(
                      'New Total: ${data['newQuantity']}',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String title;
  final String value;
  const _DetailRow({required this.title, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style:
                  GoogleFonts.poppins(color: Colors.grey[600], fontSize: 16)),
          Text(value,
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600, fontSize: 16)),
        ],
      ),
    );
  }
}

// --- FULL PRODUCT LIST PAGE (NOW FUNCTIONAL) ---
class FullProductListPage extends StatefulWidget {
  final InventoryService inventoryService;
  const FullProductListPage({super.key, required this.inventoryService});

  @override
  State<FullProductListPage> createState() => _FullProductListPageState();
}

class _FullProductListPageState extends State<FullProductListPage> {
  List<Product> _products = [];
  bool _isLoading = true;
  DocumentSnapshot? _lastDoc;
  bool _hasMore = true;
  final ScrollController _scrollController = ScrollController();

  // Filters
  String _sortBy = 'createdAt';
  bool _sortDesc = true;
  String? _categoryFilter = 'Dhammaan';
  DateTimeRange? _dateFilter;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchProducts(isInitial: true);
    _scrollController.addListener(() {
      if (_scrollController.position.pixels ==
          _scrollController.position.maxScrollExtent) {
        _fetchProducts();
      }
    });
    _searchController.addListener(() {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _fetchProducts(isInitial: true);
      });
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchProducts({bool isInitial = false}) async {
    if (_isLoading && !isInitial) return; // Prevent multiple simultaneous loads
    setState(() => _isLoading = true);

    if (isInitial) {
      _products = [];
      _lastDoc = null;
      _hasMore = true;
    }

    final result = await widget.inventoryService.fetchProducts(
      limit: 15,
      startAfter: _lastDoc,
      sortBy: _sortBy,
      descending: _sortDesc,
      category: _categoryFilter,
      dateRange: _dateFilter,
      searchQuery: _searchController.text,
    );

    final List<Product> fetchedProducts = result['products'];
    if (mounted) {
      setState(() {
        _products.addAll(fetchedProducts);
        _lastDoc = result['lastDoc'];
        if (fetchedProducts.length < 15) {
          _hasMore = false;
        }
        _isLoading = false;
      });
    }
  }

  void _onFilterChanged() {
    _fetchProducts(isInitial: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Dhammaan Alaabta")),
      body: Column(
        children: [
          _buildFilters(),
          Expanded(
            child: _isLoading && _products.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                    ? const Center(
                        child: Text(
                            "Lama helin alaab ku habboon shaandhayntaada."))
                    : ListView.builder(
                        controller: _scrollController,
                        itemCount: _products.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _products.length) {
                            return _isLoading
                                ? const Padding(
                                    padding: EdgeInsets.all(16.0),
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  )
                                : const SizedBox.shrink();
                          }
                          final product = _products[index];
                          return ListTile(
                            leading: product.imageUrl != null &&
                                    product.imageUrl!.isNotEmpty
                                ? Image.network(product.imageUrl!,
                                    width: 50,
                                    height: 50,
                                    fit: BoxFit.cover,
                                    errorBuilder: (c, e, s) =>
                                        Icon(Ionicons.image_outline))
                                : const Icon(Ionicons.image_outline, size: 30),
                            title: Text(product.name),
                            subtitle: Text(product.category ?? 'Qayb la\'aan'),
                            trailing: Text(
                                '\$${(product.salePriceUsd ?? 0.0).toStringAsFixed(2)}'), // MODIFIED
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        ProductDetailScreen(product: product))),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Raadi magaca alaabta...',
              prefixIcon: Icon(Ionicons.search),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: '$_sortBy.${_sortDesc ? 'desc' : 'asc'}',
                  decoration: InputDecoration(
                      labelText: 'Kala Soco',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4)),
                  items: const [
                    DropdownMenuItem(
                        value: 'createdAt.desc', child: Text('Ugu Cusub')),
                    DropdownMenuItem(
                        value: 'name.asc', child: Text('Magac (A-Z)')),
                    DropdownMenuItem(
                        value: 'salePriceUsd.desc', // MODIFIED
                        child: Text('Qiimo (Sare-Hoose)')),
                    DropdownMenuItem(
                        value: 'salePriceUsd.asc', // MODIFIED
                        child: Text('Qiimo (Hoose-Sare)')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    final parts = value.split('.');
                    setState(() {
                      _sortBy = parts[0];
                      _sortDesc = parts[1] == 'desc';
                    });
                    _onFilterChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StreamBuilder<List<String>>(
                  stream: widget.inventoryService.getCategories(),
                  builder: (context, snapshot) {
                    final categories = ['Dhammaan', ...?snapshot.data];
                    return DropdownButtonFormField<String>(
                      value: _categoryFilter,
                      decoration: InputDecoration(
                          labelText: 'Qaybta',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8)),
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
                        _onFilterChanged();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
