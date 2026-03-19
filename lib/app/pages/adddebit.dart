// lib/pages/adddebit.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart'; // Imports the Customer class we just added
import 'package:hantikaab/app/widgets/reusablewidgets.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/services/api_service.dart';

class DebitPage extends StatefulWidget {
  const DebitPage({super.key});

  @override
  State<DebitPage> createState() => _DebitPageState();
}

class _DebitPageState extends State<DebitPage> {
  late ApiService _apiService;
  late SettingsService _settingsService;
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _phoneController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();

  // State
  String _selectedCustomerName = '';
  String? _selectedCustomerId;

  DateTime _selectedDate = DateTime.now();
  String _selectedCurrency = 'USD';
  bool _isSaving = false;
  StoreSettings _storeSettings = StoreSettings();

  // 🔥 FIX 1: Stream variable to prevent infinite reloading loops
  late Stream<StoreSettings> _settingsStream;

  // Debt Warning State
  double _existingDebt = 0.0;
  String _existingDebtCurrency = 'USD';

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _apiService = Provider.of<ApiService>(context, listen: false);
    _settingsService = SettingsService(storeId: authProvider.storeId);

    // 🔥 FIX 1: Initialize stream ONCE here
    _settingsStream = _settingsService.settingsStream;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _whatsappController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins()),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  void _onCustomerSelected(Customer customer) {
    setState(() {
      _selectedCustomerId = customer.id;
      _selectedCustomerName = customer.name;
      _phoneController.text = customer.phone;
      if (customer.whatsapp != null) {
        _whatsappController.text = customer.whatsapp!;
      }

      // Check existing debt logic
      if (customer.totalOwed != null &&
          customer.totalOwed!.containsKey(_selectedCurrency)) {
        // Safe parsing of debt amount
        var debtVal = customer.totalOwed![_selectedCurrency];
        _existingDebt = (debtVal is num) ? debtVal.toDouble() : 0.0;
        _existingDebtCurrency = _selectedCurrency;
      } else {
        _existingDebt = 0.0;
      }
    });
  }

  Future<void> _saveDebtor(List<String> availableCurrencies) async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCustomerName.isEmpty) {
      _showSnackBar("Fadlan geli magaca macmiilka", isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _apiService.addDebt(
        clientName: _selectedCustomerName,
        clientPhone: _phoneController.text.trim(),
        clientWhatsapp: _whatsappController.text.trim().isEmpty
            ? null
            : _whatsappController.text.trim(),
        amountDue: double.tryParse(_amountController.text) ?? 0.0,
        reason: _reasonController.text.trim(),
        currency: _selectedCurrency,
        customerId: _selectedCustomerId,
      );

      _showSnackBar('Daynta si guul leh ayaa loo kaydiyay!');

      // Reset Form
      _formKey.currentState!.reset();
      _phoneController.clear();
      _whatsappController.clear();
      _amountController.clear();
      _reasonController.clear();
      _notesController.clear();
      setState(() {
        _selectedCustomerName = '';
        _selectedCustomerId = null;
        _existingDebt = 0.0;
        _selectedDate = DateTime.now();
      });
    } catch (e) {
      _showSnackBar("Khalad ayaa dhacay: ${e.toString()}", isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildDynamicChoiceChip(
      String label, bool isSelected, Function(bool) onSelected) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: onSelected,
      labelStyle: GoogleFonts.poppins(
        color: Colors.black87,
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
      appBar: AppBar(title: const Text('Ku Dar Dayn Cusub')),
      body: StreamBuilder<StoreSettings>(
        stream: _settingsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const _DebitSkeleton();
          }

          if (snapshot.hasData) {
            _storeSettings = snapshot.data!;
            // Set currency only if not already set to valid one
            if (!_storeSettings.currencies.contains(_selectedCurrency)) {
              if (_storeSettings.currencies.isNotEmpty) {
                // Use post frame callback to avoid build conflicts
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted)
                    setState(() =>
                        _selectedCurrency = _storeSettings.currencies.first);
                });
              }
            }
          }

          final availableCurrencies = _storeSettings.currencies.isNotEmpty
              ? _storeSettings.currencies
              : ['USD'];

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // --- SECTION 1: CUSTOMER ---
                  SectionCard(
                    title: "Faahfaahinta Macmiilka",
                    child: Column(
                      children: [
                        // 🔥 FIX 2: Smart Search using standard widgets (No AppTextField errors)
                        LayoutBuilder(builder: (context, constraints) {
                          return Autocomplete<Customer>(
                            optionsBuilder:
                                (TextEditingValue textEditingValue) async {
                              if (textEditingValue.text.length < 2) {
                                return const Iterable<Customer>.empty();
                              }
                              try {
                                return await _apiService
                                    .searchCustomers(textEditingValue.text);
                              } catch (e) {
                                return const Iterable<Customer>.empty();
                              }
                            },
                            displayStringForOption: (Customer option) =>
                                option.name,
                            onSelected: _onCustomerSelected,

                            // 🔥 THE FIX: Using standard TextFormField to avoid "focusNode not defined"
                            fieldViewBuilder: (context, textController,
                                focusNode, onFieldSubmitted) {
                              return TextFormField(
                                controller: textController,
                                focusNode: focusNode,
                                decoration: InputDecoration(
                                  labelText: 'Magaca Macmiilka (Raadi...)',
                                  prefixIcon:
                                      const Icon(Ionicons.search_outline),
                                  filled: true,
                                  fillColor: Theme.of(context)
                                      .scaffoldBackgroundColor
                                      .withOpacity(0.5),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide:
                                        BorderSide(color: Colors.grey.shade300),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide:
                                        BorderSide(color: Colors.grey.shade300),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                        color: Theme.of(context).primaryColor,
                                        width: 2.0),
                                  ),
                                ),
                                onChanged: (val) {
                                  _selectedCustomerName = val;
                                  // Reset ID if user types a new name manually
                                  if (_selectedCustomerId != null) {
                                    setState(() {
                                      _selectedCustomerId = null;
                                      _existingDebt = 0.0;
                                    });
                                  }
                                },
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'Magaca waa loo baahan yahay'
                                    : null,
                              );
                            },
                            optionsViewBuilder: (context, onSelected, options) {
                              return Align(
                                alignment: Alignment.topLeft,
                                child: Material(
                                  elevation: 4.0,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    width: constraints.maxWidth,
                                    constraints:
                                        const BoxConstraints(maxHeight: 200),
                                    decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: ListView.builder(
                                      padding: EdgeInsets.zero,
                                      shrinkWrap: true,
                                      itemCount: options.length,
                                      itemBuilder:
                                          (BuildContext context, int index) {
                                        final Customer option =
                                            options.elementAt(index);
                                        return ListTile(
                                          leading: const CircleAvatar(
                                            backgroundColor: Colors.blueAccent,
                                            radius: 16,
                                            child: Icon(Ionicons.person,
                                                color: Colors.white, size: 16),
                                          ),
                                          title: Text(option.name,
                                              style: GoogleFonts.poppins(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600)),
                                          subtitle: Text(option.phone,
                                              style: GoogleFonts.poppins(
                                                  fontSize: 12)),
                                          onTap: () => onSelected(option),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        }),

                        // Debt Warning Box
                        if (_existingDebt > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Row(
                              children: [
                                const Icon(Ionicons.alert_circle,
                                    color: Colors.red),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "DIGNIIN: Macmiilkan horey waxa loogu lahaa $_existingDebtCurrency $_existingDebt",
                                    style: GoogleFonts.poppins(
                                        color: Colors.red.shade800,
                                        fontWeight: FontWeight.w500,
                                        fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _phoneController,
                          label: 'Lambarka Taleefoonka',
                          icon: Ionicons.call_outline,
                          keyboardType: TextInputType.phone,
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Taleefanka waa loo baahan yahay'
                              : null,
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

                  // --- SECTION 2: DEBT DETAILS ---
                  SectionCard(
                    title: "Faahfaahinta Deynta",
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Text("Lacagta",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, fontWeight: FontWeight.w500)),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: availableCurrencies
                              .map((c) => _buildDynamicChoiceChip(
                                      c, _selectedCurrency == c, (selected) {
                                    if (selected)
                                      setState(() => _selectedCurrency = c);
                                  }))
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          controller: _amountController,
                          label: 'Cadadka Deynta',
                          prefix: Text(
                              '${_selectedCurrency == 'USD' ? '\$' : _selectedCurrency} '),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d*$'))
                          ],
                          validator: (value) {
                            if (value == null || value.isEmpty)
                              return 'Cadadka waa loo baahan yahay';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _reasonController,
                          label: 'Sababta Deynta',
                          icon: Ionicons.information_circle_outline,
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Sababta waa loo baahan yahay'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () => _selectDate(context),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Taariikhda Deynta',
                              prefixIcon: const Icon(Ionicons.calendar_outline),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(DateFormat('dd MMMM yyyy')
                                .format(_selectedDate)),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // --- SECTION 3: NOTES ---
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

class _DebitSkeleton extends StatelessWidget {
  const _DebitSkeleton();
  Widget _box({required double height, double? width}) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
          color: Colors.grey.shade200, borderRadius: BorderRadius.circular(12)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          _box(height: 200),
          const SizedBox(height: 16),
          _box(height: 300),
          const SizedBox(height: 16),
          _box(height: 50, width: double.infinity),
        ],
      ),
    );
  }
}
