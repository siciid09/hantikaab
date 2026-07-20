//quick_pick_modal.dart
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart'; // Adjust import to your Product model
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/services/api_service.dart';

// Internal model to track cart state within the modal
class QuickPickItem {
  final Product product;
  int qty;

  QuickPickItem({required this.product, this.qty = 1});
}

class QuickPickModal extends StatefulWidget {
  final String invoiceCurrency;
  final String branchId;
  final Function(List<QuickPickItem>) onAddItems;

  const QuickPickModal({
    Key? key,
    required this.invoiceCurrency,
    required this.branchId,
    required this.onAddItems,
  }) : super(key: key);

  @override
  State<QuickPickModal> createState() => _QuickPickModalState();
}

class _QuickPickModalState extends State<QuickPickModal> {
  // --- State ---
  String _activeCategory = 'All';
  String _searchQuery = '';

  // miniCart: productId -> QuickPickItem
  final Map<String, QuickPickItem> _miniCart = {};

  // Data
  List<Product> _products = [];
  List<String> _categories = ['All'];

  // Pagination
  bool _isLoading = false;
  bool _hasMore = true;
  int _page = 1; // 🔥 Changed to Page-based pagination to match ApiService
  final int _limit = 10;

  Timer? _debounce;
  final ScrollController _scrollController = ScrollController();

  // --- Colors (Modern Theme) ---
  final Color _primaryColor = Colors.blueAccent.shade700;
  final Color _surfaceColor = Colors.white;
  final Color _bgColor = const Color(0xFFF8FAFC); // Slate 50
  final Color _borderColor = const Color(0xFFE2E8F0); // Slate 200

