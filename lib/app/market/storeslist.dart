import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// 🔗 IMPORTS
import 'shop_provider.dart';
import 'product_view.dart'; // To open a product when clicked

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

// ============================================================================
// 🏪 PREMIUM SINGLE STORE VIEW
// ============================================================================
class StoreDetailScreen extends StatefulWidget {
  final String storeId;
  final String storeName;
  final String currency;

  const StoreDetailScreen({
    super.key,
    required this.storeId,
    required this.storeName,
    this.currency = 'USD', // Default currency
  });

  @override
  State<StoreDetailScreen> createState() => _StoreDetailScreenState();
}

class _StoreDetailScreenState extends State<StoreDetailScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- HELPER TO FORMAT CURRENCY ---
  String formatPrice(double amount) {
    return '${widget.currency} ${amount.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    // 🧠 READ FROM GLOBAL CACHE
    final shopProvider = Provider.of<ShopProvider>(context);

    // 🚀 THE DYNAMIC FILTERS (100% Real Data)
    List<DynamicProduct> storeProducts = shopProvider.allProducts.where((p) {
      // 1. Must belong to this specific store
      bool isFromStore = p.storeId == widget.storeId;

      // 2. Must have a valid image
      bool hasImage = p.imageUrl.trim().isNotEmpty;

      // 3. Must have a price strictly greater than 0
      bool hasPrice = p.getPrice(widget.currency) > 0;

      // 4. Must match the local store search query
      bool matchesSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery.toLowerCase());

      return isFromStore && hasImage && hasPrice && matchesSearch;
    }).toList();

    return Scaffold(
      backgroundColor: bgLight,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildStoreHeader(storeProducts.length),
          _buildSearchBar(),
          if (storeProducts.isEmpty)
            _buildEmptyState()
          else
            _buildProductGrid(storeProducts),
        ],
      ),
    );
  }

  // ==========================================================================
  // 1️⃣ PREMIUM STORE HEADER
  // ==========================================================================
  Widget _buildStoreHeader(int totalProducts) {
    return SliverAppBar(
      expandedHeight: 200,
      backgroundColor: brandBlue,
      pinned: true,
      elevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            // Abstract background pattern
            Positioned(
              right: -50,
              top: -50,
              child: CircleAvatar(
                radius: 100,
                backgroundColor: Colors.white.withOpacity(0.05),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -20,
              child: CircleAvatar(
                radius: 70,
                backgroundColor: Colors.white.withOpacity(0.05),
              ),
            ),
            // Store Info Content
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(left: 20, right: 20, top: 40),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      height: 70,
                      width: 70,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 10)
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        widget.storeName
                            .substring(0, min(2, widget.storeName.length))
                            .toUpperCase(),
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: brandBlue),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.storeName,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.verified,
                                  color: Colors.blueAccent, size: 18),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.star,
                                  color: Colors.amber, size: 14),
                              const SizedBox(width: 4),
                              const Text('4.8 Rating',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(width: 12),
                              Text('•  $totalProducts Products',
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.8),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ],
                          )
                        ],
                      ),
                    )
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // 2️⃣ STORE SEARCH BAR
  // ==========================================================================
  Widget _buildSearchBar() {
    return SliverToBoxAdapter(
      child: Container(
        color: bgLight,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Row(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Icon(Icons.search, color: textMuted),
              ),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'Search in ${widget.storeName}...',
                    hintStyle: const TextStyle(
                        color: textMuted,
                        fontWeight: FontWeight.w500,
                        fontSize: 14),
                    border: InputBorder.none,
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close, color: textMuted, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 3️⃣ EMPTY STATE
  // ==========================================================================
  Widget _buildEmptyState() {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined,
                size: 80, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No products match your search.'
                  : 'This store has no active products.',
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: textMuted),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // 4️⃣ FLUID PRODUCT GRID
  // ==========================================================================
  Widget _buildProductGrid(List<DynamicProduct> products) {
    return SliverPadding(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 10, bottom: 40),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          childAspectRatio: 0.65, // Modern tall card ratio
          crossAxisSpacing: 15,
          mainAxisSpacing: 15,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            return StoreProductCard(
              product: products[index],
              selectedCurrency: widget.currency,
              formattedPrice:
                  formatPrice(products[index].getPrice(widget.currency)),
            );
          },
          childCount: products.length,
        ),
      ),
    );
  }
}

// ============================================================================
// 🛒 STORE SPECIFIC PRODUCT CARD (Prevents cyclic imports)
// ============================================================================
class StoreProductCard extends StatelessWidget {
  final DynamicProduct product;
  final String selectedCurrency;
  final String formattedPrice;

  const StoreProductCard({
    super.key,
    required this.product,
    required this.selectedCurrency,
    required this.formattedPrice,
  });

  @override
  Widget build(BuildContext context) {
    final shopProvider = Provider.of<ShopProvider>(context);
    final bool isLoved = shopProvider.isFavorite(product.id);

    double currentPrice = product.getPrice(selectedCurrency);
    double oldPrice = currentPrice;
    if (product.discountPercent > 0) {
      oldPrice = currentPrice / (1 - (product.discountPercent / 100));
    }

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProductDetailScreen(
            product: product,
            selectedCurrency: selectedCurrency,
          ),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Area
            Expanded(
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: Image.network(
                      product.imageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) =>
                          const Icon(Icons.image_not_supported),
                    ),
                  ),
                  if (product.discountPercent > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          '-${product.discountPercent}%',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => shopProvider.toggleFavorite(product),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Colors.white.withOpacity(0.9),
                        child: Icon(
                          isLoved ? Icons.favorite : Icons.favorite_border,
                          size: 15,
                          color: isLoved ? Colors.red : textMuted,
                        ),
                      ),
                    ),
                  )
                ],
              ),
            ),
            // Info Area
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                        height: 1.2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 12),
                      const SizedBox(width: 4),
                      Text('${product.rating.toStringAsFixed(1)}',
                          style:
                              const TextStyle(fontSize: 10, color: textMuted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formattedPrice,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: textDark)),
                          if (product.discountPercent > 0)
                            Text(
                              '$selectedCurrency ${oldPrice.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  decoration: TextDecoration.lineThrough,
                                  color: textMuted),
                            ),
                        ],
                      ),
                      GestureDetector(
                        onTap: () {
                          shopProvider.addToCart(product, selectedCurrency);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('${product.name} added!'),
                                duration: const Duration(seconds: 1)),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                              color: brandBlue, shape: BoxShape.circle),
                          child: const Icon(Icons.add_shopping_cart,
                              size: 16, color: Colors.white),
                        ),
                      )
                    ],
                  )
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}
