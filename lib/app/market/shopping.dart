import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';

// ============================================================================
// 🎨 1. DESIGN SYSTEM (SUPER MODERN BLUE)
// ============================================================================
class HKColors {
  static const Color primary = Color(0xFF0052FF); // Hantikaab Cobalt Blue
  static const Color primaryDark = Color(0xFF0038B0);
  static const Color bg = Color(0xFFF8FAFC);
  static const Color surface = Colors.white;
  static const Color textMain = Color(0xFF020617);
  static const Color textSub = Color(0xFF64748B);
  static const Color urgentRed = Color(0xFFEF4444);
  static const Color successGreen = Color(0xFF10B981);
  static const Color border = Color(0xFFE2E8F0);
}

class HKTheme {
  static const double radius = 28.0;
  static const double radiusLg = 32.0;

  static List<BoxShadow> softShadow = [
    BoxShadow(
        color: Colors.black.withOpacity(0.04),
        blurRadius: 24,
        offset: const Offset(0, 12))
  ];

  static List<BoxShadow> glassShadow = [
    BoxShadow(
        color: HKColors.primary.withOpacity(0.15),
        blurRadius: 30,
        offset: const Offset(0, 15))
  ];

  static TextStyle h1 = GoogleFonts.inter(
      fontSize: 32,
      fontWeight: FontWeight.w900,
      color: HKColors.textMain,
      letterSpacing: -1);
  static TextStyle h2 = GoogleFonts.inter(
      fontSize: 24,
      fontWeight: FontWeight.w900,
      color: HKColors.textMain,
      letterSpacing: -0.5);
  static TextStyle body = GoogleFonts.inter(
      fontSize: 15,
      color: HKColors.textSub,
      height: 1.5,
      fontWeight: FontWeight.w500);
}

// ============================================================================
// 📦 2. MODELS & REAL FIREBASE STATE MANAGEMENT
// ============================================================================
class Product {
  final String id,
      name,
      storeId,
      storeName,
      storePhone,
      category,
      imageUrl,
      description;
  final double price, oldPrice;
  final bool isVerified;
  final Timestamp createdAt;

  Product(
      {required this.id,
      required this.name,
      required this.storeId,
      required this.storeName,
      required this.storePhone,
      required this.category,
      required this.imageUrl,
      required this.description,
      required this.price,
      required this.oldPrice,
      required this.isVerified,
      required this.createdAt});

  factory Product.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return Product(
      id: doc.id,
      name: data['name'] ?? 'Unknown Product',
      storeId: data['storeId'] ?? '',
      storeName: data['storeName'] ?? 'Hantikaab Store',
      storePhone: data['storePhone'] ?? '252653227084', // Fallback to master
      category: data['category'] ?? 'General',
      imageUrl: data['imageUrl'] ?? 'https://via.placeholder.com/400',
      description: data['description'] ?? 'No description provided.',
      price: (data['salePrices']?['SOS'] ?? data['price'] ?? 0).toDouble(),
      oldPrice: (data['oldPrice'] ?? 0).toDouble(),
      isVerified: data['isVerified'] ?? true,
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

class CartItem {
  final Product product;
  int quantity;
  CartItem({required this.product, this.quantity = 1});
}

// 🧠 THE BRAIN: Manages Auth & Cart State globally
class HKState extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? currentUser;
  String userRole = 'guest'; // 'guest', 'customer', 'admin'
  String userName = '';
  String userPhone = '';

  List<Product> wishlist = [];
  List<CartItem> cart = [];

  HKState() {
    _initAuth();
  }

  Future<void> _initAuth() async {
    _auth.authStateChanges().listen((User? user) async {
      currentUser = user;
      if (user != null) {
        DocumentSnapshot userDoc =
            await _db.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          Map data = userDoc.data() as Map<String, dynamic>;
          userRole = data['role'] ?? 'customer';
          userName = data['name'] ?? '';
          userPhone = data['phone'] ?? '';
        }
      } else {
        userRole = 'guest';
      }
      notifyListeners();
    });
  }

  // LAZY SIGNUP: Anonymous Auth converted to Customer profile
  Future<void> lazySignup(String name, String phone, String email) async {
    try {
      UserCredential uc = await _auth.signInAnonymously();
      await _db.collection('users').doc(uc.user!.uid).set({
        'name': name,
        'phone': phone,
        'email': email,
        'role': 'customer',
        'createdAt': FieldValue.serverTimestamp(),
      });
      HapticFeedback.heavyImpact();
    } catch (e) {
      debugPrint("Lazy Signup Error: $e");
    }
  }

