// lib/app/screens/debtscr.dart (Refactored)
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/pages/adddebit.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:hantikaab/app/utils/extensions.dart';

// Import the new service and data models
import 'package:hantikaab/app/services/debt_service.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';

// --- Main Debits Screen Widget ---
class DebitsScreen extends StatefulWidget {
  const DebitsScreen({super.key});

  @override
  State<DebitsScreen> createState() => _DebitsScreenState();
}

class _DebitsScreenState extends State<DebitsScreen>
    with SingleTickerProviderStateMixin {
  String _selectedDateFilter = "Bishan";
  String _selectedSortBy = "date";
  bool _sortDescending = true;
  String _selectedStatusFilter = "unpaid";
  String _searchQuery = "";

  bool _isUsdSelected = true;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late DebtService _debtService; // Use the new service

  late Future<double> _totalUnpaidDebtsFuture;
  late Future<double> _totalPaidDebtsFuture;
  late Future<List<TopCreditor>> _topCreditorsFuture;
  late Future<Map<DateTime, double>> _monthlyDebtTrendFuture;

  final TextEditingController _searchController = TextEditingController();

  List<DebtRecord> _debtRecords = [];
  DocumentSnapshot? _lastDocument;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  final int _limit = 10;

  DateTime _startDate = DateTime.now()
      .copyWith(day: 1, hour: 0, minute: 0, second: 0, millisecond: 0);
  DateTime _endDate = DateTime.now()
      .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);

  String _formatNumber(double amount) {
    final formatPattern = _isUsdSelected ? '#,##0.00' : '#,##0';
    final formatter = NumberFormat(formatPattern, 'en_US');
    return formatter.format(amount);
  }

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );
    _animationController.forward();

    _searchController.addListener(() {
      if (_searchQuery != _searchController.text) {
        setState(() {
          _searchQuery = _searchController.text;
        });
        _fetchInitialDebts();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final storeId = authProvider.storeId ?? '';
    _debtService = DebtService(storeId: storeId); // Initialize the service
    _setInitialDateFilter();
    _initializeDataStreams();
  }

  Future<void> _handleRefresh() async {
    _fetchSummaryData();
    await _fetchInitialDebts();
  }

  void _setInitialDateFilter() {
    _startDate = DateTime.now()
        .copyWith(day: 1, hour: 0, minute: 0, second: 0, millisecond: 0);
    _endDate = DateTime.now()
        .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
  }

  void _initializeDataStreams() {
    _fetchSummaryData();
    _fetchInitialDebts();
  }

  void _fetchSummaryData() {
    final currency = _isUsdSelected ? 'USD' : 'SLSH';
    setState(() {
      _totalUnpaidDebtsFuture = _debtService
          .getTotalUnpaidDebts(_startDate, _endDate, currency: currency);
      _totalPaidDebtsFuture = _debtService
          .getTotalPaidDebts(_startDate, _endDate, currency: currency);
      _monthlyDebtTrendFuture = _debtService
          .getMonthlyDebtTrend(_startDate, _endDate, currency: currency);
      _topCreditorsFuture = _debtService.getTopCreditors(currency: currency);
    });
  }

  Future<void> _fetchInitialDebts() async {
    setState(() {
      _isLoading = true;
      _hasMore = true;
      _debtRecords = [];
      _lastDocument = null;
    });

    final currency = _isUsdSelected ? 'USD' : 'SLSH';
    final result = await _debtService.getDebtRecords(
      // Use the service
      currency: currency,
      sortBy: _selectedSortBy,
      descending: _sortDescending,
      statusFilter: _selectedStatusFilter,
      searchQuery: _searchQuery,
      startDate: _startDate,
      endDate: _endDate,
      limit: _limit,
    );

    if (mounted) {
      setState(() {
        _debtRecords = result['records'];
        _lastDocument = result['lastDoc'];
        _isLoading = false;
        if (result['records'].length < _limit) {
          _hasMore = false;
        }
      });
    }
  }

  Future<void> _loadMoreDebts() async {
    if (!_hasMore || _isLoadingMore) return;

    setState(() {
      _isLoadingMore = true;
    });

    final currency = _isUsdSelected ? 'USD' : 'SLSH';
    final result = await _debtService.getDebtRecords(
      // Use the service
      currency: currency,
      sortBy: _selectedSortBy,
      descending: _sortDescending,
      statusFilter: _selectedStatusFilter,
      searchQuery: _searchQuery,
      startDate: _startDate,
      endDate: _endDate,
      limit: _limit,
      startAfter: _lastDocument,
    );

    if (mounted) {
      setState(() {
        _debtRecords.addAll(result['records']);
        _lastDocument = result['lastDoc'];
        _isLoadingMore = false;
        if (result['records'].length < _limit) {
          _hasMore = false;
        }
      });
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: ColorScheme.light(
              primary: Theme.of(context).primaryColor,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted =
          "${DateFormat('dd/MM').format(picked.start)} - ${DateFormat('dd/MM/yy').format(picked.end)}";
      setState(() {
        _selectedDateFilter = formatted;
        _startDate = picked.start
            .copyWith(hour: 0, minute: 0, second: 0, millisecond: 0);
        _endDate = picked.end
            .copyWith(hour: 23, minute: 59, second: 59, millisecond: 999);
        _fetchSummaryData();
        _fetchInitialDebts();
      });
    }
  }

  void _showDeleteDebtPopup() {
    // This method can be implemented as needed
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryBlue = const Color(0xFF0b65dd);
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final headerColor = isDarkMode ? const Color(0xFF121212) : primaryBlue;

    return Scaffold(
      backgroundColor:
          isDarkMode ? const Color(0xFF0A0A0A) : const Color(0xFFF7F8FC),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: RefreshIndicator(
          onRefresh: _handleRefresh,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              // Header section
              Container(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                decoration: BoxDecoration(
                  color: headerColor,
                  borderRadius: const BorderRadius.only(
                    bottomRight: Radius.circular(30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Boga Daymaha",
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: "Baadh magac ama taleefon...",
                              hintStyle:
                                  GoogleFonts.poppins(color: Colors.white70),
                              prefixIcon: const Icon(Ionicons.search,
                                  color: Colors.white70),
                              filled: true,
                              fillColor: Colors.white.withOpacity(0.2),
                              contentPadding: const EdgeInsets.symmetric(
                                  vertical: 0, horizontal: 20),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(30),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            style: GoogleFonts.poppins(color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 10),
                        CupertinoSlidingSegmentedControl<bool>(
                          groupValue: _isUsdSelected,
                          backgroundColor: Colors.white24,
                          thumbColor: Colors.white,
                          onValueChanged: (value) {
                            if (value != null) {
                              setState(() {
                                _isUsdSelected = value;
                                _fetchSummaryData();
                                _fetchInitialDebts();
                              });
                            }
                          },
                          children: {
                            true: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Text("USD",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      color: _isUsdSelected
                                          ? Colors.black
                                          : Colors.white)),
                            ),
                            false: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Text("SLSH",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      color: !_isUsdSelected
                                          ? Colors.black
                                          : Colors.white)),
                            ),
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Page content
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FilterBar(
                      selectedFilter: _selectedDateFilter,
                      onSelect: (filter) {
                        if (filter == "Custom") {
                          _selectDateRange(context);
                        } else {
                          setState(() {
                            _selectedDateFilter = filter;
                            final now = DateTime.now();
                            if (filter == "Maanta") {
                              _startDate = now.copyWith(
                                  hour: 0,
                                  minute: 0,
                                  second: 0,
                                  millisecond: 0);
                              _endDate = now.copyWith(
                                  hour: 23,
                                  minute: 59,
                                  second: 59,
                                  millisecond: 999);
                            } else if (filter == "Shalay") {
                              _startDate = now
                                  .subtract(const Duration(days: 1))
                                  .copyWith(
                                      hour: 0,
                                      minute: 0,
                                      second: 0,
                                      millisecond: 0);
                              _endDate = now
                                  .subtract(const Duration(days: 1))
                                  .copyWith(
                                      hour: 23,
                                      minute: 59,
                                      second: 59,
                                      millisecond: 999);
                            } else if (filter == "Toddobaadkan") {
                              _startDate = now
                                  .subtract(Duration(days: now.weekday - 1))
                                  .copyWith(
                                      hour: 0,
                                      minute: 0,
                                      second: 0,
                                      millisecond: 0);
                              _endDate = now.copyWith(
                                  hour: 23,
                                  minute: 59,
                                  second: 59,
                                  millisecond: 999);
                            } else if (filter == "Bishan") {
                              _startDate = now.copyWith(
                                  day: 1,
                                  hour: 0,
                                  minute: 0,
                                  second: 0,
                                  millisecond: 0);
                              _endDate = now.copyWith(
                                  hour: 23,
                                  minute: 59,
                                  second: 59,
                                  millisecond: 999);
                            } else if (filter == "Sanadkan") {
                              _startDate = now.copyWith(
                                  month: 1,
                                  day: 1,
                                  hour: 0,
                                  minute: 0,
                                  second: 0,
                                  millisecond: 0);
                              _endDate = now.copyWith(
                                  hour: 23,
                                  minute: 59,
                                  second: 59,
                                  millisecond: 999);
                            }
                            _fetchSummaryData();
                            _fetchInitialDebts();
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    _SectionHeader(title: "Xaalada Deymaha"),
                    const SizedBox(height: 16),
                    FutureBuilder<List<double>>(
                      future: Future.wait(
                          [_totalUnpaidDebtsFuture, _totalPaidDebtsFuture]),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                              child: CircularProgressIndicator());
                        } else if (snapshot.hasError) {
                          return Center(
                              child: Text('Error: ${snapshot.error}'));
                        } else if (snapshot.hasData) {
                          final totalUnpaid = snapshot.data![0];
                          final totalPaid = snapshot.data![1];
                          return GridView.builder(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 16,
                                    mainAxisSpacing: 16,
                                    childAspectRatio: 1.3),
                            itemCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DebtStatusDetailsScreen(
                                        status: 'unpaid',
                                        currency:
                                            _isUsdSelected ? 'USD' : 'SLSH',
                                        debtService: _debtService,
                                        startDate: _startDate,
                                        endDate: _endDate,
                                        formatNumber: _formatNumber,
                                      ),
                                    ),
                                  ),
                                  child: _DebtMetricCard(
                                      metric: DebtMetric(
                                          "Deymaha Maqan",
                                          "${_isUsdSelected ? '\$' : 'SLSH '}${_formatNumber(totalUnpaid)}",
                                          Ionicons.alert_circle_outline,
                                          Colors.orange)),
                                );
                              } else {
                                return InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DebtStatusDetailsScreen(
                                        status: 'paid',
                                        currency:
                                            _isUsdSelected ? 'USD' : 'SLSH',
                                        debtService: _debtService,
                                        startDate: _startDate,
                                        endDate: _endDate,
                                        formatNumber: _formatNumber,
                                      ),
                                    ),
                                  ),
                                  child: _DebtMetricCard(
                                      metric: DebtMetric(
                                          "Deymaha La Bixiyay",
                                          "${_isUsdSelected ? '\$' : 'SLSH '}${_formatNumber(totalPaid)}",
                                          Ionicons.checkmark_circle_outline,
                                          Colors.green)),
                                );
                              }
                            },
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                    const SizedBox(height: 24),
                    _SectionHeader(title: "Hawlaha Degdega ah"),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                          child: _ActionButton(
                            title: "Ku Dar Dayn Cusub",
                            icon: Ionicons.person_add_outline,
                            onTap: () {
                              Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (context) =>
                                              const DebitPage()))
                                  .then((_) => _handleRefresh());
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ActionButton(
                            title: "Masax Dayn",
                            icon: Ionicons.trash_outline,
                            onTap: _showDeleteDebtPopup,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _SectionHeader(title: "Deymaha Jira"),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.grey.withOpacity(0.1),
                                blurRadius: 6,
                                offset: const Offset(0, 3))
                          ]),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Kala Sooc:',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600)),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: _selectedSortBy,
                                onChanged: (String? newValue) {
                                  setState(() {
                                    _selectedSortBy = newValue!;
                                    _sortDescending =
                                        (_selectedSortBy == 'date' ||
                                                _selectedSortBy == 'amount')
                                            ? true
                                            : false;
                                    _fetchInitialDebts();
                                  });
                                },
                                items: <String>[
                                  'date',
                                  'amount'
                                ].map<DropdownMenuItem<String>>((String value) {
                                  return DropdownMenuItem<String>(
                                      value: value,
                                      child: Text(
                                          value == 'date'
                                              ? 'Taariikhda'
                                              : 'Cadadka',
                                          style: GoogleFonts.poppins()));
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Text('Xaalad:',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600)),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: _selectedStatusFilter,
                                onChanged: (String? newValue) {
                                  setState(() {
                                    _selectedStatusFilter = newValue!;
                                    _fetchInitialDebts();
                                  });
                                },
                                items: <String>[
                                  'all',
                                  'unpaid',
                                  'paid'
                                ].map<DropdownMenuItem<String>>((String value) {
                                  return DropdownMenuItem<String>(
                                      value: value,
                                      child: Text(value.capitalize(),
                                          style: GoogleFonts.poppins()));
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _debtRecords.isEmpty
                            ? Center(
                                child: Text('No debt records found.',
                                    style: GoogleFonts.poppins()))
                            : Column(
                                children: [
                                  ListView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: _debtRecords.length,
                                    itemBuilder: (context, index) {
                                      final debt = _debtRecords[index];
                                      return _DebtCard(
                                        debt: debt,
                                        isUsdSelected: _isUsdSelected,
                                        formatNumber: _formatNumber,
                                        onUpdateDebt: (id, newAmount, isPaid) {
                                          _debtService.updateDebt(id,
                                              newAmountDue: newAmount,
                                              isPaid: isPaid);
                                          _handleRefresh();
                                        },
                                        onDeleteDebt: (id) {
                                          _debtService.deleteDebt(id);
                                          _handleRefresh();
                                        },
                                      );
                                    },
                                  ),
                                  if (_isLoadingMore)
                                    const Padding(
                                        padding: EdgeInsets.all(8.0),
                                        child: CircularProgressIndicator()),
                                  if (_hasMore && !_isLoadingMore)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 16.0),
                                      child: ElevatedButton(
                                        onPressed: _loadMoreDebts,
                                        child: const Text('Load More'),
                                      ),
                                    ),
                                ],
                              ),
                    const SizedBox(height: 24),
                    _SectionHeader(title: "Analytics Deymaha"),
                    const SizedBox(height: 16),
                    _DebtAnalyticsCharts(
                      isDarkMode: isDarkMode,
                      startDate: _startDate,
                      endDate: _endDate,
                      isUsdSelected: _isUsdSelected,
                      monthlyDebtTrendFuture: _monthlyDebtTrendFuture,
                      topCreditorsFuture: _topCreditorsFuture,
                      formatNumber: _formatNumber,
                      totalUnpaidDebtsFuture: _totalUnpaidDebtsFuture,
                      totalPaidDebtsFuture: _totalPaidDebtsFuture,
                      debtService: _debtService,
                    ),
                    const SizedBox(height: 24),
                    _SectionHeader(title: "Smart Alerts & Warnings"),
                    const SizedBox(height: 16),
                    _SmartAlertsSection(
                        debtService: _debtService,
                        isUsdSelected: _isUsdSelected),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Helper Widgets (_FilterBar, _SectionHeader, etc.) ---
class _FilterBar extends StatelessWidget {
  final String selectedFilter;
  final ValueChanged<String> onSelect;
  const _FilterBar({required this.selectedFilter, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final filters = [
      "Maanta",
      "Shalay",
      "Toddobaadkan",
      "Bishan",
      "Sanadkan",
      "Custom"
    ];
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = selectedFilter == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: isSelected,
            onSelected: (selected) => onSelect(filter),
            labelStyle: GoogleFonts.poppins(
              color: isSelected
                  ? Colors.white
                  : Theme.of(context).textTheme.bodyLarge?.color,
              fontWeight: FontWeight.w600,
            ),
            selectedColor: Theme.of(context).primaryColor,
            backgroundColor: Theme.of(context).cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            side: BorderSide.none,
          );
        },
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
        fontWeight: FontWeight.w600,
        color: Theme.of(context).textTheme.bodyLarge?.color,
      ),
    );
  }
}

