import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CurrencyManager extends ChangeNotifier {
  // 1. Default fallback currencies (in case the user has bad internet)
  List<String> _availableCurrencies = ['USD', 'SLSH', 'SOS', 'KES', 'ETB'];
  bool _isLoading = true;

  // Getters for the UI to read
  List<String> get availableCurrencies => _availableCurrencies;
  bool get isLoading => _isLoading;

  // 2. Fetch from Firestore (Call this once when app starts)
  Future<void> fetchCurrencies() async {
    _isLoading = true;
    // notifyListeners(); // Optional: Tell UI we are loading

    try {
      final snap = await FirebaseFirestore.instance.collection('currencies').get();

      if (snap.docs.isNotEmpty) {
        // Extract currency codes (uses the 'code' field, or falls back to Document ID)
        final fetchedCurrencies = snap.docs.map((doc) {
          final data = doc.data();
          return (data['code'] ?? doc.id).toString().toUpperCase().trim();
        }).toList();

        // Combine defaults with fetched currencies and remove duplicates using a Set {}
        final combinedSet = <String>{..._availableCurrencies, ...fetchedCurrencies};
        _availableCurrencies = combinedSet.toList();
      }
    } catch (e) {
      debugPrint('Error fetching currencies: $e');
    } finally {
      _isLoading = false;
      notifyListeners(); // 🔥 Magically tells ALL pages to update with the new currencies!
    }
  }

  // 3. Helper to add a custom currency immediately (e.g., from Settings or Registration)
  void addCustomCurrency(String newCurrency) {
    final cleanCurrency = newCurrency.trim().toUpperCase();
    if (cleanCurrency.isNotEmpty && !_availableCurrencies.contains(cleanCurrency)) {
      _availableCurrencies.add(cleanCurrency);
      notifyListeners();
    }
  }
}