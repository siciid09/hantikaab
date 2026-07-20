// lib/pages/add_expen.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:provider/provider.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Branch Dropdown
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 For Location Tagging

class ExpensePage extends StatefulWidget {
  const ExpensePage({super.key});

  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  // Services
  late ApiService _apiService;
  late SettingsService _settingsService;

  // Form and State
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  bool _isInitialized = false;

  bool _isLoadingSettings = false; // 🔥 UI loads instantly

  // Controllers
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _categoryController = TextEditingController();

  // Data
  StoreSettings _storeSettings =
      StoreSettings(currencies: ['USD']); // 🔥 Safe default
  Map<String, dynamic>? _savedExpenseData;

  String _selectedCurrency = 'USD';
  String _selectedPaymentMethod = 'CASH';

  // --- CONFIGURATION ---
  final Map<String, String> _paymentProviders = {
    'CASH': 'Cash',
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
    'SOS': ['CASH', 'BANK', 'OTHER'],
    'SLSH': ['CASH', 'BANK', 'EDAHAB', 'ZAAD', 'OTHER'],
    'BIRR': ['E_BIRR', 'BANK', 'CASH', 'OTHER'],
    'KSH': ['M_PESA', 'AIRTEL_MONEY', 'BANK', 'CASH', 'OTHER'],
    'EUR': ['CASH', 'BANK', 'OTHER'],
  };

