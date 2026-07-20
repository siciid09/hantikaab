import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart'; // Add this for SystemChrome
// 🔗 IMPORTS
import 'shop_provider.dart'; // 🔥 Uses the global DynamicProduct model
import 'product_view.dart'; // Make sure you have this file
import 'chat.dart';

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

const Map<String, List<String>> currencyAliases = {
  "USD": ["usd", "dollar"],
  "SOS": ["sos"],
  "SLSH": ["slsh", "solsh", "sh.so"],
  "GBP": ["gbp", "pound"],
  "EUR": ["eur", "euro"],
  "AED": ["aed"],
  "BIRR": ["birr", "etb"],
  "FRANC": ["franc"],
  "KES": ["kes", "ksh"],
  "NGN": ["ngn", "naira"],
  "ZAR": ["zar", "rand"]
};

// Known Icons + Fallback pool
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
  'Miscellaneous': Icons.category,
};

final List<IconData> fallbackIcons = [
  Icons.category,
  Icons.dashboard,
  Icons.bubble_chart,
  Icons.extension,
  Icons.widgets,
  Icons.layers,
  Icons.apps,
  Icons.collections,
  Icons.view_module,
  Icons.format_shapes
];

IconData getIconForCategory(String categoryName) {
  if (categoryIcons.containsKey(categoryName))
    return categoryIcons[categoryName]!;
  return fallbackIcons[categoryName.hashCode.abs() % fallbackIcons.length];
}

// ============================================================================
// 📦 DYNAMIC STORE MODEL
// ============================================================================
class DynamicStore {
  final String id;
  final String name;
  final int productCount;
  final double rating;
  final String? imageUrl;
  DynamicStore({
    required this.id,
    required this.name,
    required this.productCount,
    this.rating = 4.8,
    this.imageUrl,
  });
}

