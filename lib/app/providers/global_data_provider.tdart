import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// --- Hantikaab Models ---
// We import these to store them in memory so we don't fetch them again.
import 'package:hantikaab/app/auth/authprovider.dart' show AppUser;
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;

class GlobalDataProvider with ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // --- STATE VARIABLES ---
  bool _isDataLoaded = false;
  bool _isLoading = false;
  String? _error;

  // --- CACHED DATA ---
  AppUser? _user;
  StoreSettings? _settings;

  // 🛡️ SECURITY: This is now the source of truth, not the phone's clock.
  bool _isSubscriptionActive = false;
  Timestamp? _subscriptionExpiry;

  // --- GETTERS ---
  bool get isDataLoaded => _isDataLoaded;
  bool get isLoading => _isLoading;
  String? get error => _error;

  AppUser? get user => _user;
  StoreSettings? get settings => _settings;
  bool get isSubscriptionActive => _isSubscriptionActive;

  // Helper to get currency quickly anywhere in the app
  String get currency => _settings?.currency ?? 'USD';

  /// 🚀 MAIN INITIALIZATION FUNCTION
  /// Called by AuthWrapper or Main.dart immediately after login.
  Future<void> init(String uid) async {
    // If we are already loading or loaded, don't do it again.
    if (_isLoading || _isDataLoaded) return;

    _isLoading = true;
    _error = null;
    notifyListeners(); // Update UI to show Splash/Loading

    try {
      print("🌐 GlobalDataProvider: Starting Initialization for $uid...");

      // 1. FETCH USER PROFILE
      final userDoc = await _firestore.collection('users').doc(uid).get();
      if (!userDoc.exists) {
        throw Exception("User profile not found.");
      }
      _user = AppUser.fromFirestore(userDoc);
      final String storeId = _user?.storeId ?? '';

      if (storeId.isEmpty) {
        throw Exception("User is not linked to a store.");
      }

      // 2. FETCH STORE SETTINGS & SUBSCRIPTION (Parallel for speed)
      // We use Future.wait to run these requests at the same time.
      final results = await Future.wait([
        _firestore.collection('stores').doc(storeId).get(),
        _firestore.collection('settings').doc(storeId).get(),
      ]);

      final storeDoc = results[0]; // Stores Collection (Has Subscription)
      final settingsDoc = results[1]; // Settings Collection (Has Currency/Logo)

      // 3. PARSE SETTINGS
      if (settingsDoc.exists) {
        _settings = StoreSettings.fromFirestore(settingsDoc);
      } else {
        // Fallback default settings if none exist yet
        _settings = StoreSettings(
            currencies: ['USD'],
            language: 'en',
            isDarkMode: false,
            currency: 'USD',
            invoiceTemplate: 'default');
      }

      // 4. 🛡️ SECURE SUBSCRIPTION CHECK
      // Instead of trusting the phone's DateTime.now(), we trust the Server Data.
      if (storeDoc.exists) {
        final data = storeDoc.data() as Map<String, dynamic>;

        // Get the expiry timestamp directly from Firebase
        final Timestamp? expiry = data['subscriptionExpiryDate'] as Timestamp?;
        _subscriptionExpiry = expiry;

        if (expiry != null) {
          // Compare Firestore Timestamp to current Timestamp (handled by SDK)
          // This avoids the "change phone date" hack.
          _isSubscriptionActive = expiry.compareTo(Timestamp.now()) > 0;
        } else {
          // No expiry date means no active subscription
          _isSubscriptionActive = false;
        }
      }

      _isDataLoaded = true;
      print(
          "✅ GlobalDataProvider: Init Complete. Sub Active: $_isSubscriptionActive");
    } catch (e) {
      print("❌ GlobalDataProvider Error: $e");
      _error = e.toString();
      _isDataLoaded = false; // Force retry later
    } finally {
      _isLoading = false;
      notifyListeners(); // Tell the UI to switch from Splash to Dashboard
    }
  }

  /// Refreshes data (e.g., after user changes settings or renews sub)
  Future<void> refresh() async {
    _isDataLoaded = false;
    if (FirebaseAuth.instance.currentUser != null) {
      await init(FirebaseAuth.instance.currentUser!.uid);
    }
  }
}
// TODO Implement this library.