class _DebtMetricCard extends StatelessWidget {
  final DebtMetric metric;
  const _DebtMetricCard({required this.metric});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: metric.color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: metric.color.withOpacity(0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: metric.color.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: metric.color,
            radius: 20,
            child: Icon(metric.icon, color: Colors.white, size: 20),
          ),
          const SizedBox(height: 12),
          Text(
            metric.title,
            style: GoogleFonts.poppins(
              color: metric.color.darken(0.2),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const Spacer(),
          Text(
            metric.value,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).textTheme.bodyLarge?.color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const _ActionButton({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      splashFactory: InkRipple.splashFactory,
      child: Container(
        height: 80,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Theme.of(context).primaryColor, size: 28),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w500,
                fontSize: 11,
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// --- REFACTORED Debt Card with Long-Press Overlay ---
class _DebtCard extends StatefulWidget {
  final DebtRecord debt;
  final bool isUsdSelected;
  final Function(double) formatNumber;
  final Function(String id, double? newAmount, bool? isPaid) onUpdateDebt;
  final Function(String id) onDeleteDebt;

  const _DebtCard({
    required this.debt,
    required this.isUsdSelected,
    required this.formatNumber,
    required this.onUpdateDebt,
    required this.onDeleteDebt,
  });

  @override
  State<_DebtCard> createState() => _DebtCardState();
}

class _DebtCardState extends State<_DebtCard> {
  bool _isOverlayVisible = false;
  final TextEditingController _amountPaidController = TextEditingController();

  @override
  void dispose() {
    _amountPaidController.dispose();
    super.dispose();
  }

  void _showPaymentDialog() {
    _amountPaidController.text = ''; // Clear previous entries
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Bixi Dayn", style: GoogleFonts.poppins()),
          content: TextField(
            controller: _amountPaidController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: 'Inta la bixiyay',
                hintText: 'Geli lacagta la bixiyay',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                prefixText: widget.isUsdSelected ? '\$ ' : 'SLSH '),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$'))
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child:
                  Text('Cancel', style: GoogleFonts.poppins(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(); // Close dialog first
                _handlePayment();
              },
              child:
                  Text('Save', style: GoogleFonts.poppins(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).primaryColor),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handlePayment() async {
    final enteredAmount = double.tryParse(_amountPaidController.text);

    if (enteredAmount == null || enteredAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Fadlan geli lacag sax ah.', style: GoogleFonts.poppins())));
      return;
    }

    if (enteredAmount > widget.debt.amountDue) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Lacagta la bixinayo kama badnaan karto deynta maqan.',
              style: GoogleFonts.poppins())));
      return;
    }

    final remainingDebt = widget.debt.amountDue - enteredAmount;
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    await widget.onUpdateDebt(
        widget.debt.id, remainingDebt, remainingDebt <= 0.01);

    await FirebaseFirestore.instance.collection('incomes').add({
      'amount': enteredAmount,
      'description': 'Debt payment from ${widget.debt.clientName}',
      'category': 'Debt Payment',
      'createdAt': Timestamp.now(),
      'storeId': authProvider.storeId,
      'currency': widget.debt.currency,
      'relatedDebtId': widget.debt.id,
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Lacagta si guul leh ayaa loo diiwaangeliyay.',
              style: GoogleFonts.poppins())));
    }
  }

  Future<void> _sendWhatsAppMessage() async {
    final message =
        "Asc, macmiil waxa lugugu leeyahay dayn ${widget.isUsdSelected ? '\$' : 'SLSH '}${widget.formatNumber(widget.debt.amountDue)} dhan, fadlan sida ugu dhakhsaha badan usoo bixi.\nHAN TI KAAB\nwaad mahadsantay.";
    final whatsappUrl =
        "whatsapp://send?phone=${widget.debt.clientWhatsapp ?? widget.debt.clientPhone}&text=${Uri.encodeComponent(message)}";
    final Uri launchUri = Uri.parse(whatsappUrl);

    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Could not launch WhatsApp. Make sure WhatsApp is installed.')));
    }
  }

