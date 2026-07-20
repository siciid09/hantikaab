// File: lib/app/screens/add_sale.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/pages/quick_pick_modal.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// --- Imports for Features ---
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
// --- Local Imports ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/models/sale_transaction.dart' hide Customer;
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/services/pdf/pdf_templates.dart';
import 'package:hantikaab/app/pages/addpro.dart';

// =============================================================================
// 🧠 HELPER: SKELETON ROW
// =============================================================================
Widget _buildCommonSkeletonRow() {
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(8))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 150, height: 16, color: Colors.grey[200]),
              const SizedBox(height: 8),
              Container(width: 100, height: 12, color: Colors.grey[200]),
            ],
          ),
        )
      ],
    ),
  );
}

// =============================================================================
// 🧠 LOGIC MODELS
// =============================================================================

class CartItemWrapperLocal {
  final String id;
  final String productId;
  final String productName;
  double qty;
  double price;
  double discount;
  final double costPrice;
  final int maxStock;
  bool isManualPrice;
  Map<String, String>? selectedVariants;
  final String warehouseName;
  double taxAmount;
  double fxAmount;

  CartItemWrapperLocal({
    required this.id,
    required this.productId,
    required this.productName,
    required this.qty,
    required this.price,
    required this.discount,
    required this.costPrice,
    required this.maxStock,
    this.isManualPrice = false,
    this.selectedVariants,
    this.warehouseName = 'Main',
    this.taxAmount = 0.0,
    this.fxAmount = 0.0,
  });

  double get total =>
      ((price * qty) * (1 - (discount / 100))) + taxAmount + fxAmount;
}

class CustomerWrapper {
  String id;
  String name;
  String phone;
  String? address;
  String? notes;

  CustomerWrapper({
    required this.id,
    required this.name,
    required this.phone,
    this.address,
    this.notes,
  });
}

// =============================================================================
// 🛒 MAIN SCREEN
// =============================================================================

class AddSalePage extends StatefulWidget {
  // --- NEW: Accept Pre-selected items from Inventory ---
  final List<Product>? preSelectedProducts;

  const AddSalePage({super.key, this.preSelectedProducts});

  @override
  State<AddSalePage> createState() => _AddSalePageState();
}

class _AddSalePageState extends State<AddSalePage> {
  // --- Services ---
  late ApiService _apiService;
  // Give it a safe default so the UI can render instantly
  StoreSettings _storeSettings = StoreSettings(currencies: ['USD']);

  bool _isInitialized = false;

  // 🔥 FIXED: Set to false so the UI shows INSTANTLY! No full-page blocking!
  bool _isLoading = false;

  // --- State ---
  // 🔥 FIXED: Initialized immediately so the UI never crashes while waiting for the background load.
  SaleTransaction _transaction = SaleTransaction(
    storeId: '',
    currency: 'USD',
    createdAt: Timestamp.now(),
    items: [],
    paymentDetails: [],
  );
  final List<CartItemWrapperLocal> _cartItems = [];
  String? _loadedDraftId;

  // Defaults to Walk-in
  CustomerWrapper? _selectedCustomer = CustomerWrapper(
      id: 'walkin', name: 'Walk-in Customer', phone: '', address: null);

  DateTime _selectedDate = DateTime.now();
  final _notesController = TextEditingController();

  final Map<String, TextEditingController> _paymentControllers = {};

  // --- Theme ---
  final Color _primaryColor = Colors.amber;
  final Color _accentColor = Colors.amberAccent;
  final Color _surfaceColor = Colors.white;
  final Color _backgroundColor = const Color(0xFFF5F7FA);

  // --- Payment Methods ---
  final Map<String, String> _paymentLabels = {
    'CASH': 'Cash (Kaash)',
    'BANK': 'Bank Transfer',
    'ZAAD': 'ZAAD',
    'EDAHAB': 'E-Dahab',
    'EVC_PLUS': 'EVC Plus',
    'SAHAL': 'Sahal (Golis)',
    'SOMNET': 'Somnet',
    'E_BIRR': 'E-Birr',
    'M_PESA': 'M-Pesa',
    'AIRTEL_MONEY': 'Airtel Money',
    'OTHER': 'Other',
  };

  // 🔥 FIX: SYNCED WITH INC_EXP.DART (All Methods Included)
  final Map<String, List<String>> _paymentMethodsByCurrency = {
    'USD': [
      'CASH',
      'BANK',
      'ZAAD',
      'EDAHAB',
      'SOMNET',
      'EVC_PLUS',
      'SAHAL',
      'OTHER'
    ],
    'SOS': ['CASH', 'BANK', 'EVC_PLUS', 'OTHER'], // Added EVC_PLUS
    'SLSH': ['CASH', 'BANK', 'EDAHAB', 'ZAAD', 'OTHER'],
    'BIRR': ['CASH', 'BANK', 'E_BIRR', 'OTHER'],
    'ETB': ['CASH', 'BANK', 'E_BIRR', 'OTHER'],
    'KSH': ['CASH', 'BANK', 'M_PESA', 'AIRTEL_MONEY', 'OTHER'], // Added M_PESA
    'KES': ['CASH', 'BANK', 'M_PESA', 'AIRTEL_MONEY', 'OTHER'],
    'EUR': ['CASH', 'BANK', 'OTHER'],
  };

  // --- Computations ---
  double _roundTwoDecimals(double value) => (value * 100).roundToDouble() / 100;
  double get _itemsSubtotal =>
      _cartItems.fold(0.0, (sum, item) => sum + item.total);
  double get _displayTotalAmount => _roundTwoDecimals(_itemsSubtotal);
  double get _totalPaid {
    double sum = 0.0;
    _paymentControllers.forEach((key, ctrl) {
      sum += double.tryParse(ctrl.text) ?? 0.0;
    });
    return _roundTwoDecimals(sum);
  }

  double get _debtRemaining =>
      _roundTwoDecimals(_displayTotalAmount - _totalPaid);
  bool get _isOverpaid => _totalPaid > _displayTotalAmount + 0.01;
  bool get _isCurrencyLocked => _cartItems.isNotEmpty;

