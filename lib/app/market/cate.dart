import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// 🔗 IMPORTS
import 'shop_provider.dart'; // Ensure this points to your global provider file
import 'product_view.dart'; // To open the product details
import 'visit.dart'; // 🔥 Imports the perfect ProductCard

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

// Massive Category Icon Map
final Map<String, IconData> categoryIcons = {
  'Electronics': Icons.electrical_services,
  'Smartphones': Icons.smartphone,
  'Computers': Icons.computer,
  'Accessories': Icons.cable,
  'Fashion': Icons.checkroom,
  "Men's Clothing": Icons.man,
  "Women's Clothing": Icons.woman,
  'Kids & Baby': Icons.child_care,
  'Shoes': Icons.hiking,
  'Bags': Icons.shopping_bag,
  'Watches': Icons.watch,
  'Jewelry': Icons.diamond,
  'Beauty': Icons.face_retouching_natural,
  'Skincare': Icons.spa,
  'Makeup': Icons.brush,
  'Perfumes': Icons.local_florist,
  'Home': Icons.home,
  'Furniture': Icons.chair,
  'Sports': Icons.sports_soccer,
  'Books': Icons.menu_book,
  'Toys': Icons.toys,
  'Food': Icons.fastfood,
  'Miscellaneous': Icons.category,
};