// ============================================================================
// 🏠 MAIN HOME SCREEN
// ============================================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Main State
  String selectedCurrency = 'USD';
  String searchQuery = '';
  int allProductsDisplayLimit = 10;

  // Filter Sheet State
  String activeCategory = 'All Categories';
  RangeValues priceRange = const RangeValues(0, 1000);
  double absoluteMaxPrice = 1000;
  List<String> selectedBrands = [];
  int minimumRating = 0;
  String selectedDelivery = 'All';
  String selectedDeals = 'All';
  bool filtersInitialized = false;

  // --- DYNAMIC DATA AGGREGATION ---
  List<DynamicStore> _getTopStores(List<DynamicProduct> allProducts) {
    Map<String, DynamicStore> storeMap = {};
    for (var p in allProducts) {
      if (!storeMap.containsKey(p.storeId)) {
        storeMap[p.storeId] = DynamicStore(
            id: p.storeId,
            name: p.storeName,
            productCount: 1,
            imageUrl: p.imageUrl);
      } else {
        final existing = storeMap[p.storeId]!;
        storeMap[p.storeId] = DynamicStore(
            id: existing.id,
            name: existing.name,
            productCount: existing.productCount + 1,
            imageUrl: existing.imageUrl);
      }
    }
    List<DynamicStore> stores = storeMap.values.toList()
      ..sort((a, b) => b.productCount.compareTo(a.productCount));
    return stores.take(10).toList();
  }

  double getPrice(Map<String, dynamic> prices, [String? overrideCurrency]) {
    String curr = overrideCurrency ?? selectedCurrency;
    List<String> aliases = currencyAliases[curr] ?? [curr.toLowerCase()];
    for (var entry in prices.entries) {
      if (aliases.contains(entry.key.toLowerCase()))
        return (entry.value as num).toDouble();
    }
    return 0.0;
  }

  String formatPrice(double amount) =>
      '$selectedCurrency ${amount.toStringAsFixed(2)}';

  // --- 🚀 THE MASTER FILTER FUNCTION ---
  List<DynamicProduct> _calculateFilteredProducts(
      List<DynamicProduct> allProducts,
      {String? qSearch,
      String? qCategory,
      RangeValues? qPrice,
      List<String>? qBrands,
      int? qRating,
      String? qDeals}) {
    String sq = qSearch ?? searchQuery;
    String c = qCategory ?? activeCategory;
    RangeValues pr = qPrice ?? priceRange;
    List<String> br = qBrands ?? selectedBrands;
    int rt = qRating ?? minimumRating;
    String dl = qDeals ?? selectedDeals;

    return allProducts.where((p) {
      final matchesSearch = sq.isEmpty ||
          p.name.toLowerCase().contains(sq.toLowerCase()) ||
          p.storeName.toLowerCase().contains(sq.toLowerCase());
      final matchesCategory = c == 'All Categories' || p.category == c;
      final pPrice = getPrice(p.salePrices);
      final matchesPrice = pPrice >= pr.start && pPrice <= pr.end;
      final matchesBrand = br.isEmpty || br.contains(p.storeName);
      final matchesRating = p.rating >= rt;

      bool matchesDeals = true;
      if (dl == 'On Sale') matchesDeals = p.discountPercent > 0;
      if (dl == '25%+ Off') matchesDeals = p.discountPercent >= 25;
      if (dl == '50%+ Off') matchesDeals = p.discountPercent >= 50;

      return matchesSearch &&
          matchesCategory &&
          matchesPrice &&
          matchesBrand &&
          matchesRating &&
          matchesDeals;
    }).toList();
  }

  bool get isActivelySearching =>
      searchQuery.isNotEmpty ||
      activeCategory != 'All Categories' ||
      selectedBrands.isNotEmpty ||
      minimumRating > 0 ||
      selectedDeals != 'All' ||
      priceRange.start > 0 ||
      priceRange.end < absoluteMaxPrice;

  // --- FILTER BOTTOM SHEET ---
  void _openFilterBottomSheet(ShopProvider shopProvider) {
    String tempCat = activeCategory;
    RangeValues tempPrice = priceRange;
    List<String> tempBrands = List.from(selectedBrands);
    int tempRating = minimumRating;
    String tempDelivery = selectedDelivery;
    String tempDeals = selectedDeals;

    Set<String> topBrandNames = shopProvider.allProducts
        .map((p) => p.storeName)
        .toSet()
        .take(10)
        .toSet();
    List<String> validCategories = [
      'All Categories',
      ...shopProvider.categories
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) {
        return StatefulBuilder(
            builder: (BuildContext context, StateSetter setModalState) {
          int liveCount = _calculateFilteredProducts(shopProvider.allProducts,
                  qCategory: tempCat,
                  qPrice: tempPrice,
                  qBrands: tempBrands,
                  qRating: tempRating,
                  qDeals: tempDeals)
              .length;
          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            padding: const EdgeInsets.only(top: 20),
            child: Column(
              children: [
                Center(
                    child: Container(
                        width: 50,
                        height: 5,
                        decoration: const BoxDecoration(
                            color: Colors.grey,
                            borderRadius:
                                BorderRadius.all(Radius.circular(10))))),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Filters',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: textDark)),
                      GestureDetector(
                        onTap: () {
                          setModalState(() {
                            tempCat = 'All Categories';
                            tempPrice = RangeValues(0, absoluteMaxPrice);
                            tempBrands.clear();
                            tempRating = 0;
                            tempDelivery = 'All';
                            tempDeals = 'All';
                          });
                        },
                        child: const Text('Reset',
                            style: TextStyle(
                                color: Colors.red,
                                fontWeight: FontWeight.bold)),
                      )
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _buildFilterSection(
                          'Categories',
                          DropdownButtonFormField<String>(
                            value: tempCat,
                            isExpanded: true,
                            decoration: InputDecoration(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: bgLight),
                            items: validCategories
                                .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold))))
                                .toList(),
                            onChanged: (val) =>
                                setModalState(() => tempCat = val!),
                          )),
                      _buildFilterSection(
                          'Price Range',
                          Column(
                            children: [
                              RangeSlider(
                                values: tempPrice,
                                min: 0,
                                max: absoluteMaxPrice,
                                activeColor: brandBlue,
                                inactiveColor: Colors.grey.shade200,
                                onChanged: (val) =>
                                    setModalState(() => tempPrice = val),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(formatPrice(tempPrice.start),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: textMuted)),
                                  Text(formatPrice(tempPrice.end),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: textMuted)),
                                ],
                              )
                            ],
                          )),
                      _buildFilterSection(
                          'Brand / Store',
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: topBrandNames.map((b) {
                              bool isSel = tempBrands.contains(b);
                              return FilterChip(
                                label: Text(b,
                                    style: TextStyle(
                                        color: isSel ? Colors.white : textDark,
                                        fontWeight: FontWeight.bold)),
                                selected: isSel,
                                selectedColor: brandBlue,
                                backgroundColor: bgLight,
                                onSelected: (val) => setModalState(() => val
                                    ? tempBrands.add(b)
                                    : tempBrands.remove(b)),
                              );
                            }).toList(),
                          )),
                      _buildFilterSection(
                          'Rating',
                          Wrap(
                            spacing: 10,
                            children: [0, 3, 4, 5].map((r) {
                              bool isSel = tempRating == r;
                              return ChoiceChip(
                                label: Text(r == 0 ? 'Any' : '$r+ Stars',
                                    style: TextStyle(
                                        color: isSel ? Colors.white : textDark,
                                        fontWeight: FontWeight.bold)),
                                selected: isSel,
                                selectedColor: brandBlue,
                                backgroundColor: bgLight,
                                onSelected: (val) =>
                                    setModalState(() => tempRating = r),
                              );
                            }).toList(),
                          )),
                      _buildFilterSection(
                          'Delivery',
                          Wrap(
                            spacing: 10,
                            children:
                                ['All', 'Free Shipping', 'Express'].map((d) {
                              bool isSel = tempDelivery == d;
                              return ChoiceChip(
                                label: Text(d,
                                    style: TextStyle(
                                        color: isSel ? Colors.white : textDark,
                                        fontWeight: FontWeight.bold)),
                                selected: isSel,
                                selectedColor: brandBlue,
                                backgroundColor: bgLight,
                                onSelected: (val) =>
                                    setModalState(() => tempDelivery = d),
                              );
                            }).toList(),
                          )),
                      _buildFilterSection(
                          'Deals',
                          Wrap(
                            spacing: 10,
                            children: ['All', 'On Sale', '25%+ Off', '50%+ Off']
                                .map((d) {
                              bool isSel = tempDeals == d;
                              return ChoiceChip(
                                label: Text(d,
                                    style: TextStyle(
                                        color: isSel ? Colors.white : textDark,
                                        fontWeight: FontWeight.bold)),
                                selected: isSel,
                                selectedColor: brandBlue,
                                backgroundColor: bgLight,
                                onSelected: (val) =>
                                    setModalState(() => tempDeals = d),
                              );
                            }).toList(),
                          )),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Colors.white, boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -5))
                  ]),
                  child: SafeArea(
                    child: SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: brandBlue,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15))),
                        onPressed: () {
                          setState(() {
                            activeCategory = tempCat;
                            priceRange = tempPrice;
                            selectedBrands = tempBrands;
                            minimumRating = tempRating;
                            selectedDelivery = tempDelivery;
                            selectedDeals = tempDeals;
                          });
                          Navigator.pop(context);
                        },
                        child: Text('Apply Filters ($liveCount)',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ),
                )
              ],
            ),
          );
        });
      },
    );
  }

  Widget _buildFilterSection(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w900, color: textDark)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  void openWhatsApp() async {
    // 🔥 FIX: Use universal wa.me link to bypass app restrictions
    final Uri url = Uri.parse('https://wa.me/252653227084');

    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 🧠 GLOBALLY CACHED DATA (Zero API calls here)
    final shopProvider = Provider.of<ShopProvider>(context);

    // Initialize Max Price once the provider loads
    if (!shopProvider.isLoading &&
        !filtersInitialized &&
        shopProvider.allProducts.isNotEmpty) {
      double maxP = 0;
      for (var p in shopProvider.allProducts) {
        double pPrice = getPrice(p.salePrices);
        if (pPrice > maxP) maxP = pPrice;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() {
          absoluteMaxPrice = maxP;
          priceRange = RangeValues(0, maxP);
          filtersInitialized = true;
        });
      });
    }

    // 🔥 Wraps the Scaffold to force the Status Bar color
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: brandBlue, // Matches the blue header
        statusBarIconBrightness:
            Brightness.light, // Makes WiFi/Battery icons white
        systemNavigationBarColor: bgLight, // Matches the bottom background
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: bgLight,
        // ⚠️ Removed SafeArea here so the blue header touches the absolute top edge!
        body: shopProvider.isLoading
            ? _buildLoadingSkeleton() // 🔥 Modern, short skeleton loader
            : CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                      child: _buildCurvedHeader(context, shopProvider)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 20, bottom: 40),
                      child: isActivelySearching
                          ? _buildSearchResultsView(shopProvider)
                          : _buildHomeShowcaseView(shopProvider),
                    ),
                  )
                ],
              ),
      ),
    );
  }

  // --- HEADER WIDGET ---