  // --- NAVIGATION ---
  Future<void> _navigateAndCreateProduct({String? initialName}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AddProductScreen(returnAfterSave: true),
      ),
    );

    if (result != null && result is Map<String, dynamic>) {
      try {
        final newProduct = Product.fromJson(result);
        _checkAndAddProduct(newProduct);
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Error adding product: $e"),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _apiService = Provider.of<ApiService>(context, listen: false);
      _fetchSettings();
    }
  }

  Future<void> _fetchSettings() async {
    try {
      final settings = await _apiService.getSettings();
      if (mounted) {
        setState(() {
          _storeSettings = settings;

          // Only initialize transaction on the very first background load
          if (!_isInitialized) {
            _initializeTransaction();

            // Process Incoming Products
            if (widget.preSelectedProducts != null &&
                widget.preSelectedProducts!.isNotEmpty) {
              _loadPreSelectedItems();
            }
          }

          _isInitialized = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _storeSettings = StoreSettings(currencies: ['USD']); // Safe fallback

          if (!_isInitialized) {
            _initializeTransaction();
            if (widget.preSelectedProducts != null &&
                widget.preSelectedProducts!.isNotEmpty) {
              _loadPreSelectedItems();
            }
          }

          _isInitialized = true;
        });
      }
    }
  }

  void _initializeTransaction() {
    _transaction = SaleTransaction(
      storeId: '',
      currency: _storeSettings.currencies.isNotEmpty
          ? _storeSettings.currencies.first
          : 'USD',
      createdAt: Timestamp.fromDate(_selectedDate),
      items: [],
      paymentDetails: [],
    );
  }

  // --- NEW: Helper to convert Products to Cart Items ---
  Future<void> _loadPreSelectedItems() async {
    for (var product in widget.preSelectedProducts!) {
      await _safeAddToCart(product, {});
    }
  }

  // ===========================================================================
  // 💾 SAVE & PROCESS (UPDATED WITH LOGGED-IN USER & LOWERCASE SEARCH)
  // ===========================================================================

  Future<void> _processSale({bool print = false}) async {
    // 1. Validations
    if (_cartItems.isEmpty) return _showSnack("Cart is empty!", Colors.red);
    if (_isOverpaid)
      return _showSnack("Error: Overpayment not allowed.", Colors.red);
    if (_selectedCustomer == null)
      return _showSnack("Please select or create a customer.", Colors.red);

    // 2. Debt Popup Check
    if (_debtRemaining > 0) {
      bool isWalkIn = _selectedCustomer!.id == 'walkin' ||
          _selectedCustomer!.name.contains('Walk-in');
      bool noPhone = _selectedCustomer!.phone.isEmpty;

      if (isWalkIn || noPhone) {
        _showDebtCustomerInputSheet();
        return;
      }
    }

    if (_totalPaid > 0 && _paymentControllers.isEmpty) {
      return _showSnack("Please select a payment method.", Colors.red);
    }

    // 3. Start Loading
    setState(() => _isLoading = true);

    // --- 🔥 FIX: GET LOGGED-IN USER INFO ROBUSTLY ---
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final currentUser = authProvider.user;

    // Fallback logic to ensure we don't save "Unknown"
    String staffName = 'Unknown Staff';
    if (currentUser != null) {
      if (currentUser.name != null && currentUser.name!.isNotEmpty) {
        staffName = currentUser.name!;
      } else if (currentUser.email != null) {
        staffName = currentUser.email!;
      } else {
        staffName = 'Staff (${currentUser.uid.substring(0, 4)})';
      }
    }
    // ---------------------------------------

    // Check Temporary Customer
    if (_selectedCustomer!.id.startsWith('new_')) {
      try {
        final newRealCustomer = await _apiService.createCustomer({
          'name': _selectedCustomer!.name,
          'phone': _selectedCustomer!.phone,
          'address': _selectedCustomer!.address,
          'notes': 'Created during Sale',
          // 🔥 FIX: Auto-save lowercase name for future searches
          'searchName': _selectedCustomer!.name.toLowerCase(),
        });

        setState(() {
          _selectedCustomer = CustomerWrapper(
              id: newRealCustomer.id,
              name: newRealCustomer.name,
              phone: newRealCustomer.phone,
              address: newRealCustomer.address);
        });
      } catch (e) {
        setState(() => _isLoading = false);
        return _showSnack("Failed to create new customer: $e", Colors.red);
      }
    }

    // 4. Build Transaction
    _transaction.items = _cartItems
        .map((item) => LineItemWrapper(
              productId: item.productId,
              productName: item.productName,
              quantity: item.qty,
              pricePerUnit: item.price,
              discount: item.discount,
              isManualPrice: item.isManualPrice,
              selectedVariants: item.selectedVariants,
              warehouseName: item.warehouseName,
              costPrice: item.costPrice,
            ))
        .toList();

    _transaction.customerName = _selectedCustomer!.name;
    _transaction.customerId = _selectedCustomer!.id;
    _transaction.customerPhone = _selectedCustomer!.phone;
    _transaction.customerAddress = _selectedCustomer!.address;
    _transaction.amountPaid = _totalPaid;
    _transaction.notes = _notesController.text;
    _transaction.createdAt = Timestamp.fromDate(_selectedDate);

    // 🔥 ATTACH STAFF INFO HERE
    _transaction.salesperson = staffName;

    if (_debtRemaining <= 0.01) {
      _transaction.paymentStatus = 'paid';
    } else if (_totalPaid > 0) {
      _transaction.paymentStatus = 'partial';
    } else {
      _transaction.paymentStatus = 'unpaid';
    }

    List<Map<String, dynamic>> paymentLines = [];
    _paymentControllers.forEach((method, ctrl) {
      double amount = double.tryParse(ctrl.text) ?? 0.0;
      if (amount > 0) {
        paymentLines.add({
          'method': method,
          'amount': amount,
          'currency': _transaction.currency,
          'valueInInvoiceCurrency': amount
        });
      }
    });
    _transaction.paymentDetails = paymentLines;

    // 5. Send Sale to API
    try {
      // 🔥 LEDGER ISOLATION: Get the active branch ID with correct capital letters
      final branchProv = Provider.of<BranchProvider>(context, listen: false);
      if (!branchProv.isTransactable) {
        setState(() => _isLoading = false);
        return _showSnack(
            "Please select a specific branch before completing a sale.",
            Colors.red);
      }
      final activeBranchId = branchProv.currentBranch!.id;

      final response = await _apiService.saveSaleTransaction(_transaction,
          branchId: activeBranchId // ✅ Correctly camelCased!
          );

      final saleId = response['id'] ?? 'unknown_id';
      final invoiceId = response['invoiceId'] ?? 'INV';

      if (_loadedDraftId != null) {
        await _apiService.deleteDraft(_loadedDraftId!);
      }

      if (mounted) {
        _showSaleSuccessDialog(saleId, invoiceId);
      }
    } catch (e) {
      _showSnack("Error: $e", Colors.red);
      setState(() => _isLoading = false);
    }
  }

  // ===========================================================================
  // 🔥 MODERN SALE PREVIEW / SUCCESS MODAL
  // ===========================================================================

  void _showSaleSuccessDialog(String saleId, String invoiceId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header with Green Check
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  decoration: BoxDecoration(
                    color: Colors.green[50],
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 30,
                        backgroundColor: Colors.green,
                        child: Icon(Ionicons.checkmark,
                            color: Colors.white, size: 36),
                      ),
                      const SizedBox(height: 12),
                      Text("Sale Successful!",
                          style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.green[800])),
                      const SizedBox(height: 4),
                      Text("Invoice #$invoiceId",
                          style: GoogleFonts.poppins(color: Colors.grey[600])),
                      const SizedBox(height: 12),
                      Text(
                        "${_transaction.currency} ${_displayTotalAmount.toStringAsFixed(2)}",
                        style: GoogleFonts.poppins(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),

                // Sale Details Preview
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // Customer Row
                      Row(
                        children: [
                          const Icon(Ionicons.person_outline,
                              size: 18, color: Colors.grey),
                          const SizedBox(width: 8),
                          Text(_transaction.customerName,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text(_transaction.customerPhone,
                              style: GoogleFonts.poppins(color: Colors.grey)),
                        ],
                      ),
                      const Divider(height: 24),

                      // Items Summary
                      ..._cartItems.take(2).map((item) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                    child: Text(
                                        "${item.qty}x ${item.productName}",
                                        style:
                                            GoogleFonts.poppins(fontSize: 13),
                                        overflow: TextOverflow.ellipsis)),
                                Text(
                                    "${_transaction.currency} ${item.total.toStringAsFixed(2)}",
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          )),
                      if (_cartItems.length > 2)
                        Text("+ ${_cartItems.length - 2} more items...",
                            style: GoogleFonts.poppins(
                                fontSize: 12, color: Colors.grey)),

                      const SizedBox(height: 24),

                      // 4 ACTION BUTTONS GRID
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildModernActionButton(
                            icon: Ionicons.eye_outline,
                            label: "Preview",
                            color: Colors.blue,
                            onTap: () => _generateAndPrintPdf(saleId),
                          ),
                          _buildModernActionButton(
                            icon: Ionicons.download_outline,
                            label: "Download",
                            color: Colors.orange,
                            onTap: () => _downloadReceiptPdf(saleId, invoiceId),
                          ),
                          _buildModernActionButton(
                            icon: Ionicons.logo_whatsapp,
                            label: "Send",
                            color: Colors.green,
                            onTap: () =>
                                _sendToWhatsApp(_transaction.customerPhone),
                          ),
                          _buildModernActionButton(
                            icon: Ionicons.print_outline,
                            label: "Print",
                            color: Colors.black,
                            onTap: () => _generateAndPrintPdf(saleId),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Navigation Buttons
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(24))),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.pop(context); // Go back to Home
                          },
                          child: Text("Exit Home",
                              style: GoogleFonts.poppins(
                                  color: Colors.grey[600],
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: _primaryColor,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12))),
                          onPressed: () {
                            Navigator.pop(context);
                            _resetForm();
                            setState(() => _isLoading = false);
                          },
                          child: Text("New Sale",
                              style: GoogleFonts.poppins(
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                )
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModernActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.black87)),
        ],
      ),
    );
  }

  // --- PDF Helper ---
  Future<Uint8List> _generatePdfBytes(String saleId) async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final storeDetails = await _apiService.getStoreDetails();
    Map<String, dynamic> storeData = Map<String, dynamic>.from(storeDetails);
    if (_storeSettings.logoUrl != null)
      storeData['logoUrl'] = _storeSettings.logoUrl;
    storeData['storeName'] =
        storeData['storeName'] ?? authProvider.user?.name ?? 'My Store';

    final Map<String, dynamic> saleDataMap = {
      'invoiceId': 'INV',
      'createdAt': _transaction.createdAt.toDate().toIso8601String(),
      'customerName': _transaction.customerName,
      'customerPhone': _transaction.customerPhone,
      'invoiceCurrency': _transaction.currency,
      'totalAmount': _displayTotalAmount,
      'totalPaid': _totalPaid,
      'debtAmount': _debtRemaining > 0 ? _debtRemaining : 0.0,
      'items': _cartItems
          .map((item) => {
                'productName': item.productName,
                'quantity': item.qty,
                'pricePerUnit': item.price,
                'subtotal': item.total,
                'selectedVariants': item.selectedVariants
              })
          .toList(),
    };

    return await PdfTemplates.generateInvoice(
      saleData: saleDataMap,
      store: storeData,
      planId: authProvider.subscriptionPlanId ?? 'trial',
      templatePreference: _storeSettings.invoiceTemplate,
    );
  }

  // Action 1 & 4
  Future<void> _generateAndPrintPdf(String saleId) async {
    try {
      final pdfBytes = await _generatePdfBytes(saleId);
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: 'Receipt_$saleId',
      );
    } catch (e) {
      _showSnack("Error generating PDF: $e", Colors.red);
    }
  }

  // 🔥 FIX 1: DOWNLOAD TO DOWNLOADS FOLDER (Like Web)
  Future<void> _downloadReceiptPdf(String saleId, String invoiceId) async {
    try {
      final pdfBytes = await _generatePdfBytes(saleId);
      final fileName = "Receipt_$invoiceId.pdf";

      String path;
      if (Platform.isAndroid) {
        // Force Download folder to make it visible to user
        path = "/storage/emulated/0/Download/$fileName";
      } else {
        final dir = await getApplicationDocumentsDirectory();
        path = "${dir.path}/$fileName";
      }

      final file = File(path);
      await file.writeAsBytes(pdfBytes);

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(
          children: [
            const Icon(Ionicons.checkmark_circle, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text("Downloaded to: $path")),
          ],
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 4),
      ));
    } catch (e) {
      // Fallback if permission denied
      _showSnack("Saved internally. Share to save externally.", Colors.orange);
      await Printing.sharePdf(
          bytes: await _generatePdfBytes(saleId), filename: "Receipt.pdf");
    }
  }

  // Action 3: Send (WhatsApp)
  Future<void> _sendToWhatsApp(String phone) async {
    if (phone.isEmpty) {
      _showSnack("No phone number available", Colors.red);
      return;
    }
    String cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.length == 7) {
      cleanPhone = "25263$cleanPhone";
    } else if (cleanPhone.length == 9 && cleanPhone.startsWith('63')) {
      cleanPhone = "252$cleanPhone";
    }
    final message =
        "Hello ${_transaction.customerName}, here is your receipt for ${_transaction.currency} ${_displayTotalAmount.toStringAsFixed(2)}.";
    final url = Uri.parse(
        "https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}");
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        _showSnack("Could not launch WhatsApp", Colors.red);
      }
    } catch (e) {
      _showSnack("Error opening WhatsApp: $e", Colors.red);
    }
  }

  // ===========================================================================
  // 🧩 PRODUCT & VARIANT
  // ===========================================================================

  void _checkAndAddProduct(Product product) {
    if (product.options.isNotEmpty) {
      _showVariantSelectorSheet(product);
      return;
    }
    double price =
        (product.salePrices[_transaction.currency] as num?)?.toDouble() ?? 0.0;
    if (price <= 0) {
      _showManualPriceDialog(product.name).then((enteredPrice) {
        if (enteredPrice != null && enteredPrice > 0) {
          _addItemToCart(product, {}, manualPriceOverride: enteredPrice);
        }
      });
    } else {
      _addItemToCart(product, {});
    }
  }

  Future<void> _showVariantSelectorSheet(Product product) async {
    Map<String, String> selected = {};
    for (var opt in product.options) {
      if (opt.values.isNotEmpty) selected[opt.name] = opt.values.first;
    }
    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) {
          return StatefulBuilder(builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Select Options",
                      style: GoogleFonts.poppins(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(product.name,
                      style: GoogleFonts.poppins(color: Colors.grey)),
                  const SizedBox(height: 20),
                  ...product.options.map((opt) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(opt.name,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            value: selected[opt.name],
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.grey[100],
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                            ),
                            items: opt.values
                                .map((v) =>
                                    DropdownMenuItem(value: v, child: Text(v)))
                                .toList(),
                            onChanged: (val) {
                              setModalState(() => selected[opt.name] = val!);
                            },
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryColor,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      onPressed: () {
                        Navigator.pop(ctx);
                        double price =
                            (product.salePrices[_transaction.currency] as num?)
                                    ?.toDouble() ??
                                0.0;
                        if (price <= 0) {
                          _showManualPriceDialog(product.name).then((p) {
                            if (p != null)
                              _addItemToCart(product, selected,
                                  manualPriceOverride: p);
                          });
                        } else {
                          _addItemToCart(product, selected);
                        }
                      },
                      child: Text("Add to Cart",
                          style: GoogleFonts.poppins(
                              color: Colors.black,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          });
        });
  }

  // ===========================================================================
  // 🧩 CUSTOMER & SEARCH
  // ===========================================================================

  // ---------------------------------------------------------------------------
  // 🧩 CUSTOMER CARD (WITH SEARCH BUTTON)
  // ---------------------------------------------------------------------------
  Widget _buildCustomerCard() {
    bool hasCustomer = _selectedCustomer != null;
    return Card(
      elevation: 2,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Avatar
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: _accentColor.withOpacity(0.2), shape: BoxShape.circle),
              child: Icon(hasCustomer ? Ionicons.person : Ionicons.person_add,
                  color: Colors.black),
            ),
            const SizedBox(width: 12),

            // Name Area (Clickable)
            Expanded(
              child: InkWell(
                onTap: _showCustomerSearch,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        hasCustomer
                            ? _selectedCustomer!.name
                            : "Select Customer",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: hasCustomer ? Colors.black : Colors.red)),
                    if (hasCustomer)
                      Text("${_selectedCustomer!.phone}",
                          style: GoogleFonts.poppins(
                              color: Colors.grey, fontSize: 13)),
                  ],
                ),
              ),
            ),

            // 🔥 ACTIONS: SEARCH & ADD
            if (!hasCustomer) ...[
              IconButton(
                  icon: const Icon(Ionicons.search_circle,
                      color: Colors.blue, size: 34),
                  onPressed: _showCustomerSearch,
                  tooltip: "Search"),
              IconButton(
                  icon: const Icon(Ionicons.add_circle,
                      color: Colors.green, size: 34),
                  onPressed: () => _showFullCustomerCreateDialog(),
                  tooltip: "Create New"),
            ] else
              IconButton(
                  icon: const Icon(Ionicons.create_outline,
                      color: Colors.grey, size: 28),
                  onPressed: () => _showFullCustomerCreateDialog()),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ➕ CREATE CUSTOMER (SAVES LOWERCASE SEARCH NAME)
  // ---------------------------------------------------------------------------
  void _showCustomerSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CustomerSearchSheet(
        apiService: _apiService,
        onSelect: (c) {
          setState(() => _selectedCustomer = c);
          Navigator.pop(ctx);
        },
        // 🔥 ADDED THIS MISSING PART
        onCreate: (name) {
          Navigator.pop(ctx); // Close search sheet
          _showFullCustomerCreateDialog(
              initialName: name); // Open create dialog
        },
        primaryColor: _primaryColor,
      ),
    );
  }

  void _showProductSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProductSearchSheet(
        apiService: _apiService,
        onSelect: (p) {
          Navigator.pop(ctx);
          _checkAndAddProduct(p);
        },
        onCreate: (code) {
          Navigator.pop(ctx);
          _navigateAndCreateProduct(initialName: code);
        },
      ),
    );
  }

  void _openQuickPickModal() {
    // 🔥 LEDGER ISOLATION: Use the actively selected branch, not the user's static assignment
    final branchProv = Provider.of<BranchProvider>(context, listen: false);
    final activeBranchId = branchProv.currentBranch?.id ?? 'all';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => QuickPickModal(
        invoiceCurrency: _transaction.currency,
        branchId: activeBranchId, // 🔥 PASSED TO WIDGET
        onAddItems: (List<QuickPickItem> selectedItems) async {
          for (var item in selectedItems) {
            await _safeAddToCart(item.product, {}, qty: item.qty.toDouble());
          }
        },
      ),
    );
  }

  // 🔥 Helper for Debt Popup (Replaces Bad Alert)
  Future<void> _showDebtCustomerInputSheet() async {
    final nameCtrl = TextEditingController(
        text: _selectedCustomer?.name == 'Walk-in Customer'
            ? ''
            : _selectedCustomer?.name);
    final phoneCtrl = TextEditingController(text: _selectedCustomer?.phone);

    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                  left: 20,
                  right: 20,
                  top: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Ionicons.warning, color: Colors.orange),
                    SizedBox(width: 10),
                    Text("Debt Requires Customer",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, fontSize: 18))
                  ]),
                  const SizedBox(height: 10),
                  Text(
                      "You cannot sell on debt to 'Walk-in'. Please enter details below to continue.",
                      style: GoogleFonts.poppins(color: Colors.grey)),
                  const SizedBox(height: 20),
                  TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                          labelText: "Customer Name",
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)))),
                  const SizedBox(height: 12),
                  TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                          labelText: "Phone Number",
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)))),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor),
                        onPressed: () {
                          if (nameCtrl.text.isNotEmpty &&
                              phoneCtrl.text.isNotEmpty) {
                            setState(() {
                              _selectedCustomer = CustomerWrapper(
                                  id: "new_${DateTime.now().millisecondsSinceEpoch}",
                                  name: nameCtrl.text,
                                  phone: phoneCtrl.text,
                                  address: _selectedCustomer?.address);
                            });
                            Navigator.pop(ctx);
                          }
                        },
                        child: Text("Save & Continue",
                            style: GoogleFonts.poppins(
                                color: Colors.black,
                                fontWeight: FontWeight.bold))),
                  )
                ],
              ),
            ));
  }

  // Standard Create/Edit Dialog