  @override
  void initState() {
    super.initState();
    _fetchCategories();
    _fetchProducts(refresh: true);

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        if (!_isLoading && _hasMore) {
          _fetchProducts();
        }
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ===========================================================================
  // 🗄️ DATA FETCHING LOGIC (Matching Web's SWR Infinite API)
  // ===========================================================================

  Future<void> _fetchCategories() async {
    try {
      final apiService = Provider.of<ApiService>(context, listen: false);
      final categories = await apiService.getCategories();
      if (mounted) {
        setState(() {
          _categories = ['All', ...categories];
        });
      }
    } catch (e) {
      debugPrint("Error fetching categories: $e");
    }
  }

  Future<void> _fetchProducts({bool refresh = false}) async {
    if (_isLoading) return;
    if (refresh) {
      setState(() {
        _products.clear();
        _page = 1;
        _hasMore = true;
      });
    }

    setState(() => _isLoading = true);

    try {
      final apiService = Provider.of<ApiService>(context, listen: false);

      // 🔥 BACKEND PARITY: Call API instead of raw Firestore
      final result = await apiService.getPaginatedProducts(
        currency: widget.invoiceCurrency,
        limit: _limit,
        page: _page,
        category: _activeCategory == 'All' ? null : _activeCategory,
        searchQuery: _searchQuery,
        branchId: widget.branchId, // 🔥 Isolated Context
      );

      if (mounted) {
        setState(() {
          _products.addAll(result.products);
          _hasMore = result.pagination.hasMore;
          if (_hasMore) _page++;
        });
      }
    } catch (e) {
      debugPrint("Error fetching products: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      setState(() => _searchQuery = query);
      _fetchProducts(refresh: true);
    });
  }

  // ===========================================================================
  // 🛒 MINI-CART LOGIC
  // ===========================================================================

  void _handleTapProduct(Product product) {
    if (product.quantity <= 0) return; // Out of stock

    setState(() {
      if (_miniCart.containsKey(product.id)) {
        int currentQty = _miniCart[product.id]!.qty;
        // Prevent exceeding stock
        if (currentQty < product.quantity) {
          _miniCart[product.id]!.qty += 1;
        }
      } else {
        _miniCart[product.id] = QuickPickItem(product: product, qty: 1);
      }
    });
  }

  void _handleRemoveFromCart(String productId, {bool completely = false}) {
    setState(() {
      if (!_miniCart.containsKey(productId)) return;

      if (completely || _miniCart[productId]!.qty <= 1) {
        _miniCart.remove(productId);
      } else {
        _miniCart[productId]!.qty -= 1;
      }
    });
  }

  void _handleConfirm() {
    if (_miniCart.isNotEmpty) {
      widget.onAddItems(_miniCart.values.toList());
    }
    Navigator.pop(context);
  }

  // Computations
  int get _totalItems =>
      _miniCart.values.fold(0, (sum, item) => sum + item.qty);
  double get _totalPrice {
    return _miniCart.values.fold(0.0, (sum, item) {
      double price = (item.product.salePrices[widget.invoiceCurrency] as num?)
              ?.toDouble() ??
          (item.product.salePrices['USD'] as num?)?.toDouble() ??
          0.0;
      return sum + (price * item.qty);
    });
  }

  // ===========================================================================
  // 🎨 UI BUILDERS
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    // Determine grid columns based on screen width (Responsive)
    int crossAxisCount = MediaQuery.of(context).size.width > 600 ? 4 : 2;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92, // 92% of screen
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          _buildHeader(),
          _buildCategoryScroll(),
          const Divider(height: 1, thickness: 1),

          // Product Grid
          Expanded(
            child: _products.isEmpty && !_isLoading
                ? _buildEmptyState()
                : GridView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      childAspectRatio: 0.75, // Taller cards
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: _products.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _products.length) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return _buildProductCard(_products[index]);
                    },
                  ),
          ),

          // Mini Cart Footer
          _buildMiniCartFooter(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _primaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Ionicons.cube_outline, color: _primaryColor, size: 24),
          ),
          const SizedBox(width: 12),
          Text(
            "Browse Catalog",
            style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon:
                const Icon(Ionicons.close_circle, color: Colors.grey, size: 28),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryScroll() {
    return SizedBox(
      height: 60,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isActive = _activeCategory == cat;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                cat,
                style: GoogleFonts.poppins(
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? Colors.white : Colors.grey.shade700,
                ),
              ),
              selected: isActive,
              selectedColor: _primaryColor,
              backgroundColor: _surfaceColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side:
                    BorderSide(color: isActive ? _primaryColor : _borderColor),
              ),
              onSelected: (selected) {
                if (selected) {
                  setState(() => _activeCategory = cat);
                  _fetchProducts(refresh: true);
                }
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildProductCard(Product product) {
    int inCartQty = _miniCart[product.id]?.qty ?? 0;
    bool inStock = product.quantity > 0;
    double price =
        (product.salePrices[widget.invoiceCurrency] as num?)?.toDouble() ??
            (product.salePrices['USD'] as num?)?.toDouble() ??
            0.0;

    return GestureDetector(
      onTap: () => _handleTapProduct(product),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: inCartQty > 0 ? _primaryColor : _borderColor,
            width: inCartQty > 0 ? 2 : 1,
          ),
          boxShadow: [
            if (inCartQty > 0)
              BoxShadow(
                  color: _primaryColor.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4))
            else
              BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 4,
                  offset: const Offset(0, 2)),
          ],
        ),
        child: Stack(
          children: [
            Opacity(
              opacity: inStock ? 1.0 : 0.4, // Dim if out of stock
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image Area
                  Expanded(
                    flex: 3,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(14)),
                      ),
                      child: product.imageUrl != null
                          ? ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(14)),
                              child: Image.network(product.imageUrl!,
                                  fit: BoxFit.cover),
                            )
                          : Icon(Ionicons.image_outline,
                              color: Colors.grey.shade400, size: 40),
                    ),
                  ),

                  // Details Area
                  Expanded(
                    flex: 2,
                    child: Padding(
                      padding: const EdgeInsets.all(10.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.category ?? 'Item',
                                style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    color: Colors.grey,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                product.name,
                                style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                    height: 1.1),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                          Text(
                            "${widget.invoiceCurrency} ${price.toStringAsFixed(2)}",
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: _primaryColor),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // In-Cart Badge
            if (inCartQty > 0)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: _primaryColor, shape: BoxShape.circle),
                  child: Text(
                    inCartQty.toString(),
                    style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ),
              ),

            // Stock Badge
            Positioned(
              bottom: 80, // Just above the text area
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.black87.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(4)),
                child: Text(
                  "${product.quantity} in stock",
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniCartFooter() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      height: _miniCart.isNotEmpty ? 140 : 0, // Expands when items exist
      decoration: BoxDecoration(
        color: _surfaceColor,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, -5))
        ],
      ),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            // Horizontal list of selected items
            Container(
              height: 60,
              color: Colors.blue.shade50.withOpacity(0.5),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: _miniCart.values.length,
                itemBuilder: (context, index) {
                  final item = _miniCart.values.elementAt(index);
                  return Container(
                    margin: const EdgeInsets.only(right: 12),
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    decoration: BoxDecoration(
                      color: _surfaceColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 60,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(item.product.name,
                                  style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              Text("Qty: ${item.qty}",
                                  style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      color: _primaryColor,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Ionicons.remove_circle,
                              color: Colors.redAccent, size: 20),
                          onPressed: () =>
                              _handleRemoveFromCart(item.product.id),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Bottom Action Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text("Cancel",
                        style: GoogleFonts.poppins(
                            fontSize: 15,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.bold)),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryColor,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 4,
                    ),
                    onPressed: _handleConfirm,
                    child: Row(
                      children: [
                        Text("Add to POS",
                            style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white)),
                        Container(
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            width: 1,
                            height: 16,
                            color: Colors.white.withOpacity(0.5)),
                        Text(
                            "${widget.invoiceCurrency} ${_totalPrice.toStringAsFixed(2)}",
                            style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                        const SizedBox(width: 4),
                        const Icon(Ionicons.chevron_forward,
                            color: Colors.white, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Ionicons.cube_outline, size: 60, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text("No products found.",
              style: GoogleFonts.poppins(
                  fontSize: 16,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
