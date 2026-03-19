import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// 🔗 IMPORTS
import 'shop_provider.dart'; // Ensure this contains your DynamicProduct model & ShopProvider
import 'cate.dart'; // Ensure this contains your CategoriesScreen widget
import 'product_view.dart'; // Ensure this contains your ProductDetailScreen
import 'visit.dart'; // 🔥 Imports the perfect ProductCard

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true; // 🔥 Keeps tab alive in memory
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  // ⏱️ DEBOUNCER FOR LAG-FREE SEARCH
  Timer? _debounce;

  String searchQuery = '';
  String selectedCurrency = 'USD'; // Default currency

  // LOCAL STATE
  List<DynamicProduct> searchResults = [];
  List<String> recentSearches = []; // Stores user history locally

  // 🗂️ TAB STATE (0 = Explore, 1 = Categories)
  int _selectedTab = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ==========================================================================
  // 🔍 DEBOUNCED SEARCH LOGIC (Reads from Global Cache)
  // ==========================================================================
  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 300), () {
      final shopProvider = Provider.of<ShopProvider>(context, listen: false);

      setState(() {
        searchQuery = query;
        if (query.isEmpty) {
          searchResults = [];
        } else {
          // Instantly filter cached data without hitting the API
          searchResults = shopProvider.allProducts.where((p) {
            return p.name.toLowerCase().contains(query.toLowerCase()) ||
                p.storeName.toLowerCase().contains(query.toLowerCase()) ||
                p.category.toLowerCase().contains(query.toLowerCase());
          }).toList();
        }
      });
    });
  }

  void _submitSearch(String query) {
    if (query.trim().isNotEmpty && !recentSearches.contains(query.trim())) {
      setState(() {
        recentSearches.insert(0, query.trim());
        if (recentSearches.length > 6) {
          recentSearches.removeLast(); // Keep last 6
        }
      });
    }
    _searchFocus.unfocus();
  }

  // Helper for pricing
  double getPrice(Map<String, dynamic> prices) {
    for (var entry in prices.entries) {
      if (entry.key.toLowerCase() == selectedCurrency.toLowerCase()) {
        return (entry.value as num).toDouble();
      }
    }
    return prices.values.isNotEmpty
        ? (prices.values.first as num).toDouble()
        : 0.0;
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
                  const Text('Filter & Sort',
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

              // 🔥 Real Working Filters
              ListTile(
                leading: const Icon(Icons.arrow_upward, color: brandBlue),
                title: const Text('Price: Low to High',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => searchResults.sort((a, b) =>
                      getPrice(a.salePrices)
                          .compareTo(getPrice(b.salePrices))));
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.arrow_downward, color: brandBlue),
                title: const Text('Price: High to Low',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => searchResults.sort((a, b) =>
                      getPrice(b.salePrices)
                          .compareTo(getPrice(a.salePrices))));
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.local_offer, color: Colors.redAccent),
                title: const Text('Discounts Only',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  setState(() => searchResults = searchResults
                      .where((p) => p.discountPercent > 0)
                      .toList());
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
  // 🎨 MAIN UI RENDERER
  // ==========================================================================

  // 🛠️ Dynamic Content Router (Prevents Cascading Errors)
  Widget _getDynamicContent(ShopProvider provider) {
    if (provider.isLoading) {
      return _buildLoadingSkeleton(); // 🔥 Renders the pulsing skeleton
    }

    if (searchQuery.isNotEmpty) {
      return _buildSearchResults();
    }

    if (_selectedTab == 0) {
      return _buildExploreContent(provider);
    }

    // Renders your cate.dart view while keeping the tabs visible!
    return const CategoriesScreen();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // 🔥 Required for KeepAlive
    final shopProvider = Provider.of<ShopProvider>(context);

    // 🔥 PopScope: Handles the physical Back Button on Android devices.
    // If the user is actively searching, hitting 'Back' clears the search instead of exiting.
    return PopScope(
      canPop: searchQuery.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && searchQuery.isNotEmpty) {
          _searchController.clear();
          _onSearchChanged('');
          _searchFocus.unfocus();
        }
      },
      child: Scaffold(
        backgroundColor: bgLight,
        body: SafeArea(
          child: Column(
            children: [
              _buildTopSearchBar(),

              // 🗂️ The Tab Switcher (Hides when typing a search query)
              if (searchQuery.isEmpty) _buildModernTabs(),

              Expanded(
                child: RefreshIndicator(
                  color: brandBlue,
                  onRefresh: () async {
                    await Future.delayed(const Duration(seconds: 1));
                    setState(() {});
                  },
                  child: _getDynamicContent(shopProvider),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 🦴 SKELETON LOADER (Pulsing placeholder)
  // ==========================================================================
  Widget _buildLoadingSkeleton() {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 10, bottom: 100),
      children: [
        // Mock Categories Row
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: SkeletonBox(width: 150, height: 20),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: 5,
            itemBuilder: (context, index) => const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Column(
                children: [
                  SkeletonBox(width: 60, height: 60, isCircle: true),
                  SizedBox(height: 8),
                  SkeletonBox(width: 50, height: 10),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 30),

        // Mock Grid Row
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: SkeletonBox(width: 200, height: 20),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.55,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
            ),
            itemCount: 4,
            itemBuilder: (context, index) =>
                const SkeletonBox(width: double.infinity, height: 250),
          ),
        ),
      ],
    );
  }

  // --- 1. TOP SEARCH BAR ---
  Widget _buildTopSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: bgLight,
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Colors.grey.shade200),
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
                      focusNode: _searchFocus,
                      onChanged: _onSearchChanged,
                      onSubmitted: _submitSearch,
                      decoration: const InputDecoration(
                        hintText: 'Search products, brands...',
                        hintStyle: TextStyle(
                            color: textMuted,
                            fontWeight: FontWeight.w500,
                            fontSize: 14),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (searchQuery.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close, color: textMuted, size: 20),
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                        _searchFocus.unfocus();
                      },
                    ),
                  if (searchQuery.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: Icon(Icons.mic_none, color: textMuted),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            height: 50,
            width: 50,
            decoration: BoxDecoration(
              color: brandBlue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: IconButton(
              icon: const Icon(Icons.tune, color: brandBlue),
              onPressed: _openFilterSheet, // 🔥 Connects to the Filter Sheet!
            ),
          )
        ],
      ),
    );
  }

  // --- 2. THE MODERN TABS (Explore vs Categories) ---
  Widget _buildModernTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Container(
        height: 45,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Expanded(child: _buildTabButton(title: "Explore", index: 0)),
            Expanded(child: _buildTabButton(title: "Categories", index: 1)),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({required String title, required int index}) {
    bool isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.05), blurRadius: 5)
                ]
              : [],
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? brandBlue : textMuted,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  // --- 3. EXPLORE CONTENT (When not searching) ---
  Widget _buildExploreContent(ShopProvider provider) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 10, bottom: 100),
      children: [
        if (recentSearches.isNotEmpty) _buildRecentSearches(),
        if (provider.trendingSearches.isNotEmpty)
          _buildTrendingSearches(provider.trendingSearches),
        _buildCategoriesTiles(provider.categories),
        _buildSuggestedBrands(provider.brands),
        _buildPersonalizedRecommendations(provider.allProducts),
      ],
    );
  }

  // --- 4. RECENT SEARCHES ---
  Widget _buildRecentSearches() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Recent Searches',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textDark)),
              GestureDetector(
                onTap: () => setState(() => recentSearches.clear()),
                child: const Text('Clear All',
                    style: TextStyle(
                        color: textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              )
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: recentSearches
                .map((query) => GestureDetector(
                      onTap: () {
                        _searchController.text = query;
                        _onSearchChanged(query);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.grey.shade200)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.history,
                                size: 14, color: textMuted),
                            const SizedBox(width: 8),
                            Text(query,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: textDark)),
                          ],
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // --- 5. TRENDING SEARCHES ---
  Widget _buildTrendingSearches(List<String> trendingSearches) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.local_fire_department, color: Colors.orange, size: 20),
              SizedBox(width: 8),
              Text('Trending Now',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textDark)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: trendingSearches
                .map((query) => GestureDetector(
                      onTap: () {
                        _searchController.text = query;
                        _onSearchChanged(query);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                            color: Colors.orange.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(query,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.deepOrange)),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // --- 6. CATEGORIES TILES ---
  Widget _buildCategoriesTiles(List<String> categories) {
    if (categories.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('Browse Categories',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () {
                  _searchController.text = categories[index];
                  _onSearchChanged(categories[index]);
                },
                child: Container(
                  width: 80,
                  margin: const EdgeInsets.only(right: 16),
                  child: Column(
                    children: [
                      Container(
                        height: 60,
                        width: 60,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 4))
                          ],
                        ),
                        child: const Icon(Icons.category_outlined,
                            color: brandBlue, size: 28),
                      ),
                      const SizedBox(height: 8),
                      Text(categories[index],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: textDark)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  // --- 7. SUGGESTED BRANDS / STORES ---
  Widget _buildSuggestedBrands(List<String> brands) {
    if (brands.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('Popular Brands & Stores',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: brands.length,
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () {
                  _searchController.text = brands[index];
                  _onSearchChanged(brands[index]);
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: brandBlue.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: brandBlue.withOpacity(0.1)),
                  ),
                  alignment: Alignment.center,
                  child: Text(brands[index],
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: brandBlue)),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }

  // --- 8. PERSONALIZED RECOMMENDATIONS ---
  Widget _buildPersonalizedRecommendations(List<DynamicProduct> allProducts) {
    if (allProducts.isEmpty) return const SizedBox();

    List<DynamicProduct> recommended = List.from(allProducts)..shuffle();
    recommended = recommended.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('Because You Viewed Recently',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.55,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
            ),
            itemCount: recommended.length,
            itemBuilder: (context, index) => ProductCard(
              product: recommended[index],
              width: double.infinity,
              selectedCurrency: selectedCurrency,
              formattedPrice:
                  '$selectedCurrency ${getPrice(recommended[index].salePrices).toStringAsFixed(2)}',
            ),
          ),
        ),
      ],
    );
  }

  // --- LIVE SEARCH RESULTS ---
  Widget _buildSearchResults() {
    if (searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded,
                size: 80, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            const Text('No matches found',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: textDark)),
            const SizedBox(height: 8),
            const Text('Try searching for a different keyword.',
                style: TextStyle(color: textMuted)),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 100),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.55,
        crossAxisSpacing: 15,
        mainAxisSpacing: 15,
      ),
      itemCount: searchResults.length,
      itemBuilder: (context, index) => ProductCard(
        product: searchResults[index],
        width: double.infinity,
        selectedCurrency: selectedCurrency,
        formattedPrice:
            '$selectedCurrency ${getPrice(searchResults[index].salePrices).toStringAsFixed(2)}',
      ),
    );
  }

  // --- SUPER MODERN PRODUCT CARD ---
  Widget _buildProductCard(DynamicProduct product) {
    double price = getPrice(product.salePrices);
    final shopProvider = Provider.of<ShopProvider>(context, listen: false);

    return GestureDetector(
      // 🔥 Routes to product detail view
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
                  Positioned(
                    top: 10,
                    right: 10,
                    child: GestureDetector(
                      onTap: () {
                        shopProvider.toggleFavorite(product);
                      },
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Colors.white,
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
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.storeName.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: brandBlue,
                          letterSpacing: 0.5),
                      maxLines: 1),
                  const SizedBox(height: 4),
                  Text(product.name,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textDark),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$selectedCurrency ${price.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: textDark)),
                      GestureDetector(
                        onTap: () {
                          // Using the new provider logic to add to cart
                          shopProvider.addToCart(product, selectedCurrency);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('${product.name} added to cart!')));
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                              color: brandBlue,
                              borderRadius: BorderRadius.circular(8)),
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
