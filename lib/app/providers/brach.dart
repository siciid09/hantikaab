import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';

class BranchProvider extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  List<Branch> _branches = [];
  Branch? _currentBranch;
  bool _isLoading = false;

  // 🔒 PRODUCTION LOCK: Prevents crashes if provider is updated while closing app
  bool _isDisposed = false;

  // 🔒 FUTURE-PROOF: Unmodifiable list prevents accidental UI mutations
  UnmodifiableListView<Branch> get branches => UnmodifiableListView(_branches);
  Branch? get currentBranch => _currentBranch;
  bool get isLoading => _isLoading;

  // Admin check for "All Branches" view
  bool get isGlobal => _currentBranch?.id == 'all';

  // Use this before any write action (sale, add product, add debt, etc.)
  bool get isTransactable =>
      _currentBranch != null && _currentBranch!.id != 'all';

  // Smart Cache Locks (Keeps Firebase Costs at 1 Read)
  String? _lastStoreId;
  String? _lastRole;
  bool _hasFetchedOnce = false;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  // Safe notifier prevents "called after dispose" crashes
  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  // ------------------------------------------------------------------------
  // 1. SILENTLY FETCH WAREHOUSES (Strict Parity with Next.js)
  // ------------------------------------------------------------------------
  Future<void> fetchBranches(
      String storeId, String role, String assignedBranchId,
      {bool forceFetch = false}) async {
    if (storeId.isEmpty) return;

    // 🔥 COST OPTIMIZATION: Prevent redundant fetches. Costs strictly 1 Read per session/role!
    if (!forceFetch &&
        _hasFetchedOnce &&
        _lastStoreId == storeId &&
        _lastRole == role) {
      return;
    }

    _lastStoreId = storeId;
    _lastRole = role;

    try {
      // Only show spinner on initial load to keep UI smooth on background refreshes
      if (!_hasFetchedOnce) {
        _isLoading = true;
        _safeNotify();
      }

      // 🔥 HYBRID FETCH: Uses serverAndCache to load instantly with 0 cost if recently read
      var snapshot = await _firestore
          .collection('warehouses')
          .where('storeId', isEqualTo: storeId)
          .get(const GetOptions(source: Source.serverAndCache));

      _hasFetchedOnce = true;

      // Safely map documents to Branch objects
      List<Branch> fetchedBranches =
          snapshot.docs.map((doc) => Branch.fromFirestore(doc)).toList();

      bool isAdminOrManager = role == 'admin' || role == 'manager';

      if (isAdminOrManager) {
        // ADMIN/MANAGER VIEW: Gets the "All Branches" global option
        _branches = [
          Branch(
            id: 'all',
            storeId: storeId,
            name: 'All Branches',
            address: 'Global Overview',
          ),
          ...fetchedBranches
        ];
      } else {
        // STANDARD USER VIEW: Permanently locked to their assigned warehouse
        _branches =
            fetchedBranches.where((b) => b.id == assignedBranchId).toList();

        // Fallback if assigned branch is missing/deleted
        if (_branches.isEmpty && fetchedBranches.isNotEmpty) {
          _branches = [fetchedBranches.first];
        }
      }

      // 🔥 CRITICAL REFERENCE SYNC: Prevents "Silent Crashes" in Dropdowns
      String targetId = _currentBranch?.id ?? assignedBranchId;
      try {
        _currentBranch = _branches.firstWhere((b) => b.id == targetId);
      } catch (e) {
        _currentBranch = _branches.isNotEmpty ? _branches.first : null;
      }
    } catch (e) {
      debugPrint("❌ [BranchProvider] Error fetching branches: $e");
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  // ------------------------------------------------------------------------
  // 2. SWITCH ACTIVE BRANCH (Role-Secured)
  // ------------------------------------------------------------------------
  void switchBranch(Branch newBranch, [String? role]) {
    // 🔒 PRODUCTION LOCK: Since _branches is already securely populated by fetchBranches
    // based on the user's actual network role, we just need to verify the branch is in the list.
    if (_branches.any((b) => b.id == newBranch.id)) {
      _currentBranch = newBranch;
      _safeNotify();
    } else {
      debugPrint("⚠️ [BranchProvider] Attempted to switch to unlisted branch.");
    }
  }

  // ------------------------------------------------------------------------
  // 3. SMART CHECK & CREATE BRANCH
  // ------------------------------------------------------------------------
  Future<bool> createNewBranch({
    required BuildContext context,
    required String storeId,
    required String branchName,
    required String planId,
    required String role,
    required String assignedBranchId,
  }) async {
    String plan = planId.toLowerCase();

    // Check subscription limit (Example logic, adjust to your actual plan names)
    if (plan == 'invalid_plan_example') {
      _showError(context, "Upgrade your plan to add multiple locations!");
      return false;
    }

    try {
      // 🔥 ROOT COLLECTION PARITY: Matching Next.js route.ts payload
      await _firestore.collection('warehouses').add({
        'storeId': storeId,
        'name': branchName.trim(),
        'phone': '',
        'address': '',
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Force refresh the branch list so the UI updates immediately
      await fetchBranches(storeId, role, assignedBranchId, forceFetch: true);

      return true;
    } catch (e) {
      debugPrint("❌ [BranchProvider] Error creating branch: $e");
      _showError(context, "Error adding location. Please check connection.");
      return false;
    }
  }

  // ------------------------------------------------------------------------
  // 4. WIPE DATA (Call this when the user logs out)
  // ------------------------------------------------------------------------
  void clear() {
    _branches = [];
    _currentBranch = null;

    // 🔒 PRODUCTION LOCK: Clear the memory caches so new logins fetch fresh data
    _lastStoreId = null;
    _lastRole = null;
    _hasFetchedOnce = false;

    _safeNotify();
  }

  // Helper for clean UI messages
  void _showError(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
