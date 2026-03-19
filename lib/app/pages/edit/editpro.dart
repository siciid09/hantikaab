// lib/app/pages/edit/editpro.dart

import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

// --- FIREBASE IMPORTS ---
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

// --- HANTIKAAB IMPORTS ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'; // Ensure Product model is imported

// =============================================================================
// 🧠 HELPER CLASSES
// =============================================================================

class _PriceField {
  final int id;
  String currency;
  final TextEditingController saleController;
  final TextEditingController costController;

  _PriceField({
    required this.id,
    required this.currency,
    String initialSale = '',
    String initialCost = '',
  })  : saleController = TextEditingController(text: initialSale),
        costController = TextEditingController(text: initialCost);

  void dispose() {
    saleController.dispose();
    costController.dispose();
  }
}

class _VariantField {
  final int id;
  final TextEditingController nameController;
  final TextEditingController valuesController;

  _VariantField({required this.id, String name = '', String values = ''})
      : nameController = TextEditingController(text: name),
        valuesController = TextEditingController(text: values);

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
// ⚡ SERVICE CLASS
// =============================================================================

class EditProductService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Future<DocumentSnapshot> getProduct(String productId) {
    return _db.collection('products').doc(productId).get();
  }

  Future<String?> _uploadImage(
      File imageFile, String productId, String storeId) async {
    try {
      final ref = _storage
          .ref()
          .child('product_images')
          .child('$storeId/${DateTime.now().millisecondsSinceEpoch}.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      print("Image Upload Error: $e");
      return null;
    }
  }

  Future<void> updateProduct(
    String productId,
    Map<String, dynamic> productData,
    File? newImageFile,
    String storeId, {
    required num quantityChange,
    required String userId,
    required String userName,
  }) async {
    if (storeId.isEmpty) throw Exception("Store ID is missing.");

    if (newImageFile != null) {
      String? imageUrl = await _uploadImage(newImageFile, productId, storeId);
      if (imageUrl != null) {
        productData['imageUrl'] = imageUrl;
      }
    }

    productData['updatedAt'] = FieldValue.serverTimestamp();
    await _db.collection('products').doc(productId).update(productData);
  }
}

// =============================================================================
// 🚀 MAIN EDIT SCREEN
// =============================================================================

class EditProductScreen extends StatefulWidget {
  final String productId;
  final Product? product; // 🔥 NEW: Accept Product Object directly

