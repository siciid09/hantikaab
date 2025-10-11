// lib/app/screens/add_sale_page.dart
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/models/sale_transaction.dart';
import 'package:hantikaab/app/services/firestore_service.dart';
import 'package:hantikaab/helpers/localization_helper.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/screens/subscribtion.dart'; // <-- ADDED IMPORT
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:permission_handler/permission_handler.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;

// =========================================================================
// == MAIN WIDGET: AddSalePage
// =========================================================================

class AddSalePage extends StatefulWidget {
  const AddSalePage({super.key});

  @override
  State<AddSalePage> createState() => _AddSalePageState();
}

class _AddSalePageState extends State<AddSalePage> {
  final _formKey = GlobalKey<FormState>();
  late SaleTransaction _transaction;
  bool _isSaving = false;
  bool _isInitialized = false; // <-- To handle initialization state
  StoreSettings _storeSettings = StoreSettings();
  LocalizationHelper _localizationHelper = LocalizationHelper('en');

  final _productNameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _priceController = TextEditingController();
  final _customerNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _customerWhatsappController = TextEditingController();
  final _amountPaidController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _paymentMethodNotesController = TextEditingController();
  final Map<String, TextEditingController> _paymentAmountControllers = {};

  late FirestoreService _firestoreService;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late String _currentStoreId;
  late String _currentUserId;
  late String _currentUserName;

  double get _displayTotalAmount {
    final existingTotal = _transaction.totalAmount;
    final pendingQty = double.tryParse(_quantityController.text) ?? 0.0;
    final pendingPrice = double.tryParse(_priceController.text) ?? 0.0;
    final pendingTotal = pendingQty * pendingPrice;
    return existingTotal + pendingTotal;
  }

  double get _displayAmountToPay {
    switch (_transaction.paymentType) {
      case 'dhamaan':
        return _displayTotalAmount;
      case 'badh':
        return double.tryParse(_amountPaidController.text) ?? 0.0;
      default:
        return 0.0;
    }
  }

