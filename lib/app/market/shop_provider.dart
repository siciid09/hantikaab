import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// ============================================================================
// 📦 1. DATA MODELS
// ============================================================================

class DynamicProduct {
  final String id;
  final String name;
  final String storeName;
  final String storeId; // 🔥 FIX: Ensures checkout can group orders by store
  final String category;
  final Map<String, dynamic> salePrices;
  final String imageUrl;
  final double rating;
  final bool isNew;
  final int discountPercent;
  final DateTime?
      createdAt; // 🔥 FIX: Ensures "New Arrivals" sorting doesn't crash

  DynamicProduct({
    required this.id,
    required this.name,
    required this.storeName,
    required this.storeId,
    required this.category,
    required this.salePrices,
    required this.imageUrl,
    this.rating = 4.5,
    this.isNew = false,
    this.discountPercent = 0,
    this.createdAt,
  });

  factory DynamicProduct.fromJson(Map<String, dynamic> json) {
    return DynamicProduct(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Unknown Product',
      storeName: json['storeName'] ?? 'Unknown Store',
      storeId: json['storeId'] ?? '',
      category: json['category'] ?? 'General',
      salePrices: json['salePrices'] ?? {},
      imageUrl: json['imageUrl'] ?? '',
      rating: 4.0 + (Random().nextDouble()),
      isNew: Random().nextBool(),
      discountPercent: Random().nextBool() ? Random().nextInt(40) + 10 : 0,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'])
          : DateTime.now(),
    );
  }

  // Helper method to get the price based on a currency string
  double getPrice(String currency) {
    for (var entry in salePrices.entries) {
      if (entry.key.toLowerCase() == currency.toLowerCase()) {
        return (entry.value as num).toDouble();
      }
    }
    return salePrices.values.isNotEmpty
        ? (salePrices.values.first as num).toDouble()
        : 0.0;
  }
}

class CartItemModel {
  final DynamicProduct product;
  final String size;
  final String color;
  final double price;
  int quantity;

  CartItemModel({
    required this.product,
    required this.size,
    required this.color,
    required this.price,
    this.quantity = 1,
  });
}

// ============================================================================
// 🧠 2. THE GLOBAL SHOP PROVIDER
// ============================================================================

class ShopProvider with ChangeNotifier {
  // --- STATE VARIABLES ---

  // 1. Marketplace Cache
  List<DynamicProduct> allProducts = [];
  List<String> categories = [];
  List<String> brands = [];
  List<String> trendingSearches = [];
  bool isLoading = true;

  // 2. Live Cart Data
  List<CartItemModel> cartItems = [];

  // 3. Favorites / Wishlist
  List<DynamicProduct> favoriteProducts = [];

  // Constructor fetches data the moment this provider is initialized
  ShopProvider() {
    fetchMarketplaceData();
  }

  // ==========================================================================
  // 🌐 API FETCHING & CACHING
  // ==========================================================================
  Future<void> fetchMarketplaceData() async {
    isLoading = true;
    notifyListeners();

    try {
      final response = await http.get(Uri.parse(
          'https://hantikaab.hiigsitech.com/api/marketplace?limit=300'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> productsJson = data['products'] ?? [];

        allProducts = productsJson
            .map((j) => DynamicProduct.fromJson(j))
            .where(
                (p) => p.imageUrl.isNotEmpty) // Only keep products with images
            .toList();

        // Dynamically generate Categories and Brands from the products
        categories = allProducts
            .map((p) => p.category)
            .where((c) => c.length > 2)
            .toSet()
            .toList()
          ..sort();
        brands = allProducts.map((p) => p.storeName).toSet().toList()..sort();

        // Generate trending searches based on common words
        trendingSearches = ['Shoes', 'Electronics', 'Phones', 'Laptops'];

        isLoading = false;
        notifyListeners();
      } else {
        isLoading = false;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error fetching marketplace: $e');
      isLoading = false;
      notifyListeners();
    }
  }

  // ==========================================================================
  // 🛒 CART MANAGEMENT LOGIC
  // ==========================================================================

  // Add item to cart
  void addToCart(DynamicProduct product, String currency,
      {String size = 'M', String color = 'Black', int quantity = 1}) {
    // Check if exact variant is already in cart
    int existingIndex = cartItems.indexWhere((item) =>
        item.product.id == product.id &&
        item.size == size &&
        item.color == color);

    if (existingIndex >= 0) {
      cartItems[existingIndex].quantity += quantity;
    } else {
      cartItems.add(CartItemModel(
        product: product,
        size: size,
        color: color,
        price: product.getPrice(currency),
        quantity: quantity,
      ));
    }
    notifyListeners();
  }

  // Remove item entirely
  void removeFromCart(CartItemModel item) {
    cartItems.remove(item);
    notifyListeners();
  }

  // Update quantity (plus / minus buttons)
  void updateQuantity(CartItemModel item, int newQuantity) {
    if (newQuantity <= 0) {
      removeFromCart(item);
    } else {
      int index = cartItems.indexOf(item);
      if (index != -1) {
        cartItems[index].quantity = newQuantity;
        notifyListeners();
      }
    }
  }

  // Clear entire cart (used after checkout)
  void clearCart() {
    cartItems.clear();
    notifyListeners();
  }

  // Math helper: Calculate Subtotal
  double get cartSubtotal {
    double total = 0.0;
    for (var item in cartItems) {
      total += (item.price * item.quantity);
    }
    return total;
  }

  // Math helper: Total items count (for the badge)
  int get cartItemCount {
    int count = 0;
    for (var item in cartItems) {
      count += item.quantity;
    }
    return count;
  }

  // ==========================================================================
  // ❤️ FAVORITES / WISHLIST LOGIC
  // ==========================================================================

  bool isFavorite(String productId) {
    return favoriteProducts.any((p) => p.id == productId);
  }

  void toggleFavorite(DynamicProduct product) {
    if (isFavorite(product.id)) {
      favoriteProducts.removeWhere((p) => p.id == product.id);
    } else {
      favoriteProducts.add(product);
    }
    notifyListeners();
  }
}