// --- HEADER WIDGET ---
  // ==========================================================================
  // 🦴 SUPER SHORT SKELETON LOADER
  // ==========================================================================
  Widget _buildLoadingSkeleton() {
    return Column(
      children: [
        // Fake Blue Curved Header
        Container(
          height: 180,
          decoration: const BoxDecoration(
            color: brandBlue,
            borderRadius: BorderRadius.only(bottomLeft: Radius.circular(45)),
          ),
        ),
        const SizedBox(height: 20),

        // Fake Body (Banner, Categories, Products)
        Expanded(
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              // Fake Banner
              Container(
                  height: 160,
                  decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(20))),
              const SizedBox(height: 24),

              // Fake Category Icons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(
                    4,
                    (index) => Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(16)))),
              ),
              const SizedBox(height: 30),

              // Fake Product Cards
              Row(
                children: List.generate(
                    2,
                    (index) => Expanded(
                        child: Container(
                            margin: EdgeInsets.only(right: index == 0 ? 15 : 0),
                            height: 220,
                            decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(20))))),
              ),
            ],
          ),
        )
      ],
    );
  }

  // --- HEADER WIDGET ---
  Widget _buildCurvedHeader(BuildContext context, ShopProvider shopProvider) {
    List<String> validCategories = [
      'All Categories',
      ...shopProvider.categories
    ];

    return Container(
      // Add MediaQuery.of(context).padding.top to push content below the notch
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 16,
          bottom: 30,
          left: 20,
          right: 20),
      decoration: const BoxDecoration(
        color: brandBlue,
        borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(45), bottomRight: Radius.zero),
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))
        ],
      ),
      child: Column(
        children: [
          // 1. TOP ROW: CATEGORY & CURRENCY (Arrows attached to text)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Category Dropdown
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Category',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: validCategories.contains(activeCategory)
                          ? activeCategory
                          : 'All Categories',
                      isExpanded: false, // 🔥 FIX: Attaches arrow next to text
                      isDense: true,
                      dropdownColor: brandBlue,
                      icon: const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(Icons.keyboard_arrow_down,
                            color: Colors.white),
                      ),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                      items: validCategories.map((String item) {
                        return DropdownMenuItem<String>(
                          value: item,
                          child: Text(item,
                              style: const TextStyle(color: Colors.white)),
                        );
                      }).toList(),
                      onChanged: (val) => setState(() => activeCategory = val!),
                    ),
                  ),
                ],
              ),

              // Currency Dropdown
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Currency',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedCurrency,
                      isExpanded: false, // 🔥 FIX: Attaches arrow next to text
                      isDense: true,
                      dropdownColor: brandBlue,
                      icon: const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(Icons.keyboard_arrow_down,
                            color: Colors.white),
                      ),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                      items: currencyAliases.keys.map((String item) {
                        return DropdownMenuItem<String>(
                          value: item,
                          child: Text(item,
                              style: const TextStyle(color: Colors.white)),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setState(() => selectedCurrency = val!),
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 20),

          // 2. BOTTOM ROW: SEARCH (75%) & CHAT (25%)
          Row(
            children: [
              // Search Bar (Takes 75% of the space)
              Expanded(
                flex: 3,
                child: Container(
                  height: 50,
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(25)),
                  child: Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 16, right: 8),
                        child: Icon(Icons.search, color: textMuted),
                      ),
                      Expanded(
                        child: TextField(
                          onChanged: (val) => setState(() => searchQuery = val),
                          decoration: InputDecoration(
                            hintText: activeCategory == 'All Categories'
                                ? 'Search products...'
                                : 'Search in $activeCategory...',
                            hintStyle:
                                const TextStyle(color: textMuted, fontSize: 13),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      if (searchQuery.isNotEmpty)
                        IconButton(
                            icon: const Icon(Icons.cancel,
                                color: textMuted, size: 20),
                            onPressed: () => setState(() => searchQuery = '')),
                      // Filter Button inside Search Bar
                      Container(
                        margin: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                            color: brandBlue.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20)),
                        child: IconButton(
                          icon: Icon(
                              isActivelySearching && searchQuery.isEmpty
                                  ? Icons.tune_rounded
                                  : Icons.tune,
                              color: brandBlue,
                              size: 20),
                          onPressed: () => _openFilterBottomSheet(shopProvider),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 10), // Small gap between Search and Chat

              // Chat Button (Takes 25% of the space)
              // Chat Button (Takes 25% of the space)
              Expanded(
                flex: 1,
                child: InkWell(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              const ChatCenter())), // Calls your existing WhatsApp function
                  borderRadius: BorderRadius.circular(25),
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.white
                          .withOpacity(0.15), // Glassmorphism effect
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.4), width: 1),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.support_agent_rounded,
                            color: Colors.white, size: 20),
                        SizedBox(width: 4),
                        Text("Chat",
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  // --- VIEWS ---
  Widget _buildSearchResultsView(ShopProvider shopProvider) {
    final results = _calculateFilteredProducts(shopProvider.allProducts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${results.length} Results',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: textDark)),
              GestureDetector(
                onTap: () => setState(() {
                  searchQuery = '';
                  activeCategory = 'All Categories';
                  priceRange = RangeValues(0, absoluteMaxPrice);
                  selectedBrands.clear();
                  minimumRating = 0;
                  selectedDelivery = 'All';
                  selectedDeals = 'All';
                }),
                child: const Text('Clear All',
                    style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              )
            ],
          ),
        ),
        if (results.isEmpty)
          const Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                  child: Text("No items match your search criteria.",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 16,
                          fontWeight: FontWeight.bold))))
        else
          _buildProductGrid(results),
      ],
    );
  }

  Widget _buildHomeShowcaseView(ShopProvider shopProvider) {
    List<DynamicProduct> allProducts = shopProvider.allProducts;
    List<DynamicProduct> flashItems =
        allProducts.where((p) => p.discountPercent > 0).toList();
    List<DynamicProduct> newItems = allProducts.where((p) => p.isNew).toList();
    List<DynamicProduct> trendingItems = allProducts.skip(10).take(10).toList();
    List<DynamicStore> topStores = _getTopStores(allProducts);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BannerCarousel(),
        const SizedBox(height: 24),
        _buildCategoryGrid(shopProvider.categories),
        const SizedBox(height: 24),
        SectionHeader(
            title: 'Special For You',
            rightLabel: 'See All',
            onRightTap: () => _navToSeeAll('Special For You', allProducts)),
        _buildHorizontalProductList(allProducts.take(10).toList()),
        SectionHeader(
            title: 'Flash Sale',
            rightLabel: 'See All',
            rightLabelColor: Colors.red,
            customTitleWidget: const Row(
              children: [
                Icon(Icons.bolt, color: Colors.amber, size: 24),
                SizedBox(width: 4),
                Text('Flash Sale',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textDark)),
                SizedBox(width: 12),
                FlashCountdownTimer()
              ],
            ),
            onRightTap: () => _navToSeeAll('Flash Sale', flashItems)),
        _buildHorizontalProductList(flashItems.take(10).toList(),
            showDiscount: true),
        SectionHeader(
            title: 'Trending Now',
            rightLabel: 'See All',
            onRightTap: () => _navToSeeAll('Trending Now', trendingItems)),
        _buildProductGrid(trendingItems.take(4).toList()),
        SectionHeader(
            title: 'Top Stores', rightLabel: 'See All', onRightTap: () {}),
        _buildTopStores(topStores),
        SectionHeader(
            title: 'New Arrivals',
            rightLabel: 'See All',
            onRightTap: () => _navToSeeAll('New Arrivals', newItems)),
        _buildProductGrid(newItems.take(4).toList(), showNew: true),
        SectionHeader(title: 'All Products', rightLabel: '', onRightTap: () {}),
        _buildPaginatedAllProducts(allProducts),
        const TrustIndicators(),
      ],
    );
  }

  void _navToSeeAll(String title, List<DynamicProduct> list) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => SeeAllScreen(
                title: title,
                products: list,
                selectedCurrency: selectedCurrency)));
  }

  // --- GRIDS AND LISTS ---
  Widget _buildCategoryGrid(List<String> categories) {
    final displayCats = categories.take(8).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        spacing: 15,
        runSpacing: 20,
        alignment: WrapAlignment.spaceBetween,
        children: displayCats.map((cat) {
          return GestureDetector(
            onTap: () => setState(() => activeCategory = cat),
            child: SizedBox(
              width: (MediaQuery.of(context).size.width - 85) / 4,
              child: Column(
                children: [
                  Container(
                    height: 60,
                    width: 60,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 2))
                        ]),
                    child: Icon(getIconForCategory(cat),
                        color: brandBlue, size: 28),
                  ),
                  const SizedBox(height: 8),
                  Text(cat,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textDark),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis)
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHorizontalProductList(List<DynamicProduct> products,
      {bool showDiscount = false}) {
    if (products.isEmpty) return const SizedBox();
    return SizedBox(
      height: 250, // Reduced height for the new sleek card
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: products.length,
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ProductCard(
              product: products[index],
              width: 160,
              selectedCurrency: selectedCurrency,
              formattedPrice: formatPrice(getPrice(products[index].salePrices)),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProductGrid(List<DynamicProduct> products,
      {bool showNew = false}) {
    if (products.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GridView.builder(
        padding: EdgeInsets.zero, physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        // 🔥 FLUID GRID ENGINE (Responsive stretching, NO white spaces)
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          childAspectRatio: 0.65, // Tuned for the new Modern Card UI
          crossAxisSpacing: 15,
          mainAxisSpacing: 15,
        ),
        itemCount: products.length,
        itemBuilder: (context, index) {
          return ProductCard(
            product: products[index],
            width: double.infinity,
            selectedCurrency: selectedCurrency,
            formattedPrice: formatPrice(getPrice(products[index].salePrices)),
          );
        },
      ),
    );
  }

  Widget _buildTopStores(List<DynamicStore> topStores) {
    if (topStores.isEmpty) return const SizedBox();
    return SizedBox(
      height: 150,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: topStores.length,
        itemBuilder: (context, index) {
          final store = topStores[index];
          return Container(
            width: 120,
            margin: const EdgeInsets.only(right: 16, bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2))
                ]),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                    radius: 28,
                    backgroundImage: store.imageUrl != null
                        ? NetworkImage(store.imageUrl!)
                        : null,
                    backgroundColor: brandBlue.withOpacity(0.1),
                    child: store.imageUrl == null
                        ? const Icon(Icons.store, color: brandBlue)
                        : null),
                const SizedBox(height: 8),
                Text(store.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                        color: brandBlue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Text('Top Seller',
                        style: TextStyle(
                            color: brandBlue,
                            fontSize: 10,
                            fontWeight: FontWeight.bold)))
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPaginatedAllProducts(List<DynamicProduct> allProducts) {
    final int itemsToShow = min(allProductsDisplayLimit, allProducts.length);
    final List<DynamicProduct> currentDisplay =
        allProducts.sublist(0, itemsToShow);

    return Column(
      children: [
        _buildProductGrid(currentDisplay),
        if (allProductsDisplayLimit < allProducts.length)
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 20),
            child: ElevatedButton.icon(
              onPressed: () => setState(() => allProductsDisplayLimit += 10),
              icon: const Icon(Icons.refresh, color: Colors.white),
              label: const Text('Load More',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                  backgroundColor: brandBlue,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20))),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// 🚀 SEE ALL SCREEN (Reusable List View Page)
// ============================================================================
class SeeAllScreen extends StatefulWidget {
  final String title;
  final List<DynamicProduct> products;
  final String selectedCurrency;

  const SeeAllScreen(
      {super.key,
      required this.title,
      required this.products,
      required this.selectedCurrency});

  @override
  State<SeeAllScreen> createState() => _SeeAllScreenState();
}

class _SeeAllScreenState extends State<SeeAllScreen> {
  int displayLimit = 12;

  double getPrice(Map<String, dynamic> prices) {
    List<String> aliases = currencyAliases[widget.selectedCurrency] ??
        [widget.selectedCurrency.toLowerCase()];
    for (var entry in prices.entries) {
      if (aliases.contains(entry.key.toLowerCase()))
        return (entry.value as num).toDouble();
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final displayList = widget.products.take(displayLimit).toList();

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: brandBlue,
        title: Text(widget.title,
            style: const TextStyle(
                fontWeight: FontWeight.w800, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: true,
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverGrid(
              // 🔥 FLUID GRID ENGINE
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  childAspectRatio: 0.65,
                  crossAxisSpacing: 15,
                  mainAxisSpacing: 15),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  return ProductCard(
                    product: displayList[index],
                    width: double.infinity,
                    selectedCurrency: widget.selectedCurrency,
                    formattedPrice:
                        '${widget.selectedCurrency} ${getPrice(displayList[index].salePrices).toStringAsFixed(2)}',
                  );
                },
                childCount: displayList.length,
              ),
            ),
          ),
          if (displayLimit < widget.products.length)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 40, top: 10),
                child: Center(
                  child: ElevatedButton.icon(
                    onPressed: () => setState(() => displayLimit += 12),
                    icon: const Icon(Icons.expand_more, color: Colors.white),
                    label: const Text('Load More',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: textDark,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 30, vertical: 15),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20))),
                  ),
                ),
              ),
            )
        ],
      ),
    );
  }
}

