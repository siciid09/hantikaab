import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';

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
  late Future<Map<String, List<DocumentSnapshot>>> _searchResultsFuture;

  @override
  void initState() {
    super.initState();
    _searchResultsFuture = _performSearch();
  }

  // MODIFICATION: Implement your actual search logic here.
  // This is a placeholder. You need to query your collections.
  Future<Map<String, List<DocumentSnapshot>>> _performSearch() async {
    // This is a simplified example. A real implementation might use a more
    // robust search solution like Algolia or perform multiple queries.
    final firestore = FirebaseFirestore.instance;
    final query = widget.searchQuery.toLowerCase();

    // Example: Search products by name (case-insensitive)
    final productsQuery = firestore
        .collection('stores')
        .doc(widget.storeId)
        .collection('products')
        .where('searchableName', isGreaterThanOrEqualTo: query)
        .where('searchableName', isLessThanOrEqualTo: '$query\uf8ff')
        .limit(15)
        .get();

    // Example: Search debts/customers by name
    final debtsQuery = firestore
        .collection('stores')
        .doc(widget.storeId)
        .collection('debts')
        .where('customerNameLower', isGreaterThanOrEqualTo: query)
        .where('customerNameLower', isLessThanOrEqualTo: '$query\uf8ff')
        .limit(15)
        .get();

    // Example: Search sales/incomes by a description or item name
    final salesQuery = firestore
        .collection('stores')
        .doc(widget.storeId)
        .collection('incomes')
        .where('searchableDesc', isGreaterThanOrEqualTo: query)
        .where('searchableDesc', isLessThanOrEqualTo: '$query\uf8ff')
        .limit(15)
        .get();

    final results = await Future.wait([productsQuery, debtsQuery, salesQuery]);

    return {
      'products': (results[0] as QuerySnapshot).docs,
      'debts': (results[1] as QuerySnapshot).docs,
      'sales': (results[2] as QuerySnapshot).docs,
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
              Tab(text: 'Iibka'),
            ],
          ),
        ),
        body: FutureBuilder<Map<String, List<DocumentSnapshot>>>(
          future: _searchResultsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }

            if (!snapshot.hasData ||
                (snapshot.data!['products']!.isEmpty &&
                    snapshot.data!['debts']!.isEmpty &&
                    snapshot.data!['sales']!.isEmpty)) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Ionicons.sad_outline,
                        size: 60, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text(
                      'Lama helin wax natiijo ah',
                      style:
                          GoogleFonts.poppins(fontSize: 18, color: Colors.grey),
                    ),
                  ],
                ),
              );
            }

            final results = snapshot.data!;
            return TabBarView(
              children: [
                _buildResultsList(results['products']!, 'product'),
                _buildResultsList(results['debts']!, 'debt'),
                _buildResultsList(results['sales']!, 'sale'),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildResultsList(List<DocumentSnapshot> docs, String type) {
    if (docs.isEmpty) {
      return Center(
        child: Text(
          'Lama helin wax u dhigma.',
          style: GoogleFonts.poppins(fontSize: 16, color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      itemCount: docs.length,
      itemBuilder: (context, index) {
        final doc = docs[index];
        // You must cast doc.data() to Map<String, dynamic> to access fields
        final data = doc.data() as Map<String, dynamic>? ?? {};

        switch (type) {
          case 'product':
            return ListTile(
              leading: const Icon(Ionicons.cube_outline, color: Colors.blue),
              title: Text(data['name'] ?? 'No Name'),
              subtitle: Text('Qty: ${data['quantity'] ?? 0}'),
            );
          case 'debt':
            return ListTile(
              leading:
                  const Icon(Ionicons.person_outline, color: Colors.orange),
              title: Text(data['customerName'] ?? 'No Name'),
              subtitle: Text('Amount: ${data['amount'] ?? 0}'),
            );
          case 'sale':
            return ListTile(
              leading:
                  const Icon(Ionicons.receipt_outline, color: Colors.green),
              title: Text(data['description'] ?? 'No Description'),
              subtitle: Text('Amount: ${data['amount'] ?? 0}'),
            );
          default:
            return const SizedBox.shrink();
        }
      },
    );
  }
} // TODO Implement this library.
