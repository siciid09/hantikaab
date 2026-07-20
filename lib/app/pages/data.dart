// ignore_for_file: library_private_types_in_public_api, use_build_context_synchronously

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:carousel_slider/carousel_slider.dart';

// ============================================================================
// 1. MODELS (Database Schema Mapped to Dart)
// ============================================================================

class TelecomProvider {
  final String id;
  final String name;
  final String logoUrl;
  final String colorHex;
  final bool active;

  TelecomProvider({
    required this.id,
    required this.name,
    required this.logoUrl,
    required this.colorHex,
    required this.active,
  });

  factory TelecomProvider.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return TelecomProvider(
      id: doc.id,
      name: data['name'] ?? '',
      logoUrl: data['logoUrl'] ?? '',
      colorHex: data['colorHex'] ?? '#0955BA',
      active: data['active'] ?? true,
    );
  }
}

class BundleCategory {
  final String id;
  final String name;
  final bool active;
  final int order;

  BundleCategory(
      {required this.id,
      required this.name,
      required this.active,
      required this.order});

  factory BundleCategory.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return BundleCategory(
      id: doc.id,
      name: data['name'] ?? '',
      active: data['active'] ?? true,
      order: data['order'] ?? 0,
    );
  }
}

class DataBundle {
  final String id;
  final String providerId;
  final String categoryId;
  final String name;
  final double originalPrice;
  final double discountPrice;
  final String currency;
  final String dataMB;
  final String voiceMinutes;
  final String sms;
  final String duration;
  final String shortDesc;
  final bool popular;

  DataBundle({
    required this.id,
    required this.providerId,
    required this.categoryId,
    required this.name,
    required this.originalPrice,
    required this.discountPrice,
    required this.currency,
    required this.dataMB,
    required this.voiceMinutes,
    required this.sms,
    required this.duration,
    required this.shortDesc,
    required this.popular,
  });

  factory DataBundle.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    // 🔥 Safe number parser
    double asDouble(dynamic val) {
      if (val is double) return val;
      if (val is int) return val.toDouble();
      return 0.0;
    }

    return DataBundle(
      id: doc.id,
      providerId: data['providerId'] ?? '',
      categoryId: data['categoryId'] ?? '',
      name: data['name'] ?? 'Bundle',
      originalPrice: asDouble(data['pricing']?['originalPrice']),
      discountPrice: asDouble(data['pricing']?['discountPrice']),
      currency: data['pricing']?['currency'] ?? r'$',
      dataMB: data['features']?['dataMB'] ?? '0',
      voiceMinutes: data['features']?['voiceMinutes'] ?? '0',
      sms: data['features']?['sms'] ?? '0',
      duration:
          "${data['validity']?['duration'] ?? 1} ${data['validity']?['unit'] ?? 'Days'}",
      shortDesc: data['description']?['short'] ?? '',
      popular: data['popular'] ?? false,
    );
  }
}

class Promotion {
  final String id;
  final String title;
  final String message;
  final String targetProviderId;
  final String imageUrl;

  Promotion({
    required this.id,
    required this.title,
    required this.message,
    required this.targetProviderId,
    required this.imageUrl,
  });

  factory Promotion.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Promotion(
      id: doc.id,
      title: data['title'] ?? '',
      message: data['message'] ?? '',
      targetProviderId: data['targetProviderId'] ?? '',
      imageUrl: data['imageUrl'] ?? '',
    );
  }
}

class PaymentMethod {
  final String id;
  final String name;
  final String network;
  final String paymentNumber;
  final String ussdPrefix;
  final String ussdFormat;

  PaymentMethod({
    required this.id,
    required this.name,
    required this.network,
    required this.paymentNumber,
    required this.ussdPrefix,
    required this.ussdFormat,
  });

  factory PaymentMethod.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return PaymentMethod(
      id: doc.id,
      name: data['name'] ?? '',
      network: data['network'] ?? '',
      paymentNumber: data['paymentNumber'] ?? '',
      ussdPrefix: data['ussd']?['prefix'] ?? '',
      ussdFormat: data['ussd']?['format'] ?? '',
    );
  }
}

// ============================================================================
// 2. STATE MANAGEMENT (Provider / Controller)
// ============================================================================

