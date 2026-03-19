import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hantikaab/app/auth/wrapper.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 🔗 STANDARD FLUTTER IMPORTS
import 'mainct.dart'; // Your MainMarketplaceContainer for Shopping

class GatewayScreen extends StatefulWidget {
  const GatewayScreen({super.key});

  @override
  State<GatewayScreen> createState() => _GatewayScreenState();
}

class _GatewayScreenState extends State<GatewayScreen> {
  bool _isLoading = true;
  String _selectedLang = 'en'; // Default language

  // 🌍 Dynamic Translations Dictionary
  final Map<String, Map<String, String>> _texts = {
    'en': {
      'welcome': 'Welcome to Hantikaab',
      'guide':
          'Your all-in-one ecosystem. Discover amazing products or manage your digital business with ease.',
      'shop_title': 'Shop & Discover',
      'shop_desc': 'Browse products, place orders, and track deliveries.',
      'admin_title': 'Manage Business',
      'admin_desc': 'Access the POS, manage inventory, and view analytics.',
    },
    'so': {
      'welcome': 'Ku soo dhawoow Hantikaab',
      'guide':
          'Nidaamkaaga dhameystiran. Soo ogow alaabooyin cajiib ah ama si fudud u maamul ganacsigaaga.',
      'shop_title': 'Dukaan & Sahami',
      'shop_desc': 'Daawo alaabta, dalbo, oo la soco keenista.',
      'admin_title': 'Maamul Ganacsiga',
      'admin_desc': 'Gal POS-ka, maamul alaabtaada, oo arag xisaabaadka.',
    },
    'ar': {
      'welcome': 'أهلاً بك في حنتيكاب',
      'guide':
          'نظامك المتكامل. اكتشف منتجات مذهلة أو أدر عملك الرقمي بكل سهولة.',
      'shop_title': 'تسوق واكتشف',
      'shop_desc': 'تصفح المنتجات، قدم الطلبات، وتتبع عمليات التسليم.',
      'admin_title': 'إدارة الأعمال',
      'admin_desc': 'الوصول إلى نقاط البيع وإدارة المخزون وعرض التحليلات.',
    }
  };

  @override
  void initState() {
    super.initState();
    _checkSavedMode();
  }