// ============================================================================
// 🔥 FLASH SALE COUNTDOWN TIMER WIDGET
// ============================================================================
class FlashCountdownTimer extends StatefulWidget {
  const FlashCountdownTimer({super.key});
  @override
  State<FlashCountdownTimer> createState() => _FlashCountdownTimerState();
}

class _FlashCountdownTimerState extends State<FlashCountdownTimer> {
  Duration duration = const Duration(hours: 2, minutes: 12, seconds: 56);
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => _addTime());
  }

  void _addTime() {
    const addSeconds = -1;
    setState(() {
      final seconds = duration.inSeconds + addSeconds;
      if (seconds < 0) {
        timer?.cancel();
      } else {
        duration = Duration(seconds: seconds);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    return Row(
      children: [
        _buildTimeBox(hours),
        const Text(' : ',
            style: TextStyle(fontWeight: FontWeight.w900, color: Colors.red)),
        _buildTimeBox(minutes),
        const Text(' : ',
            style: TextStyle(fontWeight: FontWeight.w900, color: Colors.red)),
        _buildTimeBox(seconds),
      ],
    );
  }

  Widget _buildTimeBox(String time) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.red.shade100)),
      child: Text(time,
          style: const TextStyle(
              fontWeight: FontWeight.w900, color: Colors.red, fontSize: 13)),
    );
  }
}

