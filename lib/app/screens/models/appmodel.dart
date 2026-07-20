// lib/app/models/appmodel.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// Helper to safely parse Timestamps from API strings or Firebase Timestamps
Timestamp _timestampFromJson(dynamic json) {
  if (json is Timestamp) {
    return json;
  }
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
// == CORE BUSINESS MODELS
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
  final List<ProductOption> options; // <--- ADDED VARIANTS
  // --- Added Warehouse Field ---
  final String? warehouseName;
  final Timestamp? expiryDate; // <--- ADDED EXPIRY DATE

  final Map<String, dynamic> salePrices;
  final Map<String, dynamic> costPrices;
  final double? salePriceUsd;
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
    this.warehouseName, // <--- Added to Constructor
    this.expiryDate, // <--- ADDED TO CONSTRUCTOR
    this.salePrices = const {},
    this.costPrices = const {},
    this.salePriceUsd,
    this.salePriceSlsh,
    this.costPriceUsd,
    this.costPriceSlsh,
    this.lowStockThreshold,
    this.options = const [], // <--- ADDED
    required this.createdAt,
    this.updatedAt,
  });

  factory Product.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Product.fromJson(data, id: doc.id);
  }

  factory Product.fromJson(Map<String, dynamic> json, {String? id}) {
    return Product(
      id: id ?? json['id'],
      storeId: json['storeId'] ?? '',
      name: json['name'] ?? 'No Name',
      description: json['description'],
      imageUrl: json['imageUrl'],
      category: json['category'],
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      warehouseName: json['warehouseName'], // <--- Added mapping

      // [ADDED THIS BLOCK]
      expiryDate: json['expiryDate'] != null
          ? _timestampFromJson(json['expiryDate'])
          : null,

      salePrices: json['salePrices'] as Map<String, dynamic>? ?? {},
      costPrices: json['costPrices'] as Map<String, dynamic>? ?? {},
      salePriceUsd: (json['salePriceUsd'] as num?)?.toDouble(),
      salePriceSlsh: (json['salePriceSlsh'] as num?)?.toDouble(),
      costPriceUsd: (json['costPriceUsd'] as num?)?.toDouble(),
      costPriceSlsh: (json['costPriceSlsh'] as num?)?.toDouble(),
      lowStockThreshold: (json['lowStockThreshold'] as num?)?.toInt(),
      createdAt: _timestampFromJson(json['createdAt']),
      updatedAt: json['updatedAt'] != null
          ? _timestampFromJson(json['updatedAt'])
          : null,
    );
  }
}

// NEW CLASS FOR VARIANTS
class ProductOption {
  final String name; // e.g., "Color"
  final List<String> values; // e.g., ["Red", "Blue"]

  ProductOption({required this.name, required this.values});

  factory ProductOption.fromJson(Map<String, dynamic> json) {
    return ProductOption(
      name: json['name'] ?? '',
      values: List<String>.from(json['values'] ?? []),
    );
  }
}

/// Represents a single line item in a sale.
/// Represents a single line item in a sale.
/// Represents a single line item in a sale.
/// Represents a single line item in a sale.
class LineItem {
  final String productId;
  String productName;
  double quantity;
  double pricePerUnit;
  double discount; // <--- ADDED THIS
  final double? costPrice; // 🔥 ADDED COST PRICE
  // Update total calculation to include discount
  double get itemTotal => (quantity * pricePerUnit) * (1 - (discount / 100));

  LineItem({
    required this.productId,
    this.productName = '',
    this.quantity = 1.0,
    this.pricePerUnit = 0.0,
    this.discount = 0.0, // <--- ADDED THIS
    this.costPrice, // 🔥 ADDED TO CONSTRUCTOR
  });

