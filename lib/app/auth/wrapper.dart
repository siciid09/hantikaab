// File: lib/screens/auth/auth_wrapper.dart
// This widget checks the user's authentication state and shows the correct screen.

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hantikaab/app/auth/login.dart';
import 'package:hantikaab/app/auth/logins.dart';
import 'package:hantikaab/app/screens/maincont.dart'; // Your main app screen with bottom nav

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // StreamBuilder listens to authentication changes in real-time
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // Show a loading indicator while checking
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // If the user is logged in (snapshot has data)
        if (snapshot.hasData) {
          // Show the main application
          return const MainScreen();
        }

        // If the user is not logged in
        return const AuthScreen();
      },
    );
  }
}