// ---------------------------------------------------------------------------
  // ➕ CREATE CUSTOMER (SAVES LOWERCASE SEARCH NAME)
  // ---------------------------------------------------------------------------
  Future<void> _showFullCustomerCreateDialog({String? initialName}) async {
    final nameCtrl =
        TextEditingController(text: initialName ?? _selectedCustomer?.name);
    final phoneCtrl = TextEditingController(text: _selectedCustomer?.phone);
    final addressCtrl = TextEditingController(text: _selectedCustomer?.address);
    bool isSaving = false;

    await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(
            builder: (context, setModalState) => Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                    left: 16,
                    right: 16,
                    top: 16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text("Edit / Create Customer",
                      style: GoogleFonts.poppins(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                          labelText: "Name", border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: "Phone", border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: addressCtrl,
                      decoration: const InputDecoration(
                          labelText: "Address", border: OutlineInputBorder())),
                  const SizedBox(height: 20),
                  ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryColor,
                          minimumSize: const Size(double.infinity, 50)),
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (nameCtrl.text.isEmpty) return;
                              setModalState(() => isSaving = true);
                              try {
                                final tempId =
                                    "new_${DateTime.now().millisecondsSinceEpoch}";

                                // 🔥 Update Local State
                                setState(() {
                                  _selectedCustomer = CustomerWrapper(
                                      id: tempId,
                                      name: nameCtrl.text,
                                      phone: phoneCtrl.text,
                                      address: addressCtrl.text,
                                      notes: "New via Mobile");
                                });

                                // 🔥 WE DON'T CALL API HERE because `_processSale`
                                // handles the API call for 'new_' IDs.
                                // But if you edit an EXISTING customer, call API update here.

                                Navigator.pop(ctx);
                              } catch (e) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text("Error: $e")));
                              } finally {
                                setModalState(() => isSaving = false);
                              }
                            },
                      child: isSaving
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text("Save Customer",
                              style: TextStyle(color: Colors.black)))
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    // Completely delete those two lines. The UI will now load instantly!

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _surfaceColor,
          elevation: 0,
          leading: const BackButton(color: Colors.black),
          title: Text("New Sale",
              style: GoogleFonts.poppins(
                  color: Colors.black, fontWeight: FontWeight.bold)),
          centerTitle: true,
          actions: [
            IconButton(
                icon:
                    const Icon(Ionicons.calendar_outline, color: Colors.black),
                onPressed: _pickDate),
            IconButton(
                icon: const Icon(Ionicons.folder_open_outline,
                    color: Colors.blue),
                onPressed: _showDraftsModal),
            IconButton(
                icon: Icon(Ionicons.save_outline, color: _primaryColor),
                onPressed: _saveDraft),
          ],
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: _primaryColor))
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCurrencyBar(),
                          const SizedBox(height: 20),
                          _buildCustomerCard(),
                          const SizedBox(height: 20),
                          _buildSearchHeader(),
                          const SizedBox(height: 20),
                          _buildCartSection(),
                          const SizedBox(height: 25),
                          _buildPaymentGrid(),
                          const SizedBox(height: 20),
                          TextField(
                            controller: _notesController,
                            maxLines: 2,
                            decoration: InputDecoration(
                              hintText: "Add sale notes...",
                              filled: true,
                              fillColor: _surfaceColor,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.all(16),
                            ),
                          ),
                          const SizedBox(height: 100),
                        ],
                      ),
                    ),
                  ),
                  _buildStickyBottomBar(),
                ],
              ),
      ),
    );
  }

  Widget _buildCartSection() {
    if (_cartItems.isEmpty) {
      return Container(
        height: 150,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(16)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Ionicons.cart_outline, size: 40, color: Colors.grey.shade400),
            const SizedBox(height: 8),
            Text("Cart is Empty",
                style: GoogleFonts.poppins(color: Colors.grey)),
          ],
        ),
      );
    }
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: _cartItems.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = _cartItems[index];
        return Card(
          elevation: 3,
          shadowColor: Colors.black12,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(item.productName,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                          if (item.selectedVariants != null &&
                              item.selectedVariants!.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Wrap(
                                    spacing: 8,
                                    children: item.selectedVariants!.entries
                                        .map((e) => Chip(
                                            label: Text("${e.key}: ${e.value}",
                                                style: const TextStyle(
                                                    fontSize: 10,
                                                    color: Colors.black)),
                                            backgroundColor: Colors.amber[100],
                                            padding: EdgeInsets.zero,
                                            visualDensity:
                                                VisualDensity.compact))
                                        .toList()))
                        ])),
                    IconButton(
                        icon: const Icon(Ionicons.trash_outline,
                            color: Colors.red, size: 20),
                        onPressed: () =>
                            setState(() => _cartItems.removeAt(index)))
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                        child: _modernInput("Qty", item.qty,
                            (v) => setState(() => item.qty = v))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _modernInput("Price", item.price,
                            (v) => setState(() => item.price = v))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _modernInput("Disc %", item.discount,
                            (v) => setState(() => item.discount = v))),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                        "Subtotal: ${_transaction.currency} ${item.total.toStringAsFixed(2)}",
                        style: GoogleFonts.poppins(
                            color: Colors.green[700],
                            fontWeight: FontWeight.bold,
                            fontSize: 15)))
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _modernInput(String label, double value, Function(double) onChanged) {
    return TextFormField(
      initialValue: value == 0 ? '' : value.toString(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textAlign: TextAlign.center,
      style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 14),
      decoration: InputDecoration(
          labelText: label,
          labelStyle: GoogleFonts.poppins(fontSize: 12),
          isDense: true,
          filled: true,
          fillColor: _backgroundColor,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 12, horizontal: 8)),
      onChanged: (v) => onChanged(double.tryParse(v) ?? 0.0),
    );
  }

  Widget _buildStickyBottomBar() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: _surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, -5))
          ]),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text("Total Payable",
                  style: GoogleFonts.poppins(color: Colors.grey, fontSize: 14)),
              Text(
                  "${_transaction.currency} ${_displayTotalAmount.toStringAsFixed(2)}",
                  style: GoogleFonts.poppins(
                      fontSize: 22, fontWeight: FontWeight.bold))
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(_isOverpaid ? "Overpaid Amount" : "Balance Due",
                  style: GoogleFonts.poppins(
                      color: _isOverpaid ? Colors.red : Colors.grey[600],
                      fontSize: 14)),
              Text(
                  "${_transaction.currency} ${(_totalPaid - _displayTotalAmount).abs().toStringAsFixed(2)}",
                  style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: _isOverpaid
                          ? Colors.red
                          : (_debtRemaining > 0 ? Colors.orange : Colors.green),
                      fontWeight: FontWeight.w600))
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryColor,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 4),
                  onPressed: _isLoading || _isOverpaid
                      ? null
                      : () => _processSale(print: false),
                  child: Text("COMPLETE SALE",
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                          letterSpacing: 1.0))),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: _selectedDate,
        firstDate: DateTime(2020),
        lastDate: DateTime.now());
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _saveDraft() async {
    if (_cartItems.isEmpty && _selectedCustomer == null) {
      _showSnack("Nothing to save!", Colors.red);
      return;
    }
    setState(() => _isLoading = true);
    try {
      // 🔥 LEDGER ISOLATION: Get the active branch ID
      final activeBranchId = Provider.of<BranchProvider>(context, listen: false)
              .currentBranch
              ?.id ??
          'all';

      final draftData = {
        'id': _loadedDraftId,
        'branchId':
            activeBranchId, // 🔥 PAYLOAD PARITY: Maps draft to specific warehouse
        'customer': _selectedCustomer != null
            ? {
                'id': _selectedCustomer!.id,
                'name': _selectedCustomer!.name,
                'phone': _selectedCustomer!.phone,
                'address': _selectedCustomer!.address
              }
            : null,
        'invoiceCurrency': _transaction.currency,
        'totalAmount': _displayTotalAmount,
        'items': _cartItems
            .map((item) => {
                  'productId': item.productId,
                  'productName': item.productName,
                  'quantity': item.qty,
                  'pricePerUnit': item.price,
                  'discount': item.discount,
                  'manualPrice': item.isManualPrice,
                  'warehouseName': item.warehouseName,
                  'selectedVariants':
                      item.selectedVariants ?? <String, String>{},
                })
            .toList(),
        'paymentLines': _paymentControllers.entries
            .map((e) => {
                  'method': e.key,
                  'amount': double.tryParse(e.value.text) ?? 0.0,
                  'currency': _transaction.currency
                })
            .toList(),
        'notes': _notesController.text,
      };
      await _apiService.saveDraft(draftData, draftId: _loadedDraftId);
      _showSnack("Draft saved!", Colors.green);
    } catch (e) {
      _showSnack("Error: $e", Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool> _onWillPop() async {
    if (_cartItems.isEmpty) return true;

    return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text("Exit without saving?"),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text("Exit")),
                      ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx, false);
                            _saveDraft();
                            Navigator.pop(context);
                          },
                          child: const Text("Save & Exit"))
                    ])) ??
        false;
  }

  void _showSnack(String msg, Color bg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating));
  }

  void _resetForm() {
    setState(() {
      _cartItems.clear();
      _selectedCustomer = CustomerWrapper(
          id: 'walkin', name: 'Walk-in Customer', phone: '', address: null);
      _paymentControllers.clear();
      _notesController.clear();
      _initializeTransaction();
      _loadedDraftId = null;
      _selectedDate = DateTime.now();
    });
  }

  // 🧠 SMART PRICE CHECKER: Asks for price one-by-one if missing
  Future<void> _safeAddToCart(Product product, Map<String, String> variants,
      {double qty = 1.0}) async {
    double price =
        (product.salePrices[_transaction.currency] as num?)?.toDouble() ?? 0.0;

    if (price <= 0) {
      final enteredPrice = await _showManualPriceDialog(product.name);
      if (enteredPrice == null || enteredPrice <= 0) return; // User canceled
      price = enteredPrice;
    }

    await _addItemToCart(product, variants,
        manualPriceOverride: price, initialQty: qty);
  }

  Future<void> _addItemToCart(Product product, Map<String, String> variants,
      {double? manualPriceOverride, double initialQty = 1.0}) async {
    if (product.quantity <= 0) {
      _showSnack("${product.name} is Out of Stock!", Colors.red);
      return;
    }

    double price = manualPriceOverride ??
        (product.salePrices[_transaction.currency] as num?)?.toDouble() ??
        0.0;
    bool isManual = manualPriceOverride != null;

    setState(() {
      _cartItems.add(CartItemWrapperLocal(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          productId: product.id,
          productName: product.name,
          qty: initialQty, // 🔥 FIX: Uses passed quantity
          price: price,
          discount: 0.0,
          maxStock: product.quantity,
          costPrice:
              (product.costPrices[_transaction.currency] as num?)?.toDouble() ??
                  (product.costPrices['USD'] as num?)?.toDouble() ??
                  0.0,
          warehouseName: product.warehouseName ?? 'Main',
          isManualPrice: isManual,
          selectedVariants: variants));
    });
  }

  Future<double?> _showManualPriceDialog(String productName) async {
    final priceCtrl = TextEditingController();
    return await showDialog<double>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text("Enter Price"),
                content: TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        prefixText: "${_transaction.currency} ")),
                actions: [
                  ElevatedButton(
                      onPressed: () =>
                          Navigator.pop(ctx, double.tryParse(priceCtrl.text)),
                      child: const Text("OK"))
                ]));
  }

  void _showDraftsModal() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => _DraftsSheet(
            apiService: _apiService,
            onLoadDraft: (draft) {
              setState(() {
                _loadedDraftId = draft['id'];
                _notesController.text = draft['notes'] ?? '';
                _transaction.currency = draft['invoiceCurrency'] ?? 'USD';
                if (draft['customer'] != null) {
                  final c = draft['customer'];
                  _selectedCustomer = CustomerWrapper(
                      id: c['id'] ?? 'walkin',
                      name: c['name'] ?? 'Walk-in',
                      phone: c['phone'] ?? '',
                      address: c['address']);
                }
                _cartItems.clear();
                for (var item in (draft['items'] as List)) {
                  _cartItems.add(CartItemWrapperLocal(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      productId: item['productId'],
                      productName: item['productName'],
                      qty: double.tryParse(item['quantity'].toString()) ?? 1.0,
                      price: double.tryParse(item['pricePerUnit'].toString()) ??
                          0.0,
                      discount:
                          double.tryParse(item['discount'].toString()) ?? 0.0,
                      costPrice: 0.0,
                      maxStock: 999,
                      isManualPrice: item['manualPrice'] ?? false,
                      warehouseName: item['warehouseName'] ?? 'Main',
                      selectedVariants: item['selectedVariants'] != null
                          ? Map<String, String>.from(item['selectedVariants'])
                          : null));
                }
              });
              Navigator.pop(context);
            }));
  }

  void _openScanner() {
    bool isScanProcessing = false;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (context) => Scaffold(
            appBar: AppBar(
                title: const Text("Scan Barcode"),
                backgroundColor: Colors.black,
                foregroundColor: Colors.white),
            body: MobileScanner(onDetect: (capture) {
              if (isScanProcessing) return;
              final List<Barcode> barcodes = capture.barcodes;
              if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                isScanProcessing = true;
                final code = barcodes.first.rawValue!;
                Navigator.pop(context);
                _handleScannedCode(code);
              }
            }))));
  }

  Future<void> _handleScannedCode(String code) async {
    if (code.isEmpty) return;
    setState(() => _isLoading = true);

    try {
      final doc = await FirebaseFirestore.instance
          .collection('products')
          .doc(code)
          .get();

      if (doc.exists) {
        final product = Product.fromFirestore(doc);
        _checkAndAddProduct(product);
      } else {
        final results = await _apiService.searchProducts(code);
        if (results.isNotEmpty) {
          _checkAndAddProduct(results.first);
        } else {
          _showSnack("Product not found: $code", Colors.red);
        }
      }
    } catch (e) {
      _showSnack("Scan Error: $e", Colors.red);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Widget _buildCurrencyBar() {
    return SizedBox(
        height: 40,
        child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _storeSettings.currencies.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final c = _storeSettings.currencies[index];
              final isSelected = _transaction.currency == c;
              return ChoiceChip(
                  label: Text(c,
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                  selected: isSelected,
                  selectedColor: _accentColor,
                  backgroundColor: _surfaceColor,
                  onSelected: _isCurrencyLocked
                      ? null
                      : (val) {
                          if (val)
                            setState(() {
                              _transaction.currency = c;
                              _paymentControllers.clear();
                            });
                        });
            }));
  }

  Widget _buildSearchHeader() {
    return Row(
      children: [
        // 1. Existing Search Bar (Wrapped in Expanded)
        Expanded(
          child: InkWell(
            onTap: _showProductSearch,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: _surfaceColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _primaryColor.withOpacity(0.5))),
              child: Row(
                children: [
                  Icon(Ionicons.search, color: _primaryColor),
                  const SizedBox(width: 12),
                  Text("Search products...",
                      style: GoogleFonts.poppins(color: Colors.grey)),
                  const Spacer(),
                  InkWell(
                      onTap: _openScanner,
                      child: const Icon(Ionicons.scan, color: Colors.black))
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // 2. NEW: Quick Pick Browse Button & Add Product
        IconButton(
            icon:
                const Icon(Ionicons.add_circle, color: Colors.green, size: 40),
            onPressed: () => _navigateAndCreateProduct(),
            tooltip: "Add Product"),
        const SizedBox(width: 8),
        InkWell(
          onTap: _openQuickPickModal,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: _primaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _primaryColor, width: 2),
            ),
            child: Row(
              children: [
                Icon(Ionicons.grid_outline, color: _primaryColor),
                const SizedBox(width: 6),
                Text("Browse",
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, color: _primaryColor)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentGrid() {
    final allowedKeys = _paymentMethodsByCurrency[_transaction.currency] ??
        ['CASH', 'BANK', 'OTHER'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text("Payment Methods",
          style:
              GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16)),
      const SizedBox(height: 12),
      Wrap(
          spacing: 10,
          runSpacing: 10,
          children: allowedKeys.map((key) {
            final isSelected = _paymentControllers.containsKey(key);
            final label = _paymentLabels[key] ?? key;
            return InkWell(
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      _paymentControllers.remove(key);
                    } else {
                      double remaining =
                          _debtRemaining > 0 ? _debtRemaining : 0;
                      _paymentControllers[key] = TextEditingController(
                          text: remaining.toStringAsFixed(2));
                    }
                  });
                },
                child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                        color: isSelected
                            ? _accentColor.withOpacity(0.3)
                            : _surfaceColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: isSelected
                                ? _primaryColor
                                : Colors.grey.shade200)),
                    child: Text(label,
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: isSelected
                                ? Colors.black
                                : Colors.grey[700]))));
          }).toList()),
      ..._paymentControllers.entries.map((e) => Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Row(children: [
            Expanded(
                child: Text(_paymentLabels[e.key] ?? e.key,
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600))),
            SizedBox(
                width: 120,
                child: TextField(
                    controller: e.value,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.right,
                    decoration: const InputDecoration(
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder()),
                    onChanged: (_) => setState(() {})))
          ])))
    ]);
  }
}