  factory LineItem.fromJson(Map<String, dynamic> json) {
    return LineItem(
      productId: json['productId'] ?? '',
      productName: json['productName'] ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      pricePerUnit: (json['pricePerUnit'] as num?)?.toDouble() ?? 0.0,
      discount:
          (json['discount'] as num?)?.toDouble() ?? 0.0, // <--- ADDED THIS
      // 🔥 CRITICAL FIX: THE APP WILL NOW ACTUALLY READ THE COST FROM THE DATABASE!
      costPrice: (json['costPrice'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'productName': productName,
      'quantity': quantity,
      'pricePerUnit': pricePerUnit,
      'discount': discount, // <--- ADDED THIS
      'costPrice': costPrice, // 🔥 ADDED MAPPING
    };
  }
}

class Sale {
  final String id;
  final String? customerId;
  final String uid; // <--- 1. ADDED UID FIELD
  final String storeId;
  final String customerName;
  final String customerPhone;
  final List<LineItem> items;
  final double totalAmount;
  final String paymentType;
  final Timestamp createdAt;
  final String currency;
  final double debtAmount;
  final double amountPaid;
  final String? notes;
  final String? description;
  final String? status;
  final String? customerWhatsapp;
  final List<dynamic>? paymentLines;
  final List<dynamic>? productIds;

  Sale({
    required this.id,
    this.customerId,
    required this.uid, // <--- 2. ADDED TO CONSTRUCTOR
    required this.storeId,
    required this.customerName,
    required this.customerPhone,
    required this.items,
    required this.totalAmount,
    required this.paymentType,
    required this.createdAt,
    required this.currency,
    required this.debtAmount,
    required this.amountPaid,
    this.notes,
    this.description,
    this.status,
    this.customerWhatsapp,
    this.paymentLines,
    this.productIds,
  });

  factory Sale.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Sale.fromJson(data, id: doc.id);
  }

  factory Sale.fromJson(Map<String, dynamic> json, {String? id}) {
    final paymentLines = json['paymentLines'] as List? ?? [];

    double calculatedPaid = 0.0;
    for (var line in paymentLines) {
      final val = line['valueInInvoiceCurrency'] ?? line['amount'];
      calculatedPaid += (val as num?)?.toDouble() ?? 0.0;
    }

    double directPaid = (json['amountPaid'] as num?)?.toDouble() ?? 0.0;
    final finalAmountPaid =
        (directPaid > calculatedPaid) ? directPaid : calculatedPaid;

    return Sale(
      id: id ?? json['id'] ?? '',
      customerId: json['customerId'] ?? json['clientId'],
      uid: json['uid'] ?? '', // <--- 3. ADDED MAPPING
      storeId: json['storeId'] ?? '',
      customerName: json['customerName'] ?? 'N/A',
      customerPhone: json['customerPhone'] ?? 'N/A',
      items: (json['items'] as List? ?? [])
          .map((item) => LineItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] ??
          json['paymentStatus'] ??
          (finalAmountPaid >= ((json['totalAmount'] as num?)?.toDouble() ?? 0)
              ? 'paid'
              : 'partial'),
      paymentType: json['paymentType'] ?? 'N/A',
      createdAt: _timestampFromJson(json['createdAt']),
      currency: json['invoiceCurrency'] ?? json['currency'] ?? 'USD',
      debtAmount: (json['debtAmount'] as num?)?.toDouble() ?? 0.0,
      amountPaid: finalAmountPaid,
      notes: json['notes'],
      description: json['description'],
      customerWhatsapp: json['customerWhatsapp'],
      paymentLines: paymentLines,
      productIds: json['productIds'] as List? ?? [],
    );
  }
}

// =========================================================================
// == UI-SPECIFIC HELPER MODELS
// =========================================================================

class AlertItem {
  final String message;
  final IconData icon;
  final Color color;
  AlertItem(this.message, this.icon, this.color);
}

class SalesMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  SalesMetric(this.title, this.value, this.icon, this.color);
}

class OriginalSalesTransaction {
  final String productName;
  final double amount;
  final String paymentType;
  final Timestamp createdAt;
  final String? customerName;
  final String currency;

  OriginalSalesTransaction({
    required this.productName,
    required this.amount,
    required this.paymentType,
    required this.createdAt,
    required this.currency,
    this.customerName,
  });

  factory OriginalSalesTransaction.fromSale(Sale sale) {
    String pName = 'Unknown Product';
    if (sale.items.isNotEmpty) {
      pName = sale.items[0].productName;
    }
    return OriginalSalesTransaction(
      productName: pName,
      amount: sale.totalAmount,
      paymentType: sale.paymentType,
      createdAt: sale.createdAt,
      customerName: sale.customerName,
      currency: sale.currency,
    );
  }
}

class Invoice {
  final String id;
  final String customerName;
  final String? customerPhone;
  final String invoiceNumber;
  final Timestamp invoiceDate;
  final double totalAmount;
  final String currency;
  String status;
  final List<dynamic> saleIds;

  Invoice(
      {required this.id,
      required this.customerName,
      this.customerPhone,
      required this.invoiceNumber,
      required this.invoiceDate,
      required this.totalAmount,
      required this.currency,
      required this.status,
      required this.saleIds});

  factory Invoice.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Invoice.fromJson(data, id: doc.id);
  }

  factory Invoice.fromJson(Map<String, dynamic> json, {String? id}) {
    return Invoice(
      id: id ?? json['id'] ?? '',
      customerName: json['customerName'] ?? 'N/A',
      customerPhone: json['customerPhone'],
      invoiceNumber: json['invoiceNumber'] ?? (id ?? '').substring(0, 6),
      invoiceDate: _timestampFromJson(json['invoiceDate']),
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency'] ?? 'USD',
      status: json['status'] ?? 'Unpaid',
      saleIds: json['saleIds'] as List<dynamic>? ?? [],
    );
  }
}

// 🔥 SCHEMA ALIGNMENT: Aliased to match Next.js 'warehouses' terminology
typedef Branch = Warehouse;

class Warehouse {
  final String id;
  final String storeId;
  final String name;
  final String? address;

  Warehouse({
    required this.id,
    required this.storeId,
    required this.name,
    this.address,
  });

  factory Warehouse.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Warehouse(
      id: doc.id,
      storeId: data['storeId'] ?? '',
      name: data['name'] ?? 'Main Location',
      address: data['address'],
    );
  }
}
