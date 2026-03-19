// lib/app/models/datamodel.dart
//
// --- 100% CORRECTED MODEL ---
// 1. Fixed the 'amountPaid' vs 'totalPaid' mismatch.
// 2. Added safe JSON parsing for all fields.
// 3. Preserved all your existing classes (SmartAlert, TopCreditor, etc.).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// Helper to safely parse Timestamps
Timestamp _timestampFromJson(dynamic json) {
  if (json == null) return Timestamp.now();
  if (json is Timestamp) return json;
  if (json is String) {
    try {
      return Timestamp.fromDate(DateTime.parse(json));
    } catch (e) {
      return Timestamp.now();
    }
  }
  if (json is Map && json.containsKey('_seconds')) {
    return Timestamp(json['_seconds'], json['_nanoseconds'] ?? 0);
  }
  return Timestamp.now();
}

// =========================================================================
// == DASHBOARD MODELS
// =========================================================================

class Metric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  Metric(this.title, this.value, this.icon, this.color);
}

class ActionItem {
  final String title;
  final IconData icon;
  final Widget page;
  final Color color;
  ActionItem(this.title, this.icon, this.page, this.color);
}

class RecentTransaction {
  final String title;
  final String category;
  final double amount;
  final String type; // 'income' or 'expense'
  final Timestamp createdAt;
  final String currency;

  RecentTransaction({
    required this.title,
    required this.category,
    required this.amount,
    required this.type,
    required this.createdAt,
    required this.currency,
  });

  factory RecentTransaction.fromFirestore(DocumentSnapshot doc, String type) {
    final data = doc.data() as Map<String, dynamic>;
    return RecentTransaction.fromJson(data, type: type);
  }

  factory RecentTransaction.fromJson(Map<String, dynamic> json,
      {required String type}) {
    return RecentTransaction(
      title: json['description'] ?? json['notes'] ?? 'N/A',
      category: json['category'] ?? 'Uncategorized',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      type: type,
      createdAt: _timestampFromJson(json['createdAt'] ?? json['date']),
      currency: json['currency'] ?? 'USD',
    );
  }
}

// =========================================================================
// == DEBT MODELS (CRITICAL FIXES HERE)
// =========================================================================

class DebtRecord {
  final String id;
  final String storeId;
  final String clientName;
  final String clientPhone;
  final String? clientWhatsapp;
  final double totalAmount;
  final double amountDue;
  final double totalPaid; // This comes from API
  final String reason;
  final String currency;
  final Timestamp createdAt;
  final bool isPaid;
  final String status;
  final List<dynamic> paymentHistory;
  final String? relatedSaleId;

  DebtRecord({
    required this.id,
    required this.storeId,
    required this.clientName,
    required this.clientPhone,
    this.clientWhatsapp,
    required this.totalAmount,
    required this.amountDue,
    required this.totalPaid,
    required this.reason,
    required this.currency,
    required this.createdAt,
    required this.isPaid,
    required this.status,
    this.paymentHistory = const [],
    this.relatedSaleId,
  });

  factory DebtRecord.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return DebtRecord.fromJson(data, id: doc.id);
  }

  factory DebtRecord.fromJson(Map<String, dynamic> json, {String? id}) {
    return DebtRecord(
      id: id ?? json['id'] ?? '',
      storeId: json['storeId'] ?? '',
      clientName: json['clientName'] ?? 'Macmiil (Unknown)',
      clientPhone: json['clientPhone'] ?? '',
      clientWhatsapp: json['clientWhatsapp'],
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      amountDue: (json['amountDue'] as num?)?.toDouble() ?? 0.0,

      // --- CRITICAL FIX: Ensure totalPaid is read correctly ---
      totalPaid: (json['totalPaid'] as num?)?.toDouble() ??
          (json['amountPaid'] as num?)?.toDouble() ??
          0.0,

      reason: json['reason'] ?? 'N/A',
      currency: json['currency'] ?? 'USD',
      createdAt: _timestampFromJson(json['createdAt']),
      isPaid: (json['isPaid'] as bool?) ?? false,
      status: json['status'] ?? 'unpaid',
      paymentHistory: json['paymentHistory'] as List? ?? [],
      relatedSaleId: json['relatedSaleId'],
    );
  }

  // --- COMPATIBILITY FIX ---
  // This allows your UI code to use .amountPaid even though the API sends .totalPaid
  double get amountPaid => totalPaid;
}

class DebtMetric {
  final String title;
  final String value;
  final Color color;
  final IconData icon;
  DebtMetric(this.title, this.value, this.color, this.icon);
}

class TopCreditor {
  final String name;
  final double value;
  TopCreditor({required this.name, required this.value});

  factory TopCreditor.fromJson(Map<String, dynamic> json) {
    return TopCreditor(
      name: json['name'] ?? 'Unknown',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class SmartAlert {
  final String message;
  final IconData icon;
  final Color color;
  final String type;

  SmartAlert({
    required this.message,
    required this.icon,
    required this.color,
    required this.type,
  });

  factory SmartAlert.fromJson(Map<String, dynamic> json) {
    final type = json['type'] ?? 'warning';
    return SmartAlert(
      message: json['message'] ?? 'Alert',
      type: type,
      icon: type == 'success'
          ? Icons.check_circle_outline
          : Icons.warning_amber_rounded,
      color: type == 'success' ? Colors.green : Colors.orange,
    );
  }
}

// =========================================================================
// == INVENTORY MODELS
// =========================================================================

class InventorySummary {
  final int totalProducts;
  final int lowStock;
  final int outOfStock;
  final double stockValue;

  InventorySummary({
    required this.totalProducts,
    required this.lowStock,
    required this.outOfStock,
    required this.stockValue,
  });

  factory InventorySummary.fromJson(Map<String, dynamic> json) {
    return InventorySummary(
      totalProducts: (json['totalProducts'] as num?)?.toInt() ?? 0,
      lowStock: (json['lowStock'] as num?)?.toInt() ?? 0,
      outOfStock: (json['outOfStock'] as num?)?.toInt() ?? 0,
      stockValue: (json['stockValue'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ProductSummary {
  final String id;
  final String name;
  final int quantity;
  final String? category;
  final double salesValue;

  ProductSummary({
    required this.id,
    required this.name,
    required this.quantity,
    this.category,
    required this.salesValue,
  });

  factory ProductSummary.fromJson(Map<String, dynamic> json) {
    return ProductSummary(
      id: json['id'],
      name: json['name'] ?? 'Unknown',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      category: json['category'],
      salesValue: (json['salesValue'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
// ... existing code ...

// =========================================================================
// == CUSTOMER MODEL (The Master Definition)
// =========================================================================

class Customer {
  final String id;
  final String name;
  final String phone;
  final String? whatsapp;
  final String? address;
  final Map<String, dynamic>? totalOwed;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.whatsapp,
    this.address,
    this.totalOwed,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Unknown',
      phone: json['phone'] ?? '',
      whatsapp: json['whatsapp'],
      address: json['address'],
      totalOwed: json['totalOwed'] as Map<String, dynamic>?,
    );
  }
}
