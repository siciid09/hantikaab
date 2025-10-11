// File: lib/data/firestore_seeder.dart
// This script automatically populates your Firestore database with sample data.
// CORRECTED: Updated faker syntax to resolve the 'commerce' error.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:faker/faker.dart';
import 'dart:math';

class FirestoreSeeder {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Faker _faker = Faker();
  final Random _random = Random();

  Future<void> seedDatabase() async {
    print("--- STARTING DATABASE SEEDING ---");

    // --- 1. Stores ---
    print("Seeding stores...");
    final storeId = _faker.guid.guid();
    await _firestore.collection('stores').doc(storeId).set({
      'name': 'HantiBile Electronics',
      'category': 'electronics',
      'address': _faker.address.streetAddress(),
      'contactInfo': _faker.phoneNumber.us(),
      'subscriptionType': 'lifetime',
      'subscriptionExpiryDate': Timestamp.fromDate(DateTime(2099, 12, 31)),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // --- 2. Users ---
    print("Seeding users...");
    final userId = _faker.guid.guid();
    await _firestore.collection('users').doc(userId).set({
      'name': 'Admin User',
      'phone': _faker.phoneNumber.us(),
      'email': 'admin@hantibile.com',
      'role': 'admin',
      'status': 'approved',
      'storeId': storeId,
      'lastLogin': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // --- 3. Categories ---
    print("Seeding categories...");
    final categoryId = _faker.guid.guid();
    await _firestore.collection('categories').doc(categoryId).set({
      'name': 'General Expenses',
      'type': 'expense',
      'description': 'Default expense category',
      'storeId': storeId,
    });

    // --- 4. Products ---
    print("Seeding products...");
    for (int i = 0; i < 10; i++) {
      await _firestore.collection('products').add({
        // --- CORRECTED LINE ---
        'name': _faker.lorem.words(2).join(' '), // Using a valid faker method
        'sku': _faker.randomGenerator.string(8, min: 8),
        'categoryId': categoryId,
        'price': _faker.randomGenerator.decimal(scale: 100, min: 20),
        'costPrice': _faker.randomGenerator.decimal(scale: 80, min: 10),
        'stockQuantity': _faker.randomGenerator.integer(100, min: 5),
        'lowStockThreshold': 10,
        'storeId': storeId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    // --- 5. Sales ---
    print("Seeding sales...");
    await _firestore.collection('sales').add({
      'storeId': storeId,
      'userId': userId,
      'date': Timestamp.now(),
      'items': [
        {'productId': 'sampleProductId1', 'quantity': 2, 'price': 50.0},
        {'productId': 'sampleProductId2', 'quantity': 1, 'price': 75.0},
      ],
      'totalAmount': 175.0,
      'paymentType': 'zaad',
      'status': 'completed',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // --- 6. Expenses ---
    print("Seeding expenses...");
    await _firestore.collection('expenses').add({
      'storeId': storeId,
      'userId': userId,
      'categoryId': categoryId,
      'amount': _faker.randomGenerator.decimal(scale: 200, min: 10),
      'paymentType': 'cash',
      'date': Timestamp.now(),
      'description': 'Office supplies',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // --- 7. Invoices ---
    print("Seeding invoices...");
    await _firestore.collection('invoices').add({
      'storeId': storeId,
      'customerName': _faker.person.name(),
      'customerWhatsApp': _faker.phoneNumber.us(),
      'date': Timestamp.now(),
      'items': [
        {'name': 'Sample Item', 'quantity': 2, 'price': 25.0}
      ],
      'total': 50.0,
      'paymentStatus': 'paid',
      'invoiceNumber': 'INV-2025-0001',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // --- 8. Debits (Deyn) ---
    print("Seeding debits...");
    await _firestore.collection('debits').add({
      'storeId': storeId,
      'clientName': _faker.person.name(),
      'clientPhone': _faker.phoneNumber.us(),
      'amountDue': 150.0,
      'dueDate':
          Timestamp.fromDate(DateTime.now().add(const Duration(days: 30))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    // --- 9. Activity Logs ---
    print("Seeding activity_logs...");
    await _firestore.collection('activity_logs').add({
      'storeId': storeId,
      'userId': userId,
      'actionType': 'seed_database',
      'collectionAffected': 'all',
      'details': {'message': 'Initial database seeding completed.'},
      'timestamp': FieldValue.serverTimestamp(),
    });

    // --- Seeding the rest of the collections with one sample document each ---
    print("Seeding remaining collections...");
    await _firestore
        .collection('payments')
        .add({'storeId': storeId, 'amount': 50.0, 'status': 'paid'});
    await _firestore.collection('inventory_alerts').add({
      'storeId': storeId,
      'productId': 'sampleProductId',
      'message': 'Low stock warning'
    });
    await _firestore
        .collection('settings')
        .doc(storeId)
        .set({'currency': 'USD', 'darkMode': false});
    await _firestore
        .collection('notifications')
        .add({'storeId': storeId, 'message': 'Welcome to HantiBile!'});
    await _firestore
        .collection('subscriptions')
        .add({'storeId': storeId, 'type': 'lifetime', 'status': 'active'});
    await _firestore.collection('roles_permissions').add({
      'roleName': 'admin',
      'permissions': ['all']
    });
    await _firestore
        .collection('discounts')
        .add({'storeId': storeId, 'code': 'SALE10', 'percentage': 10.0});
    await _firestore.collection('reports_cache').add({
      'storeId': storeId,
      'reportType': 'monthly_sales',
      'data': {'total': 5000}
    });

    print("--- DATABASE SEEDING COMPLETE ---");
  }
}
