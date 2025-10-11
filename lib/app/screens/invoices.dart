// lib/app/screens/invoices.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/models/sale_transaction.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/pdf_invoice_service.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import 'dart:typed_data';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:file_saver/file_saver.dart'; // <-- Import the new package

// Data Models (Invoice, Sale)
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
    return Invoice(
        id: doc.id,
        customerName: data['customerName'] ?? 'N/A',
        customerPhone: data['customerPhone'],
        invoiceNumber: data['invoiceNumber'] ?? doc.id.substring(0, 6),
        invoiceDate: data['invoiceDate'] ?? Timestamp.now(),
        totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
        currency: data['currency'] ?? 'USD',
        status: data['status'] ?? 'Unpaid',
        saleIds: data['saleIds'] ?? []);
  }
}

class Sale {
  final String id;
  final List<LineItem> items;
  final String customerName;
  final String? customerPhone;
  final double totalAmount;
  final double? amountPaid;
  final double? debtAmount;
  final String paymentType;
  final List<dynamic>? paymentDetails;
  final Timestamp createdAt;
  final String currency;

  Sale({
    required this.id,
    required this.items,
    required this.customerName,
    this.customerPhone,
    required this.totalAmount,
    required this.amountPaid,
    required this.debtAmount,
    required this.paymentType,
    required this.paymentDetails,
    required this.createdAt,
    required this.currency,
  });

  factory Sale.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Sale(
      id: doc.id,
      items: (data['items'] as List<dynamic>?)
              ?.map((item) => LineItem(
                    productName: item['productName'] ?? '',
                    quantity: (item['quantity'] as num?)?.toDouble() ?? 0.0,
                    pricePerUnit:
                        (item['pricePerUnit'] as num?)?.toDouble() ?? 0.0,
                  ))
              .toList() ??
          [],
      customerName: data['customerName'] ?? 'N/A',
      customerPhone: data['customerPhone'],
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0.0,
      amountPaid: (data['amountPaid'] as num?)?.toDouble(),
      debtAmount: (data['debtAmount'] as num?)?.toDouble(),
      paymentType: data['paymentType'] ?? 'dhamaan',
      paymentDetails: data['paymentDetails'],
      createdAt: data['createdAt'] ?? Timestamp.now(),
      currency: data['currency'] ?? 'USD',
    );
  }
}

class InvoiceScreen extends StatefulWidget {
  final bool startWithAddInvoice;
  const InvoiceScreen({super.key, this.startWithAddInvoice = false});
  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late String _currentStoreId;
  Map<String, dynamic>? _storeDetails;
  StoreSettings _storeSettings = StoreSettings();
  bool _isInit = true;

  late bool _isAddingNewInvoice;

