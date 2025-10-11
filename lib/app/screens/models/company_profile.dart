import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents a single company profile with all necessary details for an invoice.
///
/// This model is used to fetch and display different company information
/// (like name, logo, address) on various invoice templates.
class CompanyProfile {
  final String id;
  final String companyName;
  final String? logoUrl;
  final String? address;
  final String? phone;
  final String? email;
  final String? footerNotes; // Custom text for the invoice footer
  final String storeId; // Links this profile to a specific store

  CompanyProfile({
    required this.id,
    required this.companyName,
    this.logoUrl,
    this.address,
    this.phone,
    this.email,
    this.footerNotes,
    required this.storeId,
  });

  /// A factory constructor to create a `CompanyProfile` instance from a Firestore document.
  ///
  /// This makes it easy to convert Firestore data into a usable Dart object.
  /// It includes null checks and default values for safety.
  factory CompanyProfile.fromFirestore(DocumentSnapshot doc) {
    // It's safer to cast to Map<String, dynamic> to handle various data types.
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    return CompanyProfile(
      id: doc.id,
      companyName: data['companyName'] ?? 'Unnamed Company',
      logoUrl: data['logoUrl'],
      address: data['address'],
      phone: data['phone'],
      email: data['email'],
      footerNotes: data['footerNotes'],
      storeId: data['storeId'] ?? '',
    );
  }

  /// Converts the `CompanyProfile` instance into a map for saving to Firestore.
  ///
  /// This is useful if you build a settings page to add or edit company profiles.
  Map<String, dynamic> toFirestore() {
    return {
      'companyName': companyName,
      'logoUrl': logoUrl,
      'address': address,
      'phone': phone,
      'email': email,
      'footerNotes': footerNotes,
      'storeId': storeId,
    };
  }
}
// TODO Implement this library.
