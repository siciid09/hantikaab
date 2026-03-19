// lib/pages/addpro.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

// --- FIREBASE IMPORTS ---
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- HANTIKAAB IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/pages/edit/editpro.dart';

// --- QR & PRINTING IMPORTS ---
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// =============================================================================
// 🧠 HELPER CLASSES (State Management for Dynamic Fields)
// =============================================================================

class _PriceField {
  final int id;
  String currency;
  final TextEditingController saleController;
  final TextEditingController costController;

  _PriceField({required this.id, required this.currency})
      : saleController = TextEditingController(),
        costController = TextEditingController();

  void dispose() {
    saleController.dispose();
    costController.dispose();
  }
}

class _VariantField {
  final int id;
  final TextEditingController nameController;
  final TextEditingController valuesController;

  _VariantField({required this.id})
      : nameController = TextEditingController(),
        valuesController = TextEditingController();

  void dispose() {
    nameController.dispose();
    valuesController.dispose();
  }

  Map<String, dynamic> toMap() {
    return {
      'name': nameController.text.trim(),
      'values': valuesController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    };
  }
}

// =============================================================================
// 🚀 MAIN SCREEN: AddProductScreen
// =============================================================================

class AddProductScreen extends StatefulWidget {
  final bool returnAfterSave;

  const AddProductScreen({
    super.key,
    this.returnAfterSave = false,
  });

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  // --- Services & State ---
  late ApiService _apiService;
  late String _storeId;

  // --- Form Keys & Flags ---
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  bool _isInitialized = false;
  bool _isLoadingSettings = true;
  Map<String, dynamic>? _savedProductData;

  // --- Controllers ---
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  final _warehouseController = TextEditingController();
  final _expiryDateController = TextEditingController();

  // Tracks selected warehouse ID (hidden field)
  String? _selectedWarehouseId;

  // --- Dynamic Fields Lists ---
  List<_PriceField> _priceFields = [];
  List<_VariantField> _variantFields = [];
  List<String> _availableCurrencies = ['USD'];

  // --- Data Futures (For Dropdowns) ---
  late Future<List<String>> _categoriesFuture;
  late Future<List<Map<String, String>>> _warehousesFuture;

  // --- Media & Settings ---
  File? _productImage;
  StoreSettings _storeSettings = StoreSettings();

  // ===========================================================================
  // 🔄 INITIALIZATION & LIFECYCLE
  // ===========================================================================

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _storeId = authProvider.storeId ?? '';

      // Initialize Services
      _apiService = Provider.of<ApiService>(context, listen: false);

      // Initialize Futures for Dropdowns
      _categoriesFuture = _apiService.getCategories();
      _warehousesFuture = _getWarehousesFromFirestore();