// ============================================================================
// 🛒 REUSABLE 2026 MODERN PRODUCT CARD
// ============================================================================
class ProductCard extends StatelessWidget {
  final DynamicProduct product;
  final double width;
  final String formattedPrice;
  final String selectedCurrency;

  const ProductCard({
    super.key,
    required this.product,
    required this.width,
    required this.formattedPrice,
    required this.selectedCurrency,
  });

  // Action: Add to favorites subcollection in Firestore
  Future<void> _writeFavoriteToFirestore(bool isNowFav) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final ref = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('favorites')
          .doc(product.id);
      if (isNowFav) {
        await ref.set(
            {'productId': product.id, 'addedAt': FieldValue.serverTimestamp()});
      } else {
        await ref.delete();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopProvider = Provider.of<ShopProvider>(context);
    final bool isLoved = shopProvider.isFavorite(product.id);

    // Formatting Old Price Logic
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
                  product: product, selectedCurrency: selectedCurrency))),
      child: Container(
        width: width,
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
            // 🖼️ 1. THE IMAGE AREA (Sleek, rounded top)
            Expanded(
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: Image.network(product.imageUrl,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) =>
                            const Icon(Icons.image_not_supported)),
                  ),

                  // 🔥 Discount Badge (Top Left)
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
                        child: Text('-${product.discountPercent}%',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900)),
                      ),
                    ),

                  // ❤️ Glassmorphism Wishlist Icon (Top Right)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () {
                        shopProvider.toggleFavorite(product);
                        // Silently sync to Firestore
                        _writeFavoriteToFirestore(!isLoved);
                      },
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Colors.white.withOpacity(0.9),
                        child: Icon(
                            isLoved ? Icons.favorite : Icons.favorite_border,
                            size: 15,
                            color: isLoved ? Colors.red : textMuted),
                      ),
                    ),
                  )
                ],
              ),
            ),

            // 📝 2. THE INFO & ACTION AREA (Below Image)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Product Name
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
                      const Icon(Icons.star, color: Colors.amber, size: 12),
                      const SizedBox(width: 4),
                      Text('${product.rating.toStringAsFixed(1)} (120)',
                          style:
                              const TextStyle(fontSize: 10, color: textMuted)),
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
                          Text(formattedPrice,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: textDark)),
                          // Strikethrough Old Price
                          if (product.discountPercent > 0)
                            Text(
                                '$selectedCurrency ${oldPrice.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    decoration: TextDecoration.lineThrough,
                                    color: textMuted)),
                        ],
                      ),

                      // 🛒 Floating Circular Cart Icon
                      GestureDetector(
                        onTap: () {
                          // Wire directly to Global Shop Provider
                          shopProvider.addToCart(product, selectedCurrency);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('${product.name} added to cart!'),
                              duration: const Duration(seconds: 1)));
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

