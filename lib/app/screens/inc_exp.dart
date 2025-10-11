// lib/app/screens/inc_exp.dart

import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/helpers/localization_helper.dart';
import 'package:hantikaab/main.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/pages/add_income.dart';
import 'package:hantikaab/app/pages/add_expen.dart';

// A simple utility extension for capitalizing strings
extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return "";
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}

// --- DATA MODELS ---

/// Represents a single financial transaction, either income or expense.
class FinancialTransaction {
  final String id;
  final String type; // 'income' or 'expense'
  final String description;
  final double amount;
  final String currency;
  final String category;
  final Timestamp createdAt;

  FinancialTransaction({
    required this.id,
    required this.type,
    required this.description,
    required this.amount,
    required this.currency,
    required this.category,
    required this.createdAt,
  });

  factory FinancialTransaction.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return FinancialTransaction(
      id: doc.id,
      type: doc.reference.parent.id == 'incomes' ? 'income' : 'expense',
      description: data['description'] ?? 'N/A',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      currency: data['currency'] ?? 'USD',
      category: data['category'] ?? 'Uncategorized',
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

// --- FIREBASE SERVICE ---

/// Handles all Firestore database operations for financial data.
class FinancialService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  FinancialService({required this.storeId});

  Future<double> _getTotals(
      String collection, DateTime start, DateTime end, String currency) async {
    if (storeId.isEmpty) return 0.0;
    final snapshot = await _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .get();

    double total = 0.0;
    for (var doc in snapshot.docs) {
      total += (doc.data()['amount'] as num?)?.toDouble() ?? 0.0;
    }
    return total;
  }

  Future<double> getTotalIncome(
          DateTime start, DateTime end, String currency) =>
      _getTotals('incomes', start, end, currency);

  Future<double> getTotalExpenses(
          DateTime start, DateTime end, String currency) =>
      _getTotals('expenses', start, end, currency);

  Future<Map<String, double>> getTotalsByCategory(
      String collection, DateTime start, DateTime end, String currency) async {
    if (storeId.isEmpty) return {};
    final snapshot = await _firestore
        .collection(collection)
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .get();

    Map<String, double> categoryTotals = {};
    for (var doc in snapshot.docs) {
      final data = doc.data();
      final category = data['category'] ?? 'Uncategorized';
      final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
      categoryTotals.update(category, (value) => value + amount,
          ifAbsent: () => amount);
    }
    return categoryTotals;
  }

  Stream<List<FinancialTransaction>> getRecentTransactions(String currency) {
    if (storeId.isEmpty) return Stream.value([]);

    final incomeStream = _firestore
        .collection('incomes')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots();

    final expenseStream = _firestore
        .collection('expenses')
        .where('storeId', isEqualTo: storeId)
        .where('currency', isEqualTo: currency)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots();

    late StreamController<List<FinancialTransaction>> controller;
    StreamSubscription? incomeSubscription;
    StreamSubscription? expenseSubscription;

    List<FinancialTransaction> latestIncomes = [];
    List<FinancialTransaction> latestExpenses = [];

    void updateAndSort() {
      final allTransactions = [...latestIncomes, ...latestExpenses];
      allTransactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!controller.isClosed) {
        controller.add(allTransactions.take(10).toList());
      }
    }

    controller = StreamController<List<FinancialTransaction>>(
      onListen: () {
        incomeSubscription = incomeStream.listen((snapshot) {
          latestIncomes = snapshot.docs
              .map((doc) => FinancialTransaction.fromFirestore(doc))
              .toList();
          updateAndSort();
        });

        expenseSubscription = expenseStream.listen((snapshot) {
          latestExpenses = snapshot.docs
              .map((doc) => FinancialTransaction.fromFirestore(doc))
              .toList();
          updateAndSort();
        });
      },
      onPause: () {
        incomeSubscription?.pause();
        expenseSubscription?.pause();
      },
      onResume: () {
        incomeSubscription?.resume();
        expenseSubscription?.resume();
      },
      onCancel: () {
        incomeSubscription?.cancel();
        expenseSubscription?.cancel();
      },
    );

    return controller.stream;
  }
}

// --- MAIN SCREEN WIDGET ---
class IncomeExpensesScreen extends StatefulWidget {
  const IncomeExpensesScreen({super.key});

  @override
  State<IncomeExpensesScreen> createState() => _IncomeExpensesScreenState();
}

class _IncomeExpensesScreenState extends State<IncomeExpensesScreen> {
  late FinancialService _financialService;
  String _selectedDateFilterKey = "this_month";
  bool _isUsdSelected = true;
  bool _isInit = true;

  late DateTime _startDate;
  late DateTime _endDate;

