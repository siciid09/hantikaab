// lib/app/auth/authprovider.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart'; // ⚡ ADDED: For instant cache boot
import 'package:hantikaab/app/utils/phone_utils.dart';

enum AuthStatus {
  uninitialized,
  offline_authenticated, // ⚡ NEW: Allows instant boot from local cache
  authenticated,
  authenticating,
  unauthenticated,
  loading_data,
  error,
}

class AppUser {
  final String uid;
  final String? name;
  final String? email;
  final String? phone;
  final String? role;
  final String? storeId;
  final String? assignedBranchId; // 🔥 1. ADD THIS
  AppUser({
    required this.uid,
    this.name,
    this.email,
    this.phone,
    this.role,
    this.assignedBranchId, // 🔥 2. ADD THIS
    this.storeId,
  });

  factory AppUser.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return AppUser(
      uid: doc.id,
      name: data['name'],
      email: data['email'],
      phone: data['phone'],
      assignedBranchId: data['assignedBranchId'], // 🔥 3. ADD THIS
      role: data['role'],
      storeId: data['storeId'],
    );
  }
}

class StoreSubscription {
  final String planId;
  final Timestamp expiryDate;
  final String status;
  final int userLimit;
  final int productLimit;

  StoreSubscription({
    required this.planId,
    required this.expiryDate,
    required this.status,
    this.userLimit = 1,
    this.productLimit = 10,
  });

  factory StoreSubscription.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSubscription(
      planId: data['subscriptionType'] ?? 'trial',
      expiryDate: data['subscriptionExpiryDate'] is Timestamp
          ? data['subscriptionExpiryDate']
          : Timestamp.now(),
      status: data['status'] ?? 'expired',
      userLimit: data['userLimit'] ?? 1,
      productLimit: data['productLimit'] ?? 10,
    );
  }
}