class DataResellerController extends ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool isLoading = true;
  String? error;

  List<TelecomProvider> providers = [];
  List<BundleCategory> categories = [];
  List<DataBundle> allBundles = [];
  List<Promotion> promotions = [];
  List<PaymentMethod> paymentMethods = [];

  TelecomProvider? selectedProvider;
  BundleCategory? selectedCategory;

  Future<void> fetchAllData() async {
    try {
      isLoading = true;
      error = null;
      notifyListeners(); // 1. Shows Skeleton UI instantly!

      // 2. Fetch Core Data IN PARALLEL (Much faster!)
      // Removed the aggressive .timeout() that was causing the fake error
      final results = await Future.wait([
        _db.collection('providers').get(),
        _db.collection('bundle_categories').get(),
        _db.collection('bundles').get(),
      ]);

      final pSnap = results[0];
      final cSnap = results[1];
      final bSnap = results[2];

      providers = pSnap.docs
          .map((d) => TelecomProvider.fromFirestore(d))
          .where((p) => p.active)
          .toList();

      categories = cSnap.docs
          .map((d) => BundleCategory.fromFirestore(d))
          .where((c) => c.active)
          .toList();
      categories.sort((a, b) => a.order.compareTo(b.order));

      allBundles = bSnap.docs
          .map((d) {
            final data = d.data() as Map<String, dynamic>;
            bool active = data['availability']?['active'] ?? true;
            return active ? DataBundle.fromFirestore(d) : null;
          })
          .whereType<DataBundle>()
          .toList();

      // 3. Fetch Optional data in parallel
      try {
        final optionalResults = await Future.wait([
          _db.collection('promotions').get(),
          _db.collection('payment_methods').get(),
        ]);
        promotions = optionalResults[0]
            .docs
            .map((d) => Promotion.fromFirestore(d))
            .toList();
        paymentMethods = optionalResults[1]
            .docs
            .map((d) => PaymentMethod.fromFirestore(d))
            .toList();
      } catch (e) {
        debugPrint("Promos/Payments failed: $e");
      }

      if (providers.isNotEmpty) selectedProvider = providers.first;
      if (categories.isNotEmpty) selectedCategory = categories.first;

      // 4. Drop skeleton and show data!
      isLoading = false;
      notifyListeners();
    } catch (e) {
      debugPrint("FETCH ERROR: $e");
      isLoading = false;
      error = "Internet-kaaga ayaa aad u daciif ah. Fadlan isku day markale.";
      notifyListeners();
    }
  }

  void selectProvider(TelecomProvider provider) {
    selectedProvider = provider;
    notifyListeners();
  }

  void selectCategory(BundleCategory category) {
    selectedCategory = category;
    notifyListeners();
  }

  List<DataBundle> get filteredBundles {
    if (selectedProvider == null || selectedCategory == null) return [];
    return allBundles
        .where((b) =>
            b.providerId == selectedProvider!.id &&
            b.categoryId == selectedCategory!.id)
        .toList();
  }

  List<DataBundle> get popularBundles {
    if (selectedProvider == null) return [];
    return allBundles
        .where((b) => b.providerId == selectedProvider!.id && b.popular)
        .toList();
  }
}

// ============================================================================
// 3. MAIN UI PAGE
// ============================================================================

class DataResellerScreen extends StatefulWidget {
  const DataResellerScreen({super.key});

  @override
  _DataResellerScreenState createState() => _DataResellerScreenState();
}