  // 🧠 1. MEMORY CHECK (Boot up)
  Future<void> _checkSavedMode() async {
    final prefs = await SharedPreferences.getInstance();
    final String? mode = prefs.getString('app_mode');

    // Optional: Load saved language if you have it
    final String? lang = prefs.getString('app_lang');
    if (lang != null && mounted) {
      setState(() => _selectedLang = lang);
    }

    if (!mounted) return;

    if (mode == 'admin') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const AuthWrapper()),
      );
    } else if (mode == 'shop') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (context) => const MainMarketplaceContainer()),
      );
    } else {
      setState(() => _isLoading = false);
    }
  }

  // 🚀 2. SAVE SELECTION & ROUTE
  Future<void> _selectMode(String mode) async {
    setState(() => _isLoading = true);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_mode', mode);
    await prefs.setString('app_lang', _selectedLang); // Save lang preference

    if (!mounted) return;

    if (mode == 'admin') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const AuthWrapper()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (context) => const MainMarketplaceContainer()),
      );
    }
  }

  // ==========================================================================
  // 🎨 3. MAIN UI
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildGlowingLogo(),
              const SizedBox(height: 24),
              const CircularProgressIndicator(color: Color(0xFF0056D2)),
            ],
          ),
        ),
      );
    }

    final t = _texts[_selectedLang]!;
    final bool isRTL = _selectedLang == 'ar';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: SafeArea(
          child: Directionality(
            textDirection: isRTL ? TextDirection.rtl : TextDirection.ltr,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 24.0, vertical: 20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // --- 🌍 Top Language Selector ---
                    _buildLanguageSelector(),
                    const SizedBox(height: 40),

                    // --- ✨ Branding & Logo ---
                    Center(child: _buildGlowingLogo()),
                    const SizedBox(height: 32),

                    // --- 📝 Welcome & Guide Text ---
                    Text(
                      t['welcome']!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1A1A1A),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t['guide']!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFF8C8C8C),
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 50),

                    // --- 🚀 Super Modern Connected Cards ---
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        // 🐍 The Curved Snake Connector (drawn behind the cards)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: SnakeConnectorPainter(isRTL: isRTL),
                          ),
                        ),

                        // The Cards
                        Column(
                          children: [
                            // Card 1: Shop
                            _buildModernCard(
                              title: t['shop_title']!,
                              subtitle: t['shop_desc']!,
                              icon: Icons.shopping_bag_rounded,
                              iconBgColor: const Color(0xFF0056D2),
                              iconColor: Colors.white,
                              shadowColor:
                                  const Color(0xFF0056D2).withOpacity(0.2),
                              onTap: () => _selectMode('shop'),
                              offsetAlign:
                                  isRTL ? 1 : -1, // Shifts left or right
                            ),

                            const SizedBox(
                                height: 40), // Gap for the snake curve

                            // Card 2: Admin
                            _buildModernCard(
                              title: t['admin_title']!,
                              subtitle: t['admin_desc']!,
                              icon: Icons.admin_panel_settings_rounded,
                              iconBgColor: const Color(0xFF1A1A1A),
                              iconColor: Colors.white,
                              shadowColor:
                                  const Color(0xFF1A1A1A).withOpacity(0.2),
                              onTap: () => _selectMode('admin'),
                              offsetAlign:
                                  isRTL ? -1 : 1, // Shifts opposite direction
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 🧩 UI COMPONENTS
  // ==========================================================================

  // 🌍 Language Buttons
  Widget _buildLanguageSelector() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildLangPill('🇬🇧', 'English', 'en'),
        const SizedBox(width: 10),
        _buildLangPill('🇸🇴', 'Soomaali', 'so'),
        const SizedBox(width: 10),
        _buildLangPill('🇸🇦', 'العربية', 'ar'),
      ],
    );
  }

  Widget _buildLangPill(String flag, String name, String code) {
    bool isSelected = _selectedLang == code;
    return GestureDetector(
      onTap: () => setState(() => _selectedLang = code),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0056D2) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF0056D2) : Colors.grey.shade300,
            width: 1.5,
          ),
          boxShadow: isSelected
              ? [
                  const BoxShadow(
                      color: Color(0x330056D2),
                      blurRadius: 8,
                      offset: Offset(0, 3))
                ]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(flag, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              name,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF8C8C8C),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ✨ Exact Required Logo Code + Glow
  Widget _buildGlowingLogo() {
    return Container(
      width: 110,
      height: 110,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0056D2).withOpacity(0.15),
            blurRadius: 30,
            spreadRadius: 10,
          ),
        ],
      ),
      // 🔥 Your exact requested code snippet:
      child: ClipOval(
        child: Padding(
          padding: const EdgeInsets.all(15.0),
          child: Image.asset(
            'assets/icons/logo.png',
            fit: BoxFit.contain,
            // Fallback just in case asset isn't loaded yet during dev
            errorBuilder: (context, error, stackTrace) =>
                const Icon(Icons.store, color: Color(0xFF0056D2), size: 40),
          ),
        ),
      ),
    );
  }

  // 🚀 Super Modern Gateway Cards
  Widget _buildModernCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required Color shadowColor,
    required VoidCallback onTap,
    required double offsetAlign,
  }) {
    return Align(
      alignment: Alignment(
          offsetAlign * 0.2, 0), // Slight offset to create space for the snake
      child: SizedBox(
        width: MediaQuery.of(context).size.width * 0.85,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: iconBgColor.withOpacity(0.1), width: 2),
              boxShadow: [
                BoxShadow(
                    color: shadowColor,
                    blurRadius: 20,
                    offset: const Offset(0, 10)),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: iconColor, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF8C8C8C),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                    _selectedLang == 'ar'
                        ? Icons.arrow_back_ios_new_rounded
                        : Icons.arrow_forward_ios_rounded,
                    color: iconBgColor,
                    size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 🐍 CUSTOM PAINTER: THE "SNAKE" CONNECTOR
// ============================================================================
class SnakeConnectorPainter extends CustomPainter {
  final bool isRTL;
  SnakeConnectorPainter({required this.isRTL});

  @override
  void paint(Canvas canvas, Size size) {
    // The paint brush for the modern dotted/dashed line
    final paint = Paint()
      ..color = const Color(0xFF0056D2).withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final path = Path();

    // Logic: Draw an 'S' curve between the two offset cards.
    // If LTR: Top card is offset left, bottom is offset right.
    // Curve goes from middle-left to middle-right.
    double startX = isRTL ? size.width * 0.7 : size.width * 0.3;
    double endX = isRTL ? size.width * 0.3 : size.width * 0.7;

    double startY = size.height * 0.25; // roughly bottom of first card
    double endY = size.height * 0.75; // roughly top of second card

    path.moveTo(startX, startY);

    // Smooth Bezier Curve
    path.cubicTo(
        startX,
        size.height * 0.5, // Control point 1 (pulls down)
        endX,
        size.height * 0.5, // Control point 2 (pulls horizontal)
        endX,
        endY // Destination
        );

    // Draw the path as a dashed line for an ultra-modern tech look
    _drawDashedLine(canvas, path, paint);
  }

  // Helper to make the line dashed
  void _drawDashedLine(Canvas canvas, Path path, Paint paint) {
    const double dashWidth = 8.0;
    const double dashSpace = 6.0;
    double distance = 0.0;

    for (PathMetric pathMetric in path.computeMetrics()) {
      while (distance < pathMetric.length) {
        canvas.drawPath(
          pathMetric.extractPath(distance, distance + dashWidth),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
      distance = 0.0;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