  const EditProductScreen(
      {super.key,
      required this.productId,
      this.product // Optional: Can be null if opening from notification
      });

  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends State<EditProductScreen> {
  final EditProductService _service = EditProductService();
  final _formKey = GlobalKey<FormState>();

  late ApiService _apiService;
  bool _isLoading = true;
  bool _isSaving = false;
  late String _storeId;
  AppUser? _currentUser;

  // Controllers
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  final _warehouseController = TextEditingController();
  final _expiryDateController = TextEditingController();

  // Dynamic Lists
  List<_PriceField> _priceFields = [];
  List<_VariantField> _variantFields = [];
  List<String> _availableCurrencies = ['USD'];

  // Media & Data
  File? _newProductImageFile;
  String? _existingImageUrl;
  int _originalQuantity = 0;

  // Data Sources
  List<String> _categories = [];
  List<String> _warehouses = [];

  @override
  void initState() {
    super.initState();

    // 🔥 CRITICAL FIX: If product is passed, load it IMMEDIATELY
    if (widget.product != null) {
      _isLoading = false; // Stop spinner immediately
      _populateFromProductObject(widget.product!); // Fill the text fields
    } else {
      _isLoading = true; // Start spinner if we need to fetch from server
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initData();
    });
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
// inside editpro.dart -> _EditProductScreenState

  Future<void> _initData() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _storeId = authProvider.storeId ?? '';
    _currentUser = authProvider.user;
    _apiService = Provider.of<ApiService>(context, listen: false);

    try {
      // 1. Load Dropdown Data (Settings, Categories, Warehouses)
      // We do NOT wait for 'getProduct' if we already have widget.product
      final futures = <Future<dynamic>>[
        _apiService.getSettings(),
        _apiService.getCategories(),
        _fetchWarehouses(),
      ];

      // Only fetch product from server if we DON'T have it passed from Inventory
      if (widget.product == null) {
        futures.add(_service.getProduct(widget.productId));
      }

      final results = await Future.wait(futures);

      if (!mounted) return;

      final settings = results[0] as StoreSettings;
      final categories = results[1] as List<String>;
      final warehouses = results[2] as List<String>;

      setState(() {
        _availableCurrencies =
            settings.currencies.isNotEmpty ? settings.currencies : ['USD'];
        _categories = categories;
        _warehouses = warehouses;

        // 2. Populate form from Server Data ONLY if we didn't have local data
        if (widget.product == null && results.length > 3) {
          final productDoc = results[3] as DocumentSnapshot;
          if (productDoc.exists) {
            _populateFromFirestore(productDoc.data() as Map<String, dynamic>);
          }
        }

        // Ensure loading is off
        _isLoading = false;
      });
    } catch (e) {
      print("Init Error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 🔥 Helper: Populate UI from passed Product Object (INSTANT)
  void _populateFromProductObject(Product p) {
    _nameController.text = p.name;
    _quantityController.text = p.quantity.toString();
    _originalQuantity = p.quantity;
    _descriptionController.text = p.description ?? '';
    _categoryController.text = p.category ?? '';
    _warehouseController.text = p.warehouseName ?? 'Main';
    _existingImageUrl = p.imageUrl;

    if (p.expiryDate != null) {
      _expiryDateController.text =
          p.expiryDate!.toDate().toIso8601String().split('T')[0];
    }

    // Load Prices
    _priceFields.clear();
    final usedCurrencies =
        {...p.salePrices.keys, ...p.costPrices.keys}.toList();

    if (usedCurrencies.isEmpty) {
      _priceFields.add(_PriceField(
        id: DateTime.now().millisecondsSinceEpoch,
        currency: 'USD',
      ));
    } else {
      for (var currency in usedCurrencies) {
        _priceFields.add(_PriceField(
          id: DateTime.now().millisecondsSinceEpoch + _priceFields.length,
          currency: currency,
          initialSale: p.salePrices[currency]?.toString() ?? '',
          initialCost: p.costPrices[currency]?.toString() ?? '',
        ));
      }
    }

    // Load Variants
    _variantFields.clear();
    for (var opt in p.options) {
      _variantFields.add(_VariantField(
        id: DateTime.now().millisecondsSinceEpoch + _variantFields.length,
        name: opt.name,
        values: opt.values.join(', '),
      ));
    }
  }

  // Helper: Populate UI from Firestore Map (FALLBACK)
  void _populateFromFirestore(Map<String, dynamic> data) {
    _nameController.text = data['name'] ?? '';
    _quantityController.text = (data['quantity'] ?? 0).toString();
    _originalQuantity = (data['quantity'] ?? 0);
    _descriptionController.text = data['description'] ?? '';
    _categoryController.text = data['category'] ?? '';
    _warehouseController.text = data['warehouseName'] ?? 'Main';
    _existingImageUrl = data['imageUrl'];

    if (data['expiryDate'] != null) {
      if (data['expiryDate'] is Timestamp) {
        DateTime date = (data['expiryDate'] as Timestamp).toDate();
        _expiryDateController.text = date.toIso8601String().split('T')[0];
      } else if (data['expiryDate'] is String) {
        _expiryDateController.text = data['expiryDate'];
      }
    }

    final salePrices = data['salePrices'] as Map<String, dynamic>? ?? {};
    final costPrices = data['costPrices'] as Map<String, dynamic>? ?? {};
    final usedCurrencies = {...salePrices.keys, ...costPrices.keys}.toList();

    _priceFields.clear();
    if (usedCurrencies.isEmpty) {
      _priceFields.add(_PriceField(
        id: DateTime.now().millisecondsSinceEpoch,
        currency: _availableCurrencies.isNotEmpty
            ? _availableCurrencies.first
            : 'USD',
      ));
    } else {
      for (var currency in usedCurrencies) {
        _priceFields.add(_PriceField(
          id: DateTime.now().millisecondsSinceEpoch + _priceFields.length,
          currency: currency,
          initialSale: salePrices[currency]?.toString() ?? '',
          initialCost: costPrices[currency]?.toString() ?? '',
        ));
      }
    }

    final options = data['options'] as List<dynamic>? ?? [];
    _variantFields.clear();
    for (var opt in options) {
      final valuesList = opt['values'] as List<dynamic>? ?? [];
      final valuesString = valuesList.join(', ');
      _variantFields.add(_VariantField(
        id: DateTime.now().millisecondsSinceEpoch + _variantFields.length,
        name: opt['name'] ?? '',
        values: valuesString,
      ));
    }
  }

  Future<List<String>> _fetchWarehouses() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('warehouses')
          .where('storeId', isEqualTo: _storeId)
          .get();
      return snapshot.docs.map((doc) => doc['name'] as String).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> _pickExpiryDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _expiryDateController.text = picked.toIso8601String().split('T')[0];
      });
    }
  }

