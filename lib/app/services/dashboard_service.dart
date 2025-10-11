// lib/app/services/dashboard_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;

/// A dedicated service to handle all data fetching for the main dashboard.
/// This centralizes the business logic and keeps the UI clean.
class DashboardService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  DashboardService({required this.storeId});

  // --- NEW LIFETIME METRICS ---

  /// Fetches the sum of all incomes for all time for a specific currency.
  Future<double> getLifetimeTotalIncomes({required String currency}) async {
    if (storeId.isEmpty) return 0.0;
    double total = 0.0;
    final querySnapshot = await _firestore
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .get();

    for (var doc in querySnapshot.docs) {
      total += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  /// Fetches the sum of all expenses for all time for a specific currency.
  Future<double> getLifetimeTotalExpenses({required String currency}) async {
    if (storeId.isEmpty) return 0.0;
    double total = 0.0;
    final querySnapshot = await _firestore
        .collection('expenses')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .get();

    for (var doc in querySnapshot.docs) {
      total += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  // --- PERIOD-BASED METRICS ---

  /// Generic helper to get total amounts from a collection within a date range.
  Future<double> _getTotalAmount(
      String collection, DateTime start, DateTime end,
      {required String currency, String amountField = 'amount'}) async {
    if (storeId.isEmpty) return 0.0;
    final querySnapshot = await _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .get();

    double total = 0.0;
    for (var doc in querySnapshot.docs) {
      total += (doc.data()[amountField] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<double> getTotalIncomes(DateTime startDate, DateTime endDate,
          {required String currency}) =>
      _getTotalAmount('incomes', startDate, endDate, currency: currency);

  Future<double> getTotalExpenses(DateTime startDate, DateTime endDate,
          {required String currency}) =>
      _getTotalAmount('expenses', startDate, endDate, currency: currency);

  Future<double> getNewDebtsInPeriod(DateTime startDate, DateTime endDate,
          {required String currency}) =>
      _getTotalAmount('debits', startDate, endDate,
          currency: currency, amountField: 'amountDue');

  // --- REAL-TIME STREAMS FOR LISTS ---

  /// **REAL-TIME**: Gets a stream of products that are at or below their low stock threshold.
  Stream<List<TopSellingProduct>> getLowStockProducts() {
    if (storeId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('products')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) {
      final products = snapshot.docs
          .map((doc) => Product.fromFirestore(doc))
          .where((p) => p.quantity <= (p.lowStockThreshold ?? 5))
          .toList();
      products.sort((a, b) => a.quantity.compareTo(b.quantity));
      return products
          .map((p) => TopSellingProduct(name: p.name, unitsSold: p.quantity))
          .toList();
    });
  }

  /// **REAL-TIME**: Gets a stream of the top 5 selling products by units sold.
  Stream<List<TopSellingProduct>> getTopSellingProducts() {
    if (storeId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('sales')
        .where('storeId', isEqualTo: storeId)
        .orderBy('createdAt', descending: true)
        .limit(
            100) // Look at the last 100 sales for performance, adjust as needed
        .snapshots()
        .map((snapshot) {
      Map<String, int> productCounts = {};
      for (var doc in snapshot.docs) {
        final items = doc.data()['items'] as List<dynamic>? ?? [];
        for (var item in items) {
          final productName = item['productName'] as String;
          final quantity = (item['quantity'] as num).toInt();
          productCounts.update(productName, (value) => value + quantity,
              ifAbsent: () => quantity);
        }
      }
      final sortedProducts = productCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return sortedProducts
          .take(5)
          .map((e) => TopSellingProduct(name: e.key, unitsSold: e.value))
          .toList();
    });
  }

  /// **REAL-TIME**: Gets a stream of pending debts.
  Stream<List<PendingDebt>> getPendingDebts({required String currency}) {
    if (storeId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('isPaid', isEqualTo: false)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => PendingDebt.fromFirestore(doc))
            .toList());
  }

  /// Fetches the last 5 transactions (incomes and expenses) for the list.
  Future<List<RecentTransaction>> getRecentTransactions(
      {required String currency}) async {
    if (storeId.isEmpty) return [];
    final incomeQuery = _firestore
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(3)
        .get();

    final expenseQuery = _firestore
        .collection('expenses')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(3)
        .get();

    final results = await Future.wait([incomeQuery, expenseQuery]);
    final incomes = (results[0] as QuerySnapshot)
        .docs
        .map((d) => RecentTransaction.fromFirestore(d, 'income'));
    final expenses = (results[1] as QuerySnapshot)
        .docs
        .map((d) => RecentTransaction.fromFirestore(d, 'expense'));

    final allTransactions = [...incomes, ...expenses];
    allTransactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return allTransactions.take(5).toList();
  }

  // --- CHART DATA ---

  /// Generic helper to aggregate data for charts.
  Future<Map<DateTime, double>> _getDataForChart(
      String collection, DateTime startDate, DateTime endDate,
      {required String currency}) async {
    if (storeId.isEmpty) return {};
    final querySnapshot = await _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    Map<DateTime, double> aggregatedData = {};
    for (var doc in querySnapshot.docs) {
      final date = (doc.data()['createdAt'] as Timestamp).toDate();
      final day = DateTime(date.year, date.month, date.day);
      final amount = (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
      aggregatedData.update(day, (value) => value + amount,
          ifAbsent: () => amount);
    }
    return aggregatedData;
  }

  Future<Map<DateTime, double>> getIncomeDataForChart(
          DateTime startDate, DateTime endDate,
          {required String currency}) =>
      _getDataForChart('incomes', startDate, endDate, currency: currency);

  Future<Map<DateTime, double>> getExpenseDataForChart(
          DateTime startDate, DateTime endDate,
          {required String currency}) =>
      _getDataForChart('expenses', startDate, endDate, currency: currency);

  /// Aggregates expenses into sums by category for chart plotting.
  Future<Map<String, double>> getExpenseCategorySums(
      DateTime startDate, DateTime endDate,
      {required String currency}) async {
    if (storeId.isEmpty) return {};
    final querySnapshot = await _firestore
        .collection('expenses')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    Map<String, double> categorySums = {};
    for (var doc in querySnapshot.docs) {
      final category = doc.data()['category'] ?? 'Uncategorized';
      final amount = (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
      categorySums.update(category, (value) => value + amount,
          ifAbsent: () => amount);
    }
    return categorySums;
  }

  /// Provides a reactive stream of the store's settings.
  Stream<StoreSettings> settingsStream() {
    if (storeId.isEmpty) return Stream.value(StoreSettings());
    return _firestore
        .collection('settings')
        .where('storeId', isEqualTo: storeId)
        .limit(1)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        return StoreSettings.fromFirestore(snapshot.docs.first);
      }
      return StoreSettings();
    });
  }
}
