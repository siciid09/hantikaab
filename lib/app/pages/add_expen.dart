// lib/pages/add_expen.dart (Refactored for live currency updates and clarity)
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/services/firestore_service.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:provider/provider.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/screens/settings.dart'; // Needed for StoreSettings model

class ExpensePage extends StatefulWidget {
  const ExpensePage({super.key});

  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  // Services
  late FirestoreService _firestoreService;
  late SettingsService _settingsService;

  // Form and State
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  bool _isInitialized = false;

  // Controllers
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();

  // Data
  String? _selectedCategory;
  String _selectedCurrency =
      'USD'; // Default value, will be updated from settings
  StoreSettings _storeSettings = StoreSettings();
  Map<String, dynamic>? _savedExpenseData;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ensures services are initialized only once
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeId = authProvider.storeId;
      final userId = authProvider.userId;

      _firestoreService = FirestoreService(
        storeId: storeId ?? '',
        userId: userId ?? '',
        userName: authProvider.user?.name ?? 'Unknown User',
      );
      // in add_expen.dart or add_income.dart
      _settingsService = SettingsService(
        storeId: storeId, // Correct: Only storeId is needed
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

  /// Shows a feedback message to the user.
  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins()),
        backgroundColor: isError ? Colors.red.shade600 : Colors.green.shade600,
      ),
    );
  }

  /// Validates the form and saves the expense data to Firestore.
  Future<void> _addExpense() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      _showSnackBar("Fadlan qayb dooro.", isError: true);
      return;
    }

    setState(() => _isSaving = true);

    final expenseData = {
      'amount': double.tryParse(_amountController.text) ?? 0.0,
      'currency': _selectedCurrency,
      'description': _descriptionController.text,
      'category': _selectedCategory!,
      'notes': _notesController.text.isEmpty ? null : _notesController.text,
    };

    try {
      await _firestoreService.addExpense(expenseData);
      // On success, switch to the summary view
      setState(() {
        _savedExpenseData = expenseData;
      });
    } catch (e) {
      _showSnackBar("Cillad ayaa dhacday: ${e.toString()}", isError: true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  /// Resets the form to its initial state to add another expense.
  void _resetForm() {
    setState(() {
      _savedExpenseData = null;
      _amountController.clear();
      _descriptionController.clear();
      _notesController.clear();
      _selectedCategory = null;
      // Reset currency to the first available one from settings
      _selectedCurrency = _storeSettings.currencies.isNotEmpty
          ? _storeSettings.currencies.first
          : 'USD';
      _formKey.currentState?.reset();
    });
  }

  /// Shows a dialog to create a new expense category.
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
                  categoryController.text.trim(), 'expense');
              // Automatically select the new category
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
        title: Text(_savedExpenseData == null
            ? 'Ku Dar Kharash Cusub'
            : 'Kharash Waa La Kaydiyay'),
      ),
      // StreamBuilder listens to settings changes (like currency) in real-time
      body: StreamBuilder<StoreSettings>(
        stream: _settingsService.settingsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child: Text("Error loading settings: ${snapshot.error}"));
          }

          // Update local settings and selected currency if they have changed
          if (snapshot.hasData) {
            _storeSettings = snapshot.data!;
            if (!_storeSettings.currencies.contains(_selectedCurrency)) {
              // Use addPostFrameCallback to avoid calling setState during a build
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() {
                    _selectedCurrency = _storeSettings.currencies.isNotEmpty
                        ? _storeSettings.currencies.first
                        : 'USD';
                  });
                }
              });
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: _savedExpenseData == null
                ? _buildExpenseForm()
                : _buildSummaryView(),
          );
        },
      ),
    );
  }

  /// The main form for entering expense details.
  Widget _buildExpenseForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionCard(
            title: "Faahfaahinta Kharashka",
            child: Column(
              children: [
                // Currency selector widget driven by store settings
                CurrencySelector(
                  availableCurrencies: _storeSettings.currencies,
                  selectedCurrency: _selectedCurrency,
                  onCurrencyChanged: (currency) {
                    if (currency != null) {
                      setState(() => _selectedCurrency = currency);
                    }
                  },
                ),
                const SizedBox(height: 16),
                // Amount field with dynamic currency prefix
                AppTextField(
                  controller: _amountController,
                  label: "Lacagta",
                  prefix: Text(
                      _selectedCurrency == 'USD'
                          ? '\$ '
                          : '$_selectedCurrency ',
                      style: GoogleFonts.poppins(fontSize: 16)),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Qiimaha waa khasab';
                    if (double.tryParse(v) == null) return 'Nambar sax ah geli';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _descriptionController,
                  label: "Faahfaahin Guud",
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Faahfaahinta waa khasab'
                      : null,
                ),
              ],
            ),
          ),
          SectionCard(
            title: "Qaybta",
            child: CategorySelector(
              categoryStream: _firestoreService.getCategoryStream('expense'),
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
            text: "KAYDI KHARASHKA",
            icon: Ionicons.save_outline,
            isLoading: _isSaving,
            onPressed: _addExpense,
          ),
        ],
      ),
    );
  }

  /// The view shown after an expense is successfully saved.
  Widget _buildSummaryView() {
    if (_savedExpenseData == null) return const SizedBox.shrink();
    return Column(
      children: [
        const Icon(Ionicons.checkmark_circle, color: Colors.green, size: 80),
        const SizedBox(height: 16),
        Text("Waa Lagu Guuleystay!",
            style:
                GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        _ExpenseSummaryCard(expenseData: _savedExpenseData!),
        const SizedBox(height: 24),
        PrimaryButton(
          text: "+ Kharash Kale Diwaangali",
          icon: Ionicons.add_outline,
          onPressed: _resetForm,
        ),
      ],
    );
  }
}

