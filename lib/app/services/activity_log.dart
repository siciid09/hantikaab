// lib/services/activity_logger_service.dart
// --- FULLY CORRECTED WITH LOCATION TAGGING ---

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';

/// A dedicated service for logging user activities throughout the app.
/// This ensures all logs are consistent and managed from one place.
class ActivityLoggerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AppAuthProvider _authProvider;

  ActivityLoggerService(this._authProvider);

  /// Logs a specific action to the 'activities' collection in Firestore.
  ///
  /// - [description]: A clear description of the action (e.g., "Added new product: Laptop").
  Future<void> log(String description) async {
    final String? storeId = _authProvider.storeId;
    final String? userId = _authProvider.user?.uid;
    final String? userName =
        _authProvider.user?.name ?? _authProvider.user?.email;

    // 🔥 LOCATION TAGGING: Get the user's assigned warehouse/branch
    // Defaults to 'all' if the user is a global Admin
    final String branchId = _authProvider.user?.assignedBranchId ?? 'all';

    // Prevent logging if essential information is missing.
    if (storeId == null ||
        userId == null ||
        storeId.isEmpty ||
        userId.isEmpty) {
      print(
          "ActivityLoggerService: Canceled logging due to missing storeId or userId.");
      return;
    }

    try {
      await _firestore.collection('activities').add({
        'storeId': storeId,
        'userId': userId,
        'userName': userName ?? 'Unknown User',
        'branchId':
            branchId, // 🔥 PARITY FIX: Allows Web Portal to filter logs by location
        'description': description,
        'timestamp': FieldValue.serverTimestamp(),
      });
      print(
          "ActivityLoggerService: Logged '$description' for branch '$branchId'");
    } catch (e) {
      print("Error logging activity: $e");
    }
  }
}