  Future<void> _makeCall() async {
    final Uri launchUri = Uri(scheme: 'tel', path: widget.debt.clientPhone);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    }
  }

  Future<void> _handleDelete() async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('Xaqiijin', style: GoogleFonts.poppins()),
                content: Text('Ma hubtaa inaad tirtirto dayntan?',
                    style: GoogleFonts.poppins()),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: Text('Maya',
                          style: GoogleFonts.poppins(color: Colors.red))),
                  ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: Text('Haa', style: GoogleFonts.poppins()))
                ]));
    if (confirm == true) {
      await widget.onDeleteDebt(widget.debt.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final debt = widget.debt;
    final isFullyPaid = debt.isPaid || debt.amountDue <= 0.01;

    return GestureDetector(
      onLongPress: () {
        if (!isFullyPaid) {
          // Only show overlay for unpaid debts
          setState(() {
            _isOverlayVisible = true;
          });
        }
      },
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 8.0),
        elevation: 4,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Stack(
          children: [
            // Main Content
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(debt.clientName,
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyLarge
                                    ?.color)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                            color: isFullyPaid
                                ? Colors.green.withOpacity(0.15)
                                : Colors.orange.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8)),
                        child: Text(isFullyPaid ? 'La Bixiyay' : 'Aan La Bixin',
                            style: GoogleFonts.poppins(
                                color:
                                    isFullyPaid ? Colors.green : Colors.orange,
                                fontWeight: FontWeight.w600,
                                fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text("Taleefoon: ${debt.clientPhone}",
                      style: GoogleFonts.poppins(color: Colors.grey[700])),
                  if (debt.clientWhatsapp != null &&
                      debt.clientWhatsapp!.isNotEmpty)
                    Text("WhatsApp: ${debt.clientWhatsapp}",
                        style: GoogleFonts.poppins(color: Colors.grey[700])),
                  const SizedBox(height: 8),
                  Text("Sababta: ${debt.reason}",
                      style: GoogleFonts.poppins(
                          fontStyle: FontStyle.italic,
                          color: Colors.grey[600])),
                  const SizedBox(height: 12),
                  Text(
                      "Cadadka Deynta: ${widget.isUsdSelected ? '\$' : 'SLSH '}${widget.formatNumber(debt.amountDue)}",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: isFullyPaid ? Colors.green : Colors.red)),
                ],
              ),
            ),
            // Long-press Actions Overlay
            if (_isOverlayVisible)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _isOverlayVisible = false),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _OverlayButton(
                            icon: Ionicons.card_outline,
                            label: "Bixi Dayn",
                            onTap: () {
                              setState(() => _isOverlayVisible = false);
                              _showPaymentDialog();
                            }),
                        _OverlayButton(
                            icon: Ionicons.call_outline,
                            label: "Wac Macmiilka",
                            onTap: () {
                              setState(() => _isOverlayVisible = false);
                              _makeCall();
                            }),
                        _OverlayButton(
                            icon: Ionicons.logo_whatsapp,
                            label: "Fariin WhatsApp",
                            onTap: () {
                              setState(() => _isOverlayVisible = false);
                              _sendWhatsAppMessage();
                            }),
                        _OverlayButton(
                            icon: Ionicons.trash_outline,
                            label: "Tirtir Dayn",
                            color: Colors.red.shade400,
                            onTap: () {
                              setState(() => _isOverlayVisible = false);
                              _handleDelete();
                            }),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// A helper widget for the overlay buttons for better styling