  void addToCart(Product p, [int qty = 1]) {
    var existing = cart.where((item) => item.product.id == p.id);
    if (existing.isNotEmpty) {
      existing.first.quantity += qty;
    } else {
      cart.add(CartItem(product: p, quantity: qty));
    }
    HapticFeedback.mediumImpact();
    notifyListeners();
  }

  void updateCartQty(String productId, int delta) {
    var item = cart.firstWhere((i) => i.product.id == productId);
    item.quantity += delta;
    if (item.quantity <= 0) cart.remove(item);
    HapticFeedback.lightImpact();
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  void toggleWishlist(Product p) {
    if (wishlist.any((item) => item.id == p.id)) {
      wishlist.removeWhere((item) => item.id == p.id);
    } else {
      wishlist.add(p);
    }
    HapticFeedback.lightImpact();
    notifyListeners();
  }

  bool isFav(String id) => wishlist.any((item) => item.id == id);

  int get cartCount => cart.fold(0, (sum, item) => sum + item.quantity);
  double get cartSubtotal =>
      cart.fold(0, (sum, item) => sum + (item.product.price * item.quantity));
}

final hkState = HKState(); // Global Singleton

// ============================================================================
// 🏗️ 3. THE MASTER SHELL (lib/app/screens/maincont.dart)
// ============================================================================
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // await Firebase.initializeApp(); // Ensure Firebase is initialized in your real app
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: HKMainShell(),
  ));
}

class HKMainShell extends StatefulWidget {
  const HKMainShell({super.key});
  @override
  State<HKMainShell> createState() => _HKMainShellState();
}