  List<Invoice> _invoices = [];
  DocumentSnapshot? _lastInvoiceDocument;
  bool _isFetchingInvoices = false;
  bool _hasMoreInvoices = true;
  final int _invoiceLimit = 10;
  String _listDateFilter = "All";
  String _listStatusFilter = "All";
  final TextEditingController _listSearchController = TextEditingController();
  List<Sale> _sales = [];
  DocumentSnapshot? _lastSaleDocument;
  bool _isFetchingSales = false;
  bool _hasMoreSales = true;
  final int _saleLimit = 10;
  String _addDateFilter = "All";
  DateTimeRange? _addCustomDateRange;
  final TextEditingController _addSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _isAddingNewInvoice = widget.startWithAddInvoice;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInit) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _currentStoreId = authProvider.storeId ?? '';
      _fetchStoreDetailsAndSettings();

      if (_isAddingNewInvoice) {
        _fetchSales();
      } else {
        _fetchInvoices();
      }

      _listSearchController
          .addListener(() => _onFilterChanged(isInvoiceList: true));
      _addSearchController
          .addListener(() => _onFilterChanged(isInvoiceList: false));
      _isInit = false;
    }
  }

  @override
  void dispose() {
    _listSearchController.dispose();
    _addSearchController.dispose();
    super.dispose();
  }

  Future<void> _fetchStoreDetailsAndSettings() async {
    if (_currentStoreId.isEmpty) return;
    try {
      final settingsService = SettingsService(storeId: _currentStoreId);
      final settings = await settingsService.settingsStream.first;
      final doc =
          await _firestore.collection('stores').doc(_currentStoreId).get();
      if (mounted) {
        setState(() {
          _storeDetails = doc.data();
          _storeSettings = settings;
        });
      }
    } catch (e) {
      print("Error fetching store details: $e");
    }
  }

  // lib/app/screens/invoices.dart

  Future<void> _handleInvoiceAction(String action, dynamic item) async {
    Invoice? invoice;
    Sale? sale;

    // Show a loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const Center(child: CircularProgressIndicator());
      },
    );

    try {
      if (item is Invoice) {
        invoice = item;
        if (invoice.saleIds.isEmpty) {
          throw Exception('This invoice is not linked to any sale.');
        }
        final saleDoc = await _firestore
            .collection('sales')
            .doc(invoice.saleIds.first)
            .get();
        if (saleDoc.exists) {
          sale = Sale.fromFirestore(saleDoc);
        } else {
          throw Exception('Could not find the original sale for this invoice.');
        }
      } else if (item is Sale) {
        sale = item;
      }

      if (sale == null) return;

      if (action == 'create') {
        invoice = await _createInvoiceFromSale(sale);
        if (invoice == null) {
          throw Exception('Failed to create invoice.');
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('Invoice ${invoice?.invoiceNumber} created successfully!'),
            backgroundColor: Colors.green,
          ));
        }
      }

      if (invoice == null) return;

      if (['view', 'share', 'download'].contains(action)) {
        final pdfService = PdfInvoiceService(
          sale: sale,
          invoice: invoice,
          storeDetails: _storeDetails ?? {},
          settings: _storeSettings,
        );
        final Uint8List pdfBytes = await pdfService.generatePdf();

        // Dismiss the loading indicator before showing the next screen/dialog
        Navigator.of(context, rootNavigator: true).pop();

        switch (action) {
          case 'view':
            await Navigator.of(context).push(MaterialPageRoute(
                builder: (context) => Scaffold(
                      appBar: AppBar(
                          title: Text('Invoice Preview',
                              style: GoogleFonts.poppins(color: Colors.white)),
                          foregroundColor: Colors.white,
                          backgroundColor: Theme.of(context).primaryColor),
                      body: PdfPreview(
                          build: (format) => pdfBytes,
                          allowSharing: true,
                          allowPrinting: true,
                          canChangePageFormat: false,
                          canDebug: false),
                    )));
            break;
          case 'share':
            await Printing.sharePdf(
                bytes: pdfBytes,
                filename: 'invoice_${invoice.invoiceNumber}.pdf');
            break;
          case 'download':
            // ✅ CORRECTED DOWNLOAD LOGIC
            String fileName = 'invoice_${invoice.invoiceNumber}';
            await FileSaver.instance.saveFile(
              name: '$fileName.pdf', // <-- Add the extension to the name
              bytes: pdfBytes,
              mimeType: MimeType.pdf,
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Invoice downloaded successfully to your Downloads folder.'),
                  backgroundColor: Colors.green,
                ),
              );
            }
            break;
        }
      } else {
        // Dismiss loading indicator for non-PDF actions
        Navigator.of(context, rootNavigator: true).pop();
        switch (action) {
          case 'mark_paid':
            _updateInvoiceStatus(invoice.id, 'Paid');
            break;
          case 'mark_unpaid':
            _updateInvoiceStatus(invoice.id, 'Unpaid');
            break;
        }
      }

      if (action == 'create') {
        _onFilterChanged(isInvoiceList: true);
        setState(() => _isAddingNewInvoice = false);
      }
    } catch (e) {
      // Dismiss the loading indicator on error
      Navigator.of(context, rootNavigator: true).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  String _formatCurrency(double amount, String currency) {
    if (currency == 'USD') {
      return NumberFormat.currency(locale: 'en_US', symbol: '\$')
          .format(amount);
    } else if (currency == 'SLSH') {
      return 'SLSH ${NumberFormat('#,##0', 'en_US').format(amount)}';
    }
    return '$currency ${NumberFormat('#,##0.00', 'en_US').format(amount)}';
  }

  void _onFilterChanged({required bool isInvoiceList}) {
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      if (isInvoiceList) {
        setState(() {
          _invoices.clear();
          _lastInvoiceDocument = null;
          _hasMoreInvoices = true;
        });
        _fetchInvoices();
      } else {
        setState(() {
          _sales.clear();
          _lastSaleDocument = null;
          _hasMoreSales = true;
        });
        _fetchSales();
      }
    });
  }

  Future<void> _fetchInvoices({bool loadMore = false}) async {
    if (_isFetchingInvoices || _currentStoreId.isEmpty) return;
    setState(() => _isFetchingInvoices = true);

    Query query = _firestore
        .collection('invoices')
        .where('storeId', isEqualTo: _currentStoreId)
        .orderBy('invoiceDate', descending: true);

    if (_listStatusFilter != "All") {
      query = query.where('status', isEqualTo: _listStatusFilter);
    }

    query = _applyDateFilter(query, _listDateFilter, null, 'invoiceDate');

    if (loadMore && _lastInvoiceDocument != null) {
      query = query.startAfterDocument(_lastInvoiceDocument!);
    }

    query = query.limit(_invoiceLimit);

    try {
      final querySnapshot = await query.get();
      if (querySnapshot.docs.length < _invoiceLimit) _hasMoreInvoices = false;

      if (querySnapshot.docs.isNotEmpty) {
        _lastInvoiceDocument = querySnapshot.docs.last;
      }

      List<Invoice> newInvoices =
          querySnapshot.docs.map((doc) => Invoice.fromFirestore(doc)).toList();

      if (_listSearchController.text.isNotEmpty) {
        String queryText = _listSearchController.text.toLowerCase();
        newInvoices = newInvoices
            .where((inv) =>
                inv.customerName.toLowerCase().contains(queryText) ||
                inv.invoiceNumber.toLowerCase().contains(queryText) ||
                (inv.customerPhone ?? '').toLowerCase().contains(queryText))
            .toList();
      }

      if (mounted) {
        setState(() {
          if (loadMore) {
            _invoices.addAll(newInvoices);
          } else {
            _invoices = newInvoices;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isFetchingInvoices = false);
    }
  }

  Future<void> _fetchSales({bool loadMore = false}) async {
    if (_isFetchingSales || _currentStoreId.isEmpty) return;
    setState(() => _isFetchingSales = true);
    Query query = _firestore
        .collection('sales')
        .where('storeId', isEqualTo: _currentStoreId)
        .orderBy('createdAt', descending: true);

    query = _applyDateFilter(
        query, _addDateFilter, _addCustomDateRange, 'createdAt');

    if (loadMore && _lastSaleDocument != null) {
      query = query.startAfterDocument(_lastSaleDocument!);
    }
    query = query.limit(_saleLimit);

    try {
      final querySnapshot = await query.get();
      if (querySnapshot.docs.length < _saleLimit) _hasMoreSales = false;
      if (querySnapshot.docs.isNotEmpty) {
        _lastSaleDocument = querySnapshot.docs.last;
      }

      List<Sale> newSales =
          querySnapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList();
      if (_addSearchController.text.isNotEmpty) {
        String queryText = _addSearchController.text.toLowerCase();
        newSales = newSales
            .where((s) =>
                s.customerName.toLowerCase().contains(queryText) ||
                (s.customerPhone ?? '').toLowerCase().contains(queryText))
            .toList();
      }
      if (mounted) {
        setState(() {
          if (loadMore) {
            _sales.addAll(newSales);
          } else {
            _sales = newSales;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isFetchingSales = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).primaryColor;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
            _isAddingNewInvoice ? 'Create Invoice from Sale' : 'Invoices',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                fontSize: 22,
                color: Colors.white)),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        leading: _isAddingNewInvoice
            ? IconButton(
                icon: const Icon(Ionicons.close_outline),
                onPressed: () => setState(() => _isAddingNewInvoice = false))
            : null,
      ),
      body: _isAddingNewInvoice
          ? _buildAddNewInvoiceView()
          : _buildInvoiceListView(),
      floatingActionButton: _isAddingNewInvoice
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                setState(() {
                  _isAddingNewInvoice = true;
                  _onFilterChanged(isInvoiceList: false);
                });
              },
              icon: const Icon(Ionicons.add_outline, color: Colors.white),
              label: Text('New Invoice',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, color: Colors.white)),
              backgroundColor: primaryColor,
            ),
    );
  }

  Widget _buildInvoiceListView() {
    return Column(
      children: [
        _buildControlsHeader(isInvoiceList: true),
        Expanded(
          child: _isFetchingInvoices && _invoices.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _invoices.isEmpty
                  ? Center(
                      child: Text('No invoices found.',
                          style: GoogleFonts.poppins()))
                  : ListView.builder(
                      padding: const EdgeInsets.all(8.0),
                      itemCount: _invoices.length + (_hasMoreInvoices ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _invoices.length) {
                          return _buildLoadMoreButton(
                              () => _fetchInvoices(loadMore: true),
                              _isFetchingInvoices);
                        }
                        return _InvoiceListCard(
                          invoice: _invoices[index],
                          onFormatCurrency: _formatCurrency,
                          onActionSelected: (action) =>
                              _handleInvoiceAction(action, _invoices[index]),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildAddNewInvoiceView() {
    return Column(
      children: [
        _buildControlsHeader(isInvoiceList: false),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text('Select a sale to create an invoice from.',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        ),
        Expanded(
          child: _isFetchingSales && _sales.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _sales.isEmpty
                  ? Center(
                      child: Text(
                      'No sales found for the selected filters.',
                      style: GoogleFonts.poppins(),
                      textAlign: TextAlign.center,
                    ))
                  : ListView.builder(
                      padding: const EdgeInsets.all(8.0),
                      itemCount: _sales.length + (_hasMoreSales ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _sales.length) {
                          return _buildLoadMoreButton(
                              () => _fetchSales(loadMore: true),
                              _isFetchingSales);
                        }
                        return _SaleListCard(
                          sale: _sales[index],
                          onFormatCurrency: _formatCurrency,
                          onAddInvoice: () =>
                              _showConfirmationDialog(_sales[index]),
                          onViewSale: () =>
                              _showSaleDetailsDialog(context, _sales[index]),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildLoadMoreButton(VoidCallback onPressed, bool isLoading) {
    return isLoading
        ? const Center(
            child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator()))
        : Center(
            child: TextButton(
                onPressed: onPressed, child: const Text('Load More')));
  }

  Future<void> _updateInvoiceStatus(String invoiceId, String newStatus) async {
    await _firestore
        .collection('invoices')
        .doc(invoiceId)
        .update({'status': newStatus});
    _onFilterChanged(isInvoiceList: true);
  }

  Query _applyDateFilter(Query query, String filter, DateTimeRange? customRange,
      String dateField) {
    final now = DateTime.now();
    DateTime startDate;
    DateTime endDate;
    switch (filter) {
      case "Today":
        startDate = DateTime(now.year, now.month, now.day);
        return query.where(dateField, isGreaterThanOrEqualTo: startDate);
      case "Yesterday":
        final yesterday = now.subtract(const Duration(days: 1));
        startDate = DateTime(yesterday.year, yesterday.month, yesterday.day);
        endDate = startDate.add(const Duration(days: 1));
        return query
            .where(dateField, isGreaterThanOrEqualTo: startDate)
            .where(dateField, isLessThan: endDate);
      case "7 Days":
        startDate = now.subtract(const Duration(days: 7));
        return query.where(dateField, isGreaterThanOrEqualTo: startDate);
      case "This Month":
        startDate = DateTime(now.year, now.month, 1);
        return query.where(dateField, isGreaterThanOrEqualTo: startDate);
      case "Custom":
        if (customRange != null) {
          return query
              .where(dateField, isGreaterThanOrEqualTo: customRange.start)
              .where(dateField,
                  isLessThanOrEqualTo:
                      customRange.end.add(const Duration(days: 1)));
        }
    }
    return query;
  }

  Future<void> _selectSaleDateRange(BuildContext context) async {
    final picked = await showDateRangePicker(
        context: context, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (picked != null) {
      setState(() {
        _addCustomDateRange = picked;
        _addDateFilter = "Custom";
      });
      _onFilterChanged(isInvoiceList: false);
    }
  }

  Widget _buildControlsHeader({required bool isInvoiceList}) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(color: Theme.of(context).cardColor, boxShadow: [
        BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 5))
      ]),
      child: Column(
        children: [
          TextField(
              controller:
                  isInvoiceList ? _listSearchController : _addSearchController,
              decoration: InputDecoration(
                  hintText: isInvoiceList
                      ? 'Search by name, phone, or invoice #'
                      : 'Search sales by name or phone',
                  hintStyle: GoogleFonts.poppins(color: Colors.grey),
                  prefixIcon: const Icon(Ionicons.search, color: Colors.grey),
                  filled: true,
                  fillColor: Theme.of(context).scaffoldBackgroundColor,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 0, horizontal: 20),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide.none))),
          const SizedBox(height: 12),
          _buildFilterBar(
              title: "Date:",
              filters: isInvoiceList
                  ? ["All", "Today", "This Month"]
                  : [
                      "All",
                      "Today",
                      "Yesterday",
                      "7 Days",
                      "This Month",
                      "Custom"
                    ],
              selectedFilter: isInvoiceList ? _listDateFilter : _addDateFilter,
              onSelected: (filter) {
                if (filter == "Custom" && !isInvoiceList) {
                  _selectSaleDateRange(context);
                } else {
                  setState(() => isInvoiceList
                      ? _listDateFilter = filter
                      : _addDateFilter = filter);
                  _onFilterChanged(isInvoiceList: isInvoiceList);
                }
              }),
          if (isInvoiceList) ...[
            const SizedBox(height: 4),
            _buildFilterBar(
                title: "Status:",
                filters: ["All", "Paid", "Unpaid", "Partial", "Overdue"],
                selectedFilter: _listStatusFilter,
                onSelected: (filter) {
                  setState(() => _listStatusFilter = filter);
                  _onFilterChanged(isInvoiceList: true);
                }),
          ]
        ],
      ),
    );
  }

  Widget _buildFilterBar(
      {required String title,
      required List<String> filters,
      required String selectedFilter,
      required ValueChanged<String> onSelected}) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Text(title, style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
          const SizedBox(width: 8),
          Expanded(
              child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = filters[index];
              return ChoiceChip(
                label: Text(filter, style: GoogleFonts.poppins(fontSize: 13)),
                selected: selectedFilter == filter,
                onSelected: (selected) => onSelected(filter),
                labelStyle: GoogleFonts.poppins(
                    color: selectedFilter == filter
                        ? Colors.white
                        : Theme.of(context).textTheme.bodyLarge?.color,
                    fontWeight: FontWeight.w500),
                selectedColor: Theme.of(context).primaryColor,
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                side: BorderSide(color: Colors.grey.shade300),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              );
            },
          )),
        ],
      ),
    );
  }

  void _showConfirmationDialog(Sale sale) {
    showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text('Generate Invoice?', style: GoogleFonts.poppins()),
            content: Text(
                'Generate an invoice for the sale to ${sale.customerName}?',
                style: GoogleFonts.poppins()),
            actions: [
              TextButton(
                  child: const Text('Cancel'),
                  onPressed: () => Navigator.of(context).pop()),
              ElevatedButton(
                  child: const Text('Create'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    _handleInvoiceAction('create', sale);
                  }),
            ],
          );
        });
  }

  Future<String> _getNextInvoiceNumber() async {
    final counterRef = _firestore.collection('stores').doc(_currentStoreId);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      if (!snapshot.exists || snapshot.data()?['invoiceCounter'] == null) {
        transaction.set(
            counterRef, {'invoiceCounter': 101}, SetOptions(merge: true));
        return "INV-101";
      }
      final newNumber = (snapshot.data()!['invoiceCounter'] as int) + 1;
      transaction.update(counterRef, {'invoiceCounter': newNumber});
      return "INV-$newNumber";
    });
  }

  Future<Invoice?> _createInvoiceFromSale(Sale sale) async {
    if (_currentStoreId.isEmpty) return null;
    try {
      String initialStatus;
      switch (sale.paymentType) {
        case 'dhamaan':
          initialStatus = 'Paid';
          break;
        case 'badh':
          initialStatus = 'Partial';
          break;
        case 'waxba':
          initialStatus = 'Unpaid';
          break;
        default:
          initialStatus = 'Unpaid';
      }

      String invoiceNumber = await _getNextInvoiceNumber();
      final invoiceRef = _firestore.collection('invoices').doc();

      await invoiceRef.set({
        'invoiceNumber': invoiceNumber,
        'saleIds': [sale.id],
        'customerName': sale.customerName,
        'customerPhone': sale.customerPhone,
        'invoiceDate': Timestamp.now(),
        'totalAmount': sale.totalAmount,
        'currency': sale.currency,
        'storeId': _currentStoreId,
        'documentType': 'INVOICE',
        'status': initialStatus,
      });

      final doc = await invoiceRef.get();
      return Invoice.fromFirestore(doc);
    } catch (e) {
      return null;
    }
  }
}

