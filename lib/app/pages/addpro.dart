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
import 'dart:convert';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Branch Dropdown
import 'package:shared_preferences/shared_preferences.dart';
// --- FIREBASE IMPORTS ---
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- HANTIKAAB IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'; // Ensure Product model is imported if needed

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
  bool _isLoadingSettings = false; // 🔥 UI loads instantly
  Map<String, dynamic>? _savedProductData;

  // --- Controllers ---
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController =
      TextEditingController(); // Store Internal Category
  final _warehouseController = TextEditingController();
  final _expiryDateController = TextEditingController();

  // Tracks selected warehouse ID
  String? _selectedWarehouseId;

  // --- MARKETPLACE FIELDS ---
  Map<String, List<String>> _marketplaceCategories = {};
  String? _selectedMarketCategory;
  String? _selectedSubcategory;
  String _selectedCondition = 'new';

  // 🔥 NEW: Tab Toggle
  bool _isPublic = true; // true = Tus Macaamiisha, false = Qarso

  // --- Dynamic Fields Lists ---
  List<_PriceField> _priceFields = [];
  List<_VariantField> _variantFields = [];
  List<String> _availableCurrencies = ['USD'];

  // --- Data Futures (For Dropdowns) ---
  late Future<List<String>> _categoriesFuture;
  late Future<List<Map<String, String>>> _warehousesFuture;

  // --- Media & Settings ---
  File? _productImage;
  StoreSettings _storeSettings =
      StoreSettings(currencies: ['USD']); // 🔥 Safe default

  // ===========================================================================
  // 🔄 INITIALIZATION & LIFECYCLE
  // ===========================================================================

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _storeId = authProvider.storeId ?? '';

      _apiService = Provider.of<ApiService>(context, listen: false);

      _categoriesFuture = _apiService.getCategories();
      _warehousesFuture = _getWarehousesFromFirestore();

      _loadSettings();
      _loadMarketplaceCategories();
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

  Future<void> _loadMarketplaceCategories() async {
    final prefs = await SharedPreferences.getInstance();
    const cacheKey = 'market_categories_cache';
    const cacheTimeKey = 'market_categories_time';

    final cachedData = prefs.getString(cacheKey);
    final cacheTime = prefs.getInt(cacheTimeKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;

    if (cachedData != null && (now - cacheTime) < 172800000) {
      _parseCategoriesMap(jsonDecode(cachedData));
      return;
    }

    try {
      final snap = await FirebaseFirestore.instance.collection('cate').get();
      List<dynamic> allCategories = [];

      for (var doc in snap.docs) {
        final data = doc.data();
        if (data.containsKey('categories')) {
          allCategories.addAll(data['categories']);
        } else {
          allCategories.add(data);
        }
      }

      if (allCategories.isNotEmpty) {
        await prefs.setString(cacheKey, jsonEncode(allCategories));
        await prefs.setInt(cacheTimeKey, now);
        _parseCategoriesMap(allCategories);
      }
    } catch (e) {
      if (cachedData != null) _parseCategoriesMap(jsonDecode(cachedData));
    }
  }

  void _parseCategoriesMap(List<dynamic> rawList) {
    Map<String, List<String>> newMap = {};

    // 1. Get Main Categories
    for (var cat in rawList) {
      if (cat['level'] == 0 || cat['parentId'] == null) {
        String mainName = cat['name']?['en'] ?? cat['id'] ?? 'Unknown';
        newMap[mainName] = [];
      }
    }

    // 2. Map Subcategories to Parents
    for (var cat in rawList) {
      if (cat['level'] == 1 && cat['parentId'] != null) {
        String childName = cat['name']?['en'] ?? cat['id'] ?? 'Unknown';
        var parentDoc = rawList.firstWhere((p) => p['id'] == cat['parentId'],
            orElse: () => null);
        if (parentDoc != null) {
          String parentName =
              parentDoc['name']?['en'] ?? parentDoc['id'] ?? 'Unknown';
          if (newMap.containsKey(parentName)) {
            newMap[parentName]!.add(childName);
          }
        }
      }
    }

    if (mounted && newMap.isNotEmpty) {
      setState(() {
        _marketplaceCategories.clear();
        _marketplaceCategories.addAll(newMap);
      });
    }
  }

  // 🔥 FIX: Now fetching from "prolocations" for exact Web match
  Future<List<Map<String, String>>> _getWarehousesFromFirestore() async {
    try {
      debugPrint("🔍 [WAREHOUSE DEBUG] Fetching for storeId: '$_storeId'");

      final snapshot = await FirebaseFirestore.instance
          .collection('prolocations')
          .where('storeId', isEqualTo: _storeId)
          .get();

      debugPrint(
          "✅ [WAREHOUSE DEBUG] Found ${snapshot.docs.length} warehouses!");

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          // Safely grab the name, or provide a fallback if it's missing
          'name': data.containsKey('name')
              ? data['name'].toString()
              : 'Bakhaar Aan Magac Lahayn'
        };
      }).toList();
    } catch (e, stacktrace) {
      // THIS PRINTS THE EXACT ERROR IN YOUR TERMINAL
      debugPrint("❌ [WAREHOUSE ERROR] Fetch failed: $e");
      debugPrint("Stacktrace: $stacktrace");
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

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 60, maxWidth: 800);
    if (pickedFile != null) {
      setState(() => _productImage = File(pickedFile.path));
    }
  }
  // ===========================================================================
  // 💾 SAVE LOGIC (API & Firebase)
  // ===========================================================================

  Future<void> _saveProduct() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    if (!authProvider.canAddProduct()) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Upgrade Plan to add more products.")));
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (_categoryController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Fadlan Qaybta Bakhaarka (Internal Category) waa qasab."),
        backgroundColor: Colors.red,
      ));
      return;
    }

    if (_warehouseController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fadlan dooro Bakhaarka (Warehouse).")));
      return;
    }

    final branchProv = Provider.of<BranchProvider>(context, listen: false);
    if (!branchProv.isTransactable) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please select a specific branch, not 'All Branches'."),
          backgroundColor: Colors.red));
      return;
    }

    if (_isPublic) {
      if (_productImage == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Sawirka waa qasab marka macaamiisha la tusayo."),
          backgroundColor: Colors.red,
        ));
        return;
      }
      if (_selectedMarketCategory == null || _selectedSubcategory == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text("Fadlan dooro Qaybta iyo Qaybta Hoose ee Marketplace-ka."),
          backgroundColor: Colors.red,
        ));
        return;
      }
    }

    bool hasMissingCost =
        _priceFields.any((f) => f.costController.text.trim().isEmpty);
    if (hasMissingCost) {
      bool confirm = await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Row(children: [
                Icon(Ionicons.warning, color: Colors.orange),
                SizedBox(width: 8),
                Text("Digtooni!")
              ]),
              content: Text(
                  "Qiimaha Gadashada (Cost Price) ma aadan gelin.\n\nMa hubtaa inaad sidaan ku kaydiso?",
                  style: GoogleFonts.poppins(fontSize: 14)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text("Maya",
                        style: GoogleFonts.poppins(color: Colors.red))),
                ElevatedButton(
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text("Haa, Kaydi",
                        style: GoogleFonts.poppins(color: Colors.white))),
              ],
            ),
          ) ??
          false;
      if (!confirm) return;
    }

    setState(() => _isSaving = true);
    String? imageUrl;

    try {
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

      final Map<String, double> salePrices = {};
      final Map<String, double> costPrices = {};
      for (var f in _priceFields) {
        final s = double.tryParse(
            f.saleController.text.replaceAll(RegExp(r'[^0-9.]'), ''));
        final c = double.tryParse(
            f.costController.text.replaceAll(RegExp(r'[^0-9.]'), ''));
        if (s != null) salePrices[f.currency] = s;
        if (c != null) costPrices[f.currency] = c;
      }

      List<Map<String, dynamic>> options = [];
      for (var v in _variantFields) {
        final map = v.toMap();
        if (map['name'].isNotEmpty && (map['values'] as List).isNotEmpty) {
          options.add(map);
        }
      }

      // 🔥 LEDGER ISOLATION: Get active branch ID
      final activeBranchId = Provider.of<BranchProvider>(context, listen: false)
              .currentBranch
              ?.id ??
          'all';

      final productData = {
        'type': 'product',
        'branchId': activeBranchId, // 🔥 SAVES TO ACTIVE BRANCH
        'name': _nameController.text.trim(),
        'quantity': int.tryParse(_quantityController.text) ?? 0,
        'salePrices': salePrices,
        'costPrices': costPrices,
        'options': options,
        'description': _descriptionController.text.isEmpty
            ? null
            : _descriptionController.text,
        // 🔥 MARKETPLACE INJECTIONS
        'category': _isPublic
            ? (_selectedMarketCategory ?? _categoryController.text.trim())
            : _categoryController.text.trim(),
        'subcategory': _isPublic ? _selectedSubcategory : null,
        'customCategory':
            _categoryController.text.trim(), // Stores Internal Category
        'condition': _selectedCondition,
        'isMarketplaceItem': _isPublic,
        // -------------------------
        'warehouseName': _warehouseController.text.trim(),
        'warehouseId': _selectedWarehouseId,
        'imageUrl': imageUrl,
        'expiryDate': _expiryDateController.text.isNotEmpty
            ? _expiryDateController.text
            : null,
      };

      final newProduct = await _apiService.addProduct(productData);

      if (widget.returnAfterSave) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Product Created! Adding to cart...")));
          Navigator.pop(context, newProduct);
        }
        return;
      }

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
      final qrData = productId;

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

      await for (final page
          in Printing.raster(await pdf.save(), pages: [0], dpi: 200)) {
        final imageBytes = await page.toPng();
        String savedPath = "";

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
      _selectedMarketCategory = null;
      _selectedSubcategory = null;
      _selectedCondition = 'new';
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
      body: SingleChildScrollView(
        // 🔥 Removed loading blocker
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
          // 🔥 1. TWO-TAB VISIBILITY TOGGLE
          Container(
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isPublic = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _isPublic
                            ? Theme.of(context).primaryColor
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Ionicons.globe_outline,
                              size: 18,
                              color: _isPublic
                                  ? Colors.white
                                  : Colors.grey.shade600),
                          const SizedBox(width: 8),
                          Text("Tus Macaamiisha",
                              style: GoogleFonts.poppins(
                                  color: _isPublic
                                      ? Colors.white
                                      : Colors.grey.shade600,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _isPublic = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: !_isPublic
                            ? Colors.grey.shade800
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Ionicons.lock_closed_outline,
                              size: 18,
                              color: !_isPublic
                                  ? Colors.white
                                  : Colors.grey.shade600),
                          const SizedBox(width: 8),
                          Text("Qarso (Maamul)",
                              style: GoogleFonts.poppins(
                                  color: !_isPublic
                                      ? Colors.white
                                      : Colors.grey.shade600,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Image Section
          SectionCard(
            title:
                "Sawirka Alaabta ${_isPublic ? '(Waa Qasab)' : '(Ikhtiyaari)'}",
            child: _productImage == null
                ? _buildModernImageUploader()
                : _buildImagePreview(),
          ),

          // 3. Details Section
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

          // 4. SMART Category & Warehouse Section
          SectionCard(
            title: _isPublic
                ? "Qaybaha (Marketplace & Store)"
                : "Qaybta Bakhaarka (Store Category)",
            child: Column(
              children: [
                // 🔥 ALWAYS VISIBLE: Internal Store Category
                _buildCategoryInput(),
                const SizedBox(height: 12),

                if (_isPublic) ...[
                  // Category Dropdown
                  DropdownButtonFormField<String>(
                    value: _selectedMarketCategory,
                    decoration: InputDecoration(
                      labelText: 'Qaybta Guud (Marketplace Category)',
                      prefixIcon: const Icon(Ionicons.grid_outline),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    items: _marketplaceCategories.keys
                        .map((c) =>
                            DropdownMenuItem<String>(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedMarketCategory = val;
                        _selectedSubcategory = null;
                      });
                    },
                    validator: (v) => v == null ? 'Fadlan dooro qaybta' : null,
                  ),
                  const SizedBox(height: 12),

                  // Subcategory Dropdown (Type-Safe Fix)
                  DropdownButtonFormField<String>(
                    value: _selectedSubcategory,
                    decoration: InputDecoration(
                      labelText: 'Qaybta Hoose (Subcategory)',
                      prefixIcon: const Icon(Ionicons.list_outline),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    items: (_marketplaceCategories[_selectedMarketCategory] ??
                            <String>[])
                        .map((c) =>
                            DropdownMenuItem<String>(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) =>
                        setState(() => _selectedSubcategory = val),
                    validator: (v) =>
                        v == null ? 'Fadlan dooro qaybta hoose' : null,
                  ),
                  const SizedBox(height: 12),
                ],

                // Condition Dropdown
                DropdownButtonFormField<String>(
                  value: _selectedCondition,
                  decoration: InputDecoration(
                    labelText: 'Xaaladda (Condition)',
                    prefixIcon: const Icon(Ionicons.star_outline),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  items: const [
                    DropdownMenuItem<String>(
                        value: 'new', child: Text('Cusub (New)')),
                    DropdownMenuItem<String>(
                        value: 'used_like_new',
                        child: Text('Sida Cusub (Used - Like New)')),
                    DropdownMenuItem<String>(
                        value: 'used_good',
                        child: Text('Wanaagsan (Used - Good)')),
                    DropdownMenuItem<String>(
                        value: 'used_fair', child: Text('Caadi (Used - Fair)')),
                  ],
                  onChanged: (val) =>
                      setState(() => _selectedCondition = val ?? 'new'),
                ),
                const SizedBox(height: 12),

                // Warehouse Input
                _buildWarehouseInput(),
              ],
            ),
          ),

          // 5. Expiry Section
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

          // 6. Variants Section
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

          // 7. Prices Section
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

          // 8. Save Button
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
      label: "Qaybta Bakhaarka (Internal Category) *",
      icon: Ionicons.pricetag_outline,
      controller: _categoryController,
      optionsFuture: _categoriesFuture,
      onSelected: (val) {},
    );
  }

  Widget _buildWarehouseInput() {
    return FutureBuilder<List<Map<String, String>>>(
        future: _warehousesFuture,
        builder: (ctx, snap) {
          final options = (snap.data ?? []).map((e) => e['name']!).toList();

          return _OptimizedAutocomplete(
            label: "Bakhaarka (Warehouse) *",
            icon: Ionicons.business_outline,
            controller: _warehouseController,
            optionsList: options,
            onSelected: (name) {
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
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 180,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.blue.shade50.withOpacity(0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.blue.shade200, width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black12,
                        blurRadius: 8,
                        offset: Offset(0, 2))
                  ]),
              child: const Icon(Ionicons.image_outline,
                  color: Colors.blue, size: 36),
            ),
            const SizedBox(height: 12),
            Text("Upload Product Image",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: Colors.blue.shade800)),
            const SizedBox(height: 4),
            Text("Auto-crops to 800x1200 for web consistency",
                style: GoogleFonts.poppins(
                    color: Colors.blue.shade600, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            height: 240,
            width: 160,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                    color: Colors.black12, blurRadius: 10, offset: Offset(0, 5))
              ],
              image: DecorationImage(
                  image: FileImage(_productImage!), fit: BoxFit.cover),
            ),
          ),
          Positioned(
              top: -10,
              right: -10,
              child: InkWell(
                onTap: () => setState(() => _productImage = null),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                      color: Colors.red, shape: BoxShape.circle),
                  child: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ))
        ],
      ),
    );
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
// ⚡ OPTIMIZED AUTOCOMPLETE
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
    return FutureBuilder<List<String>>(
      future: optionsFuture != null
          ? optionsFuture
          : Future.value(optionsList ?? []),
      builder: (context, snapshot) {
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
                onChanged: (val) => controller.text = val,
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