      // Load Store Settings (Currencies)
      _loadSettings();
      _isInitialized = true;
    }
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _apiService.getSettings();
      if (mounted) {
        setState(() {
          _storeSettings = settings;
          _initializePriceFields(_storeSettings.currencies);
          _isLoadingSettings = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading settings: $e");
      if (mounted) setState(() => _isLoadingSettings = false);
    }
  }

  Future<List<Map<String, String>>> _getWarehousesFromFirestore() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('warehouses')
          .where('storeId', isEqualTo: _storeId)
          .get();

      return snapshot.docs
          .map((doc) => {'id': doc.id, 'name': doc['name'] as String})
          .toList();
    } catch (e) {
      return [];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _warehouseController.dispose();
    _expiryDateController.dispose();
    for (var field in _priceFields) field.dispose();
    for (var field in _variantFields) field.dispose();
    super.dispose();
  }

  // ===========================================================================
  // 🎮 FORM HELPERS (Dynamic Fields)
  // ===========================================================================

  void _initializePriceFields(List<String> currencies) {
    _availableCurrencies = currencies.isNotEmpty ? currencies : ['USD'];
    if (_priceFields.isEmpty && _availableCurrencies.isNotEmpty) {
      _priceFields.add(_PriceField(
          id: DateTime.now().millisecondsSinceEpoch,
          currency: _availableCurrencies.first));
    }
  }

  void _addNewPriceField() {
    setState(() => _priceFields.add(_PriceField(
        id: DateTime.now().millisecondsSinceEpoch,
        currency: _availableCurrencies.first)));
  }

  void _removePriceField(int id) {
    setState(() {
      final f = _priceFields.firstWhere((f) => f.id == id);
      f.dispose();
      _priceFields.removeWhere((f) => f.id == id);
    });
  }

  void _addNewVariantField() {
    setState(() => _variantFields
        .add(_VariantField(id: DateTime.now().millisecondsSinceEpoch)));
  }

  void _removeVariantField(int id) {
    setState(() {
      final f = _variantFields.firstWhere((f) => f.id == id);
      f.dispose();
      _variantFields.removeWhere((f) => f.id == id);
    });
  }

  Future<void> _pickExpiryDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 365)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _expiryDateController.text = picked.toIso8601String().split('T')[0];
      });
    }
  }

  // ===========================================================================
  // 📸 IMAGE HANDLING
  // ===========================================================================

  Future<void> _pickImage() async {
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 60, // Optimize for performance
        maxWidth: 800,
      );
      if (pickedFile != null) {
        setState(() => _productImage = File(pickedFile.path));
      }
    } catch (e) {
      debugPrint("Image Pick Error: $e");
    }
  }

  // ===========================================================================
  // 💾 SAVE LOGIC (API & Firebase)
  // ===========================================================================

  Future<void> _saveProduct() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    // 1. Subscription Check
    if (!authProvider.canAddProduct()) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Upgrade Plan to add more products.")));
      return;
    }

    // 2. Form Validation
    if (!_formKey.currentState!.validate()) return;

    if (_categoryController.text.isEmpty || _warehouseController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              "Fadlan buuxi Qaybta (Category) iyo Bakhaarka (Warehouse).")));
      return;
    }

    setState(() => _isSaving = true);
    String? imageUrl;

    try {
      // 3. Image Upload
      if (_productImage != null && _storeId.isNotEmpty) {
        try {
          final ref = FirebaseStorage.instance
              .ref()
              .child('product_images')
              .child('$_storeId/${DateTime.now().millisecondsSinceEpoch}.jpg');
          await ref.putFile(_productImage!);
          imageUrl = await ref.getDownloadURL();
        } catch (e) {
          debugPrint("Image Upload Failed: $e");
        }
      }

      // 4. Consolidate Prices
      final Map<String, double> salePrices = {};
      final Map<String, double> costPrices = {};
      for (var f in _priceFields) {
        final s = double.tryParse(f.saleController.text);
        final c = double.tryParse(f.costController.text);
        if (s != null) salePrices[f.currency] = s;
        if (c != null) costPrices[f.currency] = c;
      }

      // 5. Consolidate Variants
      List<Map<String, dynamic>> options = [];
      for (var v in _variantFields) {
        final map = v.toMap();
        if (map['name'].isNotEmpty && (map['values'] as List).isNotEmpty) {
          options.add(map);
        }
      }

      // 6. Construct Data Payload
      final productData = {
        'type': 'product',
        'name': _nameController.text.trim(),
        'quantity': int.tryParse(_quantityController.text) ?? 0,
        'salePrices': salePrices,
        'costPrices': costPrices,
        'options': options,
        'description': _descriptionController.text.isEmpty
            ? null
            : _descriptionController.text,
        'category': _categoryController.text.trim(),
        'warehouseName': _warehouseController.text.trim(),
        'warehouseId': _selectedWarehouseId, // Uses selected ID if available
        'imageUrl': imageUrl,
        'expiryDate': _expiryDateController.text.isNotEmpty
            ? _expiryDateController.text
            : null,
      };

      // 7. Send to API
      final newProduct = await _apiService.addProduct(productData);

      // 8. Handle Success
      if (widget.returnAfterSave) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Product Created! Adding to cart...")));
          Navigator.pop(context, newProduct);
        }
        return;
      }

      // Switch to Success View
      setState(() {
        _savedProductData = newProduct;
      });
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ===========================================================================
  // 🖨️ PDF & QR GENERATION
  // ===========================================================================

  Future<void> _generateAndSaveQRCode(
      String productId, String productName) async {
    try {
      final qrData = productId; // Encodes Product ID

      // Create PDF Document
      final pdf = pw.Document();
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.roll80,
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(productName,
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 10),
                      textAlign: pw.TextAlign.center),
                  pw.SizedBox(height: 5),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
                    width: 100,
                    height: 100,
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(productId, style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            );
          },
        ),
      );

      // Render to Image Bytes
      await for (final page
          in Printing.raster(await pdf.save(), pages: [0], dpi: 200)) {
        final imageBytes = await page.toPng();
        String savedPath = "";

        // Android Save Logic
        if (Platform.isAndroid) {
          try {
            var status = await Permission.storage.status;
            if (!status.isGranted) await Permission.storage.request();

            final dir = Directory('/storage/emulated/0/Download/Hantikaab');
            if (!await dir.exists()) await dir.create(recursive: true);

            final safeName = productName.replaceAll(RegExp(r'[^\w\s]+'), '');
            savedPath = '${dir.path}/$safeName.png';
            await File(savedPath).writeAsBytes(imageBytes);
          } catch (e) {/* fallback */}
        }

        // General Fallback
        if (savedPath.isEmpty) {
          final dir = await getApplicationDocumentsDirectory();
          final safeName = productName.replaceAll(RegExp(r'[^\w\s]+'), '');
          savedPath = '${dir.path}/$safeName.png';
          await File(savedPath).writeAsBytes(imageBytes);
        }

        if (mounted) {
          _showQRPopup(imageBytes, savedPath);
        }
        break;
      }
    } catch (e) {
      debugPrint("QR Gen Error: $e");
    }
  }

  void _showQRPopup(Uint8List imageBytes, String path) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Ionicons.checkmark_circle,
                color: Colors.green, size: 50),
            const SizedBox(height: 10),
            Text("QR Saved!",
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Container(
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey[300]!),
                    borderRadius: BorderRadius.circular(8)),
                child: Image.memory(imageBytes, height: 150)),
            const SizedBox(height: 10),
            Text("Location:\n$path",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey)),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
            onPressed: () => Navigator.pop(ctx),
            child: const Text("OK", style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _resetForm() {
    setState(() {
      _savedProductData = null;
      _nameController.clear();
      _quantityController.clear();
      _descriptionController.clear();
      _categoryController.clear();
      _warehouseController.clear();
      _expiryDateController.clear();
      _selectedWarehouseId = null;
      _productImage = null;
      for (var f in _priceFields) f.dispose();
      for (var f in _variantFields) f.dispose();
      _priceFields = [];
      _variantFields = [];
      _initializePriceFields(_storeSettings.currencies);
      _formKey.currentState?.reset();
    });
  }

  // ===========================================================================
  // 🧩 MAIN UI BUILDER
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_savedProductData == null
            ? 'Ku Dar Alaab Cusub'
            : 'Alaabta Waa la Kaydiyey'),
      ),
      body: _isLoadingSettings
          ? _buildSkeletonLoading()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: _savedProductData == null
                  ? _buildProductForm()
                  : _buildSummaryView(),
            ),
    );
  }

  Widget _buildProductForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Image Section
          SectionCard(
            title: "Sawirka Alaabta",
            child: _productImage == null
                ? _buildModernImageUploader()
                : _buildImagePreview(),
          ),

          // 2. Details Section
          SectionCard(
            title: "Faahfaahinta Alaabta",
            child: Column(
              children: [
                AppTextField(
                  controller: _nameController,
                  label: "Magaca Alaabta",
                  icon: Ionicons.cube_outline,
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                AppTextField(
                    controller: _descriptionController,
                    label: "Faahfaahin",
                    maxLines: 2,
                    isOptional: true),
              ],
            ),
          ),

          // 3. Category & Warehouse Section (USING OPTIMIZED WIDGETS)
          SectionCard(
            title: "Qaybta & Bakhaarka",
            child: Column(
              children: [
                _buildCategoryInput(),
                const SizedBox(height: 12),
                _buildWarehouseInput(),
              ],
            ),
          ),

          // 4. Expiry Section
          SectionCard(
            title: "Taariikhda Dhicitaanka (Expiry)",
            child: Column(
              children: [
                AppTextField(
                  controller: _expiryDateController,
                  label: "Dooro Taariikhda (Optional)",
                  icon: Ionicons.calendar_outline,
                  readOnly: true,
                  onTap: _pickExpiryDate,
                  isOptional: true,
                ),
              ],
            ),
          ),

          // 5. Variants Section
          SectionCard(
            title: "Dheeraad (e.g Midab, Nooc)",
            child: Column(
              children: [
                if (_variantFields.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Text("Ma jiraan dheeraad (e.g. Midab, Size)",
                        style: GoogleFonts.poppins(
                            color: Colors.grey, fontSize: 12)),
                  )
                else
                  Column(
                    children: _variantFields.asMap().entries.map((entry) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildVariantGroup(entry.value),
                      );
                    }).toList(),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Ionicons.add_circle_outline),
                      label: const Text("Kudar Dheeraad (e.g. Midab)"),
                      onPressed: _addNewVariantField,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.blue,
                          padding: const EdgeInsets.symmetric(vertical: 12)),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 6. Prices Section
          SectionCard(
            title: "Kaydka & Qiimaha",
            child: Column(
              children: [
                AppTextField(
                  controller: _quantityController,
                  label: "Tirada Guud",
                  keyboardType: TextInputType.number,
                  validator: (v) => v!.isEmpty ? 'Required' : null,
                ),
                const Divider(height: 24),
                Column(
                  children: _priceFields.asMap().entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildPriceFieldGroup(entry.value, entry.key),
                    );
                  }).toList(),
                ),
                if (_availableCurrencies.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: OutlinedButton.icon(
                      icon: const Icon(Ionicons.add_outline),
                      label: const Text("Kudar Lacag Kale"),
                      onPressed: _addNewPriceField,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amber),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 7. Save Button
          PrimaryButton(
            text: "KAYDI (SAVE)",
            icon: Ionicons.save_outline,
            isLoading: _isSaving,
            onPressed: _isSaving ? null : _saveProduct,
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ===========================================================================
  // 🔽 DROPDOWN INPUTS (Category & Warehouse)
  // ===========================================================================

  Widget _buildCategoryInput() {
    return _OptimizedAutocomplete(
      label: "Qaybta (Category)",
      icon: Ionicons.pricetag_outline,
      controller: _categoryController,
      optionsFuture: _categoriesFuture,
      onSelected: (val) {
        // Handle specific selection logic if needed
      },
    );
  }

  Widget _buildWarehouseInput() {
    return FutureBuilder<List<Map<String, String>>>(
        future: _warehousesFuture,
        builder: (ctx, snap) {
          // Prepare list of names for Autocomplete
          final options = (snap.data ?? []).map((e) => e['name']!).toList();

          return _OptimizedAutocomplete(
            label: "Bakhaarka (Warehouse)",
            icon: Ionicons.business_outline,
            controller: _warehouseController,
            optionsList: options,
            onSelected: (name) {
              // Find ID matching the selected name
              final selected = snap.data!.firstWhere(
                  (element) => element['name'] == name,
                  orElse: () => {'id': '', 'name': ''});

              if (selected['id']!.isNotEmpty) {
                setState(() => _selectedWarehouseId = selected['id']);
              }
            },
          );
        });
  }

  // ===========================================================================
  // 📦 WIDGET COMPONENTS
  // ===========================================================================

  Widget _buildVariantGroup(_VariantField field) {
    return Card(
      elevation: 0,
      color: Colors.grey[50],
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey[200]!)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Nooca & Qiimayaasha",
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600, color: Colors.grey[700])),
                InkWell(
                  onTap: () => _removeVariantField(field.id),
                  child: const Padding(
                    padding: EdgeInsets.all(4.0),
                    child: Icon(Ionicons.trash_outline,
                        color: Colors.red, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                    flex: 4,
                    child: AppTextField(
                      controller: field.nameController,
                      label: "Nooca",
                      hint: "e.g Midab",
                      isOptional: false,
                    )),
                const SizedBox(width: 10),
                Expanded(
                    flex: 6,
                    child: AppTextField(
                      controller: field.valuesController,
                      label: "Qiimayaasha",
                      hint: "e.g Casaan, Cagaar",
                      isOptional: false,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceFieldGroup(_PriceField field, int index) {
    final isUSD = field.currency == 'USD';
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _availableCurrencies.contains(field.currency)
                      ? field.currency
                      : null,
                  items: _availableCurrencies
                      .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c, style: GoogleFonts.poppins())))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => field.currency = val);
                  },
                  decoration: const InputDecoration(
                      labelText: "Lacagta", border: InputBorder.none),
                ),
              ),
              if (index > 0 || _priceFields.length > 1)
                IconButton(
                  icon: const Icon(Ionicons.remove_circle_outline,
                      color: Colors.red),
                  onPressed: () => _removePriceField(field.id),
                ),
            ],
          ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: field.saleController,
                  label: "Iibka",
                  prefix: Text(isUSD ? '\$ ' : 'Sh '),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppTextField(
                  controller: field.costController,
                  label: "Gadashada",
                  prefix: Text(isUSD ? '\$ ' : 'Sh '),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  isOptional: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModernImageUploader() {
    return InkWell(
      onTap: _pickImage,
      child: Container(
        height: 140,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration:
                  BoxDecoration(color: Colors.blue[50], shape: BoxShape.circle),
              child: const Icon(Ionicons.cloud_upload,
                  color: Colors.blue, size: 28),
            ),
            const SizedBox(height: 8),
            Text("Tap to upload image",
                style:
                    GoogleFonts.poppins(color: Colors.grey[600], fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Stack(children: [
      Container(
        height: 180,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          image: DecorationImage(
              image: FileImage(_productImage!), fit: BoxFit.cover),
        ),
      ),
      Positioned(
          top: 8,
          right: 8,
          child: InkWell(
            onTap: () => setState(() => _productImage = null),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: const Icon(Icons.close, color: Colors.red, size: 20),
            ),
          ))
    ]);
  }

  Widget _buildSkeletonLoading() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      itemBuilder: (context, index) {
        return Container(
          margin: const EdgeInsets.only(bottom: 20),
          height: index == 0 ? 150 : 100,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(12),
          ),
        );
      },
    );
  }

  Widget _buildSummaryView() {
    return Column(
      children: [
        const Icon(Ionicons.checkmark_circle, color: Colors.green, size: 80),
        const SizedBox(height: 16),
        Text("Product Saved!",
            style:
                GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        _ProductSummaryCard(productData: _savedProductData!),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.qr_code, color: Colors.white),
            label: const Text("DOWNLOAD QR CODE",
                style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.black),
            onPressed: () {
              final pid = _savedProductData?['id'] ?? 'unknown';
              final pname = _savedProductData?['name'] ?? 'product';
              _generateAndSaveQRCode(pid, pname);
            },
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(
            text: "+ Add Another",
            icon: Ionicons.add_outline,
            onPressed: _resetForm),
      ],
    );
  }
}

