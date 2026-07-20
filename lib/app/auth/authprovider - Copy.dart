// lib/app/auth/authprovider.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:hantikaab/app/utils/phone_utils.dart';

// =============================================================================
// 1. AUTH STATUS ENUM (The State Machine)
// =============================================================================
enum AuthStatus {
  uninitialized,
  authenticated,
  authenticating,
  unauthenticated,
  loading_data,
  error,
}

// =============================================================================
// 2. DATA MODELS
// =============================================================================

class AppUser {
  final String uid;
  final String? name;
  final String? email;
  final String? phone;
  final String? role;
  final String? storeId;

  AppUser({
    required this.uid,
    this.name,
    this.email,
    this.phone,
    this.role,
    this.storeId,
  });

  factory AppUser.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return AppUser(
      uid: doc.id,
      name: data['name'],
      email: data['email'],
      phone: data['phone'],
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
      expiryDate: data['subscriptionExpiryDate'] ?? Timestamp.now(),
      status: data['status'] ?? 'expired',
      userLimit: data['userLimit'] ?? 1,
      productLimit: data['productLimit'] ?? 10,
    );
  }
}

// =============================================================================
// 3. THE PROVIDER (The Brain)
// =============================================================================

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

  // Getters
  AppUser? get user => _user;
  String? get userId => _user?.uid;
  String? get storeId => _user?.storeId;
  StoreSubscription? get subscription => _subscription;
  AuthStatus get status => _status;
  String? get subscriptionPlanId => _subscription?.planId;
  String? get errorMessage => _errorMessage;

  AppAuthProvider() {
    _authListener = _auth.authStateChanges().listen(_onAuthStateChanged);
  }

  // 🛡️ Kill Firestore listeners BEFORE logout/switch
  void _clearAllListeners() {
    _userSubscription?.cancel();
    _storeSubscription?.cancel();
    _userSubscription = null;
    _storeSubscription = null;
  }

  // --- 1. CORE AUTH STATE LISTENER ---
  void _onAuthStateChanged(User? firebaseUser) {
    _clearAllListeners();

    if (firebaseUser == null) {
      _user = null;
      _subscription = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    } else {
      if (_status == AuthStatus.authenticated &&
          _user?.uid == firebaseUser.uid) {
        return;
      }

      _status = AuthStatus.loading_data;
      notifyListeners();

      _userSubscription = _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .snapshots()
          .listen((userDoc) {
        if (userDoc.exists) {
          _user = AppUser.fromFirestore(userDoc);
          _saveDeviceToken(firebaseUser.uid);

          if (_user?.storeId != null) {
            _listenToStore(_user!.storeId!);
          } else {
            _subscription = null;
            _status = AuthStatus.authenticated;
            notifyListeners();
          }
        } else {
          _user = null;
          _subscription = null;
          _status = AuthStatus.unauthenticated;
          notifyListeners();
        }
      }, onError: (e) {
        _status = AuthStatus.unauthenticated;
        notifyListeners();
      });
    }
  }

  // --- 2. STORE LISTENER (WITH SAFETY TIMER) ---
  void _listenToStore(String storeId) {
    _storeSubscription?.cancel();

    // 🛡️ SAFETY TIMER: If data takes too long, force an error to allow "Retry"
    Timer(const Duration(seconds: 10), () {
      if (_status == AuthStatus.loading_data) {
        _user = null;
        _subscription = null;
        _status = AuthStatus.error;
        _errorMessage = "Slow internet connection. Please retry.";
        notifyListeners();
      }
    });

    _storeSubscription = _firestore
        .collection('stores')
        .doc(storeId)
        .snapshots()
        .listen((storeDoc) {
      if (storeDoc.exists) {
        _subscription = StoreSubscription.fromFirestore(storeDoc);
      } else {
        _subscription = null;
      }

      _status = AuthStatus.authenticated;
      notifyListeners();
    }, onError: (e) {
      _errorMessage = "Unable to load store data.";
      _status = AuthStatus.error;
      notifyListeners();
    });
  }

  // --- 3. METHODS FOR REGISTRATION & LOGIN ---

  // 🛡️ CRITICAL FIX: Robust check for existing users
  // Checks both "+252..." and "252..." formats to prevent duplicate registrations/data loss
  Future<bool> checkUserExists(String phone) async {
    try {
      // 1. Clean the input phone (e.g. "+252 63..." -> "+25263...")
      String cleanPhone = phone.replaceAll(RegExp(r'[\s\-\(\)]'), '');

      // 2. Create variations to check against existing bad data
      // If user typed +252..., noPlus becomes 252...
      // If user typed 252..., withPlus becomes +252...
      String noPlus =
          cleanPhone.startsWith('+') ? cleanPhone.substring(1) : cleanPhone;
      String withPlus =
          cleanPhone.startsWith('+') ? cleanPhone : "+$cleanPhone";

      // 3. Check BOTH formats (Parallel check for speed)
      final results = await Future.wait([
        _firestore
            .collection('users')
            .where('phone', isEqualTo: withPlus)
            .limit(1)
            .get(),
        _firestore
            .collection('users')
            .where('phone', isEqualTo: noPlus)
            .limit(1)
            .get(),
      ]);

      // 4. If EITHER returns a doc, the user exists
      bool exists = results[0].docs.isNotEmpty || results[1].docs.isNotEmpty;

      return exists;
    } catch (e) {
      throw Exception("Connection failed. Please check your internet.");
    }
  }

  Future<String?> signInWithPhonePassword(String phone, String password) async {
    try {
      _status = AuthStatus.authenticating;
      notifyListeners();

      final email = PhoneUtils.makeEmail(phone);

      // 🛡️ TIMEOUT added to prevent hang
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

  // --- 4. UTILITY METHODS ---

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
        email: user.email!,
        password: currentPassword,
      );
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

  // 🛡️ UPDATED SIGNOUT: Deep Clean and UI State Reset
  Future<void> signOut() async {
    // 1. Manually force unauthenticated state to unlock UI threads (Aggressive Reset)
    _status = AuthStatus.unauthenticated;

    // 2. Kill all Firestore streams immediately
    _clearAllListeners();

    // 3. Wipe current memory
    _user = null;
    _subscription = null;
    _errorMessage = null;
    notifyListeners();

    // 4. Final Firebase Logout
    await _auth.signOut();
  }

  bool get isSubscriptionActive {
    if (_subscription == null) return false;
    if (_subscription!.status == 'trial' || _subscription!.status == 'active') {
      return _subscription!.expiryDate.toDate().isAfter(DateTime.now());
    }
    return false;
  }

  void retryLoading() {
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
    } catch (e) {
      // Ignore token errors
    }
  }

  @override
  void dispose() {
    _authListener?.cancel();
    _clearAllListeners();
    super.dispose();
  }
}