// 🔥 3. FAST SEARCH SHEET
class _ProductSearchSheet extends StatefulWidget {
  final ApiService apiService;
  final Function(Product) onSelect;
  final Function(String) onCreate;
  const _ProductSearchSheet(
      {required this.apiService,
      required this.onSelect,
      required this.onCreate});
  @override
  State<_ProductSearchSheet> createState() => _ProductSearchSheetState();
}

class _ProductSearchSheetState extends State<_ProductSearchSheet> {
  List<Product> _results = [];
  bool _isSearching = false;
  Timer? _debounce;
  final _controller = TextEditingController();

  void _search(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (query.isEmpty) {
        setState(() {
          _results = [];
          _isSearching = false;
        });
        return;
      }
      setState(() => _isSearching = true);

      // 🔥 FIX: Convert query to lowercase
      final lowerQuery = query.toLowerCase();

      final res = await widget.apiService.searchProducts(lowerQuery);
      if (mounted) {
        setState(() {
          _results = res;
          _isSearching = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                  controller: _controller,
                  autofocus: true,
                  onChanged: _search,
                  decoration: InputDecoration(
                      hintText: "Search products...",
                      prefixIcon: const Icon(Ionicons.search),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12))))),
          Expanded(
              child: _isSearching
                  ? _buildSkeletonList()
                  : _results.isEmpty && _controller.text.isNotEmpty
                      ? _buildEmptyState()
                      : ListView.separated(
                          separatorBuilder: (context, index) => const Divider(),
                          itemCount: _results.length,
                          itemBuilder: (ctx, i) {
                            final p = _results[i];
                            return ListTile(
                                title: Text(p.name,
                                    style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w600)),
                                subtitle: Text("Stock: ${p.quantity}",
                                    style: GoogleFonts.poppins(
                                        color: Colors.grey)),
                                trailing: const Icon(
                                    Ionicons.add_circle_outline,
                                    color: Colors.blue),
                                onTap: () => widget.onSelect(p));
                          }))
        ]));
  }

  Widget _buildEmptyState() {
    return Column(
      children: [
        ListTile(
            leading: const Icon(Ionicons.add_circle, color: Colors.green),
            title: Text("Create '${_controller.text}'",
                style: const TextStyle(
                    color: Colors.green, fontWeight: FontWeight.bold)),
            onTap: () => widget.onCreate(_controller.text)),
        const Padding(
          padding: EdgeInsets.all(20.0),
          child:
              Text("No products found.", style: TextStyle(color: Colors.grey)),
        )
      ],
    );
  }

  Widget _buildSkeletonList() {
    return ListView.builder(
      itemCount: 5,
      itemBuilder: (context, index) {
        return _buildCommonSkeletonRow();
      },
    );
  }
}