class _DataResellerScreenState extends State<DataResellerScreen> {
  final DataResellerController _controller = DataResellerController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleStateChange);
    // 🔥 Run fetch after the screen is drawn
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.fetchAllData();
    });
  }

  void _handleStateChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121212) : const Color(0xFFF4F7FB);

    return Scaffold(
      backgroundColor: bgColor,
      body: _controller.isLoading
          ? const _GlobalSkeletonLoader()
          : _controller.error != null
              ? _buildErrorState()
              : CustomScrollView(
                  physics: const BouncingScrollPhysics(),
                  slivers: [
                    _buildModernHeader(),
                    if (_controller.promotions.isNotEmpty) _buildPromoSlider(),
                    if (_controller.promotions.isNotEmpty)
                      _buildGradientActiveBanner(),
                    _buildProviderSelector(),
                    if (_controller.popularBundles.isNotEmpty)
                      _buildPopularSection(),
                    _buildCategoryTabs(),
                    _buildBundlesList(),
                    const SliverToBoxAdapter(
                        child: SizedBox(height: 100)), // Bottom padding
                  ],
                ),
    );
  }

  // --- Header ---
  Widget _buildModernHeader() {
    return SliverAppBar(
      expandedHeight: 120.0,
      floating: true,
      pinned: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0955BA), Color(0xFF003073)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(30),
              bottomRight: Radius.circular(30),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        "Data & Voice",
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        "Stay connected anywhere",
                        style: GoogleFonts.poppins(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child:
                        const Icon(Ionicons.time_outline, color: Colors.white),
                  )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- Promo Slider ---
  Widget _buildPromoSlider() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 20.0, bottom: 10.0),
        child: CarouselSlider(
          options: CarouselOptions(
            height: 140,
            autoPlay: true,
            enlargeCenterPage: true,
            viewportFraction: 0.9,
            autoPlayInterval: const Duration(seconds: 4),
          ),
          items: _controller.promotions.map((promo) {
            return Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                image: promo.imageUrl.isNotEmpty
                    ? DecorationImage(
                        image: NetworkImage(promo.imageUrl), fit: BoxFit.cover)
                    : null,
                gradient: promo.imageUrl.isEmpty
                    ? const LinearGradient(
                        colors: [Color(0xFF8E2DE2), Color(0xFF4A00E0)])
                    : null,
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 5))
                ],
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [Colors.black.withOpacity(0.7), Colors.transparent],
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                  ),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      promo.title,
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold),
                    ),
                    Text(
                      promo.message,
                      style: GoogleFonts.poppins(
                          color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // --- Active Promotion Banner (Gradient) ---
  Widget _buildGradientActiveBanner() {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.teal.shade400, Colors.blue.shade600],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.teal.withOpacity(0.3),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
              child: const Icon(Ionicons.flash, color: Colors.white),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Double Data Weekend!",
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14)),
                  Text("Get 2x MBs on all Anfac Plus bundles.",
                      style: GoogleFonts.poppins(
                          color: Colors.white70, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Provider Selector (Rounded Logos) ---
  Widget _buildProviderSelector() {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20.0, top: 15.0, bottom: 10.0),
            child: Text("Select Provider",
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          SizedBox(
            height: 90,
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              itemCount: _controller.providers.length,
              itemBuilder: (context, index) {
                final provider = _controller.providers[index];
                final isSelected =
                    _controller.selectedProvider?.id == provider.id;
                Color baseColor =
                    Color(int.parse(provider.colorHex.replaceAll('#', '0xFF')));

                return GestureDetector(
                  onTap: () => _controller.selectProvider(provider),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 75,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? baseColor.withOpacity(0.1)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: isSelected ? baseColor : Colors.transparent,
                          width: 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          height: 45,
                          width: 45,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withOpacity(0.05),
                                  blurRadius: 10)
                            ],
                            image: provider.logoUrl.isNotEmpty
                                ? DecorationImage(
                                    image: NetworkImage(provider.logoUrl),
                                    fit: BoxFit.cover)
                                : null,
                          ),
                          child: provider.logoUrl.isEmpty
                              ? Center(
                                  child: Text(provider.name[0],
                                      style: TextStyle(
                                          color: baseColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 20)))
                              : null,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          provider.name,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w900, // 🔥 Always Bold
                            color: isSelected ? baseColor : Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- Category Tabs ---
  Widget _buildCategoryTabs() {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.only(top: 20, bottom: 10),
        height: 40,
        child: ListView.builder(
          physics: const BouncingScrollPhysics(),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          itemCount: _controller.categories.length,
          itemBuilder: (context, index) {
            final category = _controller.categories[index];
            final isSelected = _controller.selectedCategory?.id == category.id;

            return GestureDetector(
              onTap: () => _controller.selectCategory(category),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 5),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF0955BA) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                              color: const Color(0xFF0955BA).withOpacity(0.4),
                              blurRadius: 8,
                              offset: const Offset(0, 4))
                        ]
                      : [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.03),
                              blurRadius: 4)
                        ],
                  border: Border.all(
                      color: isSelected
                          ? Colors.transparent
                          : Colors.grey.shade200),
                ),
                child: Text(
                  category.name,
                  style: GoogleFonts.poppins(
                    color: isSelected ? Colors.white : Colors.black87,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- Popular Horizontal Section ---
  Widget _buildPopularSection() {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10),
            child: Text("Popular Services 🚀",
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          SizedBox(
            height: 140,
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              itemCount: _controller.popularBundles.length,
              itemBuilder: (context, index) {
                final bundle = _controller.popularBundles[index];
                return GestureDetector(
                  onTap: () => _showPaymentBottomSheet(context, bundle),
                  child: Container(
                    width: 220,
                    margin:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        Colors.orange.shade400,
                        Colors.deepOrange.shade600
                      ]),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.orange.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 5))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(10)),
                              child: Text(bundle.duration,
                                  style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold)),
                            ),
                            const Icon(Ionicons.flame,
                                color: Colors.white, size: 18),
                          ],
                        ),
                        Text(bundle.name,
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text("${bundle.currency}${bundle.discountPrice}",
                                style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            if (bundle.originalPrice > bundle.discountPrice)
                              Text("${bundle.currency}${bundle.originalPrice}",
                                  style: GoogleFonts.poppins(
                                      color: Colors.white54,
                                      fontSize: 12,
                                      decoration: TextDecoration.lineThrough)),
                          ],
                        )
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- Bundles Vertical List ---
  Widget _buildBundlesList() {
    final bundles = _controller.filteredBundles;
    if (bundles.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40.0),
          child: Center(
            child: Column(
              children: [
                Icon(Ionicons.folder_open_outline,
                    size: 60, color: Colors.grey.shade400),
                const SizedBox(height: 15),
                Text("No bundles available here.",
                    style:
                        GoogleFonts.poppins(color: Colors.grey, fontSize: 14)),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final bundle = bundles[index];
            return _ExpandableBundleCard(
                bundle: bundle,
                onBuy: () => _showPaymentBottomSheet(context, bundle));
          },
          childCount: bundles.length,
        ),
      ),
    );
  }

  // --- Error State ---
  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Ionicons.cloud_offline_outline,
                size: 70, color: Colors.blueGrey),
            const SizedBox(height: 20),
            Text(_controller.error!,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    color: Colors.blueGrey.shade700,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 30),
            SizedBox(
              width: 180,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: () => _controller.fetchAllData(),
                icon:
                    const Icon(Ionicons.refresh, color: Colors.white, size: 20),
                label: const Text("Iska hubi",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0955BA),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15))),
              ),
            )
          ],
        ),
      ),
    );
  }

  // ============================================================================
  // 4. PAYMENT BOTTOM SHEET & CHECKOUT LOGIC
  // ============================================================================

  void _showPaymentBottomSheet(BuildContext context, DataBundle bundle) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CheckoutSheet(
        bundle: bundle,
        providerName: _controller.selectedProvider?.name ?? '',
        paymentMethods: _controller.paymentMethods,
      ),
    );
  }
}

