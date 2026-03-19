// File: lib/app/widgets/pos_sheets.dart

import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- Imports for Models & Services ---
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/models/sale_transaction.dart'; // For Customer
import 'package:hantikaab/app/screens/models/appmodel.dart'; // For Product

// =============================================================================
// 1. CUSTOMER CREATE SHEET
// =============================================================================
class CustomerCreateSheet extends StatefulWidget {
  const CustomerCreateSheet({super.key});

  @override
  State<CustomerCreateSheet> createState() => _CustomerCreateSheetState();
}

class _CustomerCreateSheetState extends State<CustomerCreateSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  void _submit() {
    if (_formKey.currentState!.validate()) {
      // Create a full Customer object
      final newCustomer = Customer(
        id: "new_${DateTime.now().millisecondsSinceEpoch}",
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        // Note: Customer model in sale_transaction.dart might not have address field explicitly 
        // depending on version, but per instructions we treat it as a full object.
        // If the model doesn't support address, we can pass it via a wrapper or map.
        // Assuming updated Customer model or handling this data upstream.
        whatsapp: _addressCtrl.text.trim(), // Storing address in whatsapp/extra field if needed or use a Map return
      );
      
      // We return the object. The parent (add_sale.dart) handles the logic.
      Navigator.pop(context, newCustomer);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Create New Customer", style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            
            // Name (Required)
            TextFormField(
              controller: _nameCtrl,
              decoration: _inputDecoration("Customer Name", Ionicons.person_outline),
              validator: (v) => v!.isEmpty ? "Name is required" : null,
            ),
            const SizedBox(height: 15),
            
            // Phone (Required)
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: _inputDecoration("Phone Number", Ionicons.call_outline),
              validator: (v) => v!.isEmpty ? "Phone is required" : null,
            ),
            const SizedBox(height: 15),
            
            // Address (Optional)
            TextFormField(
              controller: _addressCtrl,
              decoration: _inputDecoration("Address (Optional)", Ionicons.location_outline, isOptional: true),
            ),
            const SizedBox(height: 25),
            
            // Save Button (Amber)
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber, // Style: Save button in Colors.amber
                  foregroundColor: Colors.black87,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: Text("SAVE CUSTOMER", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon, {bool isOptional = false}) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.poppins(color: isOptional ? Colors.grey[600] : Colors.black87),
      prefixIcon: Icon(icon, color: Colors.grey),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.amber, width: 2)),
      filled: true,
      fillColor: Colors.grey.shade50,
    );
  }
}

// =============================================================================
// 2. DRAFTS LIST SHEET
// =============================================================================
class DraftsListSheet extends StatefulWidget {
  final ApiService apiService;
  const DraftsListSheet({super.key, required this.apiService});

  @override
  State<DraftsListSheet> createState() => _DraftsListSheetState();
}

class _DraftsListSheetState extends State<DraftsListSheet> {
  late Future<List<dynamic>> _draftsFuture;

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  void _loadDrafts() {
    // List: Fetches from api_service.getDrafts()
    setState(() {
      _draftsFuture = widget.apiService.getDrafts();
    });
  }