  void _addNewVariantField() {
    setState(() => _variantFields
        .add(_VariantField(id: DateTime.now().millisecondsSinceEpoch)));
  }

  void _removeVariantField(int id) {
    setState(() {
      final field = _variantFields.firstWhere((f) => f.id == id);
      field.dispose();
      _variantFields.removeWhere((f) => f.id == id);
    });
  }

  void _addNewPriceField() {
    setState(() => _priceFields.add(_PriceField(
        id: DateTime.now().millisecondsSinceEpoch,
        currency: _availableCurrencies.isNotEmpty
            ? _availableCurrencies.first
            : 'USD')));
  }

  void _removePriceField(int id) {
    setState(() {
      final field = _priceFields.firstWhere((f) => f.id == id);
      field.dispose();
      _priceFields.removeWhere((f) => f.id == id);
    });
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 60, maxWidth: 800);
    if (pickedFile != null) {
      setState(() => _newProductImageFile = File(pickedFile.path));
    }
  }

  // ===========================================================================
  // 💾 VALIDATION & SAVE
  // ===========================================================================

  Future<void> _validateAndSave() async {
    if (!_formKey.currentState!.validate() || _currentUser == null) return;
    if (_categoryController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fadlan qaybta (Category) geli.")));
      return;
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
                Text("Digtoonis")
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

    _updateProduct();
  }

  Future<void> _updateProduct() async {
    setState(() => _isSaving = true);

    try {
      final newQuantity = int.tryParse(_quantityController.text) ?? 0;
      final quantityChange = newQuantity - _originalQuantity;

      final Map<String, double> salePrices = {};
      final Map<String, double> costPrices = {};
      for (var field in _priceFields) {
        final s = double.tryParse(field.saleController.text);
        final c = double.tryParse(field.costController.text);
        if (s != null) salePrices[field.currency] = s;
        if (c != null) costPrices[field.currency] = c;
      }

      List<Map<String, dynamic>> options = [];
      for (var v in _variantFields) {
        final map = v.toMap();
        if (map['name'].isNotEmpty && (map['values'] as List).isNotEmpty) {
          options.add(map);
        }
      }

      final productData = {
        'name': _nameController.text.trim(),
        'quantity': newQuantity,
        'salePrices': salePrices,
        'costPrices': costPrices,
        'options': options,
        'description': _descriptionController.text.isNotEmpty
            ? _descriptionController.text
            : null,
        'category': _categoryController.text.trim(),
        'warehouseName': _warehouseController.text.trim(),
        'expiryDate': _expiryDateController.text.isNotEmpty
            ? Timestamp.fromDate(DateTime.parse(_expiryDateController.text))
            : null,
      };

      await _service.updateProduct(
        widget.productId,
        productData,
        _newProductImageFile,
        _storeId,
        quantityChange: quantityChange,
        userId: _currentUser!.uid,
        userName: _currentUser!.name ?? 'Admin',
      );

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Product Updated Successfully!")));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error updating product: $e")));
      }
    }
  }

  // ===========================================================================
  // 🧩 UI BUILDER
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formFieldTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(primary: Colors.amber),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Colors.amber, width: 2.0),
          borderRadius: BorderRadius.circular(12.0),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Product'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code, color: Colors.black),
            onPressed: () {}, // Removed complex QR logic for cleaner file
            tooltip: "Save QR",
          )
        ],
      ),
      body: _isLoading
          ? _buildSkeletonLoading()
          : Theme(
              data: formFieldTheme,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Image
                      SectionCard(
                        title: "Sawirka Alaabta",
                        child: (_newProductImageFile == null &&
                                _existingImageUrl == null)
                            ? _buildModernImageUploader()
                            : _buildImagePreview(),
                      ),

                      // Details
                      SectionCard(
                        title: "Faahfaahinta Alaabta",
                        child: Column(
                          children: [
                            AppTextField(
                              controller: _nameController,
                              label: "Magaca Alaabta",
                              icon: Ionicons.cube_outline,
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Required' : null,
                            ),
                            const SizedBox(height: 12),
                            AppTextField(
                              controller: _descriptionController,
                              label: "Faahfaahin",
                              maxLines: 3,
                              isOptional: true,
                            ),
                          ],
                        ),
                      ),

                      // Category & Warehouse
                      SectionCard(
                        title: "Qaybta & Bakhaarka",
                        child: Column(
                          children: [
                            _buildHybridInput(
                              controller: _categoryController,
                              label: "Qor ama Dooro Qaybta (Category)",
                              items: _categories,
                              icon: Ionicons.pricetag_outline,
                            ),
                            const SizedBox(height: 16),
                            _buildHybridInput(
                              controller: _warehouseController,
                              label: "Qor ama Dooro Bakhaarka",
                              items: _warehouses,
                              icon: Ionicons.business_outline,
                            ),
                          ],
                        ),
                      ),

                      // Expiry Date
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

                      // Variants
                      SectionCard(
                        title: "Dheeraad (Variants)",
                        child: Column(
                          children: [
                            if (_variantFields.isEmpty)
                              Text("Ma jiraan dheeraad (e.g. Size, Color)",
                                  style: GoogleFonts.poppins(
                                      color: Colors.grey, fontSize: 12))
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _variantFields.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (ctx, i) =>
                                    _buildVariantGroup(_variantFields[i]),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 12.0),
                              child: OutlinedButton.icon(
                                icon: const Icon(Ionicons.add_circle_outline),
                                label:
                                    const Text("Kudar dheeraad (e.g. Color)"),
                                onPressed: _addNewVariantField,
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.blue),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Prices
                      SectionCard(
                        title: "Kaydka & Qiimaha",
                        child: Column(
                          children: [
                            AppTextField(
                              controller: _quantityController,
                              label: "Tirada Kaydka",
                              keyboardType: TextInputType.number,
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Required' : null,
                            ),
                            const Divider(height: 24),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _priceFields.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 16),
                              itemBuilder: (context, index) {
                                return _buildPriceFieldGroup(
                                    _priceFields[index], index);
                              },
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 16.0),
                              child: SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: ElevatedButton.icon(
                                  icon: const Icon(Ionicons.add_outline,
                                      color: Colors.black),
                                  label: Text("Kudar Lacag Kale (Add Currency)",
                                      style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black)),
                                  onPressed: _addNewPriceField,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        Colors.amber.withOpacity(0.2),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        side: BorderSide(
                                            color: Colors.amber.shade400)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      PrimaryButton(
                        text: "UPDATE PRODUCT",
                        icon: Ionicons.save_outline,
                        isLoading: _isSaving,
                        onPressed: _isSaving ? null : _validateAndSave,
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // 🔥 HYBRID INPUT WIDGET
  Widget _buildHybridInput({
    required TextEditingController controller,
    required String label,
    required List<String> items,
    required IconData icon,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.grey),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white,
        suffixIcon: PopupMenuButton<String>(
          icon: const Icon(Icons.arrow_drop_down_circle, color: Colors.blue),
          onSelected: (String value) {
            controller.text = value;
          },
          itemBuilder: (BuildContext context) {
            return items.isEmpty
                ? [
                    const PopupMenuItem(
                        enabled: false, child: Text("No options found"))
                  ]
                : items.map((String choice) {
                    return PopupMenuItem<String>(
                      value: choice,
                      child: Text(choice),
                    );
                  }).toList();
          },
        ),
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
            Text("Tap to change image",
                style:
                    GoogleFonts.poppins(color: Colors.grey[600], fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    ImageProvider imageProvider;
    if (_newProductImageFile != null) {
      imageProvider = FileImage(_newProductImageFile!);
    } else if (_existingImageUrl != null) {
      imageProvider = NetworkImage(_existingImageUrl!);
    } else {
      return _buildModernImageUploader();
    }
    return Container(
        height: 200,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
        ),
        child: Stack(children: [
          Positioned(
              right: 8,
              top: 8,
              child: InkWell(
                  onTap: () => setState(() => _newProductImageFile = null),
                  child: const CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.close, color: Colors.white))))
        ]));
  }

  Widget _buildVariantGroup(_VariantField field) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey[200]!)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              flex: 2,
              child: AppTextField(
                controller: field.nameController,
                label: "Nooca",
                hint: "Color",
                isOptional: false,
              )),
          const SizedBox(width: 8),
          Expanded(
              flex: 3,
              child: AppTextField(
                controller: field.valuesController,
                label: "Qiimayaasha",
                hint: "Red, Blue",
                isOptional: false,
              )),
          IconButton(
            icon: const Icon(Ionicons.trash_outline, color: Colors.red),
            onPressed: () => _removeVariantField(field.id),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceFieldGroup(_PriceField field, int index) {
    final isUSD = field.currency == 'USD';
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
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
                      labelText: "Lacagta",
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero),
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
                  label: "Iibka (Sale Price)",
                  prefix: Text(isUSD ? '\$ ' : 'Sh '),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppTextField(
                  controller: field.costController,
                  label: "Gadashada (Cost)",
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
}