class AppAuthProvider with ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  AppUser? _user;
  StoreSubscription? _subscription;
  StreamSubscription? _userSubscription;
  StreamSubscription? _storeSubscription;
  StreamSubscription? _authListener;

  AuthStatus _status = AuthStatus.uninitialized;
  String? _errorMessage;

  AppUser? get user => _user;
  String? get userId => _user?.uid;
  String? get storeId => _user?.storeId;
  StoreSubscription? get subscription => _subscription;
  AuthStatus get status => _status;
  String? get subscriptionPlanId => _subscription?.planId;
  String? get errorMessage => _errorMessage;

  AppAuthProvider() {
    _loadFromCache(); // ⚡ NEW: Attempt instant cache boot as soon as app opens
    _authListener = _auth.authStateChanges().listen(_onAuthStateChanged);
  }

  // ⚡ ==========================================
  // ⚡ CACHE MANAGEMENT ENGINE (INSTANT BOOT)
  // ⚡ ==========================================
  Future<void> _loadFromCache() async {
    final prefs = await SharedPreferences.getInstance();

    final uid = prefs.getString('cache_uid');
    final storeIdStr = prefs.getString('cache_storeId');
    final expiryStr = prefs.getString('cache_sub_expiry');
    final subStatus = prefs.getString('cache_sub_status') ?? 'expired';

    // If cached data exists, try to boot instantly
    if (uid != null && storeIdStr != null && expiryStr != null) {
      final expiryDate = DateTime.parse(expiryStr);

      _user = AppUser(uid: uid, storeId: storeIdStr);
      _subscription = StoreSubscription(
        planId: 'cached',
        expiryDate: Timestamp.fromDate(expiryDate),
        status: subStatus,
      );

      // SECURITY: Only unlock offline if the cached expiry is in the future
      if (expiryDate.isAfter(DateTime.now())) {
        _status = AuthStatus.offline_authenticated;
        notifyListeners(); // BOOM! UI unlocks instantly.
      }
    }
  }

  Future<void> _saveToCache() async {
    if (_user == null || _subscription == null) return;
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('cache_uid', _user!.uid);
    if (_user!.storeId != null) {
      await prefs.setString('cache_storeId', _user!.storeId!);
    }
    await prefs.setString('cache_sub_expiry',
        _subscription!.expiryDate.toDate().toIso8601String());
    await prefs.setString('cache_sub_status', _subscription!.status);
  }

  Future<void> _clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cache_uid');
    await prefs.remove('cache_storeId');
    await prefs.remove('cache_sub_expiry');
    await prefs.remove('cache_sub_status');
  }
  // ==============================================

  void _clearAllListeners() {
    _userSubscription?.cancel();
    _storeSubscription?.cancel();
    _userSubscription = null;
    _storeSubscription = null;
  }

  // --- 1. CORE AUTH LISTENER (BACKGROUND SYNC) ---
  void _onAuthStateChanged(User? firebaseUser) {
    _clearAllListeners();

    if (firebaseUser == null) {
      _user = null;
      _subscription = null;
      _status = AuthStatus.unauthenticated;
      _clearCache(); // ⚡ NEW: Wipe cache if completely logged out
      notifyListeners();
      return;
    }

    // ⚡ NEW: Only show loading screen if we didn't already open from cache
    if (_status != AuthStatus.offline_authenticated) {
      _status = AuthStatus.loading_data;
      notifyListeners();
    }

    _userSubscription = _firestore
        .collection('users')
        .doc(firebaseUser.uid)
        .snapshots()
        .listen((userDoc) {
      if (userDoc.exists) {
        try {
          _user = AppUser.fromFirestore(userDoc);
          _saveDeviceToken(firebaseUser.uid);

          if (_user!.storeId != null) {
            _listenToStore(_user!.storeId!);
          } else {
            _subscription = null;
            _status = AuthStatus.authenticated;
            notifyListeners();
          }
        } catch (e) {
          if (_status != AuthStatus.offline_authenticated) {
            _status = AuthStatus.error;
            _errorMessage = "Data error. Please restart the app.";
            notifyListeners();
          }
        }
      } else {
        signOut(); // User doc deleted
      }
    }, onError: (e) {
      if (_status != AuthStatus.offline_authenticated) {
        _status = AuthStatus.error;
        _errorMessage = "Connection lost. Please retry.";
        notifyListeners();
      }
    });
  }

  // --- 2. STORE LISTENER (BACKGROUND SYNC) ---
  void _listenToStore(String storeId) {
    _storeSubscription?.cancel();

    _storeSubscription = _firestore
        .collection('stores')
        .doc(storeId)
        .snapshots()
        .listen((storeDoc) {
      if (storeDoc.exists) {
        try {
          _subscription = StoreSubscription.fromFirestore(storeDoc);
          _status = AuthStatus.authenticated;
          _saveToCache(); // ⚡ NEW: Save the fresh data to cache silently
          notifyListeners();
        } catch (e) {
          if (_status != AuthStatus.offline_authenticated) {
            _status = AuthStatus.error;
            _errorMessage = "Store data error.";
            notifyListeners();
          }
        }
      } else {
        _subscription = null;
        _status = AuthStatus.authenticated;
        notifyListeners();
      }
    }, onError: (e) {
      if (_status != AuthStatus.offline_authenticated) {
        _status = AuthStatus.error;
        _errorMessage = "Unable to load store.";
        notifyListeners();
      }
    });
  }

  // --- 3. METHODS FOR REGISTRATION & LOGIN ---
  Future<bool> checkUserExists(String identifier) async {
    try {
      if (identifier.contains('@')) {
        final emailResult = await _firestore
            .collection('users')
            .where('email', isEqualTo: identifier.trim())
            .limit(1)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 8));
        return emailResult.docs.isNotEmpty;
      }

      String cleanPhone = identifier.replaceAll(RegExp(r'[\s\-\(\)]'), '');
      String noPlus =
          cleanPhone.startsWith('+') ? cleanPhone.substring(1) : cleanPhone;
      String withPlus =
          cleanPhone.startsWith('+') ? cleanPhone : "+$cleanPhone";

      final results = await Future.wait([
        _firestore
            .collection('users')
            .where('phone', isEqualTo: withPlus)
            .limit(1)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 8)),
        _firestore
            .collection('users')
            .where('phone', isEqualTo: noPlus)
            .limit(1)
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 8)),
      ]);

      return results[0].docs.isNotEmpty || results[1].docs.isNotEmpty;
    } catch (e) {
      throw Exception("Connection failed. Please check your internet.");
    }
  }

  Future<String?> signInWithPhonePassword(
      String identifier, String password) async {
    try {
      _status = AuthStatus.authenticating;
      notifyListeners();

      // Determine if the input is an email or phone number
      final email = identifier.contains('@')
          ? identifier.trim()
          : PhoneUtils.makeEmail(identifier);

      UserCredential cred = await _auth
          .signInWithEmailAndPassword(email: email, password: password)
          .timeout(const Duration(seconds: 15));
      if (cred.user != null) {
        _onAuthStateChanged(cred.user);
      }
      return null;
    } on FirebaseAuthException catch (e) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return e.message;
    } on TimeoutException {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return "Login timed out. Check your connection.";
    } catch (e) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return "An unknown error occurred.";
    }
  }

  Future<void> refreshUser() async {
    if (_auth.currentUser != null) {
      final doc = await _firestore
          .collection('users')
          .doc(_auth.currentUser!.uid)
          .get();
      if (doc.exists) {
        _user = AppUser.fromFirestore(doc);
        notifyListeners();
      }
    }
  }

  Future<String> getToken() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception("User not logged in");
    return await user.getIdToken(true) ?? "";
  }

  Future<void> updatePassword(
      String currentPassword, String newPassword) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null)
      throw Exception('No user signed in.');
    try {
      AuthCredential credential = EmailAuthProvider.credential(
          email: user.email!, password: currentPassword);
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw Exception(e.message ?? 'Failed to update password.');
    }
  }

  Future<void> sendPasswordResetEmail() async {
    final user = _auth.currentUser;
    if (user == null || user.email == null)
      throw Exception('No user email found.');
    await _auth.sendPasswordResetEmail(email: user.email!);
  }

  bool canAddProduct() => isSubscriptionActive;
  bool canAddUser() => isSubscriptionActive;

  Future<void> signOut() async {
    // 🔥 FIX: Sign out from Firebase FIRST to cleanly kill the server session.
    // This prevents Firestore from freezing the app with ghost connections.
    try {
      await _auth.signOut();
    } catch (_) {}

    _clearAllListeners();
    await _clearCache();
    _user = null;
    _subscription = null;
    _errorMessage = null;
    _status = AuthStatus.unauthenticated;

    // NOW notify the UI to show the Login Screen securely
    notifyListeners();
  }

  bool get isSubscriptionActive {
    if (_subscription == null) return false;
    // ⚡ UPDATED: Check for 'cached' status to allow offline access if time is valid
    if (_subscription!.status == 'trial' ||
        _subscription!.status == 'active' ||
        _subscription!.status == 'cached') {
      return _subscription!.expiryDate.toDate().isAfter(DateTime.now());
    }
    return false;
  }

  void retryLoading() {
    _status = AuthStatus.loading_data;
    notifyListeners();

    final user = _auth.currentUser;
    if (user != null) {
      _onAuthStateChanged(user);
    } else {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    }
  }

  Future<void> _saveDeviceToken(String uid) async {
    try {
      FirebaseMessaging messaging = FirebaseMessaging.instance;
      String? token = await messaging.getToken();
      if (token != null) {
        await _firestore.collection('users').doc(uid).update({
          'fcmToken': token,
          'lastTokenUpdate': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {}
  }

  @override
  void dispose() {
    _authListener?.cancel();
    _clearAllListeners();
    super.dispose();
  }
}