  late Future<List<double>> _summaryFuture;
  late Future<Map<String, double>> _incomeCategoryFuture;
  late Future<Map<String, double>> _expenseCategoryFuture;
  late Stream<List<FinancialTransaction>> _recentTransactionsStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInit) {
      final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
      final storeId = authProvider.storeId ?? '';
      _financialService = FinancialService(storeId: storeId);
      _updateDateRangeAndFetchData();
      _isInit = false;
    }
  }

  void _updateDateRangeAndFetchData() {
    final now = DateTime.now();
    switch (_selectedDateFilterKey) {
      case "today":
        _startDate = DateTime(now.year, now.month, now.day);
        _endDate = DateTime(now.year, now.month, now.day, 23, 59, 59);
        break;
      case "this_week":
        _startDate = now.subtract(Duration(days: now.weekday - 1));
        _endDate = _startDate
            .add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
        break;
      case "this_year":
        _startDate = DateTime(now.year, 1, 1);
        _endDate = DateTime(now.year, 12, 31, 23, 59, 59);
        break;
      case "this_month":
      default:
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    }
    _fetchData();
  }

  void _fetchData() {
    final currency = _isUsdSelected ? 'USD' : 'SLSH';
    setState(() {
      _summaryFuture = Future.wait([
        _financialService.getTotalIncome(_startDate, _endDate, currency),
        _financialService.getTotalExpenses(_startDate, _endDate, currency),
      ]);
      _incomeCategoryFuture = _financialService.getTotalsByCategory(
          'incomes', _startDate, _endDate, currency);
      _expenseCategoryFuture = _financialService.getTotalsByCategory(
          'expenses', _startDate, _endDate, currency);
      _recentTransactionsStream =
          _financialService.getRecentTransactions(currency);
    });
  }

  String _formatNumber(double amount) {
    final format = NumberFormat.currency(
        locale: 'en_US',
        symbol: _isUsdSelected ? '\$ ' : 'SLSH ',
        decimalDigits: 2);
    return format.format(amount);
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
        _selectedDateFilterKey = "custom";
        _fetchData();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final headerColor =
        isDarkMode ? const Color(0xFF1A202C) : const Color(0xFF0b65dd);
    final scaffoldColor =
        isDarkMode ? const Color(0xFF121212) : const Color(0xFFF7F8FC);

    final locale = Provider.of<LocaleProvider>(context).locale;
    final localizationHelper = LocalizationHelper(locale.languageCode);

    return Scaffold(
      backgroundColor: scaffoldColor,
      body: Column(
        children: [
          _CustomHeader(
            localizationHelper: localizationHelper,
            headerColor: headerColor,
            isUsdSelected: _isUsdSelected,
            onCurrencyToggle: (isUsd) {
              setState(() {
                _isUsdSelected = isUsd;
                _fetchData();
              });
            },
            onAddIncome: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const IncomePage()))
                .then((_) => _fetchData()),
            onAddExpense: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ExpensePage()))
                .then((_) => _fetchData()),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                _FilterChips(
                  localizationHelper: localizationHelper,
                  selectedFilterKey: _selectedDateFilterKey,
                  onSelect: (filterKey) {
                    if (filterKey == "custom") {
                      _selectDateRange();
                    } else {
                      setState(() {
                        _selectedDateFilterKey = filterKey;
                        _updateDateRangeAndFetchData();
                      });
                    }
                  },
                  customDateRange: _selectedDateFilterKey == "custom"
                      ? DateTimeRange(start: _startDate, end: _endDate)
                      : null,
                ),
                const SizedBox(height: 20),
                _SummaryCard(
                  localizationHelper: localizationHelper,
                  summaryFuture: _summaryFuture,
                  formatNumber: _formatNumber,
                ),
                const SizedBox(height: 20),
                _CategoryPieChartCard(
                  localizationHelper: localizationHelper,
                  incomeCategoryFuture: _incomeCategoryFuture,
                  expenseCategoryFuture: _expenseCategoryFuture,
                ),
                const SizedBox(height: 20),
                _SectionHeader(
                    title: localizationHelper.translate('recent_transactions')),
                const SizedBox(height: 10),
                _RecentTransactionsList(
                  localizationHelper: localizationHelper,
                  stream: _recentTransactionsStream,
                  formatNumber: _formatNumber,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --- REUSABLE WIDGETS ---

class _CustomHeader extends StatelessWidget {
  final LocalizationHelper localizationHelper;
  final Color headerColor;
  final bool isUsdSelected;
  final ValueChanged<bool> onCurrencyToggle;
  final VoidCallback onAddIncome;
  final VoidCallback onAddExpense;

  const _CustomHeader({
    required this.localizationHelper,
    required this.headerColor,
    required this.isUsdSelected,
    required this.onCurrencyToggle,
    required this.onAddIncome,
    required this.onAddExpense,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 10,
        left: 16,
        right: 16,
        bottom: 16,
      ),
      decoration: BoxDecoration(
        color: headerColor,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(
                  localizationHelper.translate('income_expenses_overview'),
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              CupertinoSlidingSegmentedControl<bool>(
                groupValue: isUsdSelected,
                backgroundColor: Colors.white.withOpacity(0.2),
                thumbColor: Colors.white,
                onValueChanged: (value) {
                  if (value != null) onCurrencyToggle(value);
                },
                children: {
                  true: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text("USD",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color: isUsdSelected ? headerColor : Colors.white)),
                  ),
                  false: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text("SLSH",
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color:
                                !isUsdSelected ? headerColor : Colors.white)),
                  ),
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onAddIncome,
                  icon: const Icon(Ionicons.add_circle_outline,
                      color: Colors.white),
                  label: Text(localizationHelper.translate('add_income_button'),
                      style: GoogleFonts.poppins(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade500,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onAddExpense,
                  icon: const Icon(Ionicons.remove_circle_outline,
                      color: Colors.white),
                  label: Text(
                      localizationHelper.translate('add_expense_button'),
                      style: GoogleFonts.poppins(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade500,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  final LocalizationHelper localizationHelper;
  final String selectedFilterKey;
  final ValueChanged<String> onSelect;
  final DateTimeRange? customDateRange;

  const _FilterChips(
      {required this.localizationHelper,
      required this.selectedFilterKey,
      required this.onSelect,
      this.customDateRange});

  @override
  Widget build(BuildContext context) {
    final filters = {
      "today": "Today",
      "this_week": "This Week",
      "this_month": "This Month",
      "this_year": "This Year",
      "custom": "Custom"
    };

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: filters.entries.map((entry) {
          final filterKey = entry.key;
          final isSelected = selectedFilterKey == filterKey;

          String label = localizationHelper.translate(filterKey);
          if (filterKey == "custom" && customDateRange != null) {
            label =
                "${DateFormat('dd/MM').format(customDateRange!.start)} - ${DateFormat('dd/MM/yy').format(customDateRange!.end)}";
          }

          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              label: Text(label),
              selected: isSelected,
              onSelected: (selected) => onSelect(filterKey),
              labelStyle: GoogleFonts.poppins(
                color: isSelected
                    ? Colors.white
                    : Theme.of(context).textTheme.bodyLarge?.color,
                fontWeight: FontWeight.w600,
              ),
              selectedColor: Theme.of(context).primaryColor,
              backgroundColor: Theme.of(context).cardColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              side: BorderSide(color: Colors.grey.shade300),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final LocalizationHelper localizationHelper;
  final Future<List<double>> summaryFuture;
  final String Function(double) formatNumber;

  const _SummaryCard({
    required this.localizationHelper,
    required this.summaryFuture,
    required this.formatNumber,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: FutureBuilder<List<double>>(
          future: summaryFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) {
              return Center(
                  child: Text(localizationHelper.translate('error_occurred'),
                      style: GoogleFonts.poppins()));
            }

            final totalIncome = snapshot.data?[0] ?? 0.0;
            final totalExpenses = snapshot.data?[1] ?? 0.0;
            final netProfit = totalIncome - totalExpenses;

            return Column(
              children: [
                _SummaryRow(
                  icon: Ionicons.arrow_up_circle,
                  color: Colors.green,
                  title: localizationHelper.translate('income'),
                  amount: formatNumber(totalIncome),
                ),
                const Divider(height: 24),
                _SummaryRow(
                  icon: Ionicons.arrow_down_circle,
                  color: Colors.red,
                  title: localizationHelper.translate('expense'),
                  amount: formatNumber(totalExpenses),
                ),
                const Divider(height: 24),
                _SummaryRow(
                  icon: netProfit >= 0 ? Ionicons.wallet : Ionicons.warning,
                  color: netProfit >= 0
                      ? Theme.of(context).primaryColor
                      : Colors.orange,
                  title: localizationHelper.translate('profit'),
                  amount: formatNumber(netProfit),
                  isBold: true,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String amount;
  final bool isBold;

  const _SummaryRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.amount,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(width: 12),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
        const Spacer(),
        Text(
          amount,
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CategoryPieChartCard extends StatefulWidget {
  final LocalizationHelper localizationHelper;
  final Future<Map<String, double>> incomeCategoryFuture;
  final Future<Map<String, double>> expenseCategoryFuture;

  const _CategoryPieChartCard({
    required this.localizationHelper,
    required this.incomeCategoryFuture,
    required this.expenseCategoryFuture,
  });

  @override
  State<_CategoryPieChartCard> createState() => _CategoryPieChartCardState();
}

class _CategoryPieChartCardState extends State<_CategoryPieChartCard> {
  int _selectedSegment = 0; // 0 for Income, 1 for Expenses

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            CupertinoSlidingSegmentedControl<int>(
              groupValue: _selectedSegment,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              thumbColor: _selectedSegment == 0
                  ? Colors.green.shade400
                  : Colors.red.shade400,
              onValueChanged: (value) =>
                  setState(() => _selectedSegment = value ?? 0),
              children: {
                0: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(widget.localizationHelper.translate('income'),
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color:
                                _selectedSegment == 0 ? Colors.white : null))),
                1: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(widget.localizationHelper.translate('expense'),
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color:
                                _selectedSegment == 1 ? Colors.white : null))),
              },
            ),
            const SizedBox(height: 20),
            FutureBuilder<Map<String, double>>(
              future: _selectedSegment == 0
                  ? widget.incomeCategoryFuture
                  : widget.expenseCategoryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                      height: 180,
                      child: Center(child: CircularProgressIndicator()));
                }
                if (snapshot.hasError ||
                    !snapshot.hasData ||
                    snapshot.data!.isEmpty) {
                  return SizedBox(
                    height: 180,
                    child: Center(
                      child: Text(
                        widget.localizationHelper
                            .translate('no_data_for_period'),
                        style: GoogleFonts.poppins(color: Colors.grey),
                      ),
                    ),
                  );
                }

                final data = snapshot.data!;
                final totalValue =
                    data.values.fold(0.0, (sum, item) => sum + item);
                final baseColor =
                    _selectedSegment == 0 ? Colors.green : Colors.red;
                final colors = List.generate(
                    data.length,
                    (index) => HSLColor.fromColor(baseColor)
                        .withLightness(0.4 + (index * 0.05))
                        .toColor());

                return SizedBox(
                  height: 180,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 35,
                            sections: data.entries.map((entry) {
                              final i = data.keys.toList().indexOf(entry.key);
                              return PieChartSectionData(
                                color: colors[i],
                                value: entry.value,
                                title:
                                    '${(entry.value / totalValue * 100).toStringAsFixed(0)}%',
                                radius: 45,
                                titleStyle: GoogleFonts.poppins(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    fontSize: 12),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: ListView(
                          children: data.entries.map((entry) {
                            final i = data.keys.toList().indexOf(entry.key);
                            return _Indicator(
                              color: colors[i],
                              text: entry.key,
                              isSquare: false,
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).textTheme.bodyLarge?.color,
      ),
    );
  }
}

class _RecentTransactionsList extends StatelessWidget {
  final LocalizationHelper localizationHelper;
  final Stream<List<FinancialTransaction>> stream;
  final String Function(double) formatNumber;

  const _RecentTransactionsList(
      {required this.localizationHelper,
      required this.stream,
      required this.formatNumber});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FinancialTransaction>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
              child: Text(
                  "${localizationHelper.translate('error')}: ${snapshot.error}",
                  style: GoogleFonts.poppins()));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40.0),
              child: Text(
                  localizationHelper.translate('no_recent_transactions'),
                  style: GoogleFonts.poppins(color: Colors.grey)),
            ),
          );
        }

        final transactions = snapshot.data!;
        return ListView.separated(
          itemCount: transactions.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final tx = transactions[index];
            final isIncome = tx.type == 'income';
            final color = isIncome ? Colors.green : Colors.red;
            final icon = isIncome
                ? Ionicons.arrow_up_outline
                : Ionicons.arrow_down_outline;

            return ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              leading: CircleAvatar(
                backgroundColor: color.withOpacity(0.1),
                child: Icon(icon, color: color, size: 20),
              ),
              title: Text(
                tx.description.capitalize(),
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                "${tx.category.capitalize()} • ${DateFormat.yMMMd().format(tx.createdAt.toDate())}",
                style: GoogleFonts.poppins(color: Colors.grey.shade600),
              ),
              trailing: Text(
                formatNumber(tx.amount),
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: color,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Indicator extends StatelessWidget {
  final Color color;
  final String text;
  final bool isSquare;

  const _Indicator({
    required this.color,
    required this.text,
    this.isSquare = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: <Widget>[
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: isSquare ? BoxShape.rectangle : BoxShape.circle,
              color: color,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text.capitalize(),
              style: GoogleFonts.poppins(
                  fontSize: 14, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          )
        ],
      ),
    );
  }
}
