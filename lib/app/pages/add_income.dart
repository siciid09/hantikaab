// lib/pages/add_income.dart (Refactored for live currency updates and subscription check)
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/services/firestore_service.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:provider/provider.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/screens/settings.dart'; // Needed for StoreSettings model
import 'package:hantikaab/app/screens/subscribtion.dart'; // <-- ADDED FOR NAVIGATION

class IncomePage extends StatefulWidget {
  const IncomePage({super.key});

  @override
  State<IncomePage> createState() => _IncomePageState();
}

class _IncomePageState extends State<IncomePage> {
  late FirestoreService _firestoreService;
  late SettingsService _settingsService;
  final _formKey = GlobalKey<FormState>();

  bool _isSaving = false;
  Map<String, dynamic>? _savedIncomeData;

  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedCategory;
  String _selectedCurrency = 'USD'; // Default value

  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      _firestoreService = FirestoreService(
        storeId: authProvider.storeId ?? '',
        userId: authProvider.userId ?? '',
        userName: authProvider.user?.name ?? 'Unknown User',
      );
// in adddebit.dart
      _settingsService = SettingsService(
        storeId: authProvider.storeId, // Correct
      );
      _isInitialized = true;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins()),
        backgroundColor: isError ? Colors.red.shade600 : Colors.green.shade600,
      ),
    );
  }

  // ============== NEW UPGRADE DIALOG =================
  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Tijaabadii Waa Dhamaatay", style: GoogleFonts.poppins()),
        content: Text(
            "Si aad u sii wadato diiwaangelinta dakhliga, fadlan cusbooneysii qorshahaaga.",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Iska Dhaaf"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop(); // Close dialog
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SubscriptionScreen(),
              ));
            },
            child: const Text("Hadda Cusbooneysii"),
          ),
        ],
      ),
    );
  }
  // ======================================================

  Future<void> _addIncome() async {
    // ============== MODIFIED: SUBSCRIPTION CHECK ADDED HERE ==============
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    if (!authProvider.isSubscriptionActive) {
      _showUpgradeDialog();
      return; // Stop execution if subscription is not active
    }
    // ====================================================================

    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      _showSnackBar("Fadlan qayb dooro.", isError: true);
      return;
    }

    setState(() => _isSaving = true);

    final incomeData = {
      'amount': double.tryParse(_amountController.text) ?? 0.0,
      'currency': _selectedCurrency,
      'description': _descriptionController.text,
      'category': _selectedCategory!,
      'notes': _notesController.text.isEmpty ? null : _notesController.text,
    };

    try {
      await _firestoreService.addIncome(incomeData);
      setState(() {
        _savedIncomeData = incomeData;
      });
    } catch (e) {
      _showSnackBar("Cillad ayaa dhacday: ${e.toString()}", isError: true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _resetForm(List<String> availableCurrencies) {
    setState(() {
      _savedIncomeData = null;
      _amountController.clear();
      _descriptionController.clear();
      _notesController.clear();
      _selectedCategory = null;
      _selectedCurrency =
          availableCurrencies.isNotEmpty ? availableCurrencies.first : 'USD';
      _formKey.currentState?.reset();
    });
  }

  void _showAddCategoryDialog() {
    final categoryController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Abuur Qayb Cusub",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        content: TextFormField(
          controller: categoryController,
          decoration: InputDecoration(
            labelText: "Magaca Qaybta",
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            child: const Text("Kansal"),
            onPressed: () => Navigator.of(context).pop(),
          ),
          ElevatedButton(
            child: const Text("Save"),
            onPressed: () async {
              if (categoryController.text.trim().isEmpty) return;
              await _firestoreService.addCategory(
                  categoryController.text.trim(), 'income');
              setState(
                  () => _selectedCategory = categoryController.text.trim());
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_savedIncomeData == null
            ? 'Ku Dar Dakhli Cusub'
            : 'Dakhli Waa La Kaydiyay'),
      ),
      // lib/pages/add_expen.dart or lib/pages/add_income.dart

// ...
      body: StreamBuilder<StoreSettings>(
        stream: _settingsService.settingsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          // Provide a default StoreSettings object if one doesn't exist
          final settings = snapshot.data ?? StoreSettings();
          final availableCurrencies = settings.currencies;
// ...

          // This ensures that if the selected currency is removed from settings,
          // it defaults to the first available one.
          if (!availableCurrencies.contains(_selectedCurrency)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              setState(() {
                _selectedCurrency = availableCurrencies.isNotEmpty
                    ? availableCurrencies.first
                    : 'USD';
              });
            });
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: _savedIncomeData == null
                ? _buildIncomeForm(availableCurrencies)
                : _buildSummaryView(availableCurrencies),
          );
        },
      ),
    );
  }

  Widget _buildIncomeForm(List<String> availableCurrencies) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: "Faahfaahinta Dakhliga",
            child: Column(
              children: [
                if (availableCurrencies.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<String>(
                      groupValue: _selectedCurrency,
                      backgroundColor: isDarkMode
                          ? Colors.black54
                          : theme.primaryColor.withOpacity(0.1),
                      thumbColor: theme.primaryColor,
                      onValueChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedCurrency = value);
                        }
                      },
                      children: {
                        for (var currency in availableCurrencies)
                          currency: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            child: Text(
                              currency,
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                color: _selectedCurrency == currency
                                    ? (isDarkMode ? Colors.black : Colors.white)
                                    : theme.textTheme.bodyLarge?.color,
                              ),
                            ),
                          ),
                      },
                    ),
                  ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _amountController,
                  label: "Lacagta",
                  prefix: Text(_selectedCurrency == 'USD'
                      ? '\$ '
                      : '$_selectedCurrency '),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Required';
                    if (double.tryParse(v) == null) return 'Nambar sax ah geli';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _descriptionController,
                  label: "Faahfaahin Guud",
                  validator: (v) =>
                      v!.isEmpty ? 'Faahfaahinta waa loo baahan yahay' : null,
                ),
              ],
            ),
          ),
          SectionCard(
            title: "Qaybta",
            child: CategorySelector(
              categoryStream: _firestoreService.getCategoryStream('income'),
              selectedCategory: _selectedCategory,
              onCategorySelected: (category) {
                setState(() => _selectedCategory = category);
              },
              onAddCategory: _showAddCategoryDialog,
            ),
          ),
          SectionCard(
            title: "Xusuusin (Ikhtiyaari)",
            child: AppTextField(
              controller: _notesController,
              label: "Faahfaahin dheeraad ah...",
              maxLines: 3,
              isOptional: true,
            ),
          ),
          const SizedBox(height: 24),
          PrimaryButton(
            text: "KAYDI DAKHLIGA",
            icon: Ionicons.save_outline,
            isLoading: _isSaving,
            onPressed: _addIncome,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryView(List<String> availableCurrencies) {
    if (_savedIncomeData == null) return const SizedBox.shrink();
    return Column(
      children: [
        const Icon(Ionicons.checkmark_circle, color: Colors.green, size: 80),
        const SizedBox(height: 16),
        Text("Waa Lagu Guuleystay!",
            style:
                GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        _IncomeSummaryCard(incomeData: _savedIncomeData!),
        const SizedBox(height: 24),
        PrimaryButton(
          text: "+ Dakhli Kale Diwaangali",
          icon: Ionicons.add_outline,
          onPressed: () => _resetForm(availableCurrencies),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text("Ku Laabo Hore"),
        )
      ],
    );
  }
}

class _IncomeSummaryCard extends StatelessWidget {
  final Map<String, dynamic> incomeData;
  const _IncomeSummaryCard({required this.incomeData});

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
            Text(incomeData['description'],
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                style: GoogleFonts.poppins(fontSize: 16),
                children: [
                  const TextSpan(text: "Lacagta: "),
                  TextSpan(
                    text:
                        "${(incomeData['amount'] as double).toStringAsFixed(2)} ${incomeData['currency']}",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.green),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text("Qaybta: ${incomeData['category']}"),
          ],
        ),
      ),
    );
  }
}
