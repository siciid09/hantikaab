// lib/pages/adddebit.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/services/firestore_service.dart';
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/screens/settings.dart'; // Needed for StoreSettings model

class DebitPage extends StatefulWidget {
  const DebitPage({super.key});

  @override
  State<DebitPage> createState() => _DebitPageState();
}

class _DebitPageState extends State<DebitPage> {
  late FirestoreService _firestoreService;
  late SettingsService _settingsService;
  final _formKey = GlobalKey<FormState>();

  // Form Controllers
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();

  // State
  DateTime _selectedDate = DateTime.now();
  String _selectedCurrency = 'USD';
  bool _isSaving = false;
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
    _nameController.dispose();
    _phoneController.dispose();
    _whatsappController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // lib/pages/adddebit.dart

// ...
  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      // Allow selecting dates up to 100 years in the future
      lastDate: DateTime(2101),
    );
// ...
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  Future<void> _saveDebtor(List<String> availableCurrencies) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final debtData = {
      'clientName': _nameController.text.trim(),
      'clientPhone': _phoneController.text.trim(),
      'clientWhatsapp': _whatsappController.text.trim(),
      'amountDue': double.tryParse(_amountController.text) ?? 0.0,
      'reason': _reasonController.text.trim(),
      'createdAt': Timestamp.fromDate(_selectedDate),
      'notes': _notesController.text.trim(),
      'currency': _selectedCurrency,
    };

    try {
      await _firestoreService.addDebt(debtData);
      _showSnackBar('Daynta si guul leh ayaa loo kaydiyay!');

      _formKey.currentState?.reset();
      _nameController.clear();
      _phoneController.clear();
      _whatsappController.clear();
      _amountController.clear();
      _reasonController.clear();
      _notesController.clear();
      setState(() {
        _selectedDate = DateTime.now();
        // Reset to the first available currency from settings
        _selectedCurrency =
            availableCurrencies.isNotEmpty ? availableCurrencies.first : 'USD';
      });
    } catch (e) {
      _showSnackBar("Khalad ayaa dhacay: $e", isError: true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ✅ FIXED: Helper method for building currency chips, adopted from add_sale.dart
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ku Dar Dayn Cusub'),
      ),
      // The StreamBuilder correctly listens for settings changes
      body: StreamBuilder<StoreSettings>(
        stream: _settingsService.settingsStream,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final settings = snapshot.data!;
          final availableCurrencies = settings.currencies;

          // Ensure the selected currency is always valid
          if (!availableCurrencies.contains(_selectedCurrency)) {
            _selectedCurrency = availableCurrencies.isNotEmpty
                ? availableCurrencies.first
                : 'USD';
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionCard(
                    title: "Faahfaahinta Macmiilka",
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _nameController,
                          label: 'Magaca Macmiilka',
                          icon: Ionicons.person_outline,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _phoneController,
                          label: 'Lambarka Taleefoonka',
                          icon: Ionicons.call_outline,
                          keyboardType: TextInputType.phone,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _whatsappController,
                          label: 'WhatsApp (Ikhtiyaari)',
                          icon: Ionicons.logo_whatsapp,
                          keyboardType: TextInputType.phone,
                          isOptional: true,
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: "Faahfaahinta Deynta",
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ✅ FIXED: Replaced CurrencySelector with a dynamic Row of ChoiceChips
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Text(
                            "Lacagta",
                            style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: Colors.black87),
                          ),
                        ),
                        Row(
                          children: availableCurrencies.map((currency) {
                            return Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4.0),
                                child: _buildDynamicChoiceChip(
                                    currency, _selectedCurrency == currency,
                                    (selected) {
                                  if (selected) {
                                    setState(() {
                                      _selectedCurrency = currency;
                                    });
                                  }
                                }),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          controller: _amountController,
                          label: 'Cadadka Deynta',
                          // Prefix now dynamically updates based on selected currency
                          prefix: Text('$_selectedCurrency '),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d*$'))
                          ],
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Cadadka waa loo baahan yahay';
                            }
                            if ((double.tryParse(value) ?? 0) <= 0) {
                              return 'Waa in ay ka weynaataa 0';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _reasonController,
                          label: 'Sababta Deynta',
                          icon: Ionicons.information_circle_outline,
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () => _selectDate(context),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Taariikhda Deynta',
                              prefixIcon: const Icon(Ionicons.calendar_outline),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(DateFormat('dd MMMM yyyy')
                                .format(_selectedDate)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: "Xusuusin (Ikhtiyaari)",
                    child: AppTextField(
                      controller: _notesController,
                      label: 'Xasuusin gaar ah...',
                      maxLines: 3,
                      isOptional: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    text: 'Kaydi Daynta',
                    icon: Ionicons.save_outline,
                    onPressed: () => _saveDebtor(availableCurrencies),
                    isLoading: _isSaving,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