class _HKMainShellState extends State<HKMainShell>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  late AnimationController _navAnimController;

  final List<Widget> _pages = [
    const ShoppingHub(), // 0. Market
    const WishlistView(), // 1. Favorites
    const CartView(), // 2. Cart
    const ChatCenter(), // 3. Support
    const ProfileView(), // 4. Profile & SaaS Marketing
  ];

  @override
  void initState() {
    super.initState();
    _navAnimController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300))
      ..forward();
    hkState.addListener(_updateView);
  }

  @override
  void dispose() {
    hkState.removeListener(_updateView);
    _navAnimController.dispose();
    super.dispose();
  }

  void _updateView() => setState(() {});

  void switchTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HKColors.bg,
      extendBody: true, // Crucial for floating nav over content
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: _buildGlassNavBar(),
    );
  }

  Widget _buildGlassNavBar() {
    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
          .animate(CurvedAnimation(
              parent: _navAnimController, curve: Curves.easeOutCubic)),
      child: Container(
        margin: const EdgeInsets.only(left: 24, right: 24, bottom: 32),
        height: 75,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(HKTheme.radiusLg),
            boxShadow: HKTheme.glassShadow),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(HKTheme.radiusLg),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.85),
                  border: Border.all(
                      color: Colors.white.withOpacity(0.5), width: 1.5)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _navItem(Icons.home_filled, Icons.home_outlined, 0),
                  _navItem(
                      Icons.favorite_rounded, Icons.favorite_border_rounded, 1),
                  _navItem(Icons.shopping_bag_rounded,
                      Icons.shopping_bag_outlined, 2,
                      isCart: true),
                  _navItem(Icons.chat_bubble_rounded,
                      Icons.chat_bubble_outline_rounded, 3),
                  _navItem(
                      Icons.person_rounded, Icons.person_outline_rounded, 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData active, IconData inactive, int index,
      {bool isCart = false}) {
    bool isSelected = _currentIndex == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        switchTab(index);
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 60,
        height: 75,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              width: isSelected ? 50 : 0,
              height: isSelected ? 50 : 0,
              decoration: BoxDecoration(
                  color: isSelected
                      ? HKColors.primary.withOpacity(0.1)
                      : Colors.transparent,
                  shape: BoxShape.circle),
            ),
            Icon(isSelected ? active : inactive,
                color: isSelected ? HKColors.primary : HKColors.textSub,
                size: isSelected ? 28 : 24),
            if (isCart && hkState.cartCount > 0)
              Positioned(
                top: 15,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                      color: HKColors.urgentRed,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2)),
                  child: Text("${hkState.cartCount}",
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          height: 1)),
                ),
              )
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 🛍️ 4. THE BLUE BENTO HUB (lib/app/market/shopping.dart)
// ============================================================================
class ShoppingHub extends StatelessWidget {
  const ShoppingHub({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        _buildBentoHeader(),
        SliverToBoxAdapter(child: _buildDiscoverySections()),
        _buildProductFeed(),
        const SliverToBoxAdapter(
            child: SizedBox(height: 120)), // Space for bottom nav
      ],
    );
  }

  Widget _buildBentoHeader() {
    return SliverAppBar(
      expandedHeight: 220,
      collapsedHeight: 100,
      pinned: true,
      elevation: 0,
      backgroundColor: HKColors.bg,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: HKColors.primary,
              borderRadius: BorderRadius.circular(HKTheme.radius),
              gradient: const LinearGradient(
                  colors: [HKColors.primary, HKColors.primaryDark],
                  begin: Alignment.topLeft)),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(50)),
                        child: Row(children: const [
                          Text("🇸🇴 Somalia",
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          SizedBox(width: 8),
                          Text("SOS",
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 12))
                        ]),
                      ),
                      const CircleAvatar(
                          backgroundColor: Colors.white24,
                          child: Icon(Icons.notifications_active,
                              color: Colors.white, size: 20)),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    height: 55,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20)),
                    child: TextField(
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        prefixIcon:
                            const Icon(Icons.search, color: HKColors.primary),
                        suffixIcon:
                            const Icon(Icons.tune, color: HKColors.textSub),
                        hintText: "Search market...",
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoverySections() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle("#SpecialForYou"),
        _autoScrollBanners(),
        _sectionTitle("Smart Categories"),
        _buildFirebaseCategories(),
        _sectionTitle("Flash Sale"),
        _flashSaleRow(),
        Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: Text("Explore Everything", style: HKTheme.h2)),
      ],
    );
  }

  Widget _sectionTitle(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Text(title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)));

  Widget _autoScrollBanners() {
    return SizedBox(
      height: 180,
      child: PageView(
        children: [
          _bannerItem("Ramadan Mega Sales", "Up to 50% Off", HKColors.primary,
              "https://images.unsplash.com/photo-1557821552-17105176677c?q=80&w=2000"),
          _bannerItem(
              "Trusted Logistics",
              "Fast Delivery globally",
              HKColors.urgentRed,
              "https://images.unsplash.com/photo-1586528116311-ad8ed7c83a7f?q=80&w=2000"),
        ],
      ),
    );
  }

  Widget _bannerItem(String title, String sub, Color col, String img) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
          color: col,
          borderRadius: BorderRadius.circular(HKTheme.radius),
          image: DecorationImage(
              image: NetworkImage(img), fit: BoxFit.cover, opacity: 0.4)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(8)),
                child: const Text("LIMITED TIME",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold))),
            const Spacer(),
            Text(title,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900)),
            Text(sub,
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  // 🔴 REAL FIREBASE LOGIC: DENSITY DRIVEN CATEGORIES
  Widget _buildFirebaseCategories() {
    return SizedBox(
      height: 120,
      child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('categories')
            .orderBy('productCount', descending: true)
            .limit(10)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());

          // MOCK DATA FALLBACK (If Firebase is empty)
          var cats = snapshot.hasData && snapshot.data!.docs.isNotEmpty
              ? snapshot.data!.docs
                  .map((d) => d.data() as Map<String, dynamic>)
                  .toList()
              : [
                  {"name": "Electronics", "count": 120},
                  {"name": "Fashion", "count": 85},
                  {"name": "Home", "count": 40}
                ];

          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cats.length,
            itemBuilder: (c, i) {
              var data = cats[i];
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    Container(
                      height: 75,
                      width: 75,
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: HKTheme.softShadow),
                      child: const Icon(Icons.category,
                          color: HKColors.primary, size: 30),
                    ),
                    const SizedBox(height: 8),
                    Text(data['name'],
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _flashSaleRow() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: HKColors.urgentRed.withOpacity(0.2))),
      child: Row(
        children: const [
          Icon(Icons.timer, color: HKColors.urgentRed),
          SizedBox(width: 10),
          Text("04 : 12 : 56",
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: HKColors.urgentRed)),
          Spacer(),
          Icon(Icons.arrow_forward_ios, size: 14, color: HKColors.textSub),
        ],
      ),
    );
  }

  // 🔴 REAL FIREBASE LOGIC: PRODUCT FEED
  Widget _buildProductFeed() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('products')
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const SliverToBoxAdapter(
              child: Center(child: CircularProgressIndicator()));

        List<Product> products = [];
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          products = snapshot.data!.docs
              .map((doc) => Product.fromFirestore(doc))
              .toList();
        } else {
          // MOCK FALLBACK TO PREVENT EMPTY SCREEN DURING TESTING
          products = [
            Product(
                id: "1",
                name: "Premium Leather Bag",
                storeId: "s1",
                storeName: "Al-Ikhlas",
                storePhone: "252631234567",
                category: "Fashion",
                imageUrl:
                    "https://images.unsplash.com/photo-1590874103328-eac38a683ce7?q=80&w=800",
                description: "High quality leather bag.",
                price: 120.0,
                oldPrice: 150.0,
                isVerified: true,
                createdAt: Timestamp.now()),
            Product(
                id: "2",
                name: "Smart Watch Pro",
                storeId: "s2",
                storeName: "Tech Hub",
                storePhone: "252653227084",
                category: "Electronics",
                imageUrl:
                    "https://images.unsplash.com/photo-1546868871-7041f2a55e12?q=80&w=800",
                description: "Latest smartwatch.",
                price: 85.0,
                oldPrice: 100.0,
                isVerified: true,
                createdAt: Timestamp.now()),
          ];
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 0.68),
            delegate: SliverChildBuilderDelegate(
                (c, i) => _ProductCard(product: products[i]),
                childCount: products.length),
          ),
        );
      },
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  const _ProductCard({required this.product});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (c) => ProductDeepDive(product: product))),
      child: AnimatedBuilder(
          animation: hkState,
          builder: (context, child) {
            bool isFav = hkState.isFav(product.id);
            return Container(
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: HKTheme.softShadow),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          margin: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              color: HKColors.bg),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: CachedNetworkImage(
                                  imageUrl: product.imageUrl,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                  placeholder: (context, url) => const Center(
                                      child: CircularProgressIndicator()))),
                        ),
                        Positioned(
                          top: 16,
                          right: 16,
                          child: GestureDetector(
                            onTap: () => hkState.toggleWishlist(product),
                            child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle),
                                child: Icon(
                                    isFav
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: isFav
                                        ? HKColors.urgentRed
                                        : HKColors.textSub,
                                    size: 16)),
                          ),
                        ),
                        if (product.isVerified)
                          const Positioned(
                              top: 16,
                              left: 16,
                              child: Icon(Icons.verified,
                                  color: HKColors.primary, size: 18)),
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
                                color: HKColors.primary,
                                letterSpacing: 0.5)),
                        const SizedBox(height: 4),
                        Text(product.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: HKColors.textMain),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (product.oldPrice > product.price)
                                  Text("\$${product.oldPrice}",
                                      style: const TextStyle(
                                          fontSize: 10,
                                          decoration:
                                              TextDecoration.lineThrough,
                                          color: HKColors.textSub)),
                                Text("\$${product.price}",
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 18,
                                        color: HKColors.textMain)),
                              ],
                            ),
                            GestureDetector(
                              onTap: () => hkState.addToCart(product),
                              child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                      color: HKColors.bg,
                                      borderRadius: BorderRadius.circular(12)),
                                  child: const Icon(Icons.add,
                                      size: 20, color: HKColors.primary)),
                            ),
                          ],
                        )
                      ],
                    ),
                  )
                ],
              ),
            );
          }),
    );
  }
}

