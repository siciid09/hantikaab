import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// 🔗 IMPORTS
import 'shop_provider.dart';
import 'checkout.dart';
import 'storeslist.dart'; // 🔥 Now correctly imports the REAL StoreDetailScreen

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

// ============================================================================
// 🛍️ PREMIUM SINGLE PRODUCT SCREEN (100% Real Data)
// ============================================================================
class ProductDetailScreen extends StatefulWidget {
  final DynamicProduct product;
  final String selectedCurrency;

  const ProductDetailScreen({
    super.key,
    required this.product,
    required this.selectedCurrency,
  });

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _currentImageIndex = 0;
  int _quantity = 1;
  late PageController _pageController;

  late List<String> galleryImages;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    // Using real product image. If API gets multiple images, replace this list.
    galleryImages = [
      widget.product.imageUrl,
    ];
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  // --- ACTIONS ---
  void _incrementQuantity() => setState(() => _quantity++);
  void _decrementQuantity() {
    if (_quantity > 1) setState(() => _quantity--);
  }

  void _shareProduct() {
    Share.share(
      'Check out ${widget.product.name} from ${widget.product.storeName} on Hantikaab!\n\nProduct ID: ${widget.product.id}',
    );
  }

  void _openFullScreenImage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            elevation: 0,
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.network(galleryImages[_currentImageIndex]),
            ),
          ),
        ),
      ),
    );
  }

  void _addToCart(ShopProvider shop) {
    shop.addToCart(
      widget.product,
      widget.selectedCurrency,
      quantity: _quantity,
      // Removed fake size/color. Add back if your model ever supports them.
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.product.name} added to cart!'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _buyNow(ShopProvider shop) {
    shop.addToCart(
      widget.product,
      widget.selectedCurrency,
      quantity: _quantity,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            SuperModernCheckoutScreen(currency: widget.selectedCurrency),
      ),
    );
  }

  void _navigateToStore() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StoreDetailScreen(
          storeId: widget.product.storeId,
          storeName: widget.product.storeName,
          currency: widget.selectedCurrency,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shopProvider = Provider.of<ShopProvider>(context);

    return Scaffold(
      backgroundColor: bgLight,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildHeroImageGallery(shopProvider),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildThumbnailsRow(), // 🔥 Circled Thumbnails
                      _buildProductIdentityAndPrice(),
                      _buildDivider(),
                      _buildQuantitySelector(),
                      _buildDivider(),
                      _buildStoreInformation(),
                      _buildDivider(),
                      _buildDescription(),
                      _buildDivider(),
                      _buildSpecifications(),
                      _buildDivider(),
                      _buildRealReviewsSection(), // 🔥 Real Firestore Reviews
                    ],
                  ),
                ),
              ),
            ],
          ),
          _buildStickyBottomBar(shopProvider),
        ],
      ),
    );
  }

  // ==========================================================================
  // 1️⃣ HERO IMAGE SECTION
  // ==========================================================================
  Widget _buildHeroImageGallery(ShopProvider shop) {
    final bool isLoved = shop.isFavorite(widget.product.id);

    return SliverAppBar(
      expandedHeight: 420,
      backgroundColor: Colors.white,
      automaticallyImplyLeading: false,
      pinned: true,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            PageView.builder(
              controller: _pageController,
              onPageChanged: (index) =>
                  setState(() => _currentImageIndex = index),
              itemCount: galleryImages.length,
              itemBuilder: (context, index) {
                return GestureDetector(
                  onTap: _openFullScreenImage, // 🔥 Opens Full Screen
                  child: Image.network(
                    galleryImages[index],
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorBuilder: (c, e, s) => const Center(
                        child: Icon(Icons.image_not_supported,
                            size: 50, color: textMuted)),
                  ),
                );
              },
            ),

            // Full Screen Button Hint
            Positioned(
              bottom: 20,
              right: 20,
              child: _buildGlassIcon(Icons.fullscreen, _openFullScreenImage,
                  padding: 8),
            ),

            // Top Navigation Bar
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 20,
              right: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildGlassIcon(Icons.arrow_back_ios_new_rounded,
                      () => Navigator.pop(context)),
                  Row(
                    children: [
                      _buildGlassIcon(
                          Icons.share_outlined, _shareProduct), // 🔥 Real Share
                      const SizedBox(width: 12),
                      _buildGlassIcon(
                        isLoved ? Icons.favorite : Icons.favorite_border,
                        () => shop.toggleFavorite(widget.product),
                        iconColor: isLoved ? Colors.red : textDark,
                      ),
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

  Widget _buildGlassIcon(IconData icon, VoidCallback onTap,
      {Color iconColor = textDark, double padding = 10}) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: EdgeInsets.all(padding),
            decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.8), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 1.5️⃣ CIRCLED THUMBNAILS ROW
  // ==========================================================================
  Widget _buildThumbnailsRow() {
    if (galleryImages.length <= 1)
      return const SizedBox.shrink(); // Hide if only 1 image

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      height: 80,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: galleryImages.length,
        itemBuilder: (context, index) {
          bool isSelected = _currentImageIndex == index;
          return GestureDetector(
            onTap: () {
              _pageController.animateToPage(index,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut);
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: isSelected ? brandBlue : Colors.transparent,
                    width: 2),
              ),
              child: CircleAvatar(
                radius: 25,
                backgroundColor: bgLight,
                backgroundImage: NetworkImage(galleryImages[index]),
              ),
            ),
          );
        },
      ),
    );
  }

  // ==========================================================================
  // 2️⃣ IDENTITY & PRICING
  // ==========================================================================
  Widget _buildProductIdentityAndPrice() {
    double currentPrice = widget.product.getPrice(widget.selectedCurrency);
    double oldPrice = currentPrice;
    if (widget.product.discountPercent > 0) {
      oldPrice = currentPrice / (1 - (widget.product.discountPercent / 100));
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${widget.product.storeName.toUpperCase()}  ✔',
                  style: const TextStyle(
                      color: brandBlue,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 0.5)),
              const Spacer(),
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 16),
                  const SizedBox(width: 4),
                  Text(widget.product.rating.toStringAsFixed(1),
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: textDark)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(widget.product.name,
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                  height: 1.2)),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                  '${widget.selectedCurrency} ${currentPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: textDark)),
              const SizedBox(width: 10),
              if (widget.product.discountPercent > 0) ...[
                Text(
                    '${widget.selectedCurrency} ${oldPrice.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontSize: 14,
                        color: textMuted,
                        decoration: TextDecoration.lineThrough)),
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text('-${widget.product.discountPercent}%',
                      style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w900,
                          fontSize: 12)),
                ),
              ]
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // 3️⃣ REAL QUANTITY
  // ==========================================================================
  Widget _buildQuantitySelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Quantity',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
          Container(
            height: 40,
            decoration: BoxDecoration(
                color: bgLight, borderRadius: BorderRadius.circular(20)),
            child: Row(
              children: [
                IconButton(
                    icon: const Icon(Icons.remove, size: 18),
                    onPressed: _decrementQuantity),
                Text('$_quantity',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: textDark)),
                IconButton(
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: _incrementQuantity),
              ],
            ),
          )
        ],
      ),
    );
  }

  // ==========================================================================
  // 4️⃣ STORE INFORMATION (Now opens real store view)
  // ==========================================================================
  Widget _buildStoreInformation() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          CircleAvatar(
              radius: 26,
              backgroundColor: brandBlue.withOpacity(0.1),
              child: const Icon(Icons.storefront_rounded,
                  color: brandBlue, size: 28)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.product.storeName,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textDark)),
                const SizedBox(height: 4),
                const Text('Official Seller',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.green,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: _navigateToStore, // 🔥 Goes to REAL Store
            style: OutlinedButton.styleFrom(
                foregroundColor: brandBlue,
                side: const BorderSide(color: brandBlue),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20))),
            child: const Text('Visit Store',
                style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  // ==========================================================================
  // 5️⃣ DESCRIPTION (No Fake Data)
  // ==========================================================================
  Widget _buildDescription() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Description',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
          SizedBox(height: 12),
          Text(
            'No description provided by the seller.', // 🔥 Honest dynamic fallback
            style: TextStyle(
                fontSize: 14, color: textMuted, fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // 6️⃣ SPECIFICATIONS (Real Data Only)
  // ==========================================================================
  Widget _buildSpecifications() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Specifications',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: textDark)),
          const SizedBox(height: 16),
          _buildSpecRow('Brand', widget.product.storeName, isEven: true),
          _buildSpecRow('Category', widget.product.category, isEven: false),
          _buildSpecRow(
              'Condition', widget.product.isNew ? 'Brand New' : 'Used',
              isEven: true),
          _buildSpecRow(
              'Product ID', widget.product.id.substring(0, 8).toUpperCase(),
              isEven: false),
        ],
      ),
    );
  }

  Widget _buildSpecRow(String label, String value, {required bool isEven}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      color: isEven ? bgLight : Colors.white,
      child: Row(
        children: [
          Expanded(
              flex: 2,
              child: Text(label,
                  style: const TextStyle(
                      color: textMuted, fontWeight: FontWeight.w600))),
          Expanded(
              flex: 3,
              child: Text(value,
                  style: const TextStyle(
                      color: textDark, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }

  // ==========================================================================
  // 7️⃣ REAL REVIEWS SECTION (Firestore Integration)
  // ==========================================================================
  Widget _buildRealReviewsSection() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Customer Reviews',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textDark)),
              TextButton(
                  onPressed: _showAddReviewSheet,
                  child: const Text('+ Add Review',
                      style: TextStyle(
                          color: brandBlue, fontWeight: FontWeight.bold))),
            ],
          ),
          const SizedBox(height: 10),

          // 🔥 REAL FIRESTORE STREAM
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('reviews')
                .where('productId', isEqualTo: widget.product.id)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: brandBlue));
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text("No reviews provided yet. Be the first!",
                        style: TextStyle(
                            color: textMuted, fontStyle: FontStyle.italic)),
                  ),
                );
              }

              var reviews = snapshot.data!.docs;
              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: reviews.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 30, color: bgLight),
                itemBuilder: (context, index) {
                  var review = reviews[index].data() as Map<String, dynamic>;
                  return _buildSingleReview(
                    name: review['userName'] ?? 'Anonymous',
                    rating: (review['rating'] ?? 5).toString(),
                    text: review['comment'] ?? '',
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSingleReview(
      {required String name, required String rating, required String text}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
                radius: 16,
                backgroundColor: Colors.grey.shade200,
                child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontSize: 12))),
            const SizedBox(width: 10),
            Text(name,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: textDark)),
            const Spacer(),
            const Icon(Icons.star, color: Colors.amber, size: 14),
            const SizedBox(width: 4),
            Text(rating, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        Text(text,
            style:
                const TextStyle(color: textMuted, fontSize: 13, height: 1.4)),
      ],
    );
  }

  // 🔥 ADD REVIEW BOTTOM SHEET
  void _showAddReviewSheet() {
    int selectedStars = 5;
    TextEditingController commentController = TextEditingController();

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        builder: (context) {
          return StatefulBuilder(builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom:
                    MediaQuery.of(context).viewInsets.bottom, // Avoid keyboard
                left: 24, right: 24, top: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Write a Review',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: textDark)),
                  const SizedBox(height: 20),

                  // Star Picker
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      return IconButton(
                        icon: Icon(
                            index < selectedStars
                                ? Icons.star
                                : Icons.star_border,
                            color: Colors.amber,
                            size: 36),
                        onPressed: () =>
                            setModalState(() => selectedStars = index + 1),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),

                  // Comment Box
                  TextField(
                    controller: commentController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Share your experience with this product...',
                      filled: true,
                      fillColor: bgLight,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: brandBlue,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      onPressed: () async {
                        if (commentController.text.trim().isEmpty) return;

                        final user = FirebaseAuth.instance.currentUser;
                        await FirebaseFirestore.instance
                            .collection('reviews')
                            .add({
                          'productId': widget.product.id,
                          'rating': selectedStars,
                          'comment': commentController.text.trim(),
                          'userId': user?.uid ?? 'guest',
                          'userName': user?.displayName ?? 'Anonymous User',
                          'createdAt': FieldValue.serverTimestamp(),
                        });

                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Review submitted!'),
                                  backgroundColor: Colors.green));
                        }
                      },
                      child: const Text('Submit Review',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          });
        });
  }

  // ==========================================================================
  // 8️⃣ STICKY BOTTOM ACTION BAR (SAFE AREA FIXED)
  // ==========================================================================
  Widget _buildStickyBottomBar(ShopProvider shop) {
    double total = widget.product.getPrice(widget.selectedCurrency) * _quantity;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, -5))
          ],
        ),
        child: SafeArea(
          // 🔥 Ensures it doesn't mix with Android bottom navigation buttons
          bottom: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total Price',
                        style: TextStyle(
                            color: textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600)),
                    Text(
                        '${widget.selectedCurrency} ${total.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: textDark)),
                  ],
                ),
                const SizedBox(width: 20),
                Container(
                  height: 50,
                  width: 50,
                  decoration: BoxDecoration(
                      color: brandBlue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(16)),
                  child: IconButton(
                    icon: const Icon(Icons.add_shopping_cart, color: brandBlue),
                    onPressed: () => _addToCart(shop),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => _buyNow(shop),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: brandBlue,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16))),
                      child: const Text('Buy Now',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDivider() => Container(height: 8, color: bgLight);
}
