// lib/models/appmodel.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// =========================================================================
// == CORE BUSINESS MODELS
// These are the main data structures representing items in your database.
// =========================================================================

/// Represents a product in the inventory.
class Product {
  final String id;
  final String storeId;
  final String name;
  final String? description;
  final String? imageUrl;
  final String? category;
  final int quantity;
  final double salePriceUsd;
  final double? salePriceSlsh;
  final double? costPriceUsd;
  final double? costPriceSlsh;
  final int? lowStockThreshold;
  final Timestamp createdAt;
  final Timestamp? updatedAt;

  Product({
    required this.id,
    required this.storeId,
    required this.name,
    this.description,
    this.imageUrl,
    this.category,
    required this.quantity,
    required this.salePriceUsd,
    this.salePriceSlsh,
    this.costPriceUsd,
    this.costPriceSlsh,
    this.lowStockThreshold,
    required this.createdAt,
    this.updatedAt,
  });

  factory Product.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Product(
      id: doc.id,
      storeId: data['storeId'] ?? '',
      name: data['name'] ?? 'Unnamed Product',
      description: data['description'],
      imageUrl: data['imageUrl'],
      category: data['category'],
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      salePriceUsd: (data['salePriceUsd'] as num?)?.toDouble() ?? 0.0,
      salePriceSlsh: (data['salePriceSlsh'] as num?)?.toDouble(),
      costPriceUsd: (data['costPriceUsd'] as num?)?.toDouble(),
      costPriceSlsh: (data['costPriceSlsh'] as num?)?.toDouble(),
      lowStockThreshold: (data['lowStockThreshold'] as num?)?.toInt() ?? 5,
      createdAt: data['createdAt'] ?? Timestamp.now(),
      updatedAt: data['updatedAt'],
    );
  }
}

/// Represents a single, unified sales transaction.
class Sale {
  String saleId; // Mutable to be set by FirestoreService after doc creation
  final String storeId;
  final String productName;
  final double quantity;
  final double pricePerUnit;
  final String currency;
  final List<Map<String, dynamic>> paymentDetails;
  final String? customerName;
  final String? customerPhone;
  final String
      paymentType; // 'dhamaan' (full), 'badh' (partial), 'waxba' (debt)
  final double? amountPaid;
  final String? notes;
  final Timestamp createdAt;

  Sale({
    this.saleId = '',
    required this.storeId,
    required this.productName,
    required this.quantity,
    required this.pricePerUnit,
    required this.currency,
    this.paymentDetails = const [],
    this.customerName,
    this.customerPhone,
    required this.paymentType,
    this.amountPaid,
    this.notes,
    required this.createdAt,
  });

  // Calculated property for total
  double get itemTotal => pricePerUnit * quantity;

  // Calculated property for debt amount
  double get debtAmount {
    if (paymentType == 'waxba') return itemTotal;
    if (paymentType == 'badh') return itemTotal - (amountPaid ?? 0.0);
    return 0.0;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'storeId': storeId,
      'productName': productName,
      'quantity': quantity,
      'pricePerUnit': pricePerUnit,
      'itemTotal': itemTotal,
      'currency': currency,
      'paymentDetails': paymentDetails,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'paymentType': paymentType,
      'amountPaid': amountPaid,
      'debtAmount': debtAmount,
      'notes': notes,
      'createdAt': createdAt,
    };
  }
}

/// Represents a single debt record.
class Debt {
  final String id;
  final String storeId;
  final String clientName;
  final String clientPhone;
  final double amountDue;
  final String reason;
  final bool isPaid;
  final String currency;
  final Timestamp createdAt;
  final String? relatedSaleId;

  Debt({
    required this.id,
    required this.storeId,
    required this.clientName,
    required this.clientPhone,
    required this.amountDue,
    required this.reason,
    this.isPaid = false,
    required this.currency,
    required this.createdAt,
    this.relatedSaleId,
  });

  factory Debt.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Debt(
      id: doc.id,
      storeId: data['storeId'] ?? '',
      clientName: data['clientName'] ?? 'N/A',
      clientPhone: data['clientPhone'] ?? 'N/A',
      amountDue: (data['amountDue'] as num?)?.toDouble() ?? 0.0,
      reason: data['reason'] ?? 'Purchase',
      isPaid: data['isPaid'] ?? false,
      currency: data['currency'] ?? 'USD',
      createdAt: data['createdAt'] ?? Timestamp.now(),
      relatedSaleId: data['relatedSaleId'],
    );
  }
}

/// Represents a single income record.
class Income {
  // ... (No changes from your provided file)
}

/// Represents a single expense record.
class Expense {
  // ... (No changes from your provided file)
}

/// Represents a category for income, expenses, or products.
class Category {
  // ... (No changes from your provided file)
}

// =========================================================================
// == UI / VIEW MODELS
// These are helper classes used to structure data for specific widgets.
// =========================================================================

/// For the metric cards on the Dashboard screen.
class Metric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  Metric(this.title, this.value, this.icon, this.color);
}

/// For the "Hawlaha Degdega ah" action cards on the Dashboard screen.
class ActionItem {
  final String title;
  final IconData icon;
  final Widget page;
  ActionItem(this.title, this.icon, this.page);
}

/// For the recent transaction list on the Dashboard screen.
class RecentTransaction {
  final String title;
  final String category;
  final double amount;
  final bool isIncome;
  final Timestamp createdAt;

  RecentTransaction({
    required this.title,
    required this.category,
    required this.amount,
    required this.isIncome,
    required this.createdAt,
  });
}

/// For product lists on the Dashboard screen.
class ProductSummary {
  final String name;
  final int quantity; // Can be stock level or units sold

  ProductSummary({required this.name, required this.quantity});

  factory ProductSummary.fromProduct(Product product) {
    return ProductSummary(
      name: product.name,
      quantity: product.quantity,
    );
  }
}

/// For the metric cards on the Reports screen.
class AnalyticsMetric {
  final String title;
  final String value;
  final String change;
  final IconData icon;
  final Color color;
  final bool isGrowth;

  AnalyticsMetric({
    required this.title,
    required this.value,
    required this.change,
    required this.icon,
    required this.color,
    required this.isGrowth,
  });
}

/// For the alert cards on the Reports and Sales screens.
class AlertItem {
  final String message;
  final IconData icon;
  final Color color;
  AlertItem(this.message, this.icon, this.color);
}

/// For the metric cards on the Sales screen.
class SalesMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  SalesMetric(this.title, this.value, this.icon, this.color);
}

/// Represents a transaction on the Sales screen list.
class SalesTransaction {
  final String productName;
  final double amount;
  final String paymentType;
  final Timestamp createdAt;
  final String? customerName;
  final String currency;

  SalesTransaction({
    required this.productName,
    required this.amount,
    required this.paymentType,
    required this.createdAt,
    required this.currency,
    this.customerName,
  });

  factory SalesTransaction.fromSale(Sale sale) {
    return SalesTransaction(
      productName: sale.productName,
      amount: sale.itemTotal,
      paymentType: sale.paymentType,
      createdAt: sale.createdAt,
      customerName: sale.customerName,
      currency: sale.currency,
    );
  }
}