// ============================================================================
// 💎 5. PRODUCT DEEP DIVE (lib/app/market/product_view.dart)
// ============================================================================
class ProductDeepDive extends StatefulWidget {
  final Product product;
  const ProductDeepDive({super.key, required this.product});

  @override
  State<ProductDeepDive> createState() => _ProductDeepDiveState();
}

class _ProductDeepDiveState extends State<ProductDeepDive> {
  int qty = 1;

  @override
  Widget build(BuildContext context) {
    bool isAdmin = hkState.userRole == 'admin'; // Role Aware

    return Scaffold(
      backgroundColor: HKColors.bg,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildParallaxGallery(),
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: const BoxDecoration(
                      color: HKColors.surface,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(32))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeaderInfo(),
                      const SizedBox(height: 24),
                      _buildStoreTrustBox(),
                      const SizedBox(height: 32),
                      const Text("Description",
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 12),
                      Text(widget.product.description, style: HKTheme.body),
                      const SizedBox(height: 150), // Buffer for Sticky Bar
                    ],
                  ),
                ),
              ),
            ],
          ),
          _buildStickyActionBar(isAdmin),
        ],
      ),
    );
  }

  Widget _buildParallaxGallery() {
    return SliverAppBar(
      expandedHeight: MediaQuery.of(context).size.height * 0.55,
      pinned: true,
      stretch: true,
      backgroundColor: HKColors.primary,
      leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: ClipRRect(
                  child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                          decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              shape: BoxShape.circle),
                          child: const Icon(Icons.arrow_back_ios_new,
                              color: Colors.white, size: 20)))))),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Hero(
            tag: widget.product.id,
            child: CachedNetworkImage(
                imageUrl: widget.product.imageUrl, fit: BoxFit.cover)),
      ),
    );
  }

  Widget _buildHeaderInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
                color: HKColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8)),
            child: const Text("NEW ARRIVAL",
                style: TextStyle(
                    color: HKColors.primary,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5))),
        const SizedBox(height: 16),
        Text(widget.product.name, style: HKTheme.h1),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text("\$${widget.product.price}",
                style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: HKColors.primary)),
            const SizedBox(width: 12),
            if (widget.product.oldPrice > widget.product.price)
              Text("\$${widget.product.oldPrice}",
                  style: const TextStyle(
                      fontSize: 18,
                      color: HKColors.textSub,
                      decoration: TextDecoration.lineThrough)),
            const Spacer(),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: HKColors.successGreen.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: const Text("In Stock",
                    style: TextStyle(
                        color: HKColors.successGreen,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)))
          ],
        ),
      ],
    );
  }

  Widget _buildStoreTrustBox() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: HKColors.bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.black.withOpacity(0.03))),
      child: Row(
        children: [
          CircleAvatar(
              radius: 25,
              backgroundColor: HKColors.primary,
              child: Text(widget.product.storeName[0],
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold))),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(widget.product.storeName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 16)),
                  if (widget.product.isVerified)
                    const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(Icons.verified,
                            color: HKColors.primary, size: 16))
                ]),
                const Text("Verified Merchant",
                    style: TextStyle(color: HKColors.textSub, fontSize: 13)),
              ],
            ),
          ),
          Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: const Icon(Icons.chat_bubble_outline,
                  color: HKColors.primary, size: 20)),
        ],
      ),
    );
  }

  Widget _buildStickyActionBar(bool isAdmin) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        height: 110,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(40)),
            boxShadow: HKTheme.glassShadow),
        child: Row(
          children: [
            if (!isAdmin) ...[
              // QTY Selector
              Container(
                decoration: BoxDecoration(
                    color: HKColors.bg,
                    borderRadius: BorderRadius.circular(20)),
                child: Row(
                  children: [
                    IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: () =>
                            setState(() => qty > 1 ? qty-- : null)),
                    Text("$qty",
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setState(() => qty++)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    hkState.addToCart(widget.product, qty);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text("Added to Cart"),
                        backgroundColor: HKColors.successGreen));
                    Navigator.pop(context); // Go back to shop
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: HKColors.primary,
                      minimumSize: const Size(0, 70),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20))),
                  child: const Text("Add to Cart",
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Colors.white)),
                ),
              ),
            ] else ...[
              Expanded(
                  child: ElevatedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.edit_note, color: Colors.white),
                      label: const Text("Edit Stock",
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: HKColors.primary,
                          minimumSize: const Size(0, 70),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20))))),
            ]
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 💳 6. CART & CHECKOUT ENGINE
// ============================================================================
class CartView extends StatelessWidget {
  const CartView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HKColors.bg,
      appBar: AppBar(
          backgroundColor: HKColors.bg,
          elevation: 0,
          title: Text("Your Cart", style: HKTheme.h1.copyWith(fontSize: 24))),
      body: hkState.cart.isEmpty ? _buildEmpty() : _buildList(context),
    );
  }

  Widget _buildEmpty() => Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.shopping_cart_outlined,
            size: 80, color: HKColors.textSub.withOpacity(0.3)),
        const SizedBox(height: 20),
        const Text("Your cart is empty",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))
      ]));

  Widget _buildList(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
            itemCount: hkState.cart.length,
            itemBuilder: (c, i) {
              var item = hkState.cart[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: HKTheme.softShadow),
                child: Row(children: [
                  Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          image: DecorationImage(
                              image: CachedNetworkImageProvider(
                                  item.product.imageUrl),
                              fit: BoxFit.cover))),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(item.product.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16),
                            maxLines: 1),
                        Text("\$${item.product.price}",
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: HKColors.primary,
                                fontSize: 16))
                      ])),
                  Container(
                    decoration: BoxDecoration(
                        color: HKColors.bg,
                        borderRadius: BorderRadius.circular(16)),
                    child: Column(children: [
                      GestureDetector(
                          onTap: () =>
                              hkState.updateCartQty(item.product.id, 1),
                          child: const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: Icon(Icons.add, size: 16))),
                      Text("${item.quantity}",
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      GestureDetector(
                          onTap: () =>
                              hkState.updateCartQty(item.product.id, -1),
                          child: const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: Icon(Icons.remove, size: 16))),
                    ]),
                  )
                ]),
              );
            },
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 110),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(40)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 20,
                    offset: const Offset(0, -10))
              ]),
          child: Column(
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text("Total",
                    style: TextStyle(
                        fontSize: 18,
                        color: HKColors.textSub,
                        fontWeight: FontWeight.bold)),
                Text("\$${hkState.cartSubtotal.toStringAsFixed(2)}",
                    style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: HKColors.primary))
              ]),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (c) => const CheckoutView())),
                style: ElevatedButton.styleFrom(
                    backgroundColor: HKColors.textMain,
                    minimumSize: const Size(double.infinity, 65),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20))),
                child: const Text("Proceed to Checkout",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              )
            ],
          ),
        )
      ],
    );
  }
}