  // lib/app/screens/add_sale_page.dart

// ...
  double get _displayDebtAmount {
    final total = _displayTotalAmount;
    final paid = _displayAmountToPay;
    final debt = total - paid;
    // Ensure the debt amount is never negative
    return debt < 0 ? 0.0 : debt;
  }
// ...

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _currentStoreId = authProvider.storeId ?? '';
      _currentUserId = authProvider.userId ?? '';
      _currentUserName = authProvider.user?.name ?? 'Unknown User';
      _firestoreService = FirestoreService(
        storeId: _currentStoreId,
        userId: _currentUserId,
        userName: _currentUserName,
      );
      _fetchSettingsAndInitialize();
    }
  }

  Future<void> _fetchSettingsAndInitialize() async {
    // in add_sale.dart
    final settingsService =
        SettingsService(storeId: _currentStoreId); // Correct
    final settings = await settingsService.settingsStream.first;

    if (mounted) {
      setState(() {
        _storeSettings = settings;
        _localizationHelper = LocalizationHelper(settings.language);
        _initializeTransaction();
        _isInitialized = true;
      });
    }
  }

  @override
  void dispose() {
    _productNameController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _customerWhatsappController.dispose();
    _amountPaidController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _paymentMethodNotesController.dispose();
    _disposePaymentAmountControllers();
    super.dispose();
  }

  void _disposePaymentAmountControllers() {
    _paymentAmountControllers.forEach((_, controller) => controller.dispose());
    _paymentAmountControllers.clear();
  }

  void _initializeTransaction() {
    _transaction = SaleTransaction(
      storeId: _currentStoreId,
      currency: _storeSettings.currencies.isNotEmpty
          ? _storeSettings.currencies.first
          : 'USD',
      createdAt: Timestamp.now(),
      items: [],
      paymentDetails: [],
    );
  }

  String _formatCurrency(double amount) {
    final currency = _transaction.currency;
    if (currency == 'USD') {
      return NumberFormat.currency(locale: 'en_US', symbol: '\$')
          .format(amount);
    } else if (currency == 'SLSH') {
      return 'SLSH ${NumberFormat('#,##0', 'en_US').format(amount)}';
    } else {
      return '$currency ${NumberFormat('#,##0.00', 'en_US').format(amount)}';
    }
  }

  void _resetForm() {
    setState(() {
      _formKey.currentState?.reset();
      _productNameController.clear();
      _quantityController.text = '1';
      _priceController.clear();
      _customerNameController.clear();
      _customerPhoneController.clear();
      _customerWhatsappController.clear();
      _amountPaidController.clear();
      _descriptionController.clear();
      _notesController.clear();
      _paymentMethodNotesController.clear();
      _disposePaymentAmountControllers();
      _initializeTransaction();
    });
  }

  void _addNewLineItem() {
    if (_productNameController.text.isEmpty || _priceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_localizationHelper.translate('enter product and price')),
        backgroundColor: Colors.orange,
      ));
      return;
    }
    setState(() {
      final newItem = LineItem(
        productName: _productNameController.text,
        quantity: double.tryParse(_quantityController.text) ?? 1.0,
        pricePerUnit: double.tryParse(_priceController.text) ?? 0.0,
      );
      _transaction.items.insert(0, newItem);
      _updatePaymentDetailsOnItemChange();
      _productNameController.clear();
      _quantityController.text = '1';
      _priceController.clear();
      FocusScope.of(context).unfocus();
    });
  }

  void _deleteLineItem(int index) {
    setState(() {
      _transaction.items.removeAt(index);
      _updatePaymentDetailsOnItemChange();
    });
  }

  void _updatePaymentDetailsOnItemChange() {
    if (_transaction.paymentDetails.length == 1) {
      final detail = _transaction.paymentDetails.first;
      final methodKey = detail.keys.first;
      if (methodKey != 'si kale') {
        final amountToPay = _transaction.amountToPay;
        _paymentAmountControllers[methodKey]?.text =
            amountToPay > 0 ? amountToPay.toStringAsFixed(2) : '';
        detail[methodKey] = amountToPay;
      }
    }
  }

  // ============== NEW UPGRADE DIALOG =================
  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(_localizationHelper.translate('trial_ended_title')),
        content: Text(_localizationHelper.translate('trial_ended_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_localizationHelper.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop(); // Close dialog
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SubscriptionScreen(),
              ));
            },
            child: Text(_localizationHelper.translate('upgrade_now')),
          ),
        ],
      ),
    );
  }
  // ======================================================

  Future<void> _saveSale() async {
    // ============== MODIFIED: SUBSCRIPTION CHECK ADDED HERE ==============
    // ============== MODIFIED: SUBSCRIPTION CHECK ADDED HERE ==============
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    // CORRECTED: Use a boolean getter that likely exists on your provider
    // to check if the subscription is paid or the trial is still valid.
    if (!authProvider.isSubscriptionActive) {
      _showUpgradeDialog();
      return; // Stop the function if subscription is not active
    }
    // ====================================================================

    FocusScope.of(context).unfocus();

    if (_productNameController.text.isNotEmpty &&
        _priceController.text.isNotEmpty) {
      _addNewLineItem();
    }

    await Future.delayed(const Duration(milliseconds: 50));

    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_localizationHelper.translate('fill required fields')),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (_transaction.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_localizationHelper.translate('add at least one item')),
        backgroundColor: Colors.red,
      ));
      return;
    }

    _transaction.customerName = _customerNameController.text;
    _transaction.customerPhone = _customerPhoneController.text;
    _transaction.customerWhatsapp = _customerWhatsappController.text.isEmpty
        ? null
        : _customerWhatsappController.text;
    _transaction.description = _descriptionController.text.isEmpty
        ? null
        : _descriptionController.text;
    _transaction.notes =
        _notesController.text.isEmpty ? null : _notesController.text;
    _transaction.paymentMethodNotes = _paymentMethodNotesController.text.isEmpty
        ? null
        : _paymentMethodNotesController.text;
    _transaction.amountPaid = double.tryParse(_amountPaidController.text);

    setState(() => _isSaving = true);
    try {
      final saleId = await _firestoreService.saveSaleTransaction(_transaction);
      _transaction.saleId = saleId; // Assign the returned saleId
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(_localizationHelper.translate('sale saved successfully'))),
      );
      final storeDoc =
          await _firestore.collection('stores').doc(_currentStoreId).get();
      final storeDetails = storeDoc.data() ?? {};
      if (mounted) {
        _showInvoiceGenerationPopup(context, _transaction, storeDetails);
      }
      _resetForm();
    } catch (e) {
      print("Error saving sale: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kaydinta way fashilantay: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<List<String>> _fetchProductNames(String query) async {
    if (_currentStoreId.isEmpty) return [];
    List<String> productNames = [];
    try {
      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: _currentStoreId)
          .orderBy('name')
          .startAt([query.toLowerCase()])
          .endAt(['${query.toLowerCase()}\uf8ff'])
          .limit(10)
          .get();
      productNames = querySnapshot.docs
          .map((doc) => doc.data()['name'] as String)
          .toList();
    } catch (e) {
      print("Error fetching product names: $e");
    }
    return productNames;
  }

  Future<void> _fetchProductPrice(String productName) async {
    if (_currentStoreId.isEmpty) return;
    try {
      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: _currentStoreId)
          .where('name', isEqualTo: productName)
          .limit(1)
          .get();
      if (querySnapshot.docs.isNotEmpty) {
        final data = querySnapshot.docs.first.data();
        final price = (data['salePrice'] as num?)?.toDouble() ?? 0.0;
        _priceController.text = price.toString();
        setState(() {});
      }
    } catch (e) {
      print("Error fetching product price: $e");
    }
  }

  Future<void> _showInvoiceGenerationPopup(BuildContext context,
      SaleTransaction transaction, Map<String, dynamic> storeDetails) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_localizationHelper.translate('generate invoice_q')),
        content:
            Text(_localizationHelper.translate('generate invoice for sale')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(_localizationHelper.translate('no thanks'))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Create the invoice record in Firestore first
              await _firestoreService.createInvoiceFromSale(transaction);
              // Then generate and show the PDF
              _generateAndShowPdf(transaction, storeDetails);
            },
            child: Text(_localizationHelper.translate('yes_generate')),
          ),
        ],
      ),
    );
  }

  Future<void> _generateAndShowPdf(
      SaleTransaction transaction, Map<String, dynamic> storeDetails) async {
    final pdf = pw.Document();
    final String companyName = storeDetails['name'] ?? 'Hanti-kaab Business';
    final String companyPhone = storeDetails['phone'] ?? 'N/A';
    final String companyAddress =
        storeDetails['address'] ?? 'Hargeisa, Somalia';

    final theme = pw.ThemeData.withFont(
      base: await PdfGoogleFonts.poppinsRegular(),
      bold: await PdfGoogleFonts.poppinsBold(),
    );

    pw.ImageProvider? logoImage;
    if (_storeSettings.logoUrl != null) {
      try {
        final response = await http.get(Uri.parse(_storeSettings.logoUrl!));
        if (response.statusCode == 200) {
          logoImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        print("Error fetching logo for PDF: $e");
      }
    }

    pw.Widget _buildLogo() {
      if (logoImage != null) {
        return pw.Image(logoImage,
            width: 50, height: 50, fit: pw.BoxFit.contain);
      }
      final String letter =
          companyName.isNotEmpty ? companyName[0].toUpperCase() : 'B';
      return pw.Container(
        width: 50,
        height: 50,
        decoration: const pw.BoxDecoration(
          color: PdfColors.blue700,
          shape: pw.BoxShape.circle,
        ),
        child: pw.Center(
          child: pw.Text(
            letter,
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      );
    }

    pdf.addPage(
      pw.Page(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildLogo(),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        companyName,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 16),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(companyAddress),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'INVOICE',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 32,
                            color: PdfColors.black),
                      ),
                      pw.SizedBox(height: 8),
                      // === COMPANY INFO MOVED HERE ===
                      pw.Text(companyName,
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text(companyPhone),
                      pw.SizedBox(height: 12),
                      pw.Text(
                        'Invoice No: #${transaction.saleId?.substring(0, 8) ?? 'N/A'}',
                        style: const pw.TextStyle(color: PdfColors.grey700),
                      ),
                      pw.Text(
                        'Date: ${DateFormat('dd MMMM, yyyy').format(transaction.createdAt.toDate())}',
                        style: const pw.TextStyle(color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 40),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('INVOICE TO:',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700)),
                  pw.SizedBox(height: 8),
                  pw.Text(transaction.customerName,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(transaction.customerPhone),
                ],
              ),
              pw.SizedBox(height: 30),
              pw.Table.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.blue700),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                },
                cellPadding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                headers: ['DESCRIPTION', 'QTY', 'PRICE', 'TOTAL'],
                data: transaction.items
                    .map((item) => [
                          item.productName,
                          item.quantity.toStringAsFixed(0),
                          _formatCurrency(item.pricePerUnit),
                          _formatCurrency(item.itemTotal),
                        ])
                    .toList(),
              ),
              pw.Divider(color: PdfColors.grey400, height: 1),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.SizedBox(
                    width: 250,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('SUBTOTAL:',
                                style: const pw.TextStyle(
                                    color: PdfColors.grey700)),
                            pw.Text(_formatCurrency(transaction.totalAmount)),
                          ],
                        ),
                        pw.Divider(),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('AMOUNT PAID:',
                                style: const pw.TextStyle(
                                    color: PdfColors.grey700)),
                            pw.Text(_formatCurrency(transaction.amountToPay)),
                          ],
                        ),
                        pw.SizedBox(height: 10),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(8),
                          color: PdfColors.blue700,
                          child: pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('GRAND TOTAL (AMOUNT DUE):',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      color: PdfColors.white)),
                              pw.Text(_formatCurrency(transaction.debtAmount),
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold,
                                      color: PdfColors.white)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.Spacer(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('TERMS & CONDITIONS',
                            style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.grey700)),
                        pw.SizedBox(height: 4),
                        pw.Text(
                            '1. All sales are final. Please check goods upon receipt.',
                            style: const pw.TextStyle(fontSize: 9)),
                        pw.Text(
                            '2. Interest will be charged on overdue accounts.',
                            style: const pw.TextStyle(fontSize: 9)),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Column(
                    children: [
                      pw.Container(
                        width: 150,
                        height: 1,
                        color: PdfColors.black,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text('Authorized Signature'),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 20),
              pw.Center(
                child: pw.Text('Thank you for your business!',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );

    Future<void> saveAndLaunchFile(List<int> bytes, String fileName) async {
      try {
        var status = await Permission.storage.status;
        if (!status.isGranted) {
          await Permission.storage.request();
        }

        final dir = await getDownloadsDirectory();
        if (dir != null) {
          final file = File('${dir.path}/$fileName');
          await file.writeAsBytes(bytes);

          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(content: Text('Downloaded to ${file.path}')),
          );
        } else {
          ScaffoldMessenger.of(this.context).showSnackBar(
            const SnackBar(content: Text('Could not find downloads directory')),
          );
        }
      } catch (e) {
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(content: Text('Error downloading file: $e')),
        );
      }
    }

    await showModalBottomSheet(
      context: this.context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.5,
          expand: false,
          builder: (BuildContext context, ScrollController scrollController) {
            return Scaffold(
              appBar: AppBar(
                title: Text(_localizationHelper.translate('invoice_preview'),
                    style: GoogleFonts.poppins(
                        fontSize: 20, fontWeight: FontWeight.bold)),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.download),
                    tooltip: 'Download PDF',
                    onPressed: () async {
                      final bytes = await pdf.save();
                      final fileName =
                          'Invoice-${transaction.saleId?.substring(0, 8) ?? 'file'}.pdf';
                      await saveAndLaunchFile(bytes, fileName);
                    },
                  ),
                ],
              ),
              body: PdfPreview(
                build: (format) => pdf.save(),
                allowSharing: true,
                allowPrinting: true,
                canChangePageFormat: false,
                canDebug: false,
              ),
            );
          },
        );
      },
    );
  }

  Future<bool> _onWillPop() async {
    if ((_transaction.items.isNotEmpty ||
            _productNameController.text.isNotEmpty) &&
        !_isSaving) {
      final shouldPop = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_localizationHelper.translate('are_you_sure_q'),
              style: GoogleFonts.poppins()),
          content: Text(
              _localizationHelper.translate('unsaved_changes_warning'),
              style: GoogleFonts.poppins()),
          actions: <Widget>[
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(_localizationHelper.translate('no_stay'),
                    style: GoogleFonts.poppins())),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(_localizationHelper.translate('yes_exit'),
                  style: GoogleFonts.poppins(color: Colors.red)),
            ),
          ],
        ),
      );
      return shouldPop ?? false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_localizationHelper.translate('new_sale'),
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final primaryColor = Theme.of(context).primaryColor;
    final isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_localizationHelper.translate('new_sale'),
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          leading: IconButton(
            icon: const Icon(Ionicons.arrow_back_outline),
            onPressed: () async {
              if (await _onWillPop()) {
                Navigator.of(context).pop();
              }
            },
          ),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 120.0),
            children: [
              _buildSectionHeader(
                  '1. ${_localizationHelper.translate('customer')}',
                  Ionicons.person_outline),
              _buildCustomerSection(),
              const SizedBox(height: 24),
              _buildSectionHeader(
                  '2. ${_localizationHelper.translate('products')}',
                  Ionicons.cart_outline),
              _buildLineItemsSection(),
              const SizedBox(height: 24),
              _buildSectionHeader(
                  '3. ${_localizationHelper.translate('payment')}',
                  Ionicons.wallet_outline),
              _buildPaymentSection(),
              const SizedBox(height: 24),
              _buildSectionHeader(
                  '4. ${_localizationHelper.translate('Xog dheeraad ah ikhtiyaar')}',
                  Ionicons.document_text_outline),
              _buildNotesSection(),
            ],
          ),
        ),
        floatingActionButton: Visibility(
          visible: !isKeyboardVisible,
          child: FloatingActionButton.extended(
            onPressed: _isSaving ? null : _saveSale,
            label: Text(
                _isSaving
                    ? _localizationHelper.translate('saving')
                    : _localizationHelper.translate('save_sale'),
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
            icon: _isSaving
                ? Container(
                    width: 24,
                    height: 24,
                    padding: const EdgeInsets.all(2.0),
                    child: const CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 3))
                : const Icon(Ionicons.save_outline),
            backgroundColor: primaryColor,
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).primaryColor, size: 20),
          const SizedBox(width: 8),
          Text(title,
              style: GoogleFonts.poppins(
                  fontSize: 18, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildCustomerSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _buildTextField(
              controller: _customerNameController,
              label: _localizationHelper.translate('Magaca macmiilka'),
              hint: _localizationHelper.translate('Magaca macmiilka'),
              validator: (v) => (v == null || v.isEmpty)
                  ? _localizationHelper.translate('name is required')
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _customerPhoneController,
              label: _localizationHelper.translate('lambarka macmiiilka'),
              hint: _localizationHelper.translate('enter phone number'),
              keyboardType: TextInputType.phone,
              validator: (v) => (v == null || v.isEmpty)
                  ? _localizationHelper.translate('phone is required')
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _customerWhatsappController,
              label:
                  '${_localizationHelper.translate('whatsapp')} (${_localizationHelper.translate('optional')})',
              hint: _localizationHelper.translate('enter whatsapp number'),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLineItemsSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_transaction.items.isNotEmpty)
              ..._transaction.items.asMap().entries.map((entry) {
                int idx = entry.key;
                LineItem item = entry.value;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.productName,
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
                  subtitle: Text(
                      '${item.quantity.toStringAsFixed(0)} x ${_formatCurrency(item.pricePerUnit)}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_formatCurrency(item.itemTotal),
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).primaryColor)),
                      IconButton(
                        icon: const Icon(Ionicons.trash_outline,
                            color: Colors.redAccent, size: 20),
                        onPressed: () => _deleteLineItem(idx),
                      ),
                    ],
                  ),
                );
              }),
            if (_transaction.items.isNotEmpty) const Divider(height: 20),
            Text(_localizationHelper.translate('kudarida shay cusub iibka'),
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildTextField(
                    controller: _productNameController,
                    label: _localizationHelper.translate('product'),
                    hint: _localizationHelper.translate('product name'),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: ElevatedButton(
                    onPressed: _showProductPicker,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Icon(Ionicons.list_outline),
                  ),
                )
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _buildTextField(
                      controller: _quantityController,
                      label: _localizationHelper.translate('quantity'),
                      hint: '1',
                      keyboardType: TextInputType.number,
                      onChanged: (value) => setState(() {}),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: _buildTextField(
                      controller: _priceController,
                      label: _localizationHelper.translate('price'),
                      hint: '0.00',
                      onChanged: (value) => setState(() {}),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 8.0, top: 12.0),
                        child: Text(
                            _transaction.currency == 'USD'
                                ? '\$ '
                                : '${_transaction.currency} ',
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
                      ]),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _addNewLineItem,
                icon: const Icon(Ionicons.add),
                label: Text(_localizationHelper.translate('add_this item'),
                    style: GoogleFonts.poppins()),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      Theme.of(context).primaryColor.withOpacity(0.1),
                  foregroundColor: Theme.of(context).primaryColor,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildFormSubHeader(_localizationHelper.translate('Nooca lacagta')),
            Row(
              children: _storeSettings.currencies.map((currency) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: _buildDynamicChoiceChip(
                        currency, _transaction.currency == currency, (v) {
                      if (v) {
                        setState(() {
                          _transaction.currency = currency;
                        });
                      }
                    }),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 24),
            _buildFormSubHeader(
                _localizationHelper.translate('inta la bixiyay')),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: ['dhamaan', 'badh', 'waxba'].map((type) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: _buildDynamicChoiceChip(
                        _localizationHelper.translate(type),
                        _transaction.paymentType == type, (selected) {
                      if (selected) {
                        setState(() {
                          _transaction.paymentType = type;
                          if (type == 'dhamaan' || type == 'waxba') {
                            _amountPaidController.clear();
                            _transaction.amountPaid = null;
                          }
                          _updatePaymentDetailsOnItemChange();
                        });
                      }
                    }),
                  ),
                );
              }).toList(),
            ),
            if (_transaction.paymentType == 'badh') ...[
              const SizedBox(height: 16),
              _buildTextField(
                controller: _amountPaidController,
                label: _localizationHelper.translate('amount_paid'),
                hint: '0.00',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (value) => setState(() {}),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 8.0, top: 12.0),
                  child: Text(
                      _transaction.currency == 'USD'
                          ? '\$ '
                          : '${_transaction.currency} ',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) {
                    return _localizationHelper
                        .translate('amount_paid_is_required');
                  }
                  final amount = double.tryParse(v) ?? 0;
                  if (amount <= 0)
                    return _localizationHelper
                        .translate('must_be_greater_than_zero');
                  if (amount >= _displayTotalAmount) {
                    return _localizationHelper
                        .translate('cannot_be_more_than_total');
                  }
                  return null;
                },
              )
            ],
            const Divider(height: 24),
            if (_transaction.paymentType != 'waxba') ...[
              _buildFormSubHeader(
                  _localizationHelper.translate('habka Lacagta lagu bixiyay')),
              Wrap(
                spacing: 8.0,
                runSpacing: 4.0,
                children: ['ZAAD', 'EDAHAB', 'CASH', 'GACANTA', 'SI KALE']
                    .map((method) {
                  final key = method.toLowerCase();
                  final isSelected = _transaction.paymentDetails
                      .any((e) => e.containsKey(key));
                  return _buildDynamicChoiceChip(
                      _localizationHelper.translate(method.toLowerCase()),
                      isSelected, (selected) {
                    setState(() {
                      if (selected) {
                        _transaction.paymentDetails.add({key: 0.0});
                        _paymentAmountControllers[key] =
                            TextEditingController();
                      } else {
                        _transaction.paymentDetails
                            .removeWhere((e) => e.containsKey(key));
                        _paymentAmountControllers[key]?.dispose();
                        _paymentAmountControllers.remove(key);
                      }
                      _updatePaymentDetailsOnItemChange();
                    });
                  });
                }).toList(),
              ),
              if (_transaction.paymentDetails.length > 1 ||
                  _transaction.paymentDetails
                      .any((e) => e.containsKey('si kale')))
                ..._paymentAmountControllers.entries.map((entry) {
                  if (entry.key != 'si kale') {
                    return Padding(
                      padding: const EdgeInsets.only(top: 12.0),
                      child: _buildTextField(
                        controller: entry.value,
                        label:
                            '${_localizationHelper.translate('amount')} ${_localizationHelper.translate(entry.key)}',
                        hint: '0.00',
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (val) {
                          final detail = _transaction.paymentDetails
                              .firstWhere((e) => e.containsKey(entry.key));
                          detail[entry.key] = double.tryParse(val) ?? 0.0;
                        },
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(left: 8.0, top: 12.0),
                          child: Text(
                              _transaction.currency == 'USD'
                                  ? '\$ '
                                  : '${_transaction.currency} ',
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                }),
              if (_transaction.paymentDetails
                  .any((e) => e.containsKey('si kale')))
                Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: _buildTextField(
                      controller: _paymentMethodNotesController,
                      label:
                          _localizationHelper.translate('other_method_details'),
                      hint: _localizationHelper
                          .translate('other_method_details_hint'),
                      validator: (v) => (v == null || v.isEmpty)
                          ? _localizationHelper
                              .translate('details_are_required')
                          : null),
                ),
              const Divider(height: 24),
            ],
            _buildTotalRow(
                '${_localizationHelper.translate('totalka alaabta')}:',
                _formatCurrency(_displayTotalAmount)),
            _buildTotalRow(
                '${_localizationHelper.translate('inta la bixiyay')}:',
                _formatCurrency(_displayAmountToPay)),
            const SizedBox(height: 4),
            _buildTotalRow(
              '${_localizationHelper.translate('deynta ku hadhay')}:',
              _formatCurrency(_displayDebtAmount),
              isEmphasized: true,
              color: _displayDebtAmount > 0 ? Colors.red : Colors.green,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _buildTextField(
                controller: _descriptionController,
                label: _localizationHelper.translate('Faahfaahin dheeri ah'),
                hint: _localizationHelper.translate('faahfaahin dheeri ah'),
                maxLines: 2),
            const SizedBox(height: 12),
            _buildTextField(
                controller: _notesController,
                label: _localizationHelper.translate('notes'),
                hint: _localizationHelper.translate('notes_hint'),
                maxLines: 2),
          ],
        ),
      ),
    );
  }

  Widget _buildFormSubHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        title,
        style: GoogleFonts.poppins(
            fontSize: 16, fontWeight: FontWeight.w500, color: Colors.black87),
      ),
    );
  }

  Widget _buildDynamicChoiceChip(
      String label, bool isSelected, Function(bool) onSelected) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: onSelected,
      labelStyle: GoogleFonts.poppins(
        color: isSelected ? Colors.black87 : Colors.black87,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
      ),
      selectedColor: Colors.yellow[700],
      backgroundColor: Colors.grey[200],
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? Colors.yellow.shade800 : Colors.grey.shade300,
        ),
      ),
    );
  }

  Widget _buildTotalRow(String label, String value,
      {bool isEmphasized = false, Color? color}) {
    final textStyle = GoogleFonts.poppins(
      fontSize: isEmphasized ? 18 : 16,
      fontWeight: isEmphasized ? FontWeight.bold : FontWeight.normal,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(fontSize: 15)),
          Text(value, style: textStyle),
        ],
      ),
    );
  }

  Widget _buildTextField({
    TextEditingController? controller,
    required String label,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    Widget? prefixIcon,
    int maxLines = 1,
    String? Function(String?)? validator,
    Function(String)? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        prefixIcon: prefixIcon,
      ),
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      style: GoogleFonts.poppins(),
      validator: validator,
      onChanged: onChanged,
    );
  }

  void _showProductPicker() async {
    List<String> products = await _fetchProductNames('');
    if (!mounted) return;
    String? selectedProduct = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, controller) {
            return StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 8.0),
                        child: TextField(
                          onChanged: (query) async {
                            final newProducts = await _fetchProductNames(query);
                            setState(() => products = newProducts);
                          },
                          decoration: InputDecoration(
                              hintText: _localizationHelper
                                  .translate('search_product'),
                              prefixIcon: const Icon(Ionicons.search),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10))),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: controller,
                          itemCount: products.length,
                          itemBuilder: (context, index) {
                            return ListTile(
                              title: Text(products[index],
                                  style: GoogleFonts.poppins()),
                              onTap: () =>
                                  Navigator.pop(context, products[index]),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );

    if (selectedProduct != null) {
      _productNameController.text = selectedProduct;
      await _fetchProductPrice(selectedProduct);
    }
  }
}

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}
