// lib/pages/addpro.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/firestore_service.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';

import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  // Adeegyada
  late FirestoreService _firestoreService;
  late SettingsService _settingsService;

  // Foomka iyo Xaaladda
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  bool _isInitialized = false;
  Map<String, dynamic>? _savedProductData;

  // Kontaroolayaasha
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();

  // Kontaroolayaal qiimaha oo isbedbedela kuna xidhan lacagta
  final Map<String, TextEditingController> _salePriceControllers = {};
  final Map<String, TextEditingController> _costPriceControllers = {};

  // Xogta
  String? _selectedCategory;
  File? _productImage;
  StoreSettings _storeSettings = StoreSettings();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeId = authProvider.storeId;
      final userId = authProvider.userId;

      _firestoreService = FirestoreService(
        storeId: storeId ?? '',
        userId: userId ?? '',
        userName: authProvider.user?.name ?? 'Isticmaale Aan La Aqoon',
      );
      // in addpro.dart
      _settingsService = SettingsService(
        storeId: storeId, // Correct
      );
      _isInitialized = true;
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

  void _initializePriceControllers(List<String> currencies) {
    final currencySet = currencies.toSet();
    _salePriceControllers.removeWhere((key, value) {
      if (!currencySet.contains(key)) {
        value.dispose();
        return true;
      }
      return false;
    });
    _costPriceControllers.removeWhere((key, value) {
      if (!currencySet.contains(key)) {
        value.dispose();
        return true;
      }
      return false;
    });

    for (var currency in currencies) {
      if (!_salePriceControllers.containsKey(currency)) {
        _salePriceControllers[currency] = TextEditingController();
      }
      if (!_costPriceControllers.containsKey(currency)) {
        _costPriceControllers[currency] = TextEditingController();
      }
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (pickedFile != null) {
      setState(() {
        _productImage = File(pickedFile.path);
      });
    }
  }

  void _showAddCategoryDialog() {
    final categoryController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Ku Dar Qayb Cusub", style: GoogleFonts.poppins()),
        content: TextField(
          controller: categoryController,
          decoration: const InputDecoration(labelText: "Magaca Qaybta"),
        ),
        actions: [
          TextButton(
              child: const Text("Jooji"),
              onPressed: () => Navigator.of(context).pop()),
          ElevatedButton(
            child: const Text("Kaydi"),
            onPressed: () async {
              if (categoryController.text.trim().isEmpty) return;
              await _firestoreService.addCategory(
                  categoryController.text.trim(), 'product');
              setState(
                  () => _selectedCategory = categoryController.text.trim());
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  void _showCategoryInfoDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Maxay tahay Qaybta?", style: GoogleFonts.poppins()),
        content: Text(
          "Qaybaha waxay kaa caawinayaan inaad si fudud u kala soocdo alaabtaada. Waxaad u isticmaali kartaa inaad ku shaandhayso warbixinnada (reports) iyo inaad si dhakhso leh u hesho alaabta aad raadinayso.",
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            child: const Text("Fahmay"),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  void _showUpgradeNeededDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Qorshahaaga Horumari', style: GoogleFonts.poppins()),
        content: Text(message, style: GoogleFonts.poppins()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Jooji'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SubscriptionScreen()));
            },
            child: const Text('Horumari Hadda'),
          )
        ],
      ),
    );
  }

  Future<void> _saveProduct() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    // --- Check subscription limit. If limit is reached, show dialog and stop. ---
    if (!authProvider.canAddProduct()) {
      final planName = authProvider.subscription?.planId ?? 'tijaabo';
      _showUpgradeNeededDialog(
          "Waxaad gaadhay xadkii alaabta ee qorshahaaga '$planName'. Fadlan qorshahaaga horumari si aad alaab kale ugu darto.");
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Fadlan dooro qaybta.")));
      return;
    }

    setState(() => _isSaving = true);

    final Map<String, double> salePrices = {};
    _salePriceControllers.forEach((currency, controller) {
      final price = double.tryParse(controller.text);
      if (price != null) {
        salePrices[currency] = price;
      }
    });

    final Map<String, double> costPrices = {};
    _costPriceControllers.forEach((currency, controller) {
      final price = double.tryParse(controller.text);
      if (price != null) {
        costPrices[currency] = price;
      }
    });

    final productData = {
      'name': _nameController.text,
      'quantity': int.tryParse(_quantityController.text) ?? 0,
      'salePrices': salePrices,
      'costPrices': costPrices,
      'description': _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
      'category': _selectedCategory,
      'createdAt': Timestamp.now(),
    };

    try {
      final docRef =
          await _firestoreService.addProduct(productData, _productImage);
      productData['id'] = docRef.id;
      setState(() {
        _savedProductData = productData;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Kaydinta alaabtu way fashilantay: $e")));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _resetForm() {
    setState(() {
      _savedProductData = null;
      _nameController.clear();
      _quantityController.clear();
      _descriptionController.clear();
      _selectedCategory = null;
      _productImage = null;
      _salePriceControllers.values.forEach((controller) => controller.clear());
      _costPriceControllers.values.forEach((controller) => controller.clear());
      _formKey.currentState?.reset();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_savedProductData == null
            ? 'Ku Dar Alaab Cusub'
            : 'Alaabta Waa la Kaydiyey'),
      ),
      body: StreamBuilder<StoreSettings>(
        stream: _settingsService.settingsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child:
                    Text("Cilad ayaa ka dhacday dejinta: ${snapshot.error}"));
          }

          if (snapshot.hasData) {
            _storeSettings = snapshot.data!;
            _initializePriceControllers(_storeSettings.currencies);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: _savedProductData == null
                ? _buildProductForm()
                : _buildSummaryView(),
          );
        },
      ),
    );
  }

  Widget _buildProductForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: "Sawirka Alaabta",
            child: Center(
              child: InkWell(
                onTap: _pickImage,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 150,
                  width: 150,
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: _productImage != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.file(_productImage!, fit: BoxFit.cover))
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                              const Icon(Ionicons.camera_outline, size: 40),
                              Text("Ku Dar Sawir", style: GoogleFonts.poppins())
                            ]),
                ),
              ),
            ),
          ),
          SectionCard(
            title: "Faahfaahinta Alaabta",
            child: Column(
              children: [
                AppTextField(
                  controller: _nameController,
                  label: "Magaca Alaabta",
                  icon: Ionicons.cube_outline,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Magaca waa loo baahan yahay'
                      : null,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _descriptionController,
                  label: "Faahfaahin (Ikhtiyaari)",
                  maxLines: 3,
                  isOptional: true,
                ),
              ],
            ),
          ),
          SectionCard(
            titleWidget: Row(
              children: [
                Text("Qaybta",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.w600)),
                IconButton(
                  icon: Icon(Icons.info_outline, color: Colors.grey.shade600),
                  onPressed: _showCategoryInfoDialog,
                  tooltip: "Maxay tahay Qaybta?",
                )
              ],
            ),
            child: CategorySelector(
              categoryStream: _firestoreService.getCategoryStream('product'),
              selectedCategory: _selectedCategory,
              onCategorySelected: (category) {
                setState(() => _selectedCategory = category);
              },
              onAddCategory: _showAddCategoryDialog,
            ),
          ),
          SectionCard(
            title: "Kaydka & Qiimaha",
            child: Column(
              children: [
                AppTextField(
                  controller: _quantityController,
                  label: "Tirada Kaydka ku jirta",
                  keyboardType: TextInputType.number,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Tirada waa loo baahan yahay'
                      : null,
                ),
                const SizedBox(height: 16),
                _buildPriceFields(
                  label: "Qiimaha Iibka",
                  controllers: _salePriceControllers,
                  currencies: _storeSettings.currencies,
                  isOptional: false,
                ),
                const SizedBox(height: 12),
                _buildPriceFields(
                  label: "Qiimaha Gadashada",
                  controllers: _costPriceControllers,
                  currencies: _storeSettings.currencies,
                  isOptional: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          PrimaryButton(
            text: "KAYDI",
            icon: Ionicons.save_outline,
            isLoading: _isSaving,
            // --- MODIFIED: The button now calls _saveProduct directly. ---
            // The limit check is handled inside _saveProduct.
            onPressed: _isSaving ? null : _saveProduct,
          ),
        ],
      ),
    );
  }

  Widget _buildPriceFields({
    required String label,
    required Map<String, TextEditingController> controllers,
    required List<String> currencies,
    bool isOptional = false,
  }) {
    if (currencies.isEmpty) {
      return Text("Fadlan dooro lacagaha dejinta (settings).",
          style: GoogleFonts.poppins(color: Colors.red));
    }

    List<Widget> fields = currencies.map((currency) {
      return Expanded(
        child: AppTextField(
          controller: controllers[currency]!,
          label: "$label ($currency)",
          prefix: Text(currency == 'USD' ? '\$ ' : 'Sh '),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          isOptional: isOptional,
          validator: !isOptional && currency == currencies.first
              ? (v) => (v == null || v.isEmpty)
                  ? 'Qiimaha waa loo baahan yahay'
                  : null
              : null,
        ),
      );
    }).toList();

    return Row(
      children: List.generate(fields.length * 2 - 1, (index) {
        if (index.isEven) {
          return fields[index ~/ 2];
        }
        return const SizedBox(width: 12);
      }),
    );
  }

  Widget _buildSummaryView() {
    return Column(
      children: [
        const Icon(Ionicons.checkmark_circle, color: Colors.green, size: 80),
        const SizedBox(height: 16),
        Text("Alaabta si guul leh ayaa loo kaydiyay!",
            style:
                GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        _ProductSummaryCard(productData: _savedProductData!),
        const SizedBox(height: 24),
        PrimaryButton(
          text: "+ Midkale Diwaangali",
          icon: Ionicons.add_outline,
          onPressed: _resetForm,
        ),
      ],
    );
  }
}

class _ProductSummaryCard extends StatelessWidget {
  final Map<String, dynamic> productData;
  const _ProductSummaryCard({required this.productData});

  @override
  Widget build(BuildContext context) {
    final String name = productData['name'] ?? 'Magac la\'aan';
    final int quantity = productData['quantity'] ?? 0;
    final Map<String, dynamic> salePrices = productData['salePrices'] ?? {};

    final priceString = salePrices.entries.map((entry) {
      final currency = entry.key;
      final price = (entry.value as num).toStringAsFixed(2);
      return "$currency: $price";
    }).join(' | ');

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text("Tirada: $quantity"),
            const SizedBox(height: 4),
            Text("Qiimaha Iibka: $priceString"),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                TextButton.icon(
                    onPressed: () {},
                    icon: const Icon(Ionicons.eye_outline),
                    label: const Text("Eeg")),
                TextButton.icon(
                    onPressed: () {},
                    icon: const Icon(Ionicons.pencil_outline),
                    label: const Text("Beddel")),
              ],
            )
          ],
        ),
      ),
    );
  }
}