class _StatusInfo {
  final String label;
  final Color color;
  final IconData icon;
  _StatusInfo(this.label, this.color, this.icon);
}

_StatusInfo _getInvoiceStatusInfo(Invoice invoice) {
  bool isOverdue =
      DateTime.now().difference(invoice.invoiceDate.toDate()).inDays > 60;

  if ((invoice.status == 'Unpaid' || invoice.status == 'Partial') &&
      isOverdue) {
    return _StatusInfo(
        'Overdue', Colors.red.shade800, Ionicons.alert_circle_outline);
  }

  switch (invoice.status) {
    case 'Paid':
      return _StatusInfo(
          'Paid', Colors.green.shade600, Ionicons.checkmark_circle_outline);
    case 'Partial':
      return _StatusInfo(
          'Partial', Colors.blue.shade600, Ionicons.pie_chart_outline);
    case 'Unpaid':
      return _StatusInfo(
          'Unpaid', Colors.orange.shade700, Ionicons.hourglass_outline);
    default:
      return _StatusInfo(
          invoice.status, Colors.grey.shade600, Ionicons.help_circle_outline);
  }
}

class _InvoiceListCard extends StatelessWidget {
  final Invoice invoice;
  final String Function(double, String) onFormatCurrency;
  final Function(String) onActionSelected;

