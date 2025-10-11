import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:hantikaab/app/models/sale_transaction.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/services/activity_log.dart';

/// A centralized service for all Firestore database operations in the app.
class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ActivityLoggerService _logger = ActivityLoggerService();

  final String storeId;
  final String userId;
  final String userName;

  FirestoreService({
    required this.storeId,
    required this.userId,
    required this.userName,
  });

  // NEW: In-memory cache to reduce Firestore reads and improve speed.
  final Map<String, dynamic> _cache = {};

  // =========================================================================
  // == STOCK HISTORY LOGGING
  // =========================================================================

  /// Logs a stock movement for a specific product into its sub-collection.
  Future<void> _logStockChange({
    required String productId,
    required num change,
    required num newQuantity,
    required String reason,
  }) async {
    if (storeId.isEmpty || userId.isEmpty) {
      print(
          "StockLoggerService: Canceled logging due to missing storeId or userId.");
      return;
    }
    try {
      await _db
          .collection('products')
          .doc(productId)
          .collection('stockHistory')
          .add({
        'change': change,
        'newQuantity': newQuantity,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'userId': userId,
        'userName': userName,
      });
    } catch (e) {
      print("Error logging stock change for product $productId: $e");
    }
  }

  // =========================================================================
  // == HIGH-LEVEL DATA FETCHING FOR SCREENS
  // =========================================================================

  /// Fetches all data needed for the Dashboard Screen.
  Future<Map<String, dynamic>> getDashboardData({
    required DateTime startDate,
    required DateTime endDate,
    required String currency,
    bool forceRefresh = false,
  }) async {
    final cacheKey =
        'dashboard_${startDate.toIso8601String()}_${endDate.toIso8601String()}_$currency';
    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }
    final results = await Future.wait([
      _getTotalAmount('incomes', startDate, endDate, currency,
          amountField: 'amount'),
      _getTotalAmount('expenses', startDate, endDate, currency,
          amountField: 'amount'),
      _getRecentTransactions(currency, 5),
      _getPendingDebts(currency, 5),
      _getTopSellingProducts(5),
      _getLowStockProducts(),
    ]);
    final data = {
      'totalIncomes': results[0] as double,
      'totalExpenses': results[1] as double,
      'recentTransactions': results[2] as List<RecentTransaction>,
      'pendingDebts': results[3] as List<Debt>,
      'topSellingProducts': results[4] as List<ProductSummary>,
      'lowStockProductsCount': (results[5] as List<ProductSummary>).length,
    };
    _cache[cacheKey] = data;
    return data;
  }

  // =========================================================================
  // == PRIVATE HELPERS & DETAILED QUERIES
  // =========================================================================

  Future<List<RecentTransaction>> _getRecentTransactions(
      String currency, int limit) async {
    final incomesSnapshot = await _db
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    List<RecentTransaction> transactions = [];
    for (var doc in incomesSnapshot.docs) {
      transactions.add(RecentTransaction(
        title: doc.data()['description'] ?? 'Dakhli',
        category: doc.data()['category'] ?? 'Qayb',
        amount: (doc.data()['amount'] as num?)?.toDouble() ?? 0.0,
        isIncome: true,
        createdAt: doc.data()['createdAt'] ?? Timestamp.now(),
      ));
    }
    final expensesSnapshot = await _db
        .collection('expenses')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    for (var doc in expensesSnapshot.docs) {
      transactions.add(RecentTransaction(
        title: doc.data()['description'] ?? 'Kharash',
        category: doc.data()['category'] ?? 'Qayb',
        amount: -((doc.data()['amount'] as num?)?.toDouble() ?? 0.0),
        isIncome: false,
        createdAt: doc.data()['createdAt'] ?? Timestamp.now(),
      ));
    }
    transactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return transactions.take(limit).toList();
  }

  Future<List<Debt>> _getPendingDebts(String currency, int limit) async {
    final snapshot = await _db
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('isPaid', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snapshot.docs.map((doc) => Debt.fromFirestore(doc)).toList();
  }

  Future<List<ProductSummary>> _getTopSellingProducts(int limit) async {
    final snapshot = await _db
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .orderBy('quantity', descending: true)
        .limit(limit)
        .get();
    return snapshot.docs
        .map((doc) => ProductSummary.fromProduct(Product.fromFirestore(doc)))
        .toList();
  }

  Future<List<ProductSummary>> _getLowStockProducts() async {
    final snapshot = await _db
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .get();
    return snapshot.docs
        .map((doc) => Product.fromFirestore(doc))
        .where(
            (product) => product.quantity <= (product.lowStockThreshold ?? 5))
        .map((product) => ProductSummary.fromProduct(product))
        .toList();
  }

  Future<double> _getTotalAmount(
      String collection, DateTime start, DateTime end, String currency,
      {String amountField = 'amount'}) async {
    var query = _db
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(end));
    final snapshot = await query.get();
    double total = 0.0;
    for (var doc in snapshot.docs) {
      total += (doc.data()[amountField] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  // =========================================================================
  // == WRITE & UPDATE OPERATIONS (CRUD)
  // =========================================================================
  Future<String> _getNextInvoiceNumber() async {
    final counterRef = _db.collection('stores').doc(storeId);
    return _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      if (!snapshot.exists || snapshot.data()?['invoiceCounter'] == null) {
        transaction.set(
            counterRef, {'invoiceCounter': 101}, SetOptions(merge: true));
        return "INV-101";
      }
      final newNumber = (snapshot.data()!['invoiceCounter'] as int) + 1;
      transaction.update(counterRef, {'invoiceCounter': newNumber});
      return "INV-$newNumber";
    });
  }

  Future<void> createInvoiceFromSale(SaleTransaction sale) async {
    if (storeId.isEmpty) return;
    try {
      String initialStatus;
      switch (sale.paymentType) {
        case 'dhamaan':
          initialStatus = 'Paid';
          break;
        case 'badh':
          initialStatus = 'Partial';
          break;
        case 'waxba':
          initialStatus = 'Unpaid';
          break;
        default:
          initialStatus = 'Unpaid';
      }

      String invoiceNumber = await _getNextInvoiceNumber();
      final invoiceRef = _db.collection('invoices').doc();

      await invoiceRef.set({
        'invoiceNumber': invoiceNumber,
        'saleIds': [sale.saleId],
        'customerName': sale.customerName,
        'customerPhone': sale.customerPhone,
        'invoiceDate': Timestamp.now(),
        'totalAmount': sale.totalAmount,
        'currency': sale.currency,
        'storeId': storeId,
        'documentType': 'INVOICE',
        'status': initialStatus,
      });
    } catch (e) {
      print("Error creating invoice from sale: $e");
      throw Exception("Failed to create invoice.");
    }
  }

  Stream<List<String>> getCategoryStream(String type) {
    if (storeId.isEmpty) return Stream.value([]);
    return _db
        .collection('categories')
        .where('storeId', isEqualTo: storeId)
        .where('type', isEqualTo: type)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => doc['name'] as String).toList());
  }

  Future<void> addCategory(String name, String type) async {
    await _db.collection('categories').add({
      'name': name,
      'type': type,
      'storeId': storeId,
      'createdAt': Timestamp.now(),
    });
    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description: "Added new $type category: '$name'",
    );
  }

  Future<String?> _uploadImage(File imageFile, String productId) async {
    try {
      final ref = _storage
          .ref()
          .child('product_images')
          .child('$storeId/$productId.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      print("Image Upload Error: $e");
      return null;
    }
  }

  Future<DocumentReference> addProduct(
      Map<String, dynamic> productData, File? imageFile) async {
    productData['storeId'] = storeId;
    productData['createdAt'] = FieldValue.serverTimestamp();
    productData['updatedAt'] = FieldValue.serverTimestamp();

    final docRef = await _db.collection('products').add(productData);

    if (imageFile != null) {
      String? imageUrl = await _uploadImage(imageFile, docRef.id);
      if (imageUrl != null) {
        await docRef.update({'imageUrl': imageUrl});
      }
    }

    await _logStockChange(
      productId: docRef.id,
      change: productData['quantity'] ?? 0,
      newQuantity: productData['quantity'] ?? 0,
      reason: "Initial stock added",
    );

    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description: "Added new product: '${productData['name']}'",
    );
    return docRef;
  }

  Future<DocumentReference> addIncome(Map<String, dynamic> incomeData) async {
    incomeData['storeId'] = storeId;
    incomeData['userId'] = userId;
    incomeData['createdAt'] = Timestamp.now();
    final docRef = await _db.collection('incomes').add(incomeData);
    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description:
          "Recorded income: ${incomeData['amount']} ${incomeData['currency']} for '${incomeData['description']}'",
    );
    return docRef;
  }

  Future<DocumentReference> addExpense(Map<String, dynamic> expenseData) async {
    expenseData['storeId'] = storeId;
    expenseData['userId'] = userId;
    expenseData['createdAt'] = Timestamp.now();
    final docRef = await _db.collection('expenses').add(expenseData);
    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description:
          "Recorded expense: ${expenseData['amount']} ${expenseData['currency']} for '${expenseData['description']}'",
    );
    return docRef;
  }

  Future<void> addDebt(Map<String, dynamic> debtData) async {
    debtData['storeId'] = storeId;
    debtData['userId'] = userId;
    debtData['isPaid'] = false;
    await _db.collection('debits').add(debtData);
    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description:
          "Recorded new debt for ${debtData['clientName']} of ${debtData['amountDue']} ${debtData['currency']}",
    );
  }

  // =========================================================================
  // == METHOD FOR THE REFACTORED SALE PAGE
  // =========================================================================

  /// Saves a complete sale transaction with all related operations.
  Future<String> saveSaleTransaction(SaleTransaction transaction) async {
    if (storeId.isEmpty || userId.isEmpty) {
      throw Exception(
          "StoreId or UserId is not available in FirestoreService.");
    }

    final docRef = _db.collection('sales').doc();
    transaction.saleId = docRef.id;

    final batch = _db.batch();
    Map<String, Map<String, dynamic>> productsToLog = {};

    // 1. Set the main sale document
    batch.set(docRef, transaction.toFirestore());

    // 2. Prepare stock updates for each item in the transaction
    for (var item in transaction.items) {
      if (item.productName.isNotEmpty) {
        final productQuery = await _db
            .collection('products')
            .where('storeId', isEqualTo: storeId)
            .where('name', isEqualTo: item.productName.trim())
            .limit(1)
            .get();

        if (productQuery.docs.isNotEmpty) {
          final productDoc = productQuery.docs.first;
          final currentQuantity = (productDoc.data())['quantity'] ?? 0;
          final newQuantity = currentQuantity - item.quantity;

          batch.update(productDoc.reference,
              {'quantity': FieldValue.increment(-item.quantity)});

          // Prepare data for logging after commit
          productsToLog[productDoc.id] = {
            'change': -item.quantity,
            'newQuantity': newQuantity,
            'reason':
                "Sale #${transaction.saleId?.substring(0, 6)} to ${transaction.customerName}"
          };
        }
      }
    }

    // 3. Create an income document if money was received
    if (transaction.amountToPay > 0) {
      final incomeRef = _db.collection('incomes').doc();
      batch.set(incomeRef, {
        'amount': transaction.amountToPay,
        'description': 'Sale to ${transaction.customerName}',
        'category': 'Sales',
        'createdAt': transaction.createdAt,
        'storeId': storeId,
        'userId': userId,
        'currency': transaction.currency,
        'paymentDetails': transaction.paymentDetails,
        'relatedSaleId': transaction.saleId,
      });
    }

    // 4. Create a debit document if there is outstanding debt
    if (transaction.debtAmount > 0) {
      final debitRef = _db.collection('debits').doc();
      batch.set(debitRef, {
        'clientName': transaction.customerName,
        'clientPhone': transaction.customerPhone,
        'amountDue': transaction.debtAmount,
        'reason':
            'Product purchase invoice #${transaction.saleId?.substring(0, 6)}',
        'createdAt': transaction.createdAt,
        'storeId': storeId,
        'userId': userId,
        'currency': transaction.currency,
        'relatedSaleId': transaction.saleId,
        'isPaid': false,
      });
    }

    // 5. Commit all database changes atomically
    await batch.commit();

    // 6. Log stock changes and general activity AFTER the commit is successful
    for (var entry in productsToLog.entries) {
      await _logStockChange(
        productId: entry.key,
        change: entry.value['change'],
        newQuantity: entry.value['newQuantity'],
        reason: entry.value['reason'],
      );
    }

    await _logger.log(
      storeId: storeId,
      userId: userId,
      userName: userName,
      description:
          "Recorded new sale (#${transaction.saleId?.substring(0, 6)}) for ${transaction.customerName} with ${transaction.items.length} items.",
    );

    return docRef.id;
  }
}