// --- MINOR COMPONENTS ---

class SectionHeader extends StatelessWidget {
  final String title;
  final String rightLabel;
  final IconData? rightIcon;
  final Color? rightLabelColor;
  final VoidCallback onRightTap;
  final Widget? customTitleWidget;
  const SectionHeader(
      {super.key,
      required this.title,
      required this.rightLabel,
      this.rightIcon,
      this.rightLabelColor,
      required this.onRightTap,
      this.customTitleWidget});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          customTitleWidget ??
              Row(children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: textDark))
              ]),
          if (rightLabel.isNotEmpty)
            GestureDetector(
              onTap: onRightTap,
              child: Row(children: [
                if (rightIcon != null && title != 'Flash Sale')
                  Icon(rightIcon,
                      size: 16, color: rightLabelColor ?? brandBlue),
                if (rightIcon != null && title != 'Flash Sale')
                  const SizedBox(width: 4),
                Text(rightLabel,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: rightLabelColor ?? brandBlue)),
              ]),
            ),
        ],
      ),
    );
  }
}

class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key});
  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  Timer? _timer;
  final List<Map<String, String>> banners = [
    {
      'title': 'Ramadan Mega Sale\nUp to 50% Off',
      'image':
          'https://images.unsplash.com/photo-1607082348824-0a96f2a4b9da?auto=format&fit=crop&w=800&q=80',
      'cta': 'Shop Now'
    },
    {
      'title': 'Welcome New Sellers',
      'image':
          'https://images.unsplash.com/photo-1498049794561-7780e7231661?auto=format&fit=crop&w=800&q=80',
      'cta': 'Discover'
    },
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_currentPage < banners.length - 1) {
        _currentPage++;
      } else {
        _currentPage = 0;
      }
      if (_pageController.hasClients)
        _pageController.animateToPage(_currentPage,
            duration: const Duration(milliseconds: 350), curve: Curves.easeIn);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
        height: 160,
        child: PageView.builder(
            controller: _pageController,
            physics: const BouncingScrollPhysics(),
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemCount: banners.length,
            itemBuilder: (context, index) {
              final banner = banners[index];
              return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      image: DecorationImage(
                          image: NetworkImage(banner['image']!),
                          fit: BoxFit.cover)),
                  child: Container(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                              colors: [
                                Colors.black.withOpacity(0.6),
                                Colors.transparent
                              ],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight)),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(banner['title']!,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  height: 1.2)),
                          const SizedBox(height: 12),
                          ElevatedButton(
                              onPressed: () {},
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: brandBlue,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 10),
                                  elevation: 0),
                              child: Text(banner['cta']!,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold)))
                        ],
                      )));
            }));
  }
}

class TrustIndicators extends StatelessWidget {
  const TrustIndicators({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2))
            ]),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _buildTrustItem(Icons.security, 'Secure Pay'),
          _buildTrustItem(Icons.local_shipping_outlined, 'Fast Delivery'),
          _buildTrustItem(Icons.assignment_return_outlined, 'Easy Returns'),
          _buildTrustItem(Icons.support_agent, '24/7 Support')
        ]));
  }

  Widget _buildTrustItem(IconData icon, String label) {
    return Column(children: [
      Icon(icon, color: brandBlue, size: 28),
      const SizedBox(height: 8),
      Text(label,
          style: const TextStyle(
              fontSize: 10, color: textMuted, fontWeight: FontWeight.w600))
    ]);
  }
}
