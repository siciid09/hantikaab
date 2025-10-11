// TODO Implement this library.
import 'package:cloud_firestore/cloud_firestore.dart';

class LineItem {
  String productName;
  double quantity;
  double pricePerUnit;
  double get itemTotal => quantity * pricePerUnit;

  LineItem({
    this.productName = '',
    this.quantity = 1.0,
    this.pricePerUnit = 0.0,
  });

  Map<String, dynamic> toMap() {
    return {
      'productName': productName,
      'quantity': quantity,
      'pricePerUnit': pricePerUnit,
      'itemTotal': itemTotal,
    };
  }
}

class SaleTransaction {
  String storeId;
  String currency;
  Timestamp createdAt;
  String? saleId;

  String customerName;
  String customerPhone;
  String? customerWhatsapp;

  List<LineItem> items;

  String paymentType;
  double? amountPaid;
  List<Map<String, dynamic>> paymentDetails;
  String? paymentMethodNotes;
  String? description;
  String? notes;

  double get totalAmount =>
      items.fold(0.0, (sum, item) => sum + item.itemTotal);

  double get amountToPay {
    switch (paymentType) {
      case 'dhamaan':
        return totalAmount;
      case 'badh':
        return amountPaid ?? 0.0;
      default:
        return 0.0;
    }
  }

  double get debtAmount {
    final safeTotal = totalAmount < 0 ? 0.0 : totalAmount;
    switch (paymentType) {
      case 'dhamaan':
        return 0.0;
      case 'waxba':
        return safeTotal;
      case 'badh':
        final paid = amountPaid ?? 0.0;
        final debt = safeTotal - paid;
        return debt < 0 ? 0.0 : debt;
      default:
        return 0.0;
    }
  }

  SaleTransaction({
    required this.storeId,
    required this.currency,
    required this.createdAt,
    this.saleId,
    this.customerName = '',
    this.customerPhone = '',
    this.customerWhatsapp,
    this.items = const [],
    this.paymentType = 'dhamaan',
    this.amountPaid,
    this.paymentDetails = const [],
    this.paymentMethodNotes,
    this.description,
    this.notes,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'storeId': storeId,
      'currency': currency,
      'createdAt': createdAt,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'customerWhatsapp': customerWhatsapp,
      'items': items.map((item) => item.toMap()).toList(),
      'paymentType': paymentType,
      'amountPaid': amountToPay,
      'paymentDetails': paymentDetails,
      'paymentMethodNotes': paymentMethodNotes,
      'description': description,
      'notes': notes,
      'totalAmount': totalAmount,
      'debtAmount': debtAmount,
      'status': debtAmount > 0 ? 'debit' : 'paid',
    };
  }
}
