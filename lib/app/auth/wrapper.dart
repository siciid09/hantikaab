// lib/app/screens/wrapper.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';

import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/auth/logins.dart';
import 'package:hantikaab/app/screens/maincont.dart';
import 'package:hantikaab/main.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppAuthProvider>(
      builder: (context, authProvider, child) {
        switch (authProvider.status) {
          case AuthStatus.authenticated:
          case AuthStatus
                .offline_authenticated: // ⚡ NEW: Allows instant UI unlock from cache
            if (authProvider.isSubscriptionActive) {
              return const MainScreen();
            } else {
              return SubscriptionExpiredScreen(
                  planId: authProvider.subscription?.planId);
            }
          case AuthStatus.unauthenticated:
            return const AuthScreen();
          case AuthStatus.error:
            return _buildErrorScreen(authProvider);
          case AuthStatus.loading_data:
          case AuthStatus.authenticating:
          case AuthStatus.uninitialized:
          default:
            return const LoadingScreen();
        }
      },
    );
  }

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
