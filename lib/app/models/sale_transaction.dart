// lib/app/models/sale_transaction.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class Customer {
  final String id;
  final String name;
  final String phone;
  final String? whatsapp;
  final String? address; // Captured in add_sale.dart
  final String? notes;
  final Map<String, dynamic> totalOwed;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.whatsapp,
    this.address,
    this.notes,
    this.totalOwed = const {},
  });

  factory Customer.fromJson(Map<String, dynamic> json, {String? id}) {
    return Customer(
      id: id ?? json['id'],
      name: json['name'] ?? 'No Name',
      phone: json['phone'] ?? 'No Phone',
      whatsapp: json['whatsapp'],
      address: json['address'],
      notes: json['notes'],
      totalOwed: json['totalOwed'] as Map<String, dynamic>? ?? {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'whatsapp': whatsapp,
      'address': address,
      'notes': notes,
    };
  }
}

class SaleTransaction {
  String? saleId;
  String storeId;
  String? warehouseId; // 🔥 ADDED: Root warehouse assignment
  String currency;
  Timestamp createdAt;
  List<LineItemWrapper> items;
  List<Map<String, dynamic>> paymentDetails;

  String customerName;
  String customerPhone;
  String? customerId;
  String? customerWhatsapp;
  String? customerAddress;
  double? amountPaid;
  String? description;
  String? notes;
  String? salesperson;
  String paymentStatus;

  SaleTransaction({
    this.saleId,
    required this.storeId,
    this.warehouseId, // 🔥 ADDED
    this.currency = 'USD',
    required this.createdAt,
    required this.items,
    required this.paymentDetails,
    this.customerName = '',
    this.customerPhone = '',
    this.customerId,
    this.customerWhatsapp,
    this.customerAddress,
    this.amountPaid,
    this.description,
    this.notes,
    this.salesperson,
    this.paymentStatus = 'unpaid',
  });

// In SaleTransaction class
  Map<String, dynamic> toMapForApi() {
    return {
      'storeId': storeId,
      'branchId':
          warehouseId, // 🔥 PAYLOAD PARITY: Web backend expects 'branchId' for the sale's location
      'invoiceCurrency': currency,
      'createdAt': createdAt.toDate().toIso8601String(),

      // --- FIX START: Add this line ---
      'customerName': customerName, // Snapshots the name to the root level
      // --- FIX END ---

      'items': items.map((i) => i.toMap()).toList(),
      'paymentLines': paymentDetails,
      'customer': {
        'id': customerId,
        'name': customerName,
        'phone': customerPhone,
        'address': customerAddress,
      },
      'salesperson': salesperson,
      'notes': notes,
      'paymentStatus': paymentStatus,
    };
  }
}

class LineItemWrapper {
  final String productId;
  final String productName;
  final double quantity;
  final double pricePerUnit;
  final double discount;
  final Map<String, String>? selectedVariants;
  final bool isManualPrice;
  final String? warehouseName;
  final String? warehouseId; // 🔥 ADDED: Required for exact stock deduction
  final double? costPrice;

  LineItemWrapper({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.pricePerUnit,
    this.discount = 0.0,
    this.selectedVariants,
    this.isManualPrice = false,
    this.warehouseName,
    this.warehouseId, // 🔥 ADDED
    this.costPrice,
  });

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'productName': productName,
      'quantity': quantity,
      'pricePerUnit': pricePerUnit,
      'discount': discount,
      'selectedVariants': selectedVariants ?? {},
      'manualPrice': isManualPrice,
      'warehouseName': warehouseName,
      'warehouseId':
          warehouseId, // 🔥 PAYLOAD PARITY: Sends exactly where to deduct stock
      'costPrice': costPrice,
    };
  }
}
