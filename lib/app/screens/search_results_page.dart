import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';

class SearchResultsPage extends StatefulWidget {
  final String searchQuery;
  final String storeId;

  const SearchResultsPage({
    super.key,
    required this.searchQuery,
    required this.storeId,
  });

  @override
  State<SearchResultsPage> createState() => _SearchResultsPageState();
}

class _SearchResultsPageState extends State<SearchResultsPage> {
  late Future<Map<String, List<dynamic>>> _searchResultsFuture;

  @override
  void initState() {
    super.initState();
    _searchResultsFuture = _performSearch();
  }

  Future<Map<String, List<dynamic>>> _performSearch() async {
    final apiService = Provider.of<ApiService>(context, listen: false);
    final query = widget.searchQuery;

    final results = await Future.wait([
      apiService.searchProducts(query),
      apiService.searchCustomers(query),
    ]);

    // Debts have no dedicated text-search endpoint yet — fetch a recent page
    // and filter client-side as a stopgap until debts-route.ts GET supports
    // ?search=, the same way customers-route.ts already does.
    List<DebtRecord> debtResults = [];
    try {
      final debtsPage = await apiService.getDebtsPageData(
        currency: 'USD',
        startDate: DateTime(2020),
        endDate: DateTime.now(),
        limit: 200,
        statusFilter: 'all',
      );
      final lowerQuery = query.toLowerCase();
      debtResults = debtsPage.debtRecords
          .where((d) => d.clientName.toLowerCase().contains(lowerQuery))
          .toList();
    } catch (e) {
      debugPrint('Debt search fallback failed: $e');
    }

    return {
      'products': results[0] as List<Product>,
      'debts': debtResults,
      'customers': results[1] as List<Customer>,
    };
  }

  @override
  Widget build(BuildContext context) {
    const mainColor = Color(0xFF0955BA);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Natiijada: "${widget.searchQuery}"',
            style: GoogleFonts.poppins(fontSize: 18),
          ),
          backgroundColor: Theme.of(context).cardColor,
          elevation: 1,
          bottom: TabBar(
            indicatorColor: mainColor,
            labelColor: mainColor,
            unselectedLabelColor: Colors.grey,
            labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            tabs: const [
              Tab(text: 'Alaabta'),
              Tab(text: 'Deymaha'),
              Tab(text: 'Macaamiisha'),
            ],
          ),
        ),
        body: FutureBuilder<Map<String, List<dynamic>>>(
          future: _searchResultsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }

            final results = snapshot.data ?? {};
            final products = results['products'] ?? [];
            final debts = results['debts'] ?? [];
            final customers = results['customers'] ?? [];

            if (products.isEmpty && debts.isEmpty && customers.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Ionicons.sad_outline,
                        size: 60, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text('Lama helin wax natiijo ah',
                        style: GoogleFonts.poppins(
                            fontSize: 18, color: Colors.grey)),
                  ],
                ),
              );
            }

            return TabBarView(
              children: [
                _buildProductsList(products.cast<Product>()),
                _buildDebtsList(debts.cast<DebtRecord>()),
                _buildCustomersList(customers.cast<Customer>()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildProductsList(List<Product> items) {
    if (items.isEmpty) return _empty();
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) => ListTile(
        leading: const Icon(Ionicons.cube_outline, color: Colors.blue),
        title: Text(items[i].name),
        subtitle: Text('Qty: ${items[i].quantity}'),
      ),
    );
  }

  Widget _buildDebtsList(List<DebtRecord> items) {
    if (items.isEmpty) return _empty();
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) => ListTile(
        leading: const Icon(Ionicons.person_outline, color: Colors.orange),
        title: Text(items[i].clientName),
        subtitle: Text('Amount: ${items[i].amountDue} ${items[i].currency}'),
      ),
    );
  }

  Widget _buildCustomersList(List<Customer> items) {
    if (items.isEmpty) return _empty();
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) => ListTile(
        leading: const Icon(Ionicons.people_outline, color: Colors.green),
        title: Text(items[i].name),
        subtitle: Text(items[i].phone),
      ),
    );
  }

  Widget _empty() => Center(
        child: Text('Lama helin wax u dhigma.',
            style: GoogleFonts.poppins(fontSize: 16, color: Colors.grey)),
      );
}