class CheckoutView extends StatefulWidget {
  const CheckoutView({super.key});
  @override
  State<CheckoutView> createState() => _CheckoutViewState();
}

class _CheckoutViewState extends State<CheckoutView> {
  bool _isProcessing = false;
  String tAddress = "";

  void _processCheckout() async {
    if (hkState.userRole == 'guest') {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please sign up in Profile first!")));
      return;
    }
    if (tAddress.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please enter delivery address.")));
      return;
    }

    setState(() => _isProcessing = true);

    try {
      // LOGIC: SINGLE VS MULTI-STORE
      Set stores = hkState.cart.map((e) => e.product.storeId).toSet();
      bool isMultiStore = stores.length > 1;

      // Determine Phone Number
      String targetPhone =
          isMultiStore ? "252653227084" : hkState.cart.first.product.storePhone;

      // 1. SAVE TO FIRESTORE
      String orderId =
          "ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}";
      await FirebaseFirestore.instance.collection('orders').add({
        'orderId': orderId,
        'userId': hkState.currentUser!.uid,
        'customerName': hkState.userName,
        'customerPhone': hkState.userPhone,
        'address': tAddress,
        'total': hkState.cartSubtotal,
        'items': hkState.cart
            .map((i) => {
                  'id': i.product.id,
                  'name': i.product.name,
                  'qty': i.quantity,
                  'price': i.product.price,
                  'storeId': i.product.storeId
                })
            .toList(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. WHATSAPP HANDOFF
      StringBuffer sb = StringBuffer();
      sb.writeln("👋 *New Hantikaab Order: $orderId*");
      sb.writeln("👤 *Name:* ${hkState.userName}\n📍 *Address:* $tAddress");
      sb.writeln("🛍️ *Items:*");
      for (var item in hkState.cart) {
        sb.writeln(
            "▫️ ${item.quantity}x ${item.product.name} @ \$${item.product.price}");
      }
      sb.writeln("🔥 *TOTAL: \$${hkState.cartSubtotal.toStringAsFixed(2)}*");
      if (isMultiStore) sb.writeln("⚠️ *Note:* Multi-store order.");

      var url =
          "https://wa.me/$targetPhone?text=${Uri.encodeComponent(sb.toString())}";
      if (await canLaunchUrl(Uri.parse(url))) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        hkState.clearCart();
        Navigator.pop(context); // Return to cart which is now empty
      }
    } catch (e) {
      debugPrint("Checkout Error: $e");
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HKColors.bg,
      appBar: AppBar(
          title: const Text("Secure Checkout",
              style: TextStyle(
                  color: HKColors.textMain, fontWeight: FontWeight.w900)),
          elevation: 0,
          backgroundColor: HKColors.bg,
          iconTheme: const IconThemeData(color: HKColors.textMain)),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text("Delivery Address",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                  onChanged: (v) => tAddress = v,
                  maxLines: 3,
                  decoration: InputDecoration(
                      hintText: "Enter full neighborhood and street details...",
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none))),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                    color: HKColors.textMain,
                    borderRadius: BorderRadius.circular(24)),
                child: Column(children: [
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Total Amount",
                            style: TextStyle(color: Colors.white70)),
                        Text("\$${hkState.cartSubtotal.toStringAsFixed(2)}",
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold))
                      ]),
                ]),
              ),
              const SizedBox(height: 40),
              ElevatedButton.icon(
                onPressed: _processCheckout,
                icon: const Icon(Icons.lock, color: Colors.white),
                label: const Text("Confirm & Open WhatsApp",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                    backgroundColor: HKColors.primary,
                    minimumSize: const Size(double.infinity, 70),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20))),
              )
            ],
          ),
          if (_isProcessing)
            Container(
                color: Colors.black54,
                child: const Center(
                    child: CircularProgressIndicator(color: Colors.white))),
        ],
      ),
    );
  }
}

