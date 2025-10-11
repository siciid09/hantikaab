// lib/app/models/datamodels.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// --- Dashboard Models ---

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
  final Color color; // Corrected: Added color property
  ActionItem(this.title, this.icon, this.page,
      this.color); // Corrected: Updated constructor
}

class RecentTransaction {
  final String title;
  final String category;
  final double amount;
  final String type; // 'income' or 'expense'
  final Timestamp createdAt;

  RecentTransaction({
    required this.title,
    required this.category,
    required this.amount,
    required this.type,
    required this.createdAt,
  });

  factory RecentTransaction.fromFirestore(DocumentSnapshot doc, String type) {
    Map data = doc.data() as Map<String, dynamic>;
    return RecentTransaction(
      title: data['description'] ?? 'N/A',
      category: data['category'] ?? 'Uncategorized',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      type: type,
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

class PendingDebt {
  final String name;
  final double amount;
  final String phone;
  final Timestamp createdAt;

  PendingDebt(this.name, this.amount, this.phone, this.createdAt);

  factory PendingDebt.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return PendingDebt(
      data['clientName'] ?? 'N/A',
      (data['amountDue'] as num?)?.toDouble() ?? 0.0,
      data['clientPhone'] ?? 'N/A',
      data['createdAt'] ?? Timestamp.now(),
    );
  }
}

class TopSellingProduct {
  final String name;
  final int unitsSold;
  final Timestamp? createdAt;

  TopSellingProduct({
    required this.name,
    required this.unitsSold,
    this.createdAt,
  });

  factory TopSellingProduct.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return TopSellingProduct(
      name: data['name'] ?? 'N/A',
      unitsSold: (data['quantity'] as num?)?.toInt() ?? 0,
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

// --- Debts Screen Models ---

class DebtMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  DebtMetric(this.title, this.value, this.icon, this.color);
}

class DebtRecord {
  final String id;
  final String clientName;
  final String clientPhone;
  final String? clientWhatsapp;
  double amountDue;
  final String reason;
  final Timestamp createdAt;
  bool isPaid;
  final String currency;

  DebtRecord({
    required this.id,
    required this.clientName,
    required this.clientPhone,
    this.clientWhatsapp,
    required this.amountDue,
    required this.reason,
    required this.createdAt,
    required this.currency,
    this.isPaid = false,
  });

  factory DebtRecord.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return DebtRecord(
      id: doc.id,
      clientName: data['clientName'] ?? 'N/A',
      clientPhone: data['clientPhone'] ?? 'N/A',
      clientWhatsapp: data['clientWhatsapp'],
      amountDue: (data['amountDue'] as num?)?.toDouble() ?? 0.0,
      reason: data['reason'] ?? 'Purchase',
      createdAt: data['createdAt'] ?? Timestamp.now(),
      isPaid: data['isPaid'] ?? false,
      currency: data['currency'] ?? 'USD',
    );
  }
}

class TopCreditor {
  final String name;
  final double totalDebt;

  TopCreditor({required this.name, required this.totalDebt});
}

class SmartAlert {
  final String message;
  final IconData icon;
  final Color color;

  SmartAlert({required this.message, required this.icon, required this.color});
}

// --- Inventory Models ---

class Product {
  final String id;
  final String name;
  final String? imageUrl;
  final String? category;
  final int quantity;
  final int? lowStockThreshold;
  final double? salePriceUsd;
  final double? salePriceSlsh;
  final double? costPriceUsd;
  final Timestamp createdAt;
  final String? description;

  Product({
    required this.id,
    required this.name,
    this.imageUrl,
    this.category,
    required this.quantity,
    this.lowStockThreshold,
    this.salePriceUsd,
    this.salePriceSlsh,
    this.costPriceUsd,
    required this.createdAt,
    this.description,
  });

  factory Product.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return Product(
      id: doc.id,
      name: data['name'] ?? 'No Name',
      imageUrl: data['imageUrl'],
      category: data['category'],
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      lowStockThreshold: (data['lowStockThreshold'] as num?)?.toInt(),
      salePriceUsd: (data['salePriceUsd'] as num?)?.toDouble(),
      salePriceSlsh: (data['salePriceSlsh'] as num?)?.toDouble(),
      costPriceUsd: (data['costPriceUsd'] as num?)?.toDouble(),
      createdAt: data['createdAt'] ?? Timestamp.now(),
      description: data['description'],
    );
  }
}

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
}

class InventoryStats {
  final String? topCategory;
  final double highestPrice;

  InventoryStats({this.topCategory, required this.highestPrice});
}