// 🔥 4. DRAFTS SHEET
class _DraftsSheet extends StatelessWidget {
  final ApiService apiService;
  final Function(Map<String, dynamic>) onLoadDraft;
  const _DraftsSheet({required this.apiService, required this.onLoadDraft});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      child: FutureBuilder<List<dynamic>>(
        future: apiService.getDrafts(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text("Loading Drafts...",
                      style: GoogleFonts.poppins(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: 4,
                    itemBuilder: (ctx, i) => _buildCommonSkeletonRow(),
                  ),
                ),
              ],
            );
          }
          final drafts = snapshot.data ?? [];
          if (drafts.isEmpty)
            return const Center(child: Text("No Drafts Found"));
          return Column(children: [
            Padding(
                padding: const EdgeInsets.all(16),
                child: Text("Saved Drafts",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold))),
            Expanded(
                child: ListView.separated(
                    itemCount: drafts.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (ctx, i) {
                      final d = drafts[i];
                      return Dismissible(
                        key: Key(d['id']),
                        direction: DismissDirection.endToStart,
                        background: Container(
                            color: Colors.red,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Ionicons.trash_outline,
                                color: Colors.white)),
                        onDismissed: (direction) async {
                          await apiService.deleteDraft(d['id']);
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text("Draft Deleted")));
                        },
                        child: ListTile(
                            leading: const Icon(Ionicons.document_text_outline,
                                color: Colors.blue),
                            title: Text(d['customer']?['name'] ?? 'Walk-in',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                "${d['invoiceCurrency'] ?? 'USD'} ${d['totalAmount']}"),
                            trailing: IconButton(
                              icon: const Icon(Ionicons.trash_outline,
                                  color: Colors.red),
                              onPressed: () async {
                                await apiService.deleteDraft(d['id']);
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text("Draft Deleted")));
                              },
                            ),
                            onTap: () => onLoadDraft(d)),
                      );
                    }))
          ]);
        },
      ),
    );
  }
}