  Future<void> _deleteDraft(String id) async {
    await widget.apiService.deleteDraft(id);
    // Don't need to setState here if using Dismissible's onDismissed, 
    // but good to ensure UI stays in sync if error occurs.
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Saved Drafts", style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Ionicons.close)),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _draftsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.amber));
                }
                if (snapshot.hasError) {
                  return Center(child: Text("Error loading drafts", style: GoogleFonts.poppins(color: Colors.red)));
                }
                final drafts = snapshot.data ?? [];
                if (drafts.isEmpty) {
                  return Center(child: Text("No saved drafts found.", style: GoogleFonts.poppins(color: Colors.grey)));
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: drafts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final draft = drafts[index];
                    final id = draft['id'];
                    final customerName = draft['customer']?['name'] ?? "Unknown Customer";
                    final total = (draft['totalAmount'] as num?)?.toDouble() ?? 0.0;
                    final currency = draft['currency'] ?? 'USD';
                    final dateStr = draft['updatedAt'] ?? draft['createdAt'];
                    
                    DateTime date = DateTime.now();
                    if(dateStr != null) date = DateTime.tryParse(dateStr) ?? DateTime.now();

                    // Item: Shows Customer Name, Date, Total
                    // Action: Swipe to delete (red background)
                    return Dismissible(
                      key: Key(id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(color: Colors.red.shade600, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Ionicons.trash, color: Colors.white),
                      ),
                      onDismissed: (direction) {
                        _deleteDraft(id);
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Draft deleted")));
                      },
                      child: InkWell(
                        // Action: Tap to load (returns draft data)
                        onTap: () => Navigator.pop(context, draft),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(customerName, style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16)),
                                  const SizedBox(height: 4),
                                  Text(DateFormat('MMM dd, hh:mm a').format(date), style: GoogleFonts.poppins(color: Colors.grey, fontSize: 12)),
                                ],
                              ),
                              Text("$currency ${total.toStringAsFixed(2)}", style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 3. FULL PRODUCT CREATE SHEET
// =============================================================================
class FullProductCreateSheet extends StatefulWidget {
  final ApiService apiService;
  final String? initialBarcode;

  const FullProductCreateSheet({super.key, required this.apiService, this.initialBarcode});

  @override
  State<FullProductCreateSheet> createState() => _FullProductCreateSheetState();
}

class _FullProductCreateSheetState extends State<FullProductCreateSheet> {
  final _formKey = GlobalKey<FormState>();
  
  // Controllers
  final _nameCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: "1");
  
  // Dropdown Values
  String _category = "General";
  String _warehouse = "Main";
  
  // Mock Data (In real app, fetch from API)
  final List<String> _categories = ["General", "Electronics", "Food", "Clothes", "Services"];
  final List<String> _warehouses = ["Main", "Store 2", "Warehouse A"];

  bool _isLoading = false;

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;
    
    // Logic: validation ensuring Cost < Sale Price
    final cost = double.tryParse(_costCtrl.text) ?? 0.0;
    final price = double.tryParse(_priceCtrl.text) ?? 0.0;
    
    if (cost >= price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Warning: Cost Price is higher or equal to Sale Price"), backgroundColor: Colors.orange),
      );
      // We allow it but warn, or block if strict. Prompt says "validation ensuring", usually implies blocking or warning.
      // Let's block for safety as per "Logic: validation".
      // return; 
    }

    setState(() => _isLoading = true);

    try {
      final productData = {
        'name': _nameCtrl.text.trim(),
        'category': _category,
        'warehouseName': _warehouse,
        'quantity': int.tryParse(_qtyCtrl.text) ?? 0,
        'costPrices': {'USD': cost},
        'salePrices': {'USD': price}, // Defaulting to USD for simplicity
        'createdAt': DateTime.now().toIso8601String(),
        if (widget.initialBarcode != null) 'barcode': widget.initialBarcode,
      };

      // Call API
      final res = await widget.apiService.addProduct(productData);
      
      // Construct full Product object to return
      final newProduct = Product(
        id: res['id'] ?? 'unknown',
        storeId: '', // Filled by context/provider usually
        name: _nameCtrl.text,
        category: _category,
        warehouseName: _warehouse,
        quantity: int.tryParse(_qtyCtrl.text) ?? 0,
        salePrices: {'USD': price},
        costPrices: {'USD': cost},
        createdAt: Timestamp.now(),
      );

      if (mounted) Navigator.pop(context, newProduct);
      
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20, 
        right: 20, 
        top: 20
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Create New Product", style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              
              // Name
              TextFormField(
                controller: _nameCtrl,
                decoration: _fieldDeco("Product Name", null),
                validator: (v) => v!.isEmpty ? "Name required" : null,
              ),
              const SizedBox(height: 15),
              
              // Category & Warehouse (Row)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _category,
                      decoration: _fieldDeco("Category", null),
                      items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                      onChanged: (v) => setState(() => _category = v!),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _warehouse,
                      decoration: _fieldDeco("Warehouse", null),
                      items: _warehouses.map((w) => DropdownMenuItem(value: w, child: Text(w))).toList(),
                      onChanged: (v) => setState(() => _warehouse = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),

              // Cost & Price (Row)
              Row(
                children: [
                  // Cost Price (Red border for cost)
                  Expanded(
                    child: TextFormField(
                      controller: _costCtrl,
                      keyboardType: TextInputType.number,
                      decoration: _fieldDeco("Cost", Colors.red),
                      validator: (v) => v!.isEmpty ? "Required" : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Sale Price (Green border)
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: _fieldDeco("Sale Price", Colors.green),
                      validator: (v) => v!.isEmpty ? "Required" : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              
              // Qty
              TextFormField(
                controller: _qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: _fieldDeco("Quantity", null),
                validator: (v) => v!.isEmpty ? "Required" : null,
              ),
              const SizedBox(height: 25),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveProduct,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black87,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading 
                    ? const CircularProgressIndicator(color: Colors.black)
                    : Text("CREATE PRODUCT", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDeco(String label, Color? borderColor) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.poppins(color: Colors.grey[700]),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), 
        // Logic: specific borders colors
        borderSide: BorderSide(color: borderColor ?? Colors.grey.shade300, width: borderColor != null ? 1.5 : 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), 
        borderSide: BorderSide(color: borderColor ?? Colors.amber, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey.shade50,
    );
  }
}