  const _InvoiceListCard(
      {required this.invoice,
      required this.onFormatCurrency,
      required this.onActionSelected});

  @override
  Widget build(BuildContext context) {
    final statusInfo = _getInvoiceStatusInfo(invoice);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      elevation: 3,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: statusInfo.color.withOpacity(0.3))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onActionSelected('view'),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                      backgroundColor: statusInfo.color.withOpacity(0.15),
                      radius: 24,
                      child: Icon(statusInfo.icon,
                          color: statusInfo.color, size: 24)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(invoice.customerName,
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold, fontSize: 17),
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(invoice.invoiceNumber,
                          style: GoogleFonts.poppins(
                              color: Colors.grey.shade700,
                              fontSize: 14,
                              fontWeight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(
                          'Issued: ${DateFormat('dd MMM, yyyy').format(invoice.invoiceDate.toDate())}',
                          style: GoogleFonts.poppins(
                              color: Colors.grey.shade600, fontSize: 13)),
                    ],
                  )),
                  PopupMenuButton<String>(
                    onSelected: onActionSelected,
                    itemBuilder: (BuildContext context) =>
                        <PopupMenuEntry<String>>[
                      const PopupMenuItem<String>(
                          value: 'view',
                          child: Row(children: [
                            Icon(Ionicons.eye_outline, size: 20),
                            SizedBox(width: 10),
                            Text('View')
                          ])),
                      const PopupMenuItem<String>(
                          value: 'download',
                          child: Row(children: [
                            Icon(Ionicons.download_outline, size: 20),
                            SizedBox(width: 10),
                            Text('Download')
                          ])),
                      const PopupMenuItem<String>(
                          value: 'share',
                          child: Row(children: [
                            Icon(Ionicons.share_social_outline, size: 20),
                            SizedBox(width: 10),
                            Text('Share')
                          ])),
                      const PopupMenuDivider(),
                      if (invoice.status != 'Paid')
                        const PopupMenuItem<String>(
                            value: 'mark_paid',
                            child: Row(children: [
                              Icon(Ionicons.checkmark_done_outline,
                                  size: 20, color: Colors.green),
                              SizedBox(width: 10),
                              Text('Mark as Paid')
                            ])),
                      if (invoice.status == 'Paid')
                        const PopupMenuItem<String>(
                            value: 'mark_unpaid',
                            child: Row(children: [
                              Icon(Ionicons.close_outline,
                                  size: 20, color: Colors.red),
                              SizedBox(width: 10),
                              Text('Mark as Unpaid')
                            ])),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(onFormatCurrency(invoice.totalAmount, invoice.currency),
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold, fontSize: 18)),
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                          color: statusInfo.color.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(statusInfo.label,
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              color: statusInfo.color,
                              fontSize: 12))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showSaleDetailsDialog(BuildContext context, Sale sale) {
  showDialog(
      context: context,
      builder: (_) => AlertDialog(
            title: Text('Faahfaahinta iibka', style: GoogleFonts.poppins()),
            content: SingleChildScrollView(
              child: ListBody(
                children: <Widget>[
                  Text('Customer: ${sale.customerName}',
                      style: GoogleFonts.poppins()),
                  Text('Phone: ${sale.customerPhone ?? 'N/A'}',
                      style: GoogleFonts.poppins()),
                  const Divider(),
                  ...sale.items.map((item) => Text(
                      '${item.quantity.toInt()}x ${item.productName}',
                      style: GoogleFonts.poppins())),
                  const Divider(),
                  Text('Total: ${sale.totalAmount}',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                  Text('Paid: ${sale.amountPaid ?? 0.0}',
                      style: GoogleFonts.poppins()),
                  Text('Due: ${sale.debtAmount ?? 0.0}',
                      style: GoogleFonts.poppins()),
                  Text(
                      'Date: ${DateFormat('dd MMM yyyy').format(sale.createdAt.toDate())}',
                      style: GoogleFonts.poppins()),
                ],
              ),
            ),
            actions: [
              TextButton(
                  child: const Text('Close'),
                  onPressed: () => Navigator.of(context).pop())
            ],
          ));
}

class _SaleListCard extends StatelessWidget {
  final Sale sale;
  final String Function(double, String) onFormatCurrency;
  final VoidCallback onAddInvoice;
  final VoidCallback onViewSale;

  const _SaleListCard(
      {required this.sale,
      required this.onFormatCurrency,
      required this.onAddInvoice,
      required this.onViewSale});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6.0),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Expanded(
                  child: Text(sale.customerName,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold, fontSize: 16))),
              Text(onFormatCurrency(sale.totalAmount, sale.currency),
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 16)),
            ]),
            const Divider(height: 16),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: 'Product: ',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
              TextSpan(text: sale.items.map((e) => e.productName).join(', '))
            ])),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: 'Phone: ',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
              TextSpan(text: sale.customerPhone ?? 'N/A')
            ])),
            Text(DateFormat('dd MMM yyyy').format(sale.createdAt.toDate()),
                style: GoogleFonts.poppins(
                    color: Colors.grey.shade600, fontSize: 12)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                    onPressed: onViewSale, child: const Text('View Sale')),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                    onPressed: onAddInvoice,
                    icon: const Icon(Ionicons.add, size: 16),
                    label: const Text('Add Invoice'))
              ],
            )
          ],
        ),
      ),
    );
  }
}