/// A card that displays the details of the saved expense.
class _ExpenseSummaryCard extends StatelessWidget {
  final Map<String, dynamic> expenseData;
  const _ExpenseSummaryCard({required this.expenseData});

  @override
  Widget build(BuildContext context) {
    final amount = (expenseData['amount'] as double).toStringAsFixed(2);
    final currency = expenseData['currency'];
    final currencyPrefix = currency == 'USD' ? '\$' : '';
    final currencySuffix = currency == 'USD' ? '' : ' $currency';

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(expenseData['description'],
                style: GoogleFonts.poppins(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                style: GoogleFonts.poppins(fontSize: 16),
                children: [
                  const TextSpan(text: "Lacagta: "),
                  TextSpan(
                    text: "$currencyPrefix$amount$currencySuffix",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.red),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text("Qaybta: ${expenseData['category']}"),
            if (expenseData['notes'] != null &&
                expenseData['notes'].isNotEmpty) ...[
              const SizedBox(height: 8),
              Text("Xusuusin: ${expenseData['notes']}"),
            ]
          ],
        ),
      ),
    );
  }
}

/// A widget for selecting a currency from a dropdown.
class CurrencySelector extends StatelessWidget {
  final List<String> availableCurrencies;
  final String selectedCurrency;
  final ValueChanged<String?> onCurrencyChanged;

  const CurrencySelector({
    super.key,
    required this.availableCurrencies,
    required this.selectedCurrency,
    required this.onCurrencyChanged,
  });

  @override
  Widget build(BuildContext context) {
    // If no currencies are set, display a message.
    if (availableCurrencies.isEmpty) {
      return Text(
        "Fadlan lacagaha ka dooro qaybta Settings.",
        style: GoogleFonts.poppins(color: Colors.red.shade700),
      );
    }

    return DropdownButtonFormField<String>(
      value: availableCurrencies.contains(selectedCurrency)
          ? selectedCurrency
          : null,
      decoration: InputDecoration(
        labelText: 'Lacagta',
        prefixIcon: const Icon(Ionicons.cash_outline),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: availableCurrencies
          .map((currency) =>
              DropdownMenuItem(value: currency, child: Text(currency)))
          .toList(),
      onChanged: onCurrencyChanged,
      validator: (value) => value == null ? 'Fadlan lacagta dooro' : null,
    );
  }
}