// ============================================================================
// 💬 7. SUPPORT HUB (chat.dart) - REAL FIREBASE LOGIC
// ============================================================================
class ChatCenter extends StatefulWidget {
  const ChatCenter({super.key});
  @override
  State<ChatCenter> createState() => _ChatCenterState();
}

class _ChatCenterState extends State<ChatCenter> {
  final TextEditingController _msgController = TextEditingController();

  void _sendMessage() async {
    if (_msgController.text.trim().isEmpty || hkState.currentUser == null)
      return;
    String msg = _msgController.text.trim();
    _msgController.clear();
    await FirebaseFirestore.instance.collection('eshop_support').add({
      'userId': hkState.currentUser!.uid,
      'userName': hkState.userName.isEmpty ? 'Guest' : hkState.userName,
      'message': msg,
      'isFromUser': true,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) {
    if (hkState.userRole == 'guest')
      return Scaffold(
          backgroundColor: HKColors.bg,
          body: Center(
              child: Text("Please sign in from Profile to use Support Chat.",
                  style: HKTheme.h2, textAlign: TextAlign.center)));

    return Scaffold(
      backgroundColor: HKColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Row(children: [
          Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                  color: HKColors.primary, shape: BoxShape.circle),
              child: const Icon(Icons.support_agent, color: Colors.white)),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
            Text("Hantikaab Concierge",
                style: TextStyle(
                    color: HKColors.textMain,
                    fontSize: 16,
                    fontWeight: FontWeight.w900)),
            Text("Online • Replies fast",
                style: TextStyle(
                    color: HKColors.successGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.bold))
          ]),
        ]),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('eshop_support')
                  .where('userId', isEqualTo: hkState.currentUser?.uid)
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());
                var docs = snapshot.data!.docs;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    var data = docs[index].data() as Map<String, dynamic>;
                    bool isMe = data['isFromUser'] ?? true;
                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(16),
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75),
                        decoration: BoxDecoration(
                            color: isMe ? HKColors.primary : Colors.white,
                            borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(24),
                                topRight: const Radius.circular(24),
                                bottomLeft: Radius.circular(isMe ? 24 : 4),
                                bottomRight: Radius.circular(isMe ? 4 : 24)),
                            boxShadow: [
                              if (!isMe)
                                BoxShadow(
                                    color: Colors.black.withOpacity(0.03),
                                    blurRadius: 10,
                                    offset: const Offset(0, 5))
                            ]),
                        child: Text(data['message'] ?? '',
                            style: TextStyle(
                                color: isMe ? Colors.white : HKColors.textMain,
                                fontSize: 15,
                                height: 1.4)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 120),
            decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                    top: BorderSide(color: Colors.black.withOpacity(0.05)))),
            child: Row(children: [
              Expanded(
                  child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                          color: HKColors.bg,
                          borderRadius: BorderRadius.circular(30)),
                      child: TextField(
                          controller: _msgController,
                          decoration: const InputDecoration(
                              hintText: "Type a message...",
                              border: InputBorder.none),
                          onSubmitted: (_) => _sendMessage()))),
              const SizedBox(width: 12),
              GestureDetector(
                  onTap: _sendMessage,
                  child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: const BoxDecoration(
                          color: HKColors.primary, shape: BoxShape.circle),
                      child: const Icon(Icons.send,
                          color: Colors.white, size: 20)))
            ]),
          )
        ],
      ),
    );
  }
}

