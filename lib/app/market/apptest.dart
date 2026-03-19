import 'package:flutter/material.dart';

// ============================================================================
// 🔗 SAFE IMPORTS
// (Removed cart.dart and checkout.dart to prevent dynamic state crashes)
// ============================================================================
import 'cate.dart';
import 'mainct.dart';
import 'eabout.dart';
import 'explore.dart';
import 'chat.dart'; // Contains your Chat screen
import 'visit.dart'; // Contains HomeScreen / MarketplaceApp
import 'gateway.dart' hide ChatCenter;

class SimpleNavigatorPage extends StatelessWidget {
  const SimpleNavigatorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('App Navigation Menu',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0056D2), // Brand Blue
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      // 🍔 This creates the Hamburger Menu on the side
      drawer: const HamburgerSideMenu(),

      // We also show the list in the main body so it's a simple list page!
      body: const HamburgerSideMenu(isDrawer: false),
    );
  }
}

// ============================================================================
// 🍔 HAMBURGER SIDE MENU (DRAWER)
// ============================================================================
class HamburgerSideMenu extends StatelessWidget {
  final bool isDrawer;
  const HamburgerSideMenu({super.key, this.isDrawer = true});

  // Helper method to jump to screens WITH a back button enabled
  void _jumpToScreen(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget listContent = ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        if (isDrawer)
          const DrawerHeader(
            decoration: BoxDecoration(color: Color(0xFF0056D2)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.widgets, size: 40, color: Colors.white),
                SizedBox(height: 10),
                Text('Hantikaab Pages',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),

        // 1. Gateway (Main Container with Bottom Nav)
        _buildMenuItem(
          icon: Icons.dashboard_customize,
          title: 'Gateway (Main App)',
          onTap: () => _jumpToScreen(context, const MainMarketplaceContainer()),
        ),

        // 2. Home Screen
        _buildMenuItem(
          icon: Icons.home,
          title: 'Visit (Home Screen)',
          onTap: () => _jumpToScreen(context, const HomeScreen()),
        ),

        // 3. Categories Screen
        _buildMenuItem(
          icon: Icons.grid_view,
          title: 'Categories',
          onTap: () => _jumpToScreen(context, const CategoriesScreen()),
        ),

        // 4. Explore / Search Screen
        _buildMenuItem(
          icon: Icons.search,
          title: 'Explore / Search',
          onTap: () => _jumpToScreen(context, const ExploreScreen()),
        ),

        // 5. Profile / About Screen
        _buildMenuItem(
          icon: Icons.person,
          title: 'Profile / About',
          onTap: () => _jumpToScreen(context, const AboutScreen()),
        ),

        // 6. Chat Screen
        _buildMenuItem(
          icon: Icons.chat,
          title: 'Chat Center',
          onTap: () => _jumpToScreen(context, const ChatCenter()),
        ),
      ],
    );

    return isDrawer ? Drawer(child: listContent) : listContent;
  }

  // Helper widget to style the list items
  Widget _buildMenuItem(
      {required IconData icon,
      required String title,
      required VoidCallback onTap}) {
    return ListTile(
      leading: Icon(icon, color: const Color(0xFF0056D2)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing:
          const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
      onTap: onTap,
    );
  }
}