// ============================================================================
// 5. REUSABLE CUSTOM WIDGETS
// ============================================================================

/// The Super Modern Expandable Bundle Card
class _ExpandableBundleCard extends StatefulWidget {
  final DataBundle bundle;
  final VoidCallback onBuy;

  const _ExpandableBundleCard({required this.bundle, required this.onBuy});

  @override
  __ExpandableBundleCardState createState() => __ExpandableBundleCardState();
}

class __ExpandableBundleCardState extends State<_ExpandableBundleCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final b = widget.bundle;
    double discountPercentage = 0;
    if (b.originalPrice > b.discountPrice && b.originalPrice > 0) {
      discountPercentage =
          ((b.originalPrice - b.discountPrice) / b.originalPrice) * 100;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
        border: Border.all(
            color: _isExpanded
                ? const Color(0xFF0955BA).withOpacity(0.5)
                : Colors.transparent,
            width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.all(18.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Row: Title and Discount Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          b.name,
                          style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87),
                        ),
                      ),
                      if (discountPercentage > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(8)),
                          child: Text("${discountPercentage.toInt()}% OFF",
                              style: GoogleFonts.poppins(
                                  color: Colors.green.shade800,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Middle Row: Price and Expand Icon
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                              "${b.currency}${b.discountPrice.toStringAsFixed(2)}",
                              style: GoogleFonts.poppins(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFF0955BA))),
                          const SizedBox(width: 8),
                          if (b.originalPrice > b.discountPrice)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4.0),
                              child: Text(
                                  "${b.currency}${b.originalPrice.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      decoration: TextDecoration.lineThrough,
                                      color: Colors.grey)),
                            ),
                        ],
                      ),
                      Icon(
                          _isExpanded
                              ? Ionicons.chevron_up
                              : Ionicons.chevron_down,
                          color: Colors.grey,
                          size: 20),
                    ],
                  ),

                  // Bottom Row: Quick Tags (Data, Validity)
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      _buildTag(
                          Ionicons.time_outline, b.duration, Colors.orange),
                      const SizedBox(width: 10),
                      if (b.dataMB != '0')
                        _buildTag(
                            Ionicons.globe_outline, b.dataMB, Colors.blue),
                    ],
                  ),

                  // Expanded Area (Super Info Dropdown)
                  AnimatedCrossFade(
                    firstChild:
                        const SizedBox(height: 0, width: double.infinity),
                    secondChild: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12.0),
                          child: Divider(height: 1),
                        ),
                        Text(b.shortDesc,
                            style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                                height: 1.5)),
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            if (b.voiceMinutes != '0')
                              _buildFeatureStat(Ionicons.call,
                                  "${b.voiceMinutes} Mins", "Voice"),
                            if (b.sms != '0')
                              _buildFeatureStat(Ionicons.mail, b.sms, "SMS"),
                            if (b.dataMB != '0')
                              _buildFeatureStat(
                                  Ionicons.cloud_download, b.dataMB, "Data"),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: widget.onBuy,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0955BA),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15)),
                              elevation: 0,
                            ),
                            child: Text("Buy Now",
                                style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15)),
                          ),
                        )
                      ],
                    ),
                    crossFadeState: _isExpanded
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    duration: const Duration(milliseconds: 300),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTag(IconData icon, String text, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: color.shade50, borderRadius: BorderRadius.circular(6)),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color.shade700),
          const SizedBox(width: 4),
          Text(text,
              style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color.shade800)),
        ],
      ),
    );
  }

  Widget _buildFeatureStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: Colors.grey.shade100, shape: BoxShape.circle),
          child: Icon(icon, color: const Color(0xFF0955BA), size: 20),
        ),
        const SizedBox(height: 6),
        Text(value,
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.black87)),
        Text(label,
            style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey)),
      ],
    );
  }
}