  final List<String> _defaultCategories = [
    "Rent",
    "Salaries",
    "Utilities (Electricity/Water)",
    "Transport",
    "Marketing",
    "Maintenance",
    "Office Supplies",
    "Purchases (Restock)",
    "Other"
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeId = authProvider.storeId ?? '';
      final userId = authProvider.userId ?? '';

      _apiService = Provider.of<ApiService>(context, listen: false);
      _settingsService = SettingsService(
        storeId: storeId,
        userId: userId,
        apiService: _apiService,
      );

      // 🔥 FIX: Load data once immediately
      _loadSettings();

      _isInitialized = true;
    }
  }

  // 🔥 FIX: Safe data loading function
  Future<void> _loadSettings() async {
    try {
      final settings = await _apiService.getSettings();
      if (mounted) {
        setState(() {
          _storeSettings = settings;

          // Set default currency if valid
          if (!_storeSettings.currencies.contains(_selectedCurrency)) {
            _selectedCurrency = _storeSettings.currencies.isNotEmpty
                ? _storeSettings.currencies.first
                : 'USD';
          }

          _updatePaymentMethodBasedOnCurrency();
          _isLoadingSettings = false; // Stop loading
        });
      }
    } catch (e) {
      print("Error loading settings: $e");
      // Stop loading even on error so screen is visible
      if (mounted) setState(() => _isLoadingSettings = false);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _categoryController.dispose();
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

  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Subscription Required"),
        content: const Text("Please upgrade your plan to add more entries."),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
            child: const Text("Upgrade"),
          )
        ],
      ),
    );
  }

  // --- LOGIC ---

  Future<void> _addExpense() async {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    if (!authProvider.isSubscriptionActive) {
      _showUpgradeDialog();
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    if (_categoryController.text.isEmpty) {
      _showSnackBar("Fadlan qaybta (Category) geli.", isError: true);
      return;
    }

    setState(() => _isSaving = true);

    final double amount = double.tryParse(_amountController.text) ?? 0.0;
    final String description = _descriptionController.text;
    final String category = _categoryController.text.trim();
    final String notes = _notesController.text;
    final DateTime date = DateTime.now();

    // 🔥 LEDGER ISOLATION: Get the active branch ID from Top Dropdown
    final String branchId =
        Provider.of<BranchProvider>(context, listen: false).currentBranch?.id ??
            'all';

    final expenseData = {
      'amount': amount,
      'currency': _selectedCurrency,
      'paymentMethod': _selectedPaymentMethod,
      'description': description,
      'category': category,
      'notes': notes.isEmpty ? null : notes,
    };

    try {
      await _apiService.addExpense(
        amount: amount,
        currency: _selectedCurrency,
        category: category,
        description: description,
        date: date,
        branchId: branchId, // 🔥 Passed to API Service
        paymentMethod: _selectedPaymentMethod,
      );

      setState(() {
        _savedExpenseData = expenseData;
      });
    } catch (e) {
      _showSnackBar("Cillad ayaa dhacday: ${e.toString()}", isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _resetForm() {
    setState(() {
      _savedExpenseData = null;
      _amountController.clear();
      _descriptionController.clear();
      _notesController.clear();
      _categoryController.clear();
      _selectedCurrency = _storeSettings.currencies.isNotEmpty
          ? _storeSettings.currencies.first
          : 'USD';
      _updatePaymentMethodBasedOnCurrency();
      _formKey.currentState?.reset();
    });
  }

  void _updatePaymentMethodBasedOnCurrency() {
    final allowedMethods =
        _paymentMethodsByCurrency[_selectedCurrency] ?? ['CASH'];
    if (!allowedMethods.contains(_selectedPaymentMethod)) {
      _selectedPaymentMethod = allowedMethods.first;
    }
  }

  // --- UI BUILD ---

  @override
  Widget build(BuildContext context) {
    // --- ROLE BASED SECURITY ---
    final authProvider = Provider.of<AppAuthProvider>(context);
    final role = authProvider.user?.role ?? 'user';
    final isAllowed = ['admin', 'manager', 'cashier'].contains(role);

    if (!isAllowed) {
      return Scaffold(
        appBar: AppBar(title: const Text("Access Denied")),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Ionicons.lock_closed, size: 64, color: Colors.red.shade300),
              const SizedBox(height: 16),
              Text("Restricted Access",
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text("You do not have permission to add expenses.",
                  style: GoogleFonts.poppins(color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_savedExpenseData == null
            ? 'Diiwaangali Kharash'
            : 'Kharash Waa La Kaydiyay'),
      ),
      body: SingleChildScrollView(
        // 🔥 FIXED: Matched the bottom padding with Income page so the button goes up!
        padding: const EdgeInsets.only(
            left: 16.0, right: 16.0, top: 16.0, bottom: 120.0),
        child: _savedExpenseData == null
            ? _buildExpenseForm()
            : _buildSummaryView(),
      ),
    );
  }

  Widget _buildExpenseForm() {
    final allowedMethods =
        _paymentMethodsByCurrency[_selectedCurrency] ?? ['CASH', 'OTHER'];

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- SECTION 1: AMOUNT & CURRENCY ---
          SectionCard(
            title: "Lacagta & Nooca",
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_storeSettings.currencies.isNotEmpty) ...[
                  Text("Xooro Lacagta (Currency)",
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: Colors.grey[600])),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: _storeSettings.currencies.map((currency) {
                      final isSelected = currency == _selectedCurrency;
                      return ChoiceChip(
                        label: Text(currency),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() {
                              _selectedCurrency = currency;
                              _updatePaymentMethodBasedOnCurrency();
                            });
                          }
                        },
                        selectedColor: Colors.red.shade600, // Expense is Red
                        labelStyle: TextStyle(
                            color: isSelected ? Colors.white : Colors.black,
                            fontWeight: FontWeight.w600),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                ],
                AppTextField(
                  controller: _amountController,
                  label: "Qadarka Kharashka",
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
              ],
            ),
          ),

          // --- SECTION 2: PAYMENT METHOD ---
          const SizedBox(height: 16),
          SectionCard(
            title: "Habka Bixinta (Payment Method)",
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  children: allowedMethods.map((methodKey) {
                    final displayName =
                        _paymentProviders[methodKey] ?? methodKey;
                    final isSelected = _selectedPaymentMethod == methodKey;
                    return ChoiceChip(
                      label: Text(displayName),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected)
                          setState(() => _selectedPaymentMethod = methodKey);
                      },
                      selectedColor: Colors.red[100],
                      backgroundColor: Colors.grey[200],
                      labelStyle: GoogleFonts.poppins(
                          color: Colors.black87,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.normal),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                            color: isSelected
                                ? Colors.red.shade700
                                : Colors.grey.shade300),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          // --- SECTION 3: CATEGORY ---
          const SizedBox(height: 16),
          SectionCard(
            title: "Qaybta Kharashka (Category)",
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: "Ka Dooro",
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 14),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        items: _defaultCategories.map((String category) {
                          return DropdownMenuItem<String>(
                            value: category,
                            child: Text(
                              category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                          );
                        }).toList(),
                        onChanged: (String? newValue) {
                          if (newValue != null) {
                            setState(() => _categoryController.text = newValue);
                          }
                        },
                        hint: Text("Dooro...",
                            style: GoogleFonts.poppins(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: AppTextField(
                        controller: _categoryController,
                        label: "Qor ama Sax",
                        icon: Ionicons.pricetag_outline,
                        hint: "Ex: Laydh",
                        validator: (v) =>
                            v!.isEmpty ? 'Qaybta waa loo baahan yahay' : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // --- SECTION 4: DETAILS ---
          const SizedBox(height: 16),
          SectionCard(
            title: "Faahfaahin (Description)",
            child: Column(
              children: [
                AppTextField(
                  controller: _descriptionController,
                  label: "Faahfaahin Guud",
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Faahfaahinta waa khasab'
                      : null,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _notesController,
                  label: "Xusuusin (Ikhtiyaari)",
                  maxLines: 3,
                  isOptional: true,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          PrimaryButton(
            text: "KAYDI KHARASHKA",
            icon: Ionicons.save_outline,
            isLoading: _isSaving,
            onPressed: _addExpense,
            // You might want to pass a color here if your button supports it
            // color: Colors.red.shade700,
          ),
        ],
      ),
    );
  }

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

// -----------------------------------------------------------
// HELPER WIDGETS
// -----------------------------------------------------------

class _ExpenseSummaryCard extends StatelessWidget {
  final Map<String, dynamic> expenseData;
  const _ExpenseSummaryCard({required this.expenseData});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _row(
                "Amount", "${expenseData['currency']} ${expenseData['amount']}",
                isBold: true, color: Colors.red),
            const Divider(),
            _row("Category", expenseData['category']),
            const Divider(),
            _row("Payment", expenseData['paymentMethod']),
            const Divider(),
            _row("Description", expenseData['description']),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(color: Colors.grey[600])),
          Text(value,
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  color: color ?? Colors.black87)),
        ],
      ),
    );
  }
}

class _FormSkeleton extends StatelessWidget {
  const _FormSkeleton();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _box(height: 120), // Currency
          const SizedBox(height: 16),
          _box(height: 80), // Payment
          const SizedBox(height: 16),
          Row(children: [
            Expanded(flex: 2, child: _box(height: 60)),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: _box(height: 60)),
          ]),
          const SizedBox(height: 16),
          _box(height: 100), // Desc
          const SizedBox(height: 24),
          _box(height: 50, width: double.infinity), // Save
        ],
      ),
    );
  }

  Widget _box({required double height, double? width}) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}
