// lib/app/pages/edit/editpro.dart (Refactored for multi-currency price fields)
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/screens/settings.dart'; // Needed for StoreSettings model

// --- Firebase Service for Edit Product ---
class EditProductService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Future<DocumentSnapshot> getProduct(String productId) {
    return _db.collection('products').doc(productId).get();
  }

  Stream<List<String>> getCategories(String storeId) {
    if (storeId.isEmpty) return Stream.value([]);
    return _db
        .collection('categories')
        .where('storeId', isEqualTo: storeId)
        .where('type', isEqualTo: 'product')
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => doc['name'] as String).toList());
  }

  Future<String?> _uploadImage(
      File imageFile, String productId, String storeId) async {
    try {
      final ref = _storage
          .ref()
          .child('product_images')
          .child('$storeId/$productId.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      print("Image Upload Error: $e");
      return null;
    }
  }

  Future<void> _logStockChange({
    required String productId,
    required num change,
    required num newQuantity,
    required String reason,
    required String userId,
    required String userName,
  }) async {
    try {
      await _db
          .collection('products')
          .doc(productId)
          .collection('stockHistory')
          .add({
        'change': change,
        'newQuantity': newQuantity,
        'reason': reason,
        'timestamp': FieldValue.serverTimestamp(),
        'userId': userId,
        'userName': userName,
      });
    } catch (e) {
      print("Error logging stock change for product $productId: $e");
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

    if (quantityChange != 0) {
      await _logStockChange(
        productId: productId,
        change: quantityChange,
        newQuantity: productData['quantity'],
        reason: "Manual stock adjustment",
        userId: userId,
        userName: userName,
      );
    }
  }
}

// --- Edit Product Screen ---
class EditProductScreen extends StatefulWidget {
  final String productId;
  const EditProductScreen({super.key, required this.productId});
  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends State<EditProductScreen> {
  final EditProductService _service = EditProductService();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = true;
  bool _isSaving = false;
  late String _storeId;
  AppUser? _currentUser;

  final _nameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _selectedCategory;

  // Map to hold controllers for dynamic currency fields
  final Map<String, TextEditingController> _salePriceControllers = {};
  final Map<String, TextEditingController> _costPriceControllers = {};

  int _originalQuantity = 0;

  File? _newProductImageFile;
  String? _existingImageUrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isLoading) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _storeId = authProvider.storeId ?? '';
      _currentUser = authProvider.user;
      _loadProductData();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    _salePriceControllers.forEach((_, controller) => controller.dispose());
    _costPriceControllers.forEach((_, controller) => controller.dispose());
    super.dispose();
  }

  Future<void> _loadProductData() async {
    if (_storeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Error: Store not found.")));
      setState(() => _isLoading = false);
      return;
    }

    try {
      final doc = await _service.getProduct(widget.productId);
      if (doc.exists && mounted) {
        final data = doc.data() as Map<String, dynamic>;

        if (data['storeId'] != _storeId) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content:
                  Text("You don't have permission to edit this product.")));
          Navigator.of(context).pop();
          return;
        }

        setState(() {
          _nameController.text = data['name'] ?? '';
          _quantityController.text = (data['quantity'] ?? 0).toString();
          _originalQuantity = (data['quantity'] ?? 0);
          _descriptionController.text = data['description'] ?? '';
          _selectedCategory = data['category'];
          _existingImageUrl = data['imageUrl'];

          // Dynamically populate price controllers
          (data['salePrices'] as Map<String, dynamic>?)?.forEach((key, value) {
            _salePriceControllers[key] =
                TextEditingController(text: value.toString());
          });
          (data['costPrices'] as Map<String, dynamic>?)?.forEach((key, value) {
            _costPriceControllers[key] =
                TextEditingController(text: value.toString());
          });

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error loading product: $e")));
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (pickedFile != null) {
      setState(() {
        _newProductImageFile = File(pickedFile.path);
      });
    }
  }

  Future<void> _updateProduct() async {
    if (!_formKey.currentState!.validate() || _currentUser == null) return;

    setState(() => _isSaving = true);

    final newQuantity = int.tryParse(_quantityController.text) ?? 0;
    final quantityChange = newQuantity - _originalQuantity;

    final Map<String, double> salePrices = {};
    _salePriceControllers.forEach((key, controller) {
      salePrices[key] = double.tryParse(controller.text) ?? 0.0;
    });

    final Map<String, double> costPrices = {};
    _costPriceControllers.forEach((key, controller) {
      costPrices[key] = double.tryParse(controller.text) ?? 0.0;
    });

    final productData = {
      'name': _nameController.text,
      'quantity': newQuantity,
      'salePrices': salePrices,
      'costPrices': costPrices,
      'description': _descriptionController.text.isNotEmpty
          ? _descriptionController.text
          : null,
      'category': _selectedCategory,
    };

    try {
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Product updated successfully!"),
            backgroundColor: Colors.green));
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error updating product: $e")));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Edit Product'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildSectionCard(
                      title: "Product Image",
                      child: Center(
                        child: InkWell(
                          onTap: _pickImage,
                          child: Container(
                            height: 150,
                            width: 150,
                            decoration: BoxDecoration(
                                color: Colors.grey[200],
                                borderRadius: BorderRadius.circular(12)),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: _newProductImageFile != null
                                  ? Image.file(_newProductImageFile!,
                                      fit: BoxFit.cover)
                                  : (_existingImageUrl != null
                                      ? Image.network(_existingImageUrl!,
                                          fit: BoxFit.cover)
                                      : const Icon(Ionicons.camera_outline)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildSectionCard(
                      title: "Product Details",
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                                labelText: "Product Name"),
                            validator: (v) => v!.isEmpty ? 'Required' : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _descriptionController,
                            decoration: const InputDecoration(
                                labelText: "Description (Optional)"),
                            maxLines: 3,
                          ),
                        ],
                      ),
                    ),
                    _buildSectionCard(
                      title: "Category",
                      child: _buildCategorySelector(),
                    ),
                    _buildSectionCard(
                      title: "Stock & Pricing",
                      child: Column(
                        children: [
                          TextFormField(
                              controller: _quantityController,
                              decoration:
                                  const InputDecoration(labelText: "Quantity"),
                              keyboardType: TextInputType.number,
                              validator: (v) => v!.isEmpty ? 'Required' : null),
                          const SizedBox(height: 16),
                          // Dynamically build price fields based on loaded data
                          ..._buildPriceFields(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _updateProduct,
                        icon: _isSaving
                            ? const SizedBox.shrink()
                            : const Icon(Ionicons.save_outline),
                        label: _isSaving
                            ? const CircularProgressIndicator(
                                color: Colors.white)
                            : const Text("UPDATE PRODUCT"),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  List<Widget> _buildPriceFields() {
    List<Widget> fields = [];
    final currencies = _salePriceControllers.keys.toList();

    for (var currency in currencies) {
      fields.add(Row(
        children: [
          Expanded(
              child: TextFormField(
                  controller: _salePriceControllers[currency],
                  decoration: InputDecoration(
                      labelText: "Sale Price ($currency)",
                      prefixText: currency == 'USD' ? '\$' : '$currency '),
                  keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(
              child: TextFormField(
                  controller: _costPriceControllers[currency],
                  decoration: InputDecoration(
                      labelText: "Cost Price ($currency)",
                      prefixText: currency == 'USD' ? '\$' : '$currency '),
                  keyboardType: TextInputType.number)),
        ],
      ));
      fields.add(const SizedBox(height: 12));
    }
    return fields;
  }

  Widget _buildCategorySelector() {
    if (_storeId.isEmpty) return const Text("Loading categories...");

    return StreamBuilder<List<String>>(
      stream: _service.getCategories(_storeId),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final categories = snapshot.data ?? [];
        return Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: categories
              .map((cat) => ChoiceChip(
                    label: Text(cat),
                    selected: _selectedCategory == cat,
                    onSelected: (selected) => setState(
                        () => _selectedCategory = selected ? cat : null),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.w600)),
            const Divider(height: 24),
            child,
          ],
        ),
      ),
    );
  }
}