/// Checkout Bottom Sheet Form
class _CheckoutSheet extends StatefulWidget {
  final DataBundle bundle;
  final String providerName;
  final List<PaymentMethod> paymentMethods;

  const _CheckoutSheet(
      {required this.bundle,
      required this.providerName,
      required this.paymentMethods});

  @override
  __CheckoutSheetState createState() => __CheckoutSheetState();
}

class __CheckoutSheetState extends State<_CheckoutSheet> {
  PaymentMethod? _selectedMethod;
  final TextEditingController _senderController = TextEditingController();
  final TextEditingController _receiverController = TextEditingController();
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    if (widget.paymentMethods.isNotEmpty) {
      _selectedMethod = widget.paymentMethods.first;
    }
  }

  Future<void> _processOrder() async {
    if (_senderController.text.length < 9 ||
        _receiverController.text.length < 9) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Fadlan geli nambar sax ah (e.g. 63XXXXXXX)"),
          backgroundColor: Colors.red));
      return;
    }
    if (_selectedMethod == null) return;

    setState(() => _isProcessing = true);

    try {
      // 1. Create Order in Database
      final orderData = {
        'status': 'pending',
        'providerId': widget.bundle.providerId,
        'bundleId': widget.bundle.id,
        'bundleName': widget.bundle.name,
        'amount': widget.bundle.discountPrice,
        'currency': widget.bundle.currency,
        'senderPhone': "252${_senderController.text.trim()}",
        'receiverPhone': "252${_receiverController.text.trim()}",
        'paymentMethod': _selectedMethod!.name,
        'paymentNumber': _selectedMethod!.paymentNumber,
        'createdAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('orders').add(orderData);

      // 2. Generate USSD String
      // Example format: *712*633227084*0.22#
      String ussdCode =
          "${_selectedMethod!.ussdPrefix}*${_selectedMethod!.paymentNumber}*${widget.bundle.discountPrice}#";
      // Safely encode the '#' for the dialer
      String encodedUssd = Uri.encodeComponent(ussdCode);
      Uri dialUri = Uri.parse("tel:$encodedUssd");

      // 3. Launch Dialer
      if (await canLaunchUrl(dialUri)) {
        await launchUrl(dialUri);
      } else {
        throw "Could not launch USSD dialer";
      }

      Navigator.pop(context); // Close sheet
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Order Created! Complete payment on your phone."),
          backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: const EdgeInsets.only(top: kToolbarHeight),
      padding: EdgeInsets.fromLTRB(24, 24, 24, bottomInset + 24),
      decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
                child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 20),
            Text("Complete Purchase",
                style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black)),
            const SizedBox(height: 15),

            // Summary Box
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.blue.shade100)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.providerName,
                          style: GoogleFonts.poppins(
                              color: Colors.blue.shade800,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                      Text(widget.bundle.name,
                          style: GoogleFonts.poppins(
                              color: Colors.black87,
                              fontSize: 16,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                  Text(
                      "${widget.bundle.currency}${widget.bundle.discountPrice}",
                      style: GoogleFonts.poppins(
                          color: Colors.blue.shade800,
                          fontSize: 20,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            const SizedBox(height: 25),

            // Select Payment Method
            Text("Payment Method",
                style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: widget.paymentMethods.map((pm) {
                bool isSel = _selectedMethod?.id == pm.id;
                return ChoiceChip(
                  label: Text(pm.name),
                  selected: isSel,
                  onSelected: (val) => setState(() => _selectedMethod = pm),
                  selectedColor: const Color(0xFF0955BA),
                  labelStyle: GoogleFonts.poppins(
                      color: isSel ? Colors.white : Colors.black87,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal),
                  backgroundColor: Colors.grey.shade100,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Colors.transparent)),
                );
              }).toList(),
            ),
            const SizedBox(height: 25),

            // Form Fields
            _buildPhoneField("Sender Phone (Laga bixinayo)", _senderController,
                Ionicons.wallet_outline),
            const SizedBox(height: 15),
            _buildPhoneField("Receiver Phone (Loo shubayo)",
                _receiverController, Ionicons.phone_portrait_outline),

            const SizedBox(height: 35),

            // Checkout Button
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _isProcessing ? null : _processOrder,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0955BA),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  elevation: 5,
                  shadowColor: const Color(0xFF0955BA).withOpacity(0.4),
                ),
                child: _isProcessing
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text("Process Payment",
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneField(
      String label, TextEditingController controller, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: Colors.grey),
            prefixText: "252 ",
            prefixStyle: GoogleFonts.poppins(
                color: Colors.black87,
                fontSize: 15,
                fontWeight: FontWeight.w600),
            hintText: "63XXXXXXX",
            hintStyle: GoogleFonts.poppins(color: Colors.grey.shade400),
            filled: true,
            fillColor: Colors.grey.shade50,
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: Color(0xFF0955BA), width: 1.5)),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 6. GLOBAL LOADING SKELETON
// ============================================================================

class _GlobalSkeletonLoader extends StatelessWidget {
  const _GlobalSkeletonLoader();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _skel(height: 100, width: double.infinity, radius: 20),
            const SizedBox(height: 30),
            _skel(height: 140, width: double.infinity, radius: 20),
            const SizedBox(height: 30),
            _skel(height: 20, width: 150),
            const SizedBox(height: 15),
            Row(children: [
              _skel(height: 60, width: 60, radius: 30),
              const SizedBox(width: 15),
              _skel(height: 60, width: 60, radius: 30),
              const SizedBox(width: 15),
              _skel(height: 60, width: 60, radius: 30),
            ]),
            const SizedBox(height: 40),
            _skel(height: 120, width: double.infinity, radius: 20),
            const SizedBox(height: 15),
            _skel(height: 120, width: double.infinity, radius: 20),
          ],
        ),
      ),
    );
  }

  Widget _skel(
      {required double height, required double width, double radius = 8}) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(radius)),
    );
  }
}
