// lib/app/auth/authprovider.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
// This now provides all the necessary models like Plan, StoreSubscription, and the SubscriptionService.
import 'package:hantikaab/app/screens/subscribtion.dart';

/// Represents the application's user model.
class AppUser {
  final String uid;
  final String? name;
  final String? email;
  final String? role;
  final String? storeId;

  AppUser({
    required this.uid,
    this.name,
    this.email,
    this.role,
    this.storeId,
  });

  factory AppUser.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return AppUser(
      uid: doc.id,
      name: data['name'],
      email: data['email'],
      role: data['role'],
      storeId: data['storeId'],
    );
  }
}

/// Enum to represent the detailed status of authentication.
enum AuthStatus {
  uninitialized,
  authenticating,
  unauthenticated,
  authenticated,
}

class AppAuthProvider with ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  AuthStatus _status = AuthStatus.uninitialized;
  AppUser? _appUser;
  StoreSubscription? _subscription;
  int _productCount = 0;
  int _userCount = 0;

  // This will hold the subscription plan details fetched from Firestore.
  final Map<String, Plan> _planCache = {};

  StreamSubscription<User?>? _authStateSubscription;
  StreamSubscription<DocumentSnapshot>? _userDocSubscription;
  StreamSubscription<QuerySnapshot>? _plansSubscription;
  StreamSubscription<DocumentSnapshot>? _storeSubscription;
  StreamSubscription<QuerySnapshot>? _productCountSubscription;
  StreamSubscription<QuerySnapshot>? _userCountSubscription;

  // --- Public Getters ---
  AuthStatus get status => _status;
  AppUser? get user => _appUser;
  StoreSubscription? get subscription => _subscription;
  String? get userId => _appUser?.uid;
  String? get storeId => _appUser?.storeId;

  bool get isSubscriptionActive {
    if (_subscription == null) {
      return false;
    }
    return (_subscription!.status == 'active' ||
            _subscription!.status == 'trial') &&
        _subscription!.expiryDate.toDate().isAfter(DateTime.now());
  }

  // --- CORRECTED: These methods now fetch the plan from the cache ---

  /// Fetches plan details from the cache. Returns a default empty plan if not found.
  Plan _getPlanById(String planId) {
    return _planCache[planId] ??
        Plan(
            id: 'unknown',
            name: 'Unknown',
            productLimit: 0,
            userLimit: 0,
            // Default values to prevent crashes
            price: 0,
            durationDays: 0,
            support: false,
            billingCycle: 'none',
            icon: Icons.error,
            color: Colors.grey);
  }

  /// Checks if the user can add a new product based on their plan.
  bool canAddProduct() {
    // Get the current plan ID or default to 'trial' if there's no subscription info.
    final planId = _subscription?.planId ?? 'trial';
    final plan = _getPlanById(planId);

    // A limit of -1 or a very high number means unlimited.
    if (plan.productLimit < 0 || plan.productLimit > 99999) return true;

    return _productCount < plan.productLimit;
  }

  /// Checks if the user can add a new team member based on their plan.
  bool canAddUser() {
    // Get the current plan ID or default to 'trial' if there's no subscription info.
    final planId = _subscription?.planId ?? 'trial';
    final plan = _getPlanById(planId);

    // A limit of -1 or a very high number means unlimited.
    if (plan.userLimit < 0 || plan.userLimit > 99999) return true;

    return _userCount < plan.userLimit;
  }

  AppAuthProvider() {
    _status = AuthStatus.authenticating;
    // Fetch all plans from Firestore and cache them
    _fetchAllPlans();
    _authStateSubscription =
        _auth.authStateChanges().listen(_onAuthStateChanged);
  }

  Future<void> _fetchAllPlans() async {
    _plansSubscription =
        _firestore.collection('plans').snapshots().listen((snapshot) {
      _planCache.clear();
      for (var doc in snapshot.docs) {
        final plan = Plan.fromFirestore(doc);
        _planCache[plan.id] = plan;
      }
      notifyListeners(); // Notify listeners in case UI depends on plan data
    });
  }

  Future<void> _onAuthStateChanged(User? firebaseUser) async {
    await _cancelSubscriptions();

    if (firebaseUser == null) {
      _appUser = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return;
    }

    _status = AuthStatus.authenticating;
    notifyListeners();

    _userDocSubscription = _firestore
        .collection('users')
        .doc(firebaseUser.uid)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists) {
        _appUser = AppUser.fromFirestore(snapshot);
        _listenToStoreData(); // Once we have the user and their storeId, listen to everything else.
        _status = AuthStatus.authenticated;
      } else {
        _appUser = null;
        _status = AuthStatus.unauthenticated;
      }
      notifyListeners();
    }, onError: (error) {
      print("Error listening to user document: $error");
      _appUser = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    });
  }

  /// Listens to all data related to the user's store.
  void _listenToStoreData() {
    if (_appUser?.storeId == null || _appUser!.storeId!.isEmpty) return;

    final storeId = _appUser!.storeId!;

    // Listen to subscription changes directly from the store document
    _storeSubscription =
        _firestore.collection('stores').doc(storeId).snapshots().listen((doc) {
      if (doc.exists) {
        _subscription = StoreSubscription.fromFirestore(doc);
        notifyListeners();
      }
    });

    // Listen to product count changes
    _productCountSubscription = _firestore
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen((snapshot) {
      _productCount = snapshot.size;
      notifyListeners();
    });

    // Listen to user count changes
    _userCountSubscription = _firestore
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .listen((snapshot) {
      _userCount = snapshot.size;
      notifyListeners();
    });
  }

  Future<void> _cancelSubscriptions() async {
    await _userDocSubscription?.cancel();
    await _storeSubscription?.cancel();
    await _productCountSubscription?.cancel();
    await _userCountSubscription?.cancel();
  }

  @override
  void dispose() {
    _authStateSubscription?.cancel();
    _plansSubscription?.cancel();
    _cancelSubscriptions();
    super.dispose();
  }
}
