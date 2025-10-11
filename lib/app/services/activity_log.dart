// lib/services/activity_logger_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// A dedicated service for logging user activities throughout the app.
/// This ensures all logs are consistent and managed from one place.
class ActivityLoggerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Logs a specific action to the 'activities' collection in Firestore.
  ///
  /// - [storeId]: The ID of the store where the activity occurred.
  /// - [userId]: The ID of the user who performed the action.
  /// - [userName]: The name of the user, for easy display in the log.
  /// - [description]: A clear description of the action (e.g., "Added new product: Laptop").
  Future<void> log({
    required String? storeId,
    required String? userId,
    required String? userName,
    required String description,
  }) async {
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
        'description': description,
        'timestamp':
            FieldValue.serverTimestamp(), // Use server time for accuracy
      });
    } catch (e) {
      // Log any errors to the console for debugging.
      print("Error logging activity: $e");
    }
  }

  Future<void> logActivity(
      {required String storeId,
      required String userId,
      required String userName,
      required String description}) async {}
}