// 🔥 UPDATED CUSTOMER SEARCH SHEET
class _CustomerSearchSheet extends StatefulWidget {
  final ApiService apiService;
  final Function(CustomerWrapper) onSelect;
  final Function(String) onCreate; // Add this callback
  final Color? primaryColor; // Optional params kept

  const _CustomerSearchSheet({
    required this.apiService,
    required this.onSelect,
    required this.onCreate, // Add this
    this.primaryColor,
    Key? key,
  }) : super(key: key);

  @override
  State<_CustomerSearchSheet> createState() => _CustomerSearchSheetState();
}

class _CustomerSearchSheetState extends State<_CustomerSearchSheet> {
  final _controller = TextEditingController();
  List<Customer> _results = [];
  Timer? _debounce;
  bool _isLoading = false;

  void _search(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (query.isEmpty) return setState(() => _results = []);

      setState(() => _isLoading = true);

      // 🔥 FIX: Convert to Lowercase for "Letter Search"
      final lowerQuery = query.toLowerCase();

      final res = await widget.apiService.searchCustomers(lowerQuery);

      if (mounted) {
        setState(() {
          _results = res;
          _isLoading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: _controller,
                        autofocus: true,
                        onChanged: _search,
                        decoration: InputDecoration(
                            hintText: "Search customer name or phone...",
                            prefixIcon: const Icon(Ionicons.search),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)))),
                  ),
                  const SizedBox(width: 8),
                  // 🔥 NEW: ALWAYS VISIBLE ADD BUTTON
                  IconButton(
                    onPressed: () => widget.onCreate(_controller.text),
                    icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Ionicons.add, color: Colors.white)),
                  )
                ],
              )),
          Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty && _controller.text.isNotEmpty
                      // 🔥 QUICK CREATE BUTTON (Also shows if no results)
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Ionicons.person_add_outline,
                                size: 40, color: Colors.grey),
                            const SizedBox(height: 10),
                            Text("No customer found for '${_controller.text}'"),
                            const SizedBox(height: 15),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  widget.onCreate(_controller.text),
                              icon: const Icon(Ionicons.add),
                              label: const Text("Create New Customer"),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white),
                            )
                          ],
                        )
                      : ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (ctx, i) {
                            final c = _results[i];
                            return ListTile(
                                title: Text(c.name),
                                subtitle: Text(c.phone),
                                leading: CircleAvatar(
                                    child: Text(c.name.isNotEmpty
                                        ? c.name[0].toUpperCase()
                                        : "?")),
                                onTap: () => widget.onSelect(CustomerWrapper(
                                    id: c.id,
                                    name: c.name,
                                    phone: c.phone,
                                    address: c.address)));
                          }))
        ]));
  }
}
