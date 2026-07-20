// lib/app/screens/wrapper.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';

// --- IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/auth/logins.dart';
import 'package:hantikaab/app/screens/maincont.dart';
// 🛡️ IMPORT main.dart to access SubscriptionExpiredScreen and LoadingScreen
import 'package:hantikaab/main.dart';

// 🛡️ THE FIX: Changed to StatefulWidget to use WidgetsBindingObserver
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

// 🛡️ THE FOREGROUND PULSE: Listens for App Resumption
class _AuthWrapperState extends State<AuthWrapper> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // Register the observer to listen for lifecycle changes
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    // Clean up the observer when the widget is destroyed
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 🛡️ This triggers every time you reopen the app or return from the home screen
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

      // If the app is stuck on a loading screen, force a pulse check
      if (authProvider.status == AuthStatus.loading_data ||
          authProvider.status == AuthStatus.uninitialized) {
        debugPrint("🔄 App Resumed: Triggering safety pulse check...");
        authProvider.retryLoading(); // Re-verifies session immediately
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppAuthProvider>(
      builder: (context, authProvider, child) {
        switch (authProvider.status) {
          // CASE 1: LOGGED IN
          case AuthStatus.authenticated:
            // THE HARD GUARD: Checks subscription status
            if (authProvider.isSubscriptionActive) {
              return const MainScreen();
            } else {
              // Plan is expired. Block access.
              return SubscriptionExpiredScreen(
                  planId: authProvider.subscription?.planId);
            }

          // CASE 2: LOGGED OUT
          case AuthStatus.unauthenticated:
            return const AuthScreen();

          // CASE 3: INTERNET OR DATA FAILED
          case AuthStatus.error:
            return _buildErrorScreen(authProvider);

          // CASE 4: LOADING STATES
          case AuthStatus.loading_data:
          case AuthStatus.authenticating:
          case AuthStatus.uninitialized:
          default:
            // Show the loading spinner defined in main.dart
            return const LoadingScreen();
        }
      },
    );
  }

  // --- Helper Widget: Error UI ---
  Widget _buildErrorScreen(AppAuthProvider auth) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Ionicons.cloud_offline_outline,
                  size: 60, color: Colors.red.shade400),
              const SizedBox(height: 20),
              Text(
                "No Connection",
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                auth.errorMessage ?? "Check your internet connection.",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(color: Colors.grey),
              ),
              const SizedBox(height: 30),
              ElevatedButton.icon(
                onPressed: () => auth.retryLoading(),
                icon: const Icon(Ionicons.refresh),
                label: const Text("Retry Connection"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0b65dd),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
