import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// 🔗 IMPORTS
import 'shop_provider.dart';
import 'checkout.dart';

// --- CONSTANTS & THEME ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final String currency = "USD";
  double discount = 0.0;
  TextEditingController promoController = TextEditingController();

  void _applyPromoCode(ShopProvider shop) {
    if (promoController.text.trim().toUpperCase() == 'HANTIKAAB10') {
      setState(() => discount = shop.cartSubtotal * 0.10);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Promo code applied!'), backgroundColor: Colors.green));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Invalid promo code'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopProvider = Provider.of<ShopProvider>(context);
    final cartItems = shopProvider.cartItems;

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: bgLight,
        elevation: 0,
        centerTitle: true,
        title: const Text('My Cart',
            style: TextStyle(
                color: textDark, fontWeight: FontWeight.w900, fontSize: 20)),
        actions: [
          if (cartItems.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined,
                  color: Colors.redAccent),
              onPressed: () => shopProvider.clearCart(),
              tooltip: 'Clear Cart',
            )
        ],
      ),
      body: cartItems.isEmpty
          ? _buildEmptyCart()
          : _buildCartContent(shopProvider),
    );
  }

  Widget _buildEmptyCart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(
                color: brandBlue.withOpacity(0.05), shape: BoxShape.circle),
            child: const Icon(Icons.shopping_cart_outlined,
                size: 80, color: brandBlue),
          ),
          const SizedBox(height: 24),
          const Text('Your cart is empty',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w900, color: textDark)),
          const SizedBox(height: 12),
          const Text(
              'Looks like you haven\'t added\nanything to your cart yet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: textMuted, height: 1.5)),
        ],
      ),
    );
  }

  Widget _buildCartContent(ShopProvider shopProvider) {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding:
                const EdgeInsets.only(left: 20, right: 20, top: 10, bottom: 40),
            itemCount: shopProvider.cartItems.length + 1,
            itemBuilder: (context, index) {
              if (index == shopProvider.cartItems.length)
                return _buildPromoCodeSection(shopProvider);
              return _buildCartItemCard(shopProvider, index);
            },
          ),
        ),
        _buildBottomSummary(shopProvider),
      ],
    );
  }

  Widget _buildCartItemCard(ShopProvider shopProvider, int index) {
    final item = shopProvider.cartItems[index];

    return Dismissible(
      key: Key(item.product.id + item.size),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 20),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 25),
        decoration: BoxDecoration(
            color: Colors.redAccent, borderRadius: BorderRadius.circular(24)),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 30),
      ),
      onDismissed: (direction) => shopProvider.removeFromCart(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 15,
                offset: const Offset(0, 8))
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: bgLight,
                borderRadius: BorderRadius.circular(16),
                image: DecorationImage(
                    image: NetworkImage(item.product.imageUrl),
                    fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.product.storeName.toUpperCase(),
                      style: const TextStyle(
                          color: brandBlue,
                          fontSize: 10,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(item.product.name,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: textDark),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$currency ${item.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: textDark)),
                      Container(
                        height: 36,
                        decoration: BoxDecoration(
                            color: bgLight,
                            borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          children: [
                            IconButton(
                                icon: const Icon(Icons.remove, size: 16),
                                onPressed: () => shopProvider.updateQuantity(
                                    item, item.quantity - 1),
                                padding: EdgeInsets.zero,
                                constraints:
                                    const BoxConstraints(minWidth: 36)),
                            Text('${item.quantity}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 14)),
                            IconButton(
                                icon: const Icon(Icons.add, size: 16),
                                onPressed: () => shopProvider.updateQuantity(
                                    item, item.quantity + 1),
                                padding: EdgeInsets.zero,
                                constraints:
                                    const BoxConstraints(minWidth: 36)),
                          ],
                        ),
                      )
                    ],
                  )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoCodeSection(ShopProvider shopProvider) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200)),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(Icons.local_offer_outlined, color: textMuted, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: promoController,
              decoration: const InputDecoration(
                  hintText: 'Promo Code',
                  hintStyle: TextStyle(color: textMuted, fontSize: 13),
                  border: InputBorder.none),
            ),
          ),
          ElevatedButton(
            onPressed: () => _applyPromoCode(shopProvider),
            style: ElevatedButton.styleFrom(
                backgroundColor: textDark,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                elevation: 0),
            child: const Text('Apply',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  Widget _buildBottomSummary(ShopProvider shopProvider) {
    double total = shopProvider.cartSubtotal - discount;

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(40)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, -5))
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSummaryRow('Subtotal', shopProvider.cartSubtotal),
            const SizedBox(height: 12),
            _buildSummaryRow('Delivery Fee', 0, isDelivery: true),
            if (discount > 0) ...[
              const SizedBox(height: 12),
              _buildSummaryRow('Discount', -discount, isDiscount: true),
            ],
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(color: bgLight, thickness: 2)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total Amount',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: textMuted)),
                Text('$currency ${total.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: textDark)),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) =>
                              SuperModernCheckoutScreen(currency: currency)));
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: brandBlue,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20))),
                child: const Text('Proceed to Checkout',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, double amount,
      {bool isDiscount = false, bool isDelivery = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: textMuted)),
        Text(
          isDelivery
              ? 'Store will calculate'
              : '${isDiscount ? "" : currency + " "}${amount.toStringAsFixed(2)}',
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: isDiscount ? Colors.green : textDark),
        ),
      ],
    );
  }
}