class _OverlayButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _OverlayButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: color ?? Colors.white, size: 22),
      label: Text(
        label,
        style: GoogleFonts.poppins(color: color ?? Colors.white, fontSize: 16),
      ),
      style: TextButton.styleFrom(
        foregroundColor: color ?? Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

class _DebtAnalyticsCharts extends StatefulWidget {
  final bool isDarkMode;
  final DateTime startDate;
  final DateTime endDate;
  final bool isUsdSelected;
  final Future<Map<DateTime, double>> monthlyDebtTrendFuture;
  final Future<List<TopCreditor>> topCreditorsFuture;
  final Function(double) formatNumber;
  final Future<double> totalUnpaidDebtsFuture;
  final Future<double> totalPaidDebtsFuture;
  final DebtService debtService;

  const _DebtAnalyticsCharts({
    required this.isDarkMode,
    required this.startDate,
    required this.endDate,
    required this.isUsdSelected,
    required this.monthlyDebtTrendFuture,
    required this.topCreditorsFuture,
    required this.formatNumber,
    required this.totalUnpaidDebtsFuture,
    required this.totalPaidDebtsFuture,
    required this.debtService,
  });

  @override
  State<_DebtAnalyticsCharts> createState() => _DebtAnalyticsChartsState();
}

class _DebtAnalyticsChartsState extends State<_DebtAnalyticsCharts> {
  LineChartBarData _makeLineData(Color color, Map<DateTime, double> data,
      DateTime startDate, DateTime endDate) {
    List<FlSpot> spots = [];
    List<DateTime> sortedDates = data.keys.toList()..sort();

    for (var date in sortedDates) {
      if (date.isAfter(startDate.subtract(const Duration(days: 1))) &&
          date.isBefore(endDate.add(const Duration(days: 1)))) {
        double value = data[date] ?? 0.0;
        spots.add(FlSpot(date.millisecondsSinceEpoch.toDouble(), value));
      }
    }

    if (spots.isEmpty) {
      spots.add(FlSpot(startDate.millisecondsSinceEpoch.toDouble(), 0));
      spots.add(FlSpot(endDate.millisecondsSinceEpoch.toDouble(), 0));
    }

    return LineChartBarData(
      spots: spots,
      isCurved: true,
      color: color,
      barWidth: 4,
      isStrokeCapRound: true,
      dotData: FlDotData(show: false),
      belowBarData: BarAreaData(show: true, color: color.withOpacity(0.1)),
    );
  }

  Widget _bottomTitles(double value, TitleMeta meta) {
    final date = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    String titleText = DateFormat('MMM').format(date);
    return SideTitleWidget(
      axisSide: meta.axisSide,
      space: 10,
      child: Text(
        titleText,
        style: GoogleFonts.poppins(color: Colors.grey, fontSize: 10),
      ),
    );
  }

  List<PieChartSectionData> _pieSections(
      double unpaid, double paid, bool isDarkMode) {
    double total = unpaid + paid;
    if (total == 0) {
      return [
        PieChartSectionData(
          color: Colors.grey.withOpacity(0.3),
          value: 100,
          title: 'No Data',
          radius: 50,
          titleStyle: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white70 : Colors.black54),
        ),
      ];
    }

    return [
      PieChartSectionData(
        color: Colors.orange.shade600,
        value: unpaid,
        title: '${(unpaid / total * 100).toStringAsFixed(0)}%',
        radius: 50,
        titleStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.bold, color: Colors.white),
      ),
      PieChartSectionData(
        color: Colors.green.shade600,
        value: paid,
        title: '${(paid / total * 100).toStringAsFixed(0)}%',
        radius: 50,
        titleStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.bold, color: Colors.white),
      ),
    ];
  }

  List<BarChartGroupData> _barGroups(
      List<TopCreditor> creditors, bool isDarkMode) {
    if (creditors.isEmpty) return [];

    List<Color> colors = [
      Colors.blue.shade400,
      Colors.purple.shade400,
      Colors.orange.shade400,
      Colors.teal.shade400,
      Colors.red.shade400,
    ];
    int colorIndex = 0;

    double maxY = creditors
            .map((e) => e.totalDebt)
            .fold(0.0, (prev, curr) => prev > curr ? prev : curr) *
        1.2;

    return creditors.asMap().entries.map((entry) {
      final index = entry.key;
      final creditor = entry.value;
      final color = colors[colorIndex % colors.length];
      colorIndex++;
      return BarChartGroupData(
        x: index,
        barRods: [
          BarChartRodData(
            toY: creditor.totalDebt,
            color: color,
            width: 16,
            borderRadius: BorderRadius.circular(5),
            backDrawRodData: BackgroundBarChartRodData(
              show: true,
              toY: maxY,
              color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade200,
            ),
          ),
        ],
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Pie Chart
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Deyn La Bixiyay vs Aan La Bixin",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: FutureBuilder<List<double>>(
                    future: Future.wait([
                      widget.totalUnpaidDebtsFuture,
                      widget.totalPaidDebtsFuture
                    ]),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.poppins(color: Colors.red)));
                      } else if (!snapshot.hasData ||
                          (snapshot.data![0] == 0 && snapshot.data![1] == 0)) {
                        return Center(
                          child: Text("Xogta deynta lama helin wali.",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, color: Colors.grey),
                              textAlign: TextAlign.center),
                        );
                      }
                      final totalUnpaid = snapshot.data![0];
                      final totalPaid = snapshot.data![1];

                      return Row(
                        children: [
                          Expanded(
                            child: PieChart(
                              PieChartData(
                                sections: _pieSections(
                                    totalUnpaid, totalPaid, widget.isDarkMode),
                                centerSpaceRadius: 40,
                                sectionsSpace: 2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Indicator(
                                  color: Colors.orange.shade600,
                                  text:
                                      'Aan La Bixin \n(${widget.isUsdSelected ? '\$' : 'SLSH '}${widget.formatNumber(totalUnpaid)})'),
                              const SizedBox(height: 8),
                              _Indicator(
                                  color: Colors.green.shade600,
                                  text:
                                      'La Bixiyay \n(${widget.isUsdSelected ? '\$' : 'SLSH '}${widget.formatNumber(totalPaid)})'),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        // Line Chart
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Isbedelka Deymaha Bil Kasta",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: FutureBuilder<Map<DateTime, double>>(
                    future: widget.monthlyDebtTrendFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.poppins(color: Colors.red)));
                      } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return Center(
                          child: Text("Xogta isbedelka deynta lama helin wali.",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, color: Colors.grey),
                              textAlign: TextAlign.center),
                        );
                      }
                      final debtTrendData = snapshot.data!;
                      final maxY = debtTrendData.values.fold(
                              0.0, (prev, curr) => prev > curr ? prev : curr) *
                          1.2;

                      return LineChart(
                        LineChartData(
                          gridData: FlGridData(show: false),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: _bottomTitles,
                                    reservedSize: 30)),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (value, meta) {
                                  if (value == meta.max) return Container();
                                  return Text(widget.formatNumber(value),
                                      style: GoogleFonts.poppins(fontSize: 10));
                                },
                                reservedSize: 50,
                              ),
                            ),
                            topTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                          ),
                          borderData: FlBorderData(show: false),
                          lineBarsData: [
                            _makeLineData(Colors.purple.shade400, debtTrendData,
                                widget.startDate, widget.endDate)
                          ],
                          minX: widget.startDate.millisecondsSinceEpoch
                              .toDouble(),
                          maxX:
                              widget.endDate.millisecondsSinceEpoch.toDouble(),
                          minY: 0,
                          maxY: maxY,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        // Bar Chart (Top Creditors)
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 0),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Macamiisha Deymaha Ugu Badan",
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: FutureBuilder<List<TopCreditor>>(
                    future: widget.topCreditorsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      } else if (snapshot.hasError) {
                        return Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.poppins(color: Colors.red)));
                      } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return Center(
                          child: Text("Ma jiraan macamiil deyn badan leh.",
                              style: GoogleFonts.poppins(
                                  fontSize: 16, color: Colors.grey),
                              textAlign: TextAlign.center),
                        );
                      }
                      final topCreditors = snapshot.data!;
                      final maxY = topCreditors.map((e) => e.totalDebt).fold(
                              0.0, (prev, curr) => prev > curr ? prev : curr) *
                          1.2;

                      return BarChart(
                        BarChartData(
                          barTouchData: BarTouchData(
                            touchCallback:
                                (FlTouchEvent event, barTouchResponse) {
                              if (event is FlTapUpEvent &&
                                  barTouchResponse != null &&
                                  barTouchResponse.spot != null) {
                                final index =
                                    barTouchResponse.spot!.touchedBarGroupIndex;
                                final creditor = topCreditors[index];
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DebtorDetailsScreen(
                                      clientName: creditor.name,
                                      currency:
                                          widget.isUsdSelected ? 'USD' : 'SLSH',
                                      debtService: widget.debtService,
                                      formatNumber: widget.formatNumber,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                          barGroups:
                              _barGroups(topCreditors, widget.isDarkMode),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (value, meta) {
                                  final index = value.toInt();
                                  if (index >= topCreditors.length) {
                                    return Container();
                                  }
                                  final creditorName = topCreditors[index].name;
                                  return SideTitleWidget(
                                    axisSide: meta.axisSide,
                                    space: 10,
                                    child: Text(creditorName.split(' ').first,
                                        style:
                                            GoogleFonts.poppins(fontSize: 10)),
                                  );
                                },
                                reservedSize: 40,
                              ),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (value, meta) {
                                  if (value == meta.max) return Container();
                                  return Text(widget.formatNumber(value),
                                      style: GoogleFonts.poppins(fontSize: 10));
                                },
                                reservedSize: 50,
                              ),
                            ),
                            topTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                          ),
                          borderData: FlBorderData(show: false),
                          gridData: FlGridData(show: false),
                          maxY: maxY,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Indicator extends StatelessWidget {
  final Color color;
  final String text;
  const _Indicator({required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(width: 16, height: 16, color: color),
        const SizedBox(width: 8),
        Text(text,
            style: GoogleFonts.poppins(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodyLarge?.color)),
      ],
    );
  }
}

class _SmartAlertsSection extends StatefulWidget {
  final DebtService debtService;
  final bool isUsdSelected;
  const _SmartAlertsSection(
      {required this.debtService, required this.isUsdSelected});

  @override
  State<_SmartAlertsSection> createState() => __SmartAlertsSectionState();
}

class __SmartAlertsSectionState extends State<_SmartAlertsSection> {
  late Future<List<SmartAlert>> _alertsFuture;

  @override
  void initState() {
    super.initState();
    _alertsFuture = _generateAlerts();
  }

  @override
  void didUpdateWidget(covariant _SmartAlertsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isUsdSelected != widget.isUsdSelected) {
      setState(() {
        _alertsFuture = _generateAlerts();
      });
    }
  }

  Future<List<SmartAlert>> _generateAlerts() async {
    List<SmartAlert> alerts = [];
    final currency = widget.isUsdSelected ? 'USD' : 'SLSH';

    final unpaidDebts =
        await widget.debtService.getAllUnpaidDebts(currency: currency);

    if (unpaidDebts.isEmpty) {
      alerts.add(SmartAlert(
          message: "Wax digniin ah oo dayn ah ma jiro xilligan.",
          icon: Ionicons.checkmark_circle_outline,
          color: Colors.green));
    } else {
      alerts.add(SmartAlert(
          message: "Waxaa jira ${unpaidDebts.length} dayn oo aan la bixin.",
          icon: Ionicons.alert_circle_outline,
          color: Colors.orange));
    }

    return alerts;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SmartAlert>>(
      future: _alertsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          children: snapshot.data!
              .map((alert) => Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: alert.color, width: 1.5),
                    ),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: Icon(alert.icon, color: alert.color, size: 28),
                      title: Text(alert.message,
                          style: GoogleFonts.poppins(fontSize: 14)),
                    ),
                  ))
              .toList(),
        );
      },
    );
  }
}

