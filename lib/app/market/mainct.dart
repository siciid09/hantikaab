import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hantikaab/app/pages/data.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
// ============================================================================
// 🔗 IMPORTS FOR YOUR 5 CORE TABS
// ============================================================================
import 'shop_provider.dart';
import 'visit.dart'; // Index 0: Home
import 'explore.dart'; // Index 1: Explore
import 'cart.dart'; // Index 2: Cart
//import 'data.dart'; // 🔥 Index 3: Internet (Replaced Chat)
import 'eabout.dart'; // Index 4: Profile

// --- THEME CONSTANTS ---
const Color brandBlue = Color(0xFF0056D2);
const Color bgLight = Color(0xFFF8F9FA);
const Color textDark = Color(0xFF1A1A1A);
const Color textMuted = Color(0xFF8C8C8C);

class MainMarketplaceContainer extends StatefulWidget {
  const MainMarketplaceContainer({super.key});

  @override
  State<MainMarketplaceContainer> createState() =>
      _MainMarketplaceContainerState();
}

class _MainMarketplaceContainerState extends State<MainMarketplaceContainer> {
  int _selectedIndex = 0;

  // ==========================================================================
  // 📱 SCREENS LIST (5 Tabs Maximum for clean UI)
  // ==========================================================================
  final List<Widget> _screens = [
    const HomeScreen(),
    const ExploreScreen(),
    const CartScreen(),
    const DataResellerScreen(), // 🔥 The Internet Data Page
    const AboutScreen(),
  ];

  // ==========================================================================
  // 🛑 MODERN EXIT CONFIRMATION DIALOG
  // ==========================================================================
  Future<bool> _showExitDialog() async {
    bool exitApp = false;
    await showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.exit_to_app_rounded,
                    color: Colors.red,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Exit Hantikaab?',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Are you sure you want to close the application?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: textMuted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 30),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          side:
                              BorderSide(color: Colors.grey.shade300, width: 2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: textDark,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          exitApp = true;
                          Navigator.of(context).pop();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Yes, Exit',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    return exitApp;
  }

  @override
  Widget build(BuildContext context) {
    final int liveCartCount = context.watch<ShopProvider>().cartItemCount;
    // 🚀 GETS HEIGHT OF PHONE'S BOTTOM BUTTONS
    final double safeBottom = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        if (_selectedIndex != 0) {
          setState(() {
            _selectedIndex = 0;
          });
        } else {
          bool shouldExit = await _showExitDialog();
          if (shouldExit) {
            SystemNavigator.pop();
          }
        }
      },
      child: Scaffold(
        backgroundColor: bgLight,
        body: Stack(
          children: [
            IndexedStack(
              index: _selectedIndex,
              children: _screens,
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 100 + safeBottom, // Extend blur behind the safe area
              child: IgnorePointer(
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            bgLight.withOpacity(0.0),
                            bgLight.withOpacity(0.85),
                            bgLight,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // 🔥 WHATSAPP FAB (Only visible on Home Tab - Index 0)
            // 🔥 WHATSAPP FAB (Only visible on Home Tab - Index 0)
            if (_selectedIndex == 0)
              Positioned(
                bottom: 100 + safeBottom, // Push up so Nav Bar doesn't cover it
                right: 20,
                child: FloatingActionButton(
                  backgroundColor: const Color(0xFF25D366), // WhatsApp Green
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  child:
                      const Icon(Icons.wechat, color: Colors.white, size: 30),
                  onPressed: () async {
                    const String phone = '+252653227084';
                    const String message =
                        'Hi Hantikaab Marketplace, I want some help!'; // Type your exact message here

                    // Uri.encodeComponent safely formats spaces and special characters automatically
                    final Uri url = Uri.parse(
                        'whatsapp://send?phone=$phone&text=${Uri.encodeComponent(message)}');

                    if (await canLaunchUrl(url)) {
                      // 🔥 mode: LaunchMode.externalApplication forces it to open the actual WhatsApp app
                      await launchUrl(url,
                          mode: LaunchMode.externalApplication);
                    } else {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('WhatsApp is not installed on this device.'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  },
                ),
              ),
            Positioned(
              bottom: 12 + safeBottom, // 🚀 LIFT ABOVE THE SYSTEM BUTTONS!
              left: 20,
              right: 20,
              child: _buildModernNavBar(liveCartCount),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // 🎨 SUPER MODERN GLASSMORPHISM NAV BAR
  // ==========================================================================
  Widget _buildModernNavBar(int cartCount) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(40),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: 75,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.85),
            borderRadius: BorderRadius.circular(40),
            border:
                Border.all(color: Colors.white.withOpacity(0.6), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 25,
                offset: const Offset(0, 10),
              )
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildNavItem(
                  0, Icons.home_outlined, Icons.home_rounded, 'Home', 0),
              _buildNavItem(1, Icons.explore_outlined, Icons.explore_rounded,
                  'Explore', 0),
              _buildNavItem(2, Icons.shopping_cart_outlined,
                  Icons.shopping_cart_rounded, 'Cart', cartCount),
              // 🔥 UPDATED INTERNET NAV ITEM
              _buildNavItem(
                  3, Icons.wifi_outlined, Icons.wifi_rounded, 'Internet', 0),
              _buildNavItem(
                  4, Icons.person_outline, Icons.person_rounded, 'Profile', 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData inactiveIcon, IconData activeIcon,
      String label, int badgeCount) {
    final bool isSelected = _selectedIndex == index;

    Widget iconWidget = Icon(
      isSelected ? activeIcon : inactiveIcon,
      key: ValueKey<bool>(isSelected),
      color: isSelected ? brandBlue : textMuted,
      size: 26,
    );

    if (badgeCount > 0) {
      iconWidget = Badge(
        backgroundColor: Colors.redAccent,
        label: Text(
          '$badgeCount',
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10),
        ),
        offset: const Offset(8, -8),
        child: iconWidget,
      );
    }

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedIndex = index;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 20.0 : 12.0, vertical: 12.0),
        decoration: BoxDecoration(
          color: isSelected ? brandBlue.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animation) {
                return ScaleTransition(
                  scale: animation,
                  child: child,
                );
              },
              child: iconWidget,
            ),
            if (isSelected) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: brandBlue,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }
}