// ============================================================================
// 🗂️ CATEGORIES & DRILL-DOWN SCREEN
// ============================================================================

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  String selectedCurrency = 'USD';

  // Drill-down state
  String? activeCategory;
  String activeSubFilter = 'All';

  // Helper to format currency
  String formatPrice(double amount) {
    return '$selectedCurrency ${amount.toStringAsFixed(2)}';
  }

  // 🎛️ OPENS THE FILTER & SEARCH BOTTOM SHEET
  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Small pill handle at the top
              Center(
                child: Container(
                  width: 50,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Title & Close Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Filter & Search',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: textDark)),
                  IconButton(
                    icon: const Icon(Icons.close, color: textMuted),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
              const SizedBox(height: 20),

              // Placeholder for future advanced filters
              // 🔥 Real Working Sort for Categories
              ListTile(
                leading: const Icon(Icons.new_releases, color: brandBlue),
                title: const Text('Newest Arrivals First',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => activeSubFilter = 'New Arrivals');
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.star, color: Colors.amber),
                title: const Text('Top Rated',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => activeSubFilter = 'Top Rated');
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.local_offer, color: Colors.redAccent),
                title: const Text('Discounts Only',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => activeSubFilter = 'Discounts');
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // ==========================================================================
  // 🎨 UI RENDERERS
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    // 🧠 1. READ FROM GLOBAL CACHE (Zero lag, no API calls here)
    final shopProvider = Provider.of<ShopProvider>(context);

    // 🔥 PopScope handles the HARDWARE back button on Android
    // If they are viewing a specific category, back button takes them to the grid.
    // If they are on the grid, back button takes them to the Home screen.
    return PopScope(
      canPop: activeCategory == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          setState(() {
            activeCategory = null;
          });
        }
      },
      child: Scaffold(
        backgroundColor: bgLight,
        body: SafeArea(
          child: shopProvider.isLoading
              ? _buildLoadingSkeleton() // 🚀 SUPER MODERN SKELETON LOADER
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: activeCategory == null
                      ? _buildMainCategoriesView(shopProvider.categories)
                      : _buildCategoryDrillDownView(shopProvider),
                ),
        ),
        // Floating Filter Button (Only shows when viewing a specific category)
        floatingActionButton: activeCategory != null && !shopProvider.isLoading
            ? FloatingActionButton.extended(
                onPressed: _openFilterSheet, // 🔥 Triggers the sheet!
                backgroundColor: textDark,
                icon: const Icon(Icons.tune, color: Colors.white, size: 20),
                label: const Text('Filter & Sort',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              )
            : null,
      ),
    );
  }

  // ==========================================================================
  // 🦴 SKELETON LOADER (Pulsing placeholder)
  // ==========================================================================
  Widget _buildLoadingSkeleton() {
    return CustomScrollView(
      physics: const NeverScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                SkeletonBox(width: 160, height: 35),
                SkeletonBox(width: 45, height: 45, isCircle: true),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: SkeletonBox(width: double.infinity, height: 120),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(left: 20, right: 20, bottom: 120),
          sliver: SliverGrid(
            // 🔥 FLUID GRID ENGINE (Matches visit.dart perfectly, no white space)
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              childAspectRatio: 0.65,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    SkeletonBox(width: 60, height: 60, isCircle: true),
                    SizedBox(height: 12),
                    SkeletonBox(width: 60, height: 12),
                  ],
                );
              },
              childCount: 12,
            ),
          ),
        ),
      ],
    );
  }

  // --- 1️⃣: MAIN CATEGORIES GRID VIEW ---
  Widget _buildMainCategoriesView(List<String> validCategories) {
    return CustomScrollView(
      key: const ValueKey('MainView'),
      physics: const BouncingScrollPhysics(),
      slivers: [
        // Header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Categories',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: textDark)),
                GestureDetector(
                  onTap: _openFilterSheet, // 🔥 Make the Search Icon work!
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10)
                        ]),
                    child: const Icon(Icons.search, color: textDark),
                  ),
                )
              ],
            ),
          ),
        ),

        // Promotional Banner
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.all(20),
            height: 120,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                  colors: [brandBlue, brandBlue.withOpacity(0.7)]),
              boxShadow: [
                BoxShadow(
                    color: brandBlue.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 5))
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -20,
                  top: -20,
                  child: Icon(Icons.local_mall,
                      size: 120, color: Colors.white.withOpacity(0.1)),
                ),
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Top Deals',
                          style: TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w700,
                              fontSize: 12)),
                      SizedBox(height: 4),
                      Text('Up to 40% Off',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 22)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Categories Grid
        SliverPadding(
          padding: const EdgeInsets.only(left: 20, right: 20, bottom: 120),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.85,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                String cat = validCategories[index];
                IconData icon = categoryIcons[cat] ?? Icons.category;

                return GestureDetector(
                  onTap: () => setState(() {
                    activeCategory = cat;
                    activeSubFilter = 'All';
                  }),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: brandBlue.withOpacity(0.08),
                              shape: BoxShape.circle),
                          child: Icon(icon, color: brandBlue, size: 28),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            cat,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textDark),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      ],
                    ),
                  ),
                );
              },
              childCount: validCategories.length,
            ),
          ),
        ),
      ],
    );
  }

  // --- 2️⃣: CATEGORY DRILL-DOWN (PRODUCTS VIEW) ---
  Widget _buildCategoryDrillDownView(ShopProvider shopProvider) {
    // 🧠 Filter directly from the global cache
    List<DynamicProduct> categoryProducts = shopProvider.allProducts
        .where((p) => p.category == activeCategory)
        .toList();

    // Apply Sub-filter
    if (activeSubFilter == 'New Arrivals') {
      categoryProducts = categoryProducts.where((p) => p.isNew).toList();
    } else if (activeSubFilter == 'Discounts') {
      categoryProducts =
          categoryProducts.where((p) => p.discountPercent > 0).toList();
    }

    return CustomScrollView(
      key: const ValueKey('DrillDownView'),
      physics: const BouncingScrollPhysics(),
      slivers: [
        // Drill Down Header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 20, 16),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: textDark),
                  onPressed: () => setState(() => activeCategory = null),
                ),
                Expanded(
                  child: Text(activeCategory!,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: textDark)),
                ),
              ],
            ),
          ),
        ),

        // Subcategories / Filters horizontally
        SliverToBoxAdapter(
          child: SizedBox(
            height: 45,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _buildSubFilterChip('All'),
                _buildSubFilterChip('New Arrivals'),
                _buildSubFilterChip('Top Rated'),
                _buildSubFilterChip('Discounts'),
              ],
            ),
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 24)),

        // Featured Category Products Grid
        if (categoryProducts.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Text('No products found in "$activeSubFilter"',
                    style: const TextStyle(
                        color: textMuted, fontWeight: FontWeight.bold)),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.only(left: 20, right: 20, bottom: 120),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio:
                    0.55, // 🔥 Taller to fit the new modern info layout
                crossAxisSpacing: 15,
                mainAxisSpacing: 15,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  return ProductCard(
                    product: categoryProducts[index],
                    width: double.infinity,
                    selectedCurrency: selectedCurrency,
                    formattedPrice: formatPrice(
                        categoryProducts[index].getPrice(selectedCurrency)),
                  );
                },
                childCount: categoryProducts.length,
              ),
            ),
          ),
      ],
    );
  }

  // Helper for Sub Filter Chips
  Widget _buildSubFilterChip(String label) {
    bool isActive = activeSubFilter == label;
    return GestureDetector(
      onTap: () => setState(() => activeSubFilter = label),
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? brandBlue : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border:
              Border.all(color: isActive ? brandBlue : Colors.grey.shade200),
          boxShadow: isActive
              ? [
                  BoxShadow(
                      color: brandBlue.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3))
                ]
              : [],
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.white : textDark,
            fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 🚀 SUPER MODERN PRODUCT CARD (2026 STYLE)
  // ==========================================================================
  Widget _buildSuperModernProductCard(
      DynamicProduct product, ShopProvider shopProvider) {
    double price = product.getPrice(selectedCurrency);

    // Calculate old price if there is a discount
    double oldPrice = 0.0;
    if (product.discountPercent > 0) {
      oldPrice = price / (1 - (product.discountPercent / 100));
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ProductDetailScreen(
              product: product,
              selectedCurrency: selectedCurrency,
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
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
            // 🖼️ 1. THE IMAGE AREA (65% height, radius 16)
            Expanded(
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                    child: Image.network(product.imageUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) =>
                            const Icon(Icons.image_not_supported)),
                  ),

                  // 🔥 Discount Badge (Top Left)
                  if (product.discountPercent > 0)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(8)),
                        child: Text('-${product.discountPercent}%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900)),
                      ),
                    ),

                  // ❤️ Glassmorphism Wishlist Icon (Top Right)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: GestureDetector(
                      onTap: () => shopProvider.toggleFavorite(product),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Colors.white.withOpacity(0.9),
                        child: Icon(
                          shopProvider.isFavorite(product.id)
                              ? Icons.favorite
                              : Icons.favorite_border,
                          size: 16,
                          color: shopProvider.isFavorite(product.id)
                              ? Colors.red
                              : textMuted,
                        ),
                      ),
                    ),
                  )
                ],
              ),
            ),

            // 📝 2. THE INFO & ACTION AREA (Below Image)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Product Name (Max 2 lines)
                  Text(product.name,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                          height: 1.2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),

                  const SizedBox(height: 4),

                  // ⭐ Rating Row
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 14),
                      const SizedBox(width: 4),
                      Text('${product.rating.toStringAsFixed(1)} (124)',
                          style:
                              const TextStyle(fontSize: 11, color: textMuted)),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // 💵 Price Row & Floating Cart Icon
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Highlighted Current Price
                          Text(formatPrice(price),
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: brandBlue)),
                          // Strikethrough Old Price
                          if (product.discountPercent > 0)
                            Text(formatPrice(oldPrice),
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    decoration: TextDecoration.lineThrough,
                                    color: textMuted)),
                        ],
                      ),

                      // 🛒 Floating Circular Cart Icon
                      GestureDetector(
                        onTap: () {
                          shopProvider.addToCart(product, selectedCurrency);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('${product.name} added to cart!')));
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color:
                                textDark, // Sleek black/dark blue cart button
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.shopping_cart_outlined,
                              size: 18, color: Colors.white),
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

// ============================================================================
// 🧱 HELPER WIDGET FOR ANIMATED SKELETON
// ============================================================================
class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final bool isCircle;
  const SkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.isCircle = false,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.3, end: 1.0).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          shape: widget.isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.isCircle ? null : BorderRadius.circular(12),
        ),
      ),
    );
  }
}
