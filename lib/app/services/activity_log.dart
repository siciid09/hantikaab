// lib/services/activity_logger_service.dart
// --- FULLY CORRECTED ---

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';

/// A dedicated service for logging user activities throughout the app.
/// This ensures all logs are consistent and managed from one place.
class ActivityLoggerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // --- ADDED: Reference to AuthProvider ---
  final AppAuthProvider _authProvider;

  // --- MODIFIED: Constructor now requires AppAuthProvider ---
  ActivityLoggerService(this._authProvider);

  /// Logs a specific action to the 'activities' collection in Firestore.
  ///
  /// - [description]: A clear description of the action (e.g., "Added new product: Laptop").
  Future<void> log(String description) async {
    // --- MODIFIED: Get user data directly from the provider ---
    final String? storeId = _authProvider.storeId;
    final String? userId = _authProvider.user?.uid;

    // --- THIS IS THE FIX ---
    // Your AppUser model uses 'name', not 'displayName'
    final String? userName =
        _authProvider.user?.name ?? _authProvider.user?.email;
    // --- END OF FIX ---

    // Prevent logging if essential information is missing.
    if (storeId == null ||
        userId == null ||
        storeId.isEmpty ||
        userId.isEmpty) {
      print(
          "ActivityLoggerService: Canceled logging due to missing storeId or userId (User may not be fully logged in yet).");
      return;
    }

    try {
      await _firestore.collection('activities').add({
        'storeId': storeId,
        'userId': userId,
        'userName': userName ?? 'Unknown User',
        'description': description,
        'timestamp':
            FieldValue.serverTimestamp(), // Use server time for accuracy
      });
      print("ActivityLoggerService: Logged '$description'");
    } catch (e) {
      // Log any errors to the console for debugging.
      print("Error logging activity: $e");
    }
  }
}