// =============================================================================
// ⚡ OPTIMIZED AUTOCOMPLETE (THE FIX)
// =============================================================================

class _OptimizedAutocomplete extends StatelessWidget {
  final String label;
  final IconData icon;
  final TextEditingController controller;
  final Future<List<String>>? optionsFuture;
  final List<String>? optionsList;
  final Function(String) onSelected;

  const _OptimizedAutocomplete({
    required this.label,
    required this.icon,
    required this.controller,
    this.optionsFuture,
    this.optionsList,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Resolve Data (Future or List)
    return FutureBuilder<List<String>>(
      future: optionsFuture != null
          ? optionsFuture
          : Future.value(optionsList ?? []),
      builder: (context, snapshot) {
        // If loading, show spinner in icon place
        if (snapshot.connectionState == ConnectionState.waiting &&
            optionsFuture != null) {
          return TextField(
            controller: controller,
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: Icon(icon, color: Colors.grey),
              suffixIcon: const Padding(
                padding: EdgeInsets.all(12.0),
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }

        final options = snapshot.data ?? [];

        // 2. Build Autocomplete with Dropdown Capability
        return LayoutBuilder(builder: (context, constraints) {
          return Autocomplete<String>(
            optionsBuilder: (TextEditingValue textEditingValue) {
              if (textEditingValue.text == '')
                return const Iterable<String>.empty();
              return options.where((String option) {
                return option
                    .toLowerCase()
                    .contains(textEditingValue.text.toLowerCase());
              });
            },
            onSelected: (String selection) {
              controller.text = selection;
              onSelected(selection);
            },
            fieldViewBuilder:
                (context, textEditingController, focusNode, onFieldSubmitted) {
              // Sync external controller if needed
              if (controller.text.isNotEmpty &&
                  textEditingController.text.isEmpty) {
                textEditingController.text = controller.text;
              }

              return TextFormField(
                controller: textEditingController,
                focusNode: focusNode,
                decoration: InputDecoration(
                  labelText: label,
                  prefixIcon: Icon(icon, color: Colors.grey),
                  // 🔥 THE FIX: Populated PopupMenuButton in Suffix
                  suffixIcon: PopupMenuButton<String>(
                    icon: const Icon(Icons.arrow_drop_down),
                    onSelected: (String value) {
                      textEditingController.text = value;
                      controller.text = value;
                      onSelected(value);
                    },
                    itemBuilder: (BuildContext context) {
                      if (options.isEmpty) {
                        return [
                          const PopupMenuItem(
                            enabled: false,
                            child: Text("No options available"),
                          )
                        ];
                      }
                      return options.map((String choice) {
                        return PopupMenuItem<String>(
                          value: choice,
                          child: Text(choice),
                        );
                      }).toList();
                    },
                  ),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (val) =>
                    controller.text = val, // Allow manual typing
              );
            },
          );
        });
      },
    );
  }
}

class _ProductSummaryCard extends StatelessWidget {
  final Map<String, dynamic> productData;
  const _ProductSummaryCard({required this.productData});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(productData['name'] ?? 'No Name',
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text("Qty: ${productData['quantity']}"),
            const SizedBox(height: 4),
            Text("Category: ${productData['category']}"),
            const Divider(),
          ],
        ),
      ),
    );
  }
}
