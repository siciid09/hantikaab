// lib/app/services/debt_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';

/// A dedicated service to handle all Firestore operations for debts.
class DebtService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  DebtService({required this.storeId});

  Future<double> getTotalUnpaidDebts(DateTime startDate, DateTime endDate,
      {required String currency}) async {
    if (storeId.isEmpty) return 0.0;
    double total = 0.0;
    final querySnapshot = await _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('isPaid', isEqualTo: false)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    for (var doc in querySnapshot.docs) {
      total += (doc.data()['amountDue'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<double> getTotalPaidDebts(DateTime startDate, DateTime endDate,
      {required String currency}) async {
    if (storeId.isEmpty) return 0.0;
    double total = 0.0;
    final querySnapshot = await _firestore
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('category', isEqualTo: 'Debt Payment')
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .get();

    for (var doc in querySnapshot.docs) {
      total += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<Map<String, dynamic>> getDebtRecords({
    required String currency,
    String? sortBy,
    bool descending = false,
    String? statusFilter,
    String? searchQuery,
    DateTime? startDate,
    DateTime? endDate,
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    if (storeId.isEmpty) return {'records': [], 'lastDoc': null};
    Query query = _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency);

    if (statusFilter == 'paid') {
      query = query.where('isPaid', isEqualTo: true);
    } else if (statusFilter == 'unpaid') {
      query = query.where('isPaid', isEqualTo: false);
    }

    if (startDate != null) {
      query = query.where('createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
    }
    if (endDate != null) {
      query = query.where('createdAt',
          isLessThanOrEqualTo: Timestamp.fromDate(endDate));
    }

    if (sortBy == 'date') {
      query = query.orderBy('createdAt', descending: descending);
    } else if (sortBy == 'amount') {
      query = query.orderBy('amountDue', descending: descending);
    } else {
      query = query.orderBy('createdAt', descending: true);
    }

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    query = query.limit(limit);

    final snapshot = await query.get();
    List<DebtRecord> records =
        snapshot.docs.map((doc) => DebtRecord.fromFirestore(doc)).toList();

    if (searchQuery != null && searchQuery.isNotEmpty) {
      records = records
          .where((record) =>
              record.clientName
                  .toLowerCase()
                  .contains(searchQuery.toLowerCase()) ||
              record.clientPhone.contains(searchQuery))
          .toList();
    }

    return {
      'records': records,
      'lastDoc': snapshot.docs.isNotEmpty ? snapshot.docs.last : null,
    };
  }

  Future<List<TopCreditor>> getTopCreditors({required String currency}) async {
    if (storeId.isEmpty) return [];
    final querySnapshot = await _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('isPaid', isEqualTo: false)
        .get();

    Map<String, double> creditorSums = {};
    for (var doc in querySnapshot.docs) {
      final clientName = doc.data()['clientName'] ?? 'Unknown Creditor';
      final amount = (doc.data()['amountDue'] as num?)?.toDouble() ?? 0.0;
      creditorSums.update(clientName, (value) => value + amount,
          ifAbsent: () => amount);
    }

    List<TopCreditor> topCreditors = creditorSums.entries
        .map((entry) => TopCreditor(name: entry.key, totalDebt: entry.value))
        .toList();

    topCreditors.sort((a, b) => b.totalDebt.compareTo(a.totalDebt));
    return topCreditors.take(5).toList();
  }

  Future<List<DebtRecord>> getAllUnpaidDebts({required String currency}) async {
    if (storeId.isEmpty) return [];
    final snapshot = await _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('isPaid', isEqualTo: false)
        .get();
    return snapshot.docs.map((doc) => DebtRecord.fromFirestore(doc)).toList();
  }

  Future<Map<DateTime, double>> getMonthlyDebtTrend(
      DateTime startDate, DateTime endDate,
      {required String currency}) async {
    if (storeId.isEmpty) return {};
    final querySnapshot = await _firestore
        .collection('debits')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .where('isPaid', isEqualTo: false)
        .get();

    Map<DateTime, double> monthlyData = {};
    for (var doc in querySnapshot.docs) {
      final date = (doc.data()['createdAt'] as Timestamp).toDate();
      final amount = (doc.data()['amountDue'] as num?)?.toDouble() ?? 0.0;
      final monthStart = DateTime(date.year, date.month, 1);
      monthlyData.update(monthStart, (value) => value + amount,
          ifAbsent: () => amount);
    }
    return monthlyData;
  }

  Future<void> updateDebt(String debtId,
      {double? newAmountDue, bool? isPaid}) async {
    if (storeId.isEmpty) return;
    Map<String, dynamic> updates = {};
    if (newAmountDue != null) updates['amountDue'] = newAmountDue;
    if (isPaid != null) updates['isPaid'] = isPaid;
    await _firestore.collection('debits').doc(debtId).update(updates);
  }

  Future<void> deleteDebt(String debtId) async {
    if (storeId.isEmpty) return;
    await _firestore.collection('debits').doc(debtId).delete();
  }
}
// TODO Implement this library.
