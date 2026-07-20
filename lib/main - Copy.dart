// lib/main.dart

import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hantikaab/app/market/gateway.dart';
import 'package:hantikaab/app/market/shop_provider.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:ionicons/ionicons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

// --- Auth & Services ---
import 'package:hantikaab/app/auth/logins.dart';
import 'package:hantikaab/app/auth/wrapper.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/services/activity_log.dart';
import 'package:hantikaab/app/services/api_service.dart';

// --- Notifications ---
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:hantikaab/app/services/notification_service.dart';
import 'package:hantikaab/app/screens/notify.dart';

// --- Screens ---
import 'package:hantikaab/app/screens/inventorydash.dart';
import 'package:hantikaab/app/screens/reports_screen.dart';
import 'package:hantikaab/app/screens/maincont.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';

// 🛡️ THE NEW IMPORTS YOU NEEDED
import 'package:hantikaab/theme.dart';
import 'firebase_options.dart';

// --- Locale Management ---
class LocaleProvider with ChangeNotifier {
  Locale _locale = const Locale('en');
  Locale get locale => _locale;

  void setLocale(Locale locale) {
    if (!L10n.all.contains(locale)) return;
    _locale = locale;
    notifyListeners();
  }
}

class L10n {
  static final all = [
    const Locale('en'),
    const Locale('so'),
    const Locale('ar'),
  ];

  static String getLanguage(String code) {
    switch (code) {
      case 'en':
        return 'English';
      case 'so':
        return 'Somali';
      case 'ar':
        return 'Arabic';
      default:
        return 'English';
    }
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print("Handling a background message: ${message.messageId}");
}

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 🛡️ Zombie Session Killer
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await user.reload();
      print("✅ Session Verified: ${user.uid}");
    }
  } catch (e) {
    print("🧟 Zombie Session Detected! Killing... Error: $e");
    await FirebaseAuth.instance.signOut();
  }

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    NotificationService().initialize();
    setupInteractedMessage();
  }

  Future<void> setupInteractedMessage() async {
    RemoteMessage? initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageNavigation(initialMessage);
    }
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageNavigation);
  }

  void _handleMessageNavigation(RemoteMessage message) {
    final type = message.data['type'];
    if (type == 'inventory_alert') {
      navigatorKey.currentState
          ?.push(MaterialPageRoute(builder: (_) => const InventoryScreen()));
    } else if (type == 'daily_summary') {
      navigatorKey.currentState
          ?.push(MaterialPageRoute(builder: (_) => const AnalyticsScreen()));
    } else if (type == 'subscription_warning') {
      navigatorKey.currentState
          ?.push(MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => AppAuthProvider()),
        ChangeNotifierProvider(
            create: (_) => BranchProvider()), // <-- NEW BRANCH PROVIDER
        ChangeNotifierProvider(
            create: (_) =>
                ShopProvider()), // 🧠 THE FIX: Global Brain is now active!// 🧠 THE FIX: Global Brain is now active!
        ProxyProvider<AppAuthProvider, ActivityLoggerService>(
          update: (context, auth, previous) => ActivityLoggerService(auth),
        ),
        // 🔥 THE FIX: ApiService now listens to BOTH Auth (Store ID) and BranchProv (Branch ID)
        ProxyProvider2<AppAuthProvider, BranchProvider, ApiService>(
          update: (context, auth, branchProv, previousApiService) => ApiService(auth, branchProv),
        ),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          final localeProvider = Provider.of<LocaleProvider>(context);
          return MaterialApp(
            navigatorKey: navigatorKey,
            title: 'HantiKaab',
            theme: themeProvider.isDarkMode
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            locale: localeProvider.locale,
            supportedLocales: L10n.all,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            debugShowCheckedModeBanner: false,
            // 🛡️ THE FIX: App starts at the Gateway to decide between Shop or Admin mode
            home: const GatewayScreen(),
          );
        },
      ),
    );
  }
}

// 🛡️ THE LOADING SCREEN
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

// 🛡️ THE SUBSCRIPTION EXPIRED UI
class SubscriptionExpiredScreen extends StatefulWidget {
  final String? planId;
  const SubscriptionExpiredScreen({super.key, this.planId});

  @override
  State<SubscriptionExpiredScreen> createState() =>
      _SubscriptionExpiredScreenState();
}

class _SubscriptionExpiredScreenState extends State<SubscriptionExpiredScreen> {
  bool _isSomali = false;

  String _t(String en, String so) => _isSomali ? so : en;

  Future<void> _launchCall() async {
    final Uri url = Uri.parse("tel:+252633227084");
    if (await canLaunchUrl(url)) await launchUrl(url);
  }

  Future<void> _launchWhatsApp() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final userName = authProvider.user?.name ?? 'Unknown User';
    final storeId = authProvider.storeId ?? 'Unknown Store';

    final String message =
        "Hello Hantikaab, my name is $userName (Store ID: $storeId). My subscription has expired and I would like to renew.";
    final String encodedMessage = Uri.encodeComponent(message);
    final Uri url =
        Uri.parse("https://wa.me/252653227084?text=$encodedMessage");

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isTrial = widget.planId == 'trial';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Text("English",
                    style: GoogleFonts.poppins(
                        color: !_isSomali ? Colors.black : Colors.grey,
                        fontWeight: FontWeight.bold)),
                Switch(
                    value: _isSomali,
                    activeColor: Colors.blue,
                    onChanged: (val) => setState(() => _isSomali = val)),
                Text("Somali",
                    style: GoogleFonts.poppins(
                        color: _isSomali ? Colors.black : Colors.grey,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          )
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Ionicons.alert_circle_outline,
                  size: 100, color: Colors.red.shade700),
              const SizedBox(height: 24),
              Text(
                isTrial
                    ? _t('Free Trial Ended', 'Tijaabadii Waa Dhamaatay')
                    : _t('Subscription Expired', 'Rukunkaagu Wuu Dhacay'),
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87),
              ),
              const SizedBox(height: 16),
              Text(
                isTrial
                    ? _t(
                        'Your free trial has ended. Please subscribe to a plan to continue.',
                        'Wakhtigii tijaabada bilaashka ahaa wuu dhamaaday. Fadlan rukun sameyso si aad u sii wadato.')
                    : _t(
                        'Your plan has expired. Please renew your subscription to continue using Hantikaab.',
                        'Rukunkaagii wuu dhacay. Fadlan cusbooneysii si aad u sii isticmaasho Hantikaab.'),
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 16, color: Colors.black54),
              ),
              const SizedBox(height: 40),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _launchWhatsApp,
                      icon: const Icon(Ionicons.logo_whatsapp, size: 24),
                      label: Text("WhatsApp",
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _launchCall,
                      icon: const Icon(Ionicons.call, size: 24),
                      label: Text(_t("Call", "Wac"),
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (context) => const SubscriptionScreen()));
                  },
                  icon: const Icon(Icons.payment),
                  label: Text(isTrial
                      ? _t('Subscribe Now', 'IsDiiwaangeli Hadda')
                      : _t('Renew Subscription', 'Cusbooneysii Rukunka')),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(color: Colors.red.shade700, width: 2),
                    foregroundColor: Colors.red.shade700,
                    textStyle: GoogleFonts.poppins(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  Provider.of<AppAuthProvider>(context, listen: false)
                      .signOut();
                },
                child: Text(_t('Logout', 'Ka Bax')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