// ============================================================================
// 👤 8. PROFILE & SAAS MARKETING FUNNEL
// ============================================================================
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    bool isGuest = hkState.userRole == 'guest';

    return Scaffold(
      backgroundColor: HKColors.bg,
      appBar: AppBar(
          backgroundColor: HKColors.bg,
          elevation: 0,
          title: Text(isGuest ? "Join Hantikaab" : "My Profile",
              style: HKTheme.h1.copyWith(fontSize: 24))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 150),
        physics: const BouncingScrollPhysics(),
        children: [
          if (isGuest) _buildLazySignup() else _buildCustomerCard(),
          const SizedBox(height: 40),

          // 🚀 THE CRITICAL SAAS MARKETING ENGINE
          _buildWhatsAppSaaSFunnel(),
        ],
      ),
    );
  }

  Widget _buildLazySignup() {
    String tName = "", tPhone = "", tEmail = "";
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          boxShadow: HKTheme.softShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Fast Checkout. No Passwords.",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 24),
          TextField(
              onChanged: (v) => tName = v,
              decoration: InputDecoration(
                  hintText: "Full Name",
                  prefixIcon: const Icon(Icons.person),
                  filled: true,
                  fillColor: HKColors.bg,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none))),
          const SizedBox(height: 16),
          TextField(
              onChanged: (v) => tPhone = v,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  hintText: "Phone Number",
                  prefixIcon: const Icon(Icons.phone),
                  filled: true,
                  fillColor: HKColors.bg,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none))),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => hkState.lazySignup(tName, tPhone, tEmail),
            style: ElevatedButton.styleFrom(
                backgroundColor: HKColors.primary,
                minimumSize: const Size(double.infinity, 60),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20))),
            child: const Text("Create Free Account",
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
          )
        ],
      ),
    );
  }

  Widget _buildCustomerCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
          color: HKColors.textMain, borderRadius: BorderRadius.circular(32)),
      child: Row(children: [
        const CircleAvatar(
            radius: 30,
            backgroundColor: Colors.white24,
            child: Icon(Icons.person, color: Colors.white, size: 30)),
        const SizedBox(width: 16),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Welcome back,",
              style: TextStyle(
                  color: Colors.white.withOpacity(0.7), fontSize: 12)),
          Text(hkState.userName,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900))
        ])
      ]),
    );
  }

  Widget _buildWhatsAppSaaSFunnel() {
    return GestureDetector(
      onTap: () async {
        HapticFeedback.heavyImpact();
        String msg =
            "Hello Hantikaab Team! 👋 I am interested in joining Hantikaab and managing my business through your platform. Can you help me get started?";
        var url = "https://wa.me/252653227084?text=${Uri.encodeComponent(msg)}";
        if (await canLaunchUrl(Uri.parse(url)))
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      },
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [HKColors.primary, HKColors.primaryDark],
                begin: Alignment.topLeft),
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                  color: HKColors.primary.withOpacity(0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 10))
            ]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8)),
                child: const Text("FOR BUSINESS OWNERS",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1))),
            const SizedBox(height: 16),
            const Text("Manage your business & sell globally.",
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    height: 1.1)),
            const SizedBox(height: 12),
            const Text(
                "Join 500+ top merchants using Hantikaab ERP. Click here to open WhatsApp and get started instantly.",
                style: TextStyle(
                    color: Colors.white70, fontSize: 14, height: 1.5)),
            const SizedBox(height: 24),
            Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20)),
                alignment: Alignment.center,
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.storefront, color: HKColors.primary),
                      SizedBox(width: 10),
                      Text("Join as a Store",
                          style: TextStyle(
                              color: HKColors.primary,
                              fontWeight: FontWeight.w900,
                              fontSize: 16))
                    ]))
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 💖 9. WISHLIST VIEW
// ============================================================================
class WishlistView extends StatelessWidget {
  const WishlistView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HKColors.bg,
      appBar: AppBar(
          backgroundColor: HKColors.bg,
          elevation: 0,
          title: Text("Wishlist", style: HKTheme.h1.copyWith(fontSize: 24))),
      body: hkState.wishlist.isEmpty
          ? const Center(child: Text("Your favorites will appear here."))
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 150),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.68),
              itemCount: hkState.wishlist.length,
              itemBuilder: (c, i) => _ProductCard(product: hkState.wishlist[i]),
            ),
    );
  }
}