// --- NEW: Details Screen for Debt Status (Paid/Unpaid) ---
class DebtStatusDetailsScreen extends StatelessWidget {
  final String status; // 'paid' or 'unpaid'
  final String currency;
  final DebtService debtService;
  final DateTime startDate;
  final DateTime endDate;
  final Function(double) formatNumber;

  const DebtStatusDetailsScreen({
    super.key,
    required this.status,
    required this.currency,
    required this.debtService,
    required this.startDate,
    required this.endDate,
    required this.formatNumber,
  });

  @override
  Widget build(BuildContext context) {
    final title = status == 'paid' ? 'Deymaha La Bixiyay' : 'Deymaha Maqan';
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: GoogleFonts.poppins()),
        backgroundColor: Theme.of(context).primaryColor,
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: debtService.getDebtRecords(
          currency: currency,
          statusFilter: status,
          startDate: startDate,
          endDate: endDate,
          limit: 100, // Fetch a larger number for detail screen
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!['records'].isEmpty) {
            return Center(
                child: Text('No records found.', style: GoogleFonts.poppins()));
          }

          final List<DebtRecord> records = snapshot.data!['records'];
          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: records.length,
            itemBuilder: (context, index) {
              final debt = records[index];
              final isFullyPaid = debt.isPaid || debt.amountDue <= 0.01;
              // Using a simple ListTile for the detailed view
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: ListTile(
                  title: Text(debt.clientName, style: GoogleFonts.poppins()),
                  subtitle: Text(
                      'Sababta: ${debt.reason}\nTaariikhda: ${DateFormat.yMMMd().format(debt.createdAt as DateTime)}',
                      style: GoogleFonts.poppins()),
                  trailing: Text(
                    '${currency == 'USD' ? '\$' : 'SLSH '}${formatNumber(debt.amountDue)}',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        color: isFullyPaid ? Colors.green : Colors.red),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// --- NEW: Details Screen for a specific Debtor ---
class DebtorDetailsScreen extends StatelessWidget {
  final String clientName;
  final String currency;
  final DebtService debtService;
  final Function(double) formatNumber;

  const DebtorDetailsScreen({
    super.key,
    required this.clientName,
    required this.currency,
    required this.debtService,
    required this.formatNumber,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(clientName, style: GoogleFonts.poppins()),
        backgroundColor: Theme.of(context).primaryColor,
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        // Using getDebtRecords with a search query to fetch specific client's data
        future: debtService.getDebtRecords(
          currency: currency,
          searchQuery: clientName,
          statusFilter: 'all',
          limit: 100,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!['records'].isEmpty) {
            return Center(
                child: Text('Lama helin wax deyn ah macmiilkan.',
                    style: GoogleFonts.poppins()));
          }

          final List<DebtRecord> records = snapshot.data!['records'];
          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: records.length,
            itemBuilder: (context, index) {
              final debt = records[index];
              final isFullyPaid = debt.isPaid || debt.amountDue <= 0.01;
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: ListTile(
                  title: Text(
                      'Taariikhda: ${DateFormat.yMMMd().format(debt.createdAt as DateTime)}',
                      style: GoogleFonts.poppins()),
                  subtitle: Text('Sababta: ${debt.reason}',
                      style: GoogleFonts.poppins()),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${currency == 'USD' ? '\$' : 'SLSH '}${formatNumber(debt.amountDue)}',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          color: isFullyPaid ? Colors.green : Colors.red,
                        ),
                      ),
                      Text(
                        isFullyPaid ? 'La Bixiyay' : 'Aan La Bixin',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: isFullyPaid ? Colors.green : Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
