import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'; // Ensure Branch model is here

class BranchProvider extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  List<Branch> _branches = [];
  Branch? _currentBranch;
  bool _isLoading = false;

  List<Branch> get branches => _branches;
  Branch? get currentBranch => _currentBranch;
  bool get isLoading => _isLoading;

  // ------------------------------------------------------------------------
  // 1. SILENTLY FETCH BRANCHES (No app-reloading!)
  // ------------------------------------------------------------------------
  Future<void> fetchBranches(String storeId) async {
    if (storeId.isEmpty) return;

    try {
      _isLoading = true;
      // We do not call notifyListeners() yet to prevent UI flickering

      var snapshot = await _firestore
          .collection('branches')
          .where('storeId', isEqualTo: storeId)
          .get();

      _branches =
          snapshot.docs.map((doc) => Branch.fromFirestore(doc)).toList();

      // Set default branch if none is currently selected
      if (_branches.isNotEmpty && _currentBranch == null) {
        _currentBranch = _branches.first;
      }
    } catch (e) {
      debugPrint("Error fetching branches: $e");
    } finally {
      _isLoading = false;
      notifyListeners(); // Update the UI dropdown instantly
    }
  }

  // ------------------------------------------------------------------------
  // 2. SWITCH ACTIVE BRANCH
  // ------------------------------------------------------------------------
  void switchBranch(Branch newBranch) {
    _currentBranch = newBranch;
    notifyListeners();
  }

  // ------------------------------------------------------------------------
  // 3. SMART CHECK & CREATE BRANCH (Isolated Logic)
  // ------------------------------------------------------------------------
  Future<bool> createNewBranch({
    required BuildContext context,
    required String storeId,
    required String branchName,
    required String planId,
  }) async {
    // --- SMART CHECK: Lowercase validation for Silver/Gold ---
    String plan = planId.toLowerCase();

    if (plan != 'gold' && plan != 'silver') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Upgrade to Silver or Gold to add multiple branches!"),
          backgroundColor: Colors.red,
        ),
      );
      return false; // Block creation
    }

    try {
      // 1. Save to Firebase
      await _firestore.collection('branches').add({
        'storeId': storeId,
        'name': branchName,
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Silently refresh the branch list so the UI updates
      await fetchBranches(storeId);

      return true; // Success
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text("Error adding branch: $e"),
            backgroundColor: Colors.red),
      );
      return false;
    }
  }

  // ------------------------------------------------------------------------
  // 4. WIPE DATA (Call this when the user logs out)
  // ------------------------------------------------------------------------
  void clear() {
    _branches = [];
    _currentBranch = null;
    notifyListeners();
  }
}
