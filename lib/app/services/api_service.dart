// lib/services/api_service.dart
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart'; // 🔥 ADDED: For Localized View
import 'package:hantikaab/app/pages/adddebit.dart';
import 'dart:convert';
import 'dart:io' show File; // For Logo Upload
import 'dart:typed_data' show Uint8List; // For PDF
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // Updated: Removed 'show Timestamp' to access FirebaseFirestore
import 'package:hantikaab/app/services/activity_log.dart';
import 'package:hantikaab/app/models/sale_transaction.dart' hide Customer;
// --- Hantikaab Models ---
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart';
import 'package:hantikaab/app/screens/models/datamodel.dart';
//import 'package:hantikaab/app/models/sale_transaction.dart';
import 'package:hantikaab/app/screens/settings.dart' show StoreSettings;
import 'package:hantikaab/app/screens/invoices.dart' show Invoice;
import 'package:hantikaab/app/screens/teamusers.dart' show TeamMember;
import 'package:hantikaab/app/screens/activitylog.dart' show ActivityLog;
import 'package:hantikaab/app/screens/notify.dart' show AppNotification;
//import 'package:hantikaab/app/screens/reports_screen.dart'
//show TransactionDetail, StaffPerformance, ProductInsight, AnalyticsMetric;

// =========================================================================
// == 1. HELPER MODELS & API WRAPPERS
// =========================================================================

/// Helper to safely parse Timestamps
Timestamp _timestampFromJson(dynamic json) {
  if (json is Timestamp) {
    return json;
  }
  if (json is String) {
    try {
      return Timestamp.fromDate(DateTime.parse(json));
    } catch (e) {
      return Timestamp.now();
    }
  }
  if (json is Map && json.containsKey('_seconds')) {
    return Timestamp(json['_seconds'], json['_nanoseconds'] ?? 0);
  }
  return Timestamp.now();
}

/// Helper model for charts
class BreakdownItem {
  final String name;
  final double value;
  BreakdownItem({required this.name, required this.value});

  factory BreakdownItem.fromJson(Map<String, dynamic> json) {
    return BreakdownItem(
      name: json['name'] as String? ?? 'Unknown',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Helper model for line charts
class SalesTrendItem {
  final DateTime date;
  final double income;
  final double expense;

  SalesTrendItem(
      {required this.date, required this.income, required this.expense});

  factory SalesTrendItem.fromJson(Map<String, dynamic> json) {
    DateTime parsedDate;
    try {
      parsedDate = DateTime.parse(
          json['date'] as String? ?? DateTime.now().toIso8601String());
    } catch (e) {
      parsedDate = DateTime.now();
    }

    return SalesTrendItem(
      date: parsedDate,
      income: (json['income'] as num?)?.toDouble() ??
          (json['sales'] as num?)?.toDouble() ??
          0.0,
      expense: (json['expense'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Matches the `pagination` object from your APIs
class PaginationData {
  final int currentPage;
  final int totalPages;
  final int totalRecords;
  final bool hasMore;

  PaginationData({
    this.currentPage = 1,
    this.totalPages = 1,
    this.totalRecords = 0,
    this.hasMore = false,
  });

  factory PaginationData.fromJson(Map<String, dynamic> json) {
    return PaginationData(
      currentPage: (json['currentPage'] as num?)?.toInt() ?? 1,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 1,
      totalRecords: (json['totalRecords'] as num?)?.toInt() ?? 0,
      hasMore: (json['hasMore'] as bool?) ?? false,
    );
  }
}

/// Matches the `kpis` object from `api_products_route.ts`.
class ProductStockKPIs {
  final int totalProducts;
  final int lowStock;
  final int outOfStock;
  // --- ADD THESE TWO ---
  final int expired;
  final int expiringSoon;
  // --------------------
  final Map<String, dynamic> stockValueMap;

  ProductStockKPIs({
    this.totalProducts = 0,
    this.lowStock = 0,
    this.outOfStock = 0,
    this.expired = 0,
    this.expiringSoon = 0,
    this.stockValueMap = const {},
  });

  factory ProductStockKPIs.fromJson(Map<String, dynamic> json) {
    return ProductStockKPIs(
      totalProducts: (json['totalProducts'] as num?)?.toInt() ?? 0,
      lowStock: (json['lowStock'] as num?)?.toInt() ?? 0,
      outOfStock: (json['outOfStock'] as num?)?.toInt() ?? 0,
      // --- READ FROM JSON ---
      expired: (json['expired'] as num?)?.toInt() ?? 0,
      expiringSoon: (json['expiringSoon'] as num?)?.toInt() ?? 0,
      stockValueMap: json['stockValueMap'] as Map<String, dynamic>? ?? {},
    );
  }
}

/// Wrapper for all data needed by `dashboard_screen.dart`
class DashboardPageData {
  final DashboardSummary summary;

  DashboardPageData({
    required this.summary,
  });
}

// --- SUPPORT MODELS ---

class SupportTicket {
  final String id;
  final String subject;
  final String status;
  final Timestamp createdAt;

  SupportTicket({
    required this.id,
    required this.subject,
    required this.status,
    required this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id'] ?? '',
      subject: json['subject'] ?? 'No Subject',
      status: json['status'] ?? 'open',
      createdAt: _timestampFromJson(json['createdAt']),
    );
  }
}

class TicketMessage {
  final String id;
  final String text;
  final String senderId;
  final String senderName;
  final Timestamp sentAt;

  TicketMessage({
    required this.id,
    required this.text,
    required this.senderId,
    required this.senderName,
    required this.sentAt,
  });

  factory TicketMessage.fromJson(Map<String, dynamic> json) {
    return TicketMessage(
      id: json['id'] ?? '',
      text: json['text'] ?? '',
      senderId: json['senderId'] ?? '',
      senderName: json['senderName'] ?? 'Unknown',
      sentAt: _timestampFromJson(json['sentAt']),
    );
  }
}

/// Matches the DashboardSummary type from `api_dashboard_route.ts`
// --- PASTE THIS INTO lib/app/screens/models/datamodel.dart (or where DashboardSummary is) ---

class DashboardSummary {
  final double todaysSales;
  final double totalIncomes;
  final double totalExpenses;
  final double netProfit;
  final int totalSalesCount;

  // --- NEW FIELDS FOR FIXES ---
  final double totalBalance; // For Header (All-Time)
  final List<AccountBalance> accountBalances; // For Digital/Bank Math
  // ----------------------------

  final double newDebtsAmount;
  final int lowStockCount;
  final int totalProducts;
  final double outstandingInvoices;
  final double totalPayables;
  final double cashBalance;
  final double profitMargin;
  final List<SalesTrendItem> incomeExpenseTrend;
  final List<BreakdownItem> expenseBreakdown;
  final List<Sale> recentSales;
  final String smartInsight;

  DashboardSummary({
    required this.todaysSales,
    required this.totalIncomes,
    required this.totalExpenses,
    required this.netProfit,
    required this.totalSalesCount,
    required this.totalBalance, // <--- NEW
    required this.accountBalances, // <--- NEW
    required this.newDebtsAmount,
    required this.lowStockCount,
    required this.totalProducts,
    required this.outstandingInvoices,
    required this.totalPayables,
    required this.cashBalance,
    required this.profitMargin,
    required this.incomeExpenseTrend,
    required this.expenseBreakdown,
    required this.recentSales,
    required this.smartInsight,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    // Helper to handle nested 'kpis' structure if present, or flat structure
    final Map<String, dynamic> data = json.containsKey('kpis')
        ? (json['kpis'] as Map<String, dynamic>)
        : json;

    // Parse Accounts List
    var accountsList = data['accountBalances'] as List? ?? [];
    List<AccountBalance> parsedAccounts = accountsList
        .map((i) => AccountBalance.fromJson(i as Map<String, dynamic>))
        .toList();

    return DashboardSummary(
      todaysSales: (data['todaysSales'] as num?)?.toDouble() ?? 0.0,
      totalIncomes: (data['totalIncomes'] as num?)?.toDouble() ?? 0.0,
      totalExpenses: (data['totalExpenses'] as num?)?.toDouble() ?? 0.0,
      netProfit: (data['netProfit'] as num?)?.toDouble() ?? 0.0,
      totalSalesCount: (data['totalSalesCount'] as num?)?.toInt() ?? 0,

      // --- NEW FIELDS MAPPING ---
      totalBalance: (data['totalBalance'] as num?)?.toDouble() ?? 0.0,
      accountBalances: parsedAccounts,
      // --------------------------

      newDebtsAmount: (data['newDebtsAmount'] as num?)?.toDouble() ?? 0.0,
      lowStockCount: (data['lowStockCount'] as num?)?.toInt() ?? 0,
      totalProducts: (data['totalProducts'] as num?)?.toInt() ?? 0,
      outstandingInvoices: (data['newDebtsAmount'] as num?)?.toDouble() ?? 0.0,
      totalPayables: (data['totalPayables'] as num?)?.toDouble() ?? 0.0,
      cashBalance: (data['cashBalance'] as num?)?.toDouble() ?? 0.0,
      profitMargin: (data['profitMargin'] as num?)?.toDouble() ?? 0.0,

      // Charts are usually outside 'kpis' in the 'summary' object
      incomeExpenseTrend: (json['incomeExpenseTrend'] as List? ?? [])
          .map<SalesTrendItem>(
              (item) => SalesTrendItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      expenseBreakdown: (json['expenseBreakdown'] as List? ?? [])
          .map<BreakdownItem>(
              (item) => BreakdownItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      recentSales: (json['recentSales'] as List? ?? [])
          .map<Sale>((item) => Sale.fromJson(item as Map<String, dynamic>))
          .toList(),

      smartInsight:
          (json['smartInsight'] as String?) ?? 'All systems operational.',
    );
  }
}

// --- ADD THIS HELPER CLASS BELOW DashboardSummary ---

class AccountBalance {
  final String name;
  final double value;

  AccountBalance({required this.name, required this.value});

  factory AccountBalance.fromJson(Map<String, dynamic> json) {
    return AccountBalance(
      name: json['name']?.toString() ?? 'Unknown',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Matches `kpis` from `api_finance_route.ts`
class FinanceKPIs {
  final double totalIncome;
  final double totalExpenses;
  final double netProfit;
  final double outstandingInvoices;
  final double payables;
  // NEW: Dynamic list of accounts (e.g., EVC Plus, Cash, E-Birr)
  final List<BalanceItem> accounts;

  FinanceKPIs({
    required this.totalIncome,
    required this.totalExpenses,
    required this.netProfit,
    required this.outstandingInvoices,
    required this.payables,
    required this.accounts,
  });

  factory FinanceKPIs.fromJson(Map<String, dynamic> json) {
    return FinanceKPIs(
      totalIncome: (json['totalIncome'] as num?)?.toDouble() ?? 0.0,
      totalExpenses: (json['totalExpenses'] as num?)?.toDouble() ?? 0.0,
      netProfit: (json['netProfit'] as num?)?.toDouble() ?? 0.0,
      outstandingInvoices:
          (json['outstandingInvoices'] as num?)?.toDouble() ?? 0.0,
      payables: (json['payables'] as num?)?.toDouble() ?? 0.0,
      // Parse the dynamic accounts list
      accounts: (json['accounts'] as List? ?? [])
          .map((item) => BalanceItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// NEW: Helper model for dynamic account balances
class BalanceItem {
  final String method;
  final double amount;

  BalanceItem({required this.method, required this.amount});

  factory BalanceItem.fromJson(Map<String, dynamic> json) {
    return BalanceItem(
      method: json['method'] ?? 'Unknown',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Matches `data` from `tab=Overview` in `api_finance_route.ts`
class FinanceOverviewData {
  final FinanceKPIs kpis;
  final List<SalesTrendItem> incomeExpenseTrend;

  FinanceOverviewData({required this.kpis, required this.incomeExpenseTrend});

  factory FinanceOverviewData.fromJson(Map<String, dynamic> json) {
    return FinanceOverviewData(
      kpis: FinanceKPIs.fromJson(json['kpis'] ?? {}),
      incomeExpenseTrend: (json['incomeExpenseTrend'] as List? ?? [])
          .map<SalesTrendItem>(
              (item) => SalesTrendItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Wrapper for all data needed by `inc_exp.dart`
class IncomeExpensePageData {
  final FinanceOverviewData overview;
  final FinanceIncomeData incomeData;
  final FinanceExpensesData expenseData;

  IncomeExpensePageData({
    required this.overview,
    required this.incomeData,
    required this.expenseData,
  });
}

/// Matches the data from your API's `tab=Income`
class FinanceIncomeData {
  final double totalIncome;
  final List<BreakdownItem> incomeByCategory;
  final List<FinancialTransaction> recentIncomes;

  FinanceIncomeData({
    required this.totalIncome,
    required this.incomeByCategory,
    required this.recentIncomes,
  });

  factory FinanceIncomeData.fromJson(Map<String, dynamic> json) {
    return FinanceIncomeData(
      totalIncome: (json['totalIncome'] as num?)?.toDouble() ?? 0.0,
      incomeByCategory: (json['incomeByCategory'] as List? ?? [])
          .map<BreakdownItem>(
              (item) => BreakdownItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      recentIncomes: (json['recentIncomes'] as List? ?? [])
          .map<FinancialTransaction>((item) => FinancialTransaction.fromJson(
              item as Map<String, dynamic>,
              type: 'income'))
          .toList(),
    );
  }
}

/// Matches the data from your API's `tab=Expenses`
class FinanceExpensesData {
  final double totalExpenses;
  final List<BreakdownItem> expensesByCategory;
  final List<FinancialTransaction> recentExpenses;

  FinanceExpensesData({
    required this.totalExpenses,
    required this.expensesByCategory,
    required this.recentExpenses,
  });

  factory FinanceExpensesData.fromJson(Map<String, dynamic> json) {
    return FinanceExpensesData(
      totalExpenses: (json['totalExpenses'] as num?)?.toDouble() ?? 0.0,
      expensesByCategory: (json['expensesByCategory'] as List? ?? [])
          .map<BreakdownItem>(
              (item) => BreakdownItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      recentExpenses: (json['recentExpenses'] as List? ?? [])
          .map<FinancialTransaction>((item) => FinancialTransaction.fromJson(
              item as Map<String, dynamic>,
              type: 'expense'))
          .toList(),
    );
  }
}

/// Wrapper for all data needed by `sales_screen.dart`
class SalesPageData {
  final SalesKPIs kpis;
  final SalesCharts charts;
  final List<Sale> salesList;
  final PaginationData pagination;

  SalesPageData({
    required this.kpis,
    required this.charts,
    required this.salesList,
    required this.pagination,
  });

  factory SalesPageData.fromJson(Map<String, dynamic> json) {
    return SalesPageData(
      kpis: SalesKPIs.fromJson(json['kpis'] ?? {}),
      charts: SalesCharts.fromJson(json['charts'] ?? {}),
      salesList: (json['salesList'] as List? ?? [])
          .map<Sale>((item) => Sale.fromJson(item as Map<String, dynamic>))
          .toList(),
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }
}

/// Matches the `kpis` object from `api_sales_route.ts`
class SalesKPIs {
  final double totalSales;
  final int totalTransactions;
  final double avgSale;
  final double totalDebts;

  SalesKPIs({
    this.totalSales = 0.0,
    this.totalTransactions = 0,
    this.avgSale = 0.0,
    this.totalDebts = 0.0,
  });

  factory SalesKPIs.fromJson(Map<String, dynamic> json) {
    return SalesKPIs(
      totalSales: (json['totalSales'] as num?)?.toDouble() ?? 0.0,
      totalTransactions: (json['totalTransactions'] as num?)?.toInt() ?? 0,
      avgSale: (json['avgSale'] as num?)?.toDouble() ?? 0.0,
      totalDebts: (json['totalDebts'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Matches the `charts` object from `api_sales_route.ts`
class SalesCharts {
  final List<BreakdownItem> paymentBreakdown;
  final List<SalesTrendItem> salesTrend;

  SalesCharts({required this.paymentBreakdown, required this.salesTrend});

  factory SalesCharts.fromJson(Map<String, dynamic> json) {
    return SalesCharts(
      paymentBreakdown: (json['paymentBreakdown'] as List? ?? [])
          .map<BreakdownItem>(
              (item) => BreakdownItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      salesTrend: (json['salesTrend'] as List? ?? [])
          .map<SalesTrendItem>(
              (item) => SalesTrendItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Matches the `charts` object from `api_debts_route.ts`
class DebtsCharts {
  final List<BreakdownItem> paidVsUnpaid;
  final List<TopCreditor> topCreditors;

  DebtsCharts({required this.paidVsUnpaid, required this.topCreditors});

  factory DebtsCharts.fromJson(Map<String, dynamic> json) {
    return DebtsCharts(
      paidVsUnpaid: (json['paidVsUnpaid'] as List? ?? [])
          .map<BreakdownItem>(
              (item) => BreakdownItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      topCreditors: (json['topCreditors'] as List? ?? [])
          .map<TopCreditor>(
              (item) => TopCreditor.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Matches the `kpis` object from `api_debts_route.ts`
class DebtsKPIs {
  final double totalUnpaid;
  final double totalPaid;
  final double totalPartial;

  DebtsKPIs({
    this.totalUnpaid = 0.0,
    this.totalPaid = 0.0,
    this.totalPartial = 0.0,
  });

  factory DebtsKPIs.fromJson(Map<String, dynamic> json) {
    return DebtsKPIs(
      totalUnpaid: (json['totalUnpaid'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['totalPaid'] as num?)?.toDouble() ?? 0.0,
      totalPartial: (json['totalPartial'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Wrapper for all data needed by `debtscr.dart`
class DebtsPageData {
  final DebtsKPIs kpis;
  final DebtsCharts charts;
  final List<SmartAlert> smartAlerts;
  final List<DebtRecord> debtRecords;
  final PaginationData pagination;

  DebtsPageData({
    required this.kpis,
    required this.charts,
    required this.smartAlerts,
    required this.debtRecords,
    required this.pagination,
  });

  factory DebtsPageData.fromJson(Map<String, dynamic> json) {
    return DebtsPageData(
      kpis: DebtsKPIs.fromJson(json['kpis'] ?? {}),
      charts: DebtsCharts.fromJson(json['charts'] ?? {}),
      smartAlerts: (json['smartAlerts'] as List? ?? [])
          .map<SmartAlert>(
              (item) => SmartAlert.fromJson(item as Map<String, dynamic>))
          .toList(),
      debtRecords: (json['debtRecords'] as List? ?? [])
          .map<DebtRecord>(
              (item) => DebtRecord.fromJson(item as Map<String, dynamic>))
          .toList(),
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }
}

// --- RETURNS MODELS ---
class ReturnsPageData {
  final ReturnsKPIs kpis;
  final List<ReturnRecord> returnsList;
  final PaginationData pagination;

  ReturnsPageData({
    required this.kpis,
    required this.returnsList,
    required this.pagination,
  });

  factory ReturnsPageData.fromJson(Map<String, dynamic> json) {
    return ReturnsPageData(
      kpis: ReturnsKPIs.fromJson(json['kpis'] ?? {}),
      returnsList: (json['returnsList'] as List? ?? [])
          .map<ReturnRecord>(
              (item) => ReturnRecord.fromJson(item as Map<String, dynamic>))
          .toList(),
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }
}

class ReturnsKPIs {
  final int totalReturns;
  final Map<String, double> totalRefunds;
  final int pendingRequests;

  ReturnsKPIs({
    this.totalReturns = 0,
    this.totalRefunds = const {},
    this.pendingRequests = 0,
  });

  factory ReturnsKPIs.fromJson(Map<String, dynamic> json) {
    final refundsMap = (json['totalRefunds'] as Map<String, dynamic>? ?? {})
        .map((key, value) => MapEntry(key, (value as num?)?.toDouble() ?? 0.0));

    return ReturnsKPIs(
      totalReturns: (json['totalReturns'] as num?)?.toInt() ?? 0,
      totalRefunds: refundsMap,
      pendingRequests: (json['pendingRequests'] as num?)?.toInt() ?? 0,
    );
  }
}

class ReturnRecord {
  final String id;
  final String originalSaleId;
  final String invoiceId;
  final Timestamp createdAt;
  final double refundAmount;
  final String refundCurrency;
  final String reason;
  final String status;
  final String processedByUserName;

  ReturnRecord({
    required this.id,
    required this.originalSaleId,
    required this.invoiceId,
    required this.createdAt,
    required this.refundAmount,
    required this.refundCurrency,
    required this.reason,
    required this.status,
    required this.processedByUserName,
  });

  factory ReturnRecord.fromJson(Map<String, dynamic> json) {
    return ReturnRecord(
      id: json['id'] as String? ?? '',
      originalSaleId: json['originalSaleId'] as String? ?? '',
      invoiceId: json['invoiceId'] as String? ?? '',
      createdAt: _timestampFromJson(json['createdAt']),
      refundAmount: (json['refundAmount'] as num?)?.toDouble() ?? 0.0,
      refundCurrency: json['refundCurrency'] as String? ?? 'USD',
      reason: json['reason'] as String? ?? 'N/A',
      status: json['status'] as String? ?? 'pending',
      processedByUserName: json['processedByUserName'] as String? ?? 'N/A',
    );
  }
}

// --- INVENTORY MODELS ---
class ProductListPageData {
  final List<Product> products;
  final PaginationData pagination;

  ProductListPageData({required this.products, required this.pagination});

  factory ProductListPageData.fromJson(Map<String, dynamic> json) {
    return ProductListPageData(
      products: (json['products'] as List<dynamic>? ?? [])
          .map((item) => Product.fromJson(item as Map<String, dynamic>))
          .toList(),
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }
}

class StockHistoryItem {
  final String id;
  final String reason;
  final int change;
  final Timestamp timestamp;
  final String userName;
  final int newQuantity;

  StockHistoryItem({
    required this.id,
    required this.reason,
    required this.change,
    required this.timestamp,
    required this.userName,
    required this.newQuantity,
  });

  factory StockHistoryItem.fromJson(Map<String, dynamic> json) {
    return StockHistoryItem(
      id: json['id'] ?? '',
      reason: json['reason'] ?? 'Update',
      change: (json['change'] as num?)?.toInt() ?? 0,
      timestamp: _timestampFromJson(json['timestamp']),
      userName: json['userName'] as String? ?? 'System',
      newQuantity: (json['newQuantity'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Wrapper for all data needed by `reports_screen.dart`
class AnalyticsPageData {
  final Map<String, dynamic> salesData;
  final Map<String, dynamic> financeData;
  final Map<String, dynamic> inventoryData;
  final Map<String, dynamic> debtsData;
  final Map<String, dynamic> customersData;
  final Map<String, dynamic> hrData;

  AnalyticsPageData({
    required this.salesData,
    required this.financeData,
    required this.inventoryData,
    required this.debtsData,
    required this.customersData,
    required this.hrData,
  });
}

/// Wrapper for all data needed by `invoices.dart`
class InvoicesPageData {
  final List<Invoice> invoices;
  final List<Sale> pendingSales;
  final PaginationData pagination;

  InvoicesPageData({
    this.invoices = const [],
    this.pendingSales = const [],
    required this.pagination,
  });

  factory InvoicesPageData.fromJson(Map<String, dynamic> json) {
    return InvoicesPageData(
      invoices: (json['invoicesList'] as List? ?? [])
          .map<Invoice>(
              (item) => Invoice.fromJson(item as Map<String, dynamic>))
          .toList(),
      pendingSales: (json['pendingSales'] as List? ?? [])
          .map<Sale>((item) => Sale.fromJson(item as Map<String, dynamic>))
          .toList(),
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }
}

/// Wrapper for data needed by `teamusers.dart`
class HRPageData {
  final List<TeamMember> employees;

  HRPageData({
    required this.employees,
  });

  factory HRPageData.fromJson(Map<String, dynamic> json) {
    return HRPageData(
      employees: (json['data'] as List? ?? [])
          .map<TeamMember>(
              (item) => TeamMember.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Wrapper for data needed by `notify.dart`
class MessagesPageData {
  final List<AppNotification> notifications;
  final List<AppNotification> announcements;

  MessagesPageData({
    required this.notifications,
    required this.announcements,
  });
}
// =========================================================================
// == 2. THE API SERVICE CLASS (The "Translator")
// =========================================================================

class ApiService {
  final String _baseUrl = "https://hantikaab.online/api";
  final AppAuthProvider _authProvider;
  ApiService(this._authProvider);

  String get _storeId => _authProvider.storeId ?? '';
  String get storeId => _storeId;
  // ---
  // --- CORE HELPER FUNCTIONS
  // ---
// Helper to format payment codes (e.g. EVC_PLUS -> EVC Plus)
  String formatPaymentMethodName(String key) {
    switch (key) {
      case 'CASH':
        return 'Cash';
      case 'BANK':
        return 'Bank Transfer';
      case 'ZAAD':
        return 'ZAAD';
      case 'EDAHAB':
        return 'E-Dahab';
      case 'EVC_PLUS':
        return 'EVC Plus';
      case 'SAHAL':
        return 'Sahal';
      case 'SOMNET':
        return 'Somnet';
      case 'E_BIRR':
        return 'E-Birr';
      case 'M_PESA':
        return 'M-Pesa';
      case 'AIRTEL_MONEY':
        return 'Airtel Money';
      case 'OTHER':
        return 'Other';
      default:
        return key.replaceAll('_', ' ');
    }
  }

  Future<String> _getAuthToken() async {
    return await _authProvider.getToken();
  }

  Future<Map<String, String>> _getHeaders() async {
    final token = await _getAuthToken();
    return {
      'Content-Type': 'application/json; charset=UTF-8',
      'Authorization': 'Bearer $token',
    };
  }

  Uri _buildUri(String path, [Map<String, dynamic>? params]) {
    // We create a new modifiable map from the passed params
    final Map<String, dynamic> queryParameters =
        Map<String, dynamic>.from(params ?? {});

    // 🔥 GLOBAL LOCATION INTERCEPTOR: Automatically inject branchId into ALL requests
    if (!queryParameters.containsKey('branchId')) {
      // Pulls the assigned branch from the logged-in user profile, defaults to 'all' for admins
      queryParameters['branchId'] =
          _authProvider.user?.assignedBranchId ?? 'all';
    }

    final stringParams = queryParameters.map((key, value) {
      if (value is DateTime) {
        return MapEntry(key, value.toIso8601String());
      }
      return MapEntry(key, value.toString());
    });

    return Uri.parse("$_baseUrl/$path")
        .replace(queryParameters: stringParams.isEmpty ? null : stringParams);
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return {};
      return jsonDecode(response.body);
    } else {
      try {
        final errorBody = jsonDecode(response.body);
        throw Exception(
            'API Error: ${response.statusCode} - ${errorBody['error'] ?? response.reasonPhrase}');
      } catch (e) {
        throw Exception(
            'API Error: ${response.statusCode} - ${response.reasonPhrase}');
      }
    }
  }

  Uint8List _handleRawResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    } else {
      try {
        final errorBody = jsonDecode(response.body);
        throw Exception(
            'API Error: ${response.statusCode} - ${errorBody['error'] ?? response.reasonPhrase}');
      } catch (e) {
        throw Exception(
            'API Error: ${response.statusCode} - ${response.reasonPhrase}');
      }
    }
  }

  // ---
  // --- SUPPORT & FEEDBACK
  // ---

  Future<List<SupportTicket>> getSupportTickets() async {
    final uri = _buildUri('support', {'tab': 'tickets'});
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    return (json as List<dynamic>? ?? [])
        .map((item) => SupportTicket.fromJson(item))
        .toList();
  }

  Future<List<TicketMessage>> getTicketMessages(String ticketId) async {
    final uri = _buildUri('support', {
      'tab': 'messages',
      'ticketId': ticketId,
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    return (json as List<dynamic>? ?? [])
        .map((item) => TicketMessage.fromJson(item))
        .toList();
  }

  Future<void> replyToTicket(String ticketId, String text) async {
    final uri = _buildUri('support');
    final body = jsonEncode({
      'type': 'new_support_reply',
      'ticketId': ticketId,
      'text': text,
    });
    await http.post(uri, headers: await _getHeaders(), body: body);
  }

  Future<void> sendFeedback(int rating, String message) async {
    final uri = _buildUri('support');
    final body = jsonEncode({
      'type': 'new_feedback',
      'rating': rating,
      'message': message,
    });
    await http.post(uri, headers: await _getHeaders(), body: body);
  }

  // =========================================================================
  // == 3. API FUNCTIONS (Mapped to your routes)
  // =========================================================================

  // ---
  // --- DASHBOARD
  // ---
  Future<DashboardPageData> getDashboardPageData(
      DateTime startDate, DateTime endDate, String currency,
      {String? branchId}) async {
    // 🔥 1. Added branchId parameter
    final uri = _buildUri('dashboard', {
      'startDate': startDate,
      'endDate': endDate,
      'currency': currency,
      if (branchId != null)
        'branchId': branchId, // 🔥 2. Passed branchId to the API request
    });

    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    return DashboardPageData(
      summary: DashboardSummary.fromJson(json),
    );
  }

  // ---
  // --- FINANCE
  // ---
  Future<FinanceOverviewData> getFinanceOverview(
      DateTime startDate, DateTime endDate, String currency,
      {String? branchId}) async {
    // 🔥 ADDED branchId
    final uri = _buildUri('finance', {
      'tab': 'Overview',
      'startDate': startDate,
      'endDate': endDate,
      'currency': currency,
      if (branchId != null) 'branchId': branchId, // 🔥 ADDED
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return FinanceOverviewData.fromJson(json['overview']);
  }

  Future<FinanceIncomeData> getFinanceIncomeData(
      DateTime startDate, DateTime endDate, String currency,
      {int limit = 20, String? branchId}) async {
    // 🔥 ADDED branchId
    final uri = _buildUri('finance', {
      'tab': 'Income',
      'startDate': startDate,
      'endDate': endDate,
      'currency': currency,
      'limit': limit,
      if (branchId != null) 'branchId': branchId, // 🔥 ADDED
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return FinanceIncomeData.fromJson(json['income']);
  }

  Future<FinanceExpensesData> getFinanceExpensesData(
      DateTime startDate, DateTime endDate, String currency,
      {int limit = 20, String? branchId}) async {
    // 🔥 ADDED branchId
    final uri = _buildUri('finance', {
      'tab': 'Expenses',
      'startDate': startDate,
      'endDate': endDate,
      'currency': currency,
      'limit': limit,
      if (branchId != null) 'branchId': branchId, // 🔥 ADDED
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return FinanceExpensesData.fromJson(json['expenses']);
  }

  Future<IncomeExpensePageData> getIncomeExpensePageData(
      DateTime startDate, DateTime endDate, String currency) async {
    final [
      overview,
      incomeData,
      expensesData,
    ] = await Future.wait([
      getFinanceOverview(startDate, endDate, currency),
      getFinanceIncomeData(startDate, endDate, currency),
      getFinanceExpensesData(startDate, endDate, currency),
    ]);

    return IncomeExpensePageData(
      overview: overview as FinanceOverviewData,
      incomeData: incomeData as FinanceIncomeData,
      expenseData: expensesData as FinanceExpensesData,
    );
  }

  // ---
  // --- SALES
  // ---
  Future<SalesPageData> getSalesPageData({
    required String currency,
    required DateTime startDate,
    required DateTime endDate,
    int page = 1,
    String status = 'all',
    String searchQuery = '',
    String view = 'dashboard',
    String? userId,
    String? branchId, // 🔥 ADDED
  }) async {
    final uri = _buildUri('sales', {
      'view': view,
      'currency': currency,
      'startDate': startDate,
      'endDate': endDate,
      'page': page,
      'status': status,
      'search': searchQuery,
      if (userId != null) 'userId': userId,
      if (branchId != null) 'branchId': branchId, // 🔥 PASSED TO BACKEND
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return SalesPageData.fromJson(json);
  }

// In ApiService class
  Future<Map<String, dynamic>> saveSaleTransaction(SaleTransaction sale,
      {List<Map<String, dynamic>>? customItems, String? branchId}) async {
    final uri = _buildUri('sales');

    final bodyMap = sale.toMapForApi();

    // 🔥 PAYLOAD PARITY: Calculate Cost & Profit exactly like Next.js Web
    double totalCost = 0.0;
    double totalRevenue = 0.0;

    for (var item in sale.items) {
      // Safely parse cost, defaulting to 0 if null
      double itemCost = 0.0;
      try {
        itemCost = item.costPrice ?? 0.0;
      } catch (e) {}

      totalCost += (itemCost * item.quantity);
      totalRevenue +=
          (item.pricePerUnit * item.quantity) * (1 - (item.discount / 100));
    }

    bodyMap['totalCost'] = totalCost;
    bodyMap['totalProfit'] = totalRevenue - totalCost;

    // 🔥 LEDGER ISOLATION: Inject explicit branch ID & warehouseId
    final resolvedBranchId =
        branchId ?? _authProvider.user?.assignedBranchId ?? 'all';
    bodyMap['branchId'] = resolvedBranchId;
    bodyMap['warehouseId'] = resolvedBranchId;

    // --- FIX START: Ensure name is sent ---
    bodyMap['saleDate'] = sale.createdAt.toDate().toIso8601String();

    // Force the name into the payload if the model didn't catch it
    if (!bodyMap.containsKey('customerName') ||
        bodyMap['customerName'] == null) {
      bodyMap['customerName'] =
          sale.customerName.isNotEmpty ? sale.customerName : 'Walk-in Customer';
    }
    // --- FIX END ---

    if (sale.customerAddress != null) {
      final customerMap = bodyMap['customer'] as Map<String, dynamic>;
      customerMap['address'] = sale.customerAddress;
    }

    final body = jsonEncode(bodyMap);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> voidSale(String saleId) async {
    final uri = _buildUri('sales/$saleId');
    final response = await http.delete(uri, headers: await _getHeaders());
    return _handleResponse(response);
  }

  Future<Sale> updateSale(String saleId, Map<String, dynamic> data) async {
    final uri = _buildUri('sales/$saleId');
    final body = jsonEncode(data);
    final response =
        await http.put(uri, headers: await _getHeaders(), body: body);
    final json = _handleResponse(response);
    return Sale.fromJson(json);
  }

  // ---
  // --- DEBTS
  // ---
  Future<DebtsPageData> getDebtsPageData({
    required String currency,
    required DateTime startDate,
    required DateTime endDate,
    int page = 1,
    int limit = 10,
    String statusFilter = 'unpaid',
    String searchQuery = '',
    String? branchId, // 🔥 ADDED
  }) async {
    final uri = _buildUri('debts', {
      'currency': currency,
      'startDate': startDate,
      'endDate': endDate,
      'page': page,
      'limit': limit,
      'statusFilter': statusFilter,
      'searchQuery': searchQuery,
      if (branchId != null) 'branchId': branchId, // 🔥 ADDED
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return DebtsPageData.fromJson(json);
  }

  Future<Map<String, dynamic>> addDebt({
    required String clientName,
    required String clientPhone,
    String? clientWhatsapp,
    required double amountDue,
    required String currency,
    String? reason,
    String? customerId,
    String? branchId, // 🔥 ADDED
    String? notes, // ADDED
  }) async {
    final uri = _buildUri('debts');
    final body = jsonEncode({
      'clientName': clientName,
      'clientPhone': clientPhone,
      'clientWhatsapp': clientWhatsapp,
      'amountDue': amountDue,
      'currency': currency,
      'reason': reason ?? 'Quick Add Debt',
      'customerId': customerId,
      if (branchId != null) 'branchId': branchId, // 🔥 INJECTED INTO PAYLOAD
      if (notes != null) 'notes': notes, // ADDED
    });

    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<void> payDebt(String debtId, double amount, String method) async {
    final uri = _buildUri('debts/$debtId');
    final body = jsonEncode({
      'amountPaid': amount,
      'paymentMethod': method,
    });
    await http.put(uri, headers: await _getHeaders(), body: body);
  }

  Future<void> deleteDebt(String debtId) async {
    final uri = _buildUri('debts/$debtId');
    await http.delete(uri, headers: await _getHeaders());
  }

  // ---
  // --- RETURNS
  // ---
  Future<ReturnsPageData> getReturnsPageData({
    required String currency,
    required DateTime startDate,
    required DateTime endDate,
    int page = 1,
    String searchQuery = '',
  }) async {
    final uri = _buildUri('returns', {
      'view': 'returns',
      'currency': currency,
      'startDate': startDate,
      'endDate': endDate,
      'page': page,
      'searchQuery': searchQuery,
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return ReturnsPageData.fromJson(json);
  }

  Future<Map<String, dynamic>> postReturn(
      Map<String, dynamic> returnData) async {
    final uri = _buildUri('returns');
    final body = jsonEncode(returnData);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  // ---
  // --- CUSTOMERS
  // ---
  Future<List<Customer>> searchCustomers(String searchQuery) async {
    final uri = _buildUri('sales', {
      'view': 'search_customers',
      'searchQuery': searchQuery,
    });

    // --- PASTE THIS INTO lib/app/services/api_service.dart ---

    // Create a new customer immediately via API

    // 👆 END PASTE 👆
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    final customersList = (json['customers'] as List? ?? [])
        .map<Customer>(
            (item) => Customer.fromJson(item as Map<String, dynamic>))
        .toList();
    return customersList;
  }

  // ---/ 👇 PASTE CREATE CUSTOMER HERE (OUTSIDE) 👇
  Future<Customer> createCustomer(Map<String, dynamic> customerData) async {
    final uri = _buildUri('customers');
    final body = jsonEncode(customerData);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    final json = _handleResponse(response);

    // Ensure this returns a Customer object
    return Customer.fromJson(json);
  }

  // 👆 END PASTE 👆
  // --- EXPENSES & INCOMES
  // ---
  Future<Map<String, dynamic>> addExpense({
    required double amount,
    required String currency,
    required String category,
    required String description,
    required DateTime date,
    String? paymentMethod, // ADDED
    String? branchId, // 🔥 Added
  }) async {
    final uri = _buildUri('expenses');
    final body = jsonEncode({
      'amount': amount,
      'currency': currency,
      'category': category,
      'description': description,
      'date': date.toIso8601String(),
      if (paymentMethod != null) 'paymentMethod': paymentMethod, // ADDED
      if (branchId != null) 'branchId': branchId, // 🔥 Passed to payload
    });

    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> addIncome({
    required double amount,
    required String currency,
    required String category,
    required String description,
    required DateTime date,
    String? paymentMethod, // ADDED
    String? branchId, // 🔥 Added
  }) async {
    final uri = _buildUri('incomes');
    final body = jsonEncode({
      'amount': amount,
      'currency': currency,
      'category': category,
      'description': description,
      'date': date.toIso8601String(),
      if (paymentMethod != null) 'paymentMethod': paymentMethod, // ADDED
      if (branchId != null) 'branchId': branchId, // 🔥 Passed to payload
    });

    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  // ---
  // --- PRODUCTS
  // ---
  Future<ProductStockKPIs> getProductsKPIs({String? branchId}) async {
    final uri = _buildUri('products',
        {'tab': 'stock', if (branchId != null) 'branchId': branchId});
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return ProductStockKPIs.fromJson(json['kpis'] ?? {});
  }

  Future<Map<String, dynamic>> fetchProducts({
    int limit = 10,
    String? startAfter,
    String? category,
    String? search,
  }) async {
    final uri = _buildUri('products', {
      'tab': 'products',
      'limit': limit,
      if (startAfter != null) 'startAfter': startAfter,
      if (category != null) 'category': category,
      if (search != null) 'search': search,
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    final productsList = (json['products'] as List? ?? [])
        .map<Product>((item) => Product.fromJson(item as Map<String, dynamic>))
        .toList();

    return {'products': productsList, 'lastDocId': json['lastDocId']};
  }

  Future<List<Product>> searchProducts(String searchQuery) async {
    final uri = _buildUri('sales', {
      'view': 'search_products',
      'searchQuery': searchQuery,
    });

    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    final productsList = (json['products'] as List? ?? [])
        .map<Product>((item) => Product.fromJson(item as Map<String, dynamic>))
        .toList();
    return productsList;
  }

  // Updated: Now explicitly returns Future<Map<String, dynamic>> which includes the new ID
  Future<Map<String, dynamic>> addProduct(
      Map<String, dynamic> productData) async {
    final uri = _buildUri('products');
    final body = jsonEncode(productData);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> updateProduct(
      String productId, Map<String, dynamic> productData) async {
    final uri = _buildUri('products', {'id': productId});
    final body = jsonEncode(productData);
    final response =
        await http.put(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<void> deleteProduct(String productId) async {
    final uri = _buildUri('products', {'id': productId, 'type': 'product'});
    await http.delete(uri, headers: await _getHeaders());
  }

  Future<List<String>> getCategories() async {
    final uri = _buildUri('products', {'tab': 'categories'});
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    final categoriesList = (json['categories'] as List<dynamic>? ?? [])
        .map<String>((item) =>
            (item as Map<String, dynamic>)['name'] as String? ?? 'N/A')
        .toList();

    return categoriesList;
  }

  Future<ProductListPageData> getPaginatedProducts({
    required String currency,
    String? category,
    String? sortBy,
    bool descending = true,
    String? searchQuery,
    int page = 1,
    int limit = 10,
    String? branchId, // 🔥 ADDED
  }) async {
    final uri = _buildUri('products', {
      if (branchId != null) 'branchId': branchId, // 🔥 ADDED
      'tab': 'products',
      'currency': currency,
      if (category != null && category != 'Dhammaan' && category != 'All')
        'category': category,
      if (sortBy != null) 'sortBy': sortBy,
      'sortDir': descending ? 'desc' : 'asc',
      if (searchQuery != null && searchQuery.isNotEmpty) 'search': searchQuery,
      'page': page.toString(),
      'limit': limit.toString(),
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return ProductListPageData.fromJson(json);
  }

  Future<List<StockHistoryItem>> getStockHistory(String productId) async {
    final uri = _buildUri('products/$productId');
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    return (json['adjustmentHistory'] as List<dynamic>? ?? [])
        .map((item) => StockHistoryItem.fromJson(item))
        .toList();
  }

  Future<void> bulkDeleteProducts(List<String> productIds) async {
    final uri = _buildUri('products');
    final body = jsonEncode({
      'type': 'product',
      'ids': productIds,
    });
    final request = http.Request('DELETE', uri);
    request.headers.addAll(await _getHeaders());
    request.body = body;
    await http.Client().send(request);
  }

  Future<Uint8List> getProductReportPdf({
    required String format,
    required String currency,
    String? category,
    DateTime? startDate,
    DateTime? endDate,
    String? branchId, // ADDED — backend already supports it
  }) async {
    final uri = _buildUri('products/export', {
      'format': format,
      'currency': currency,
      if (category != null) 'category': category,
      if (startDate != null) 'startDate': startDate.toIso8601String(),
      if (endDate != null) 'endDate': endDate.toIso8601String(),
      if (branchId != null) 'branchId': branchId,
    });

    final response = await http.get(uri, headers: await _getHeaders());
    return _handleRawResponse(response);
  }

  // ---
  // --- REPORTS
  // ---
// REPLACE YOUR EXISTING getAnalyticsPageData WITH THIS:
  Future<AnalyticsPageData> getAnalyticsPageData(
      DateTime startDate, DateTime endDate, String currency,
      {String? branchId}) async {
    // 1. Helper function to fetch a single report view safely
    Future<dynamic> fetchView(String view) async {
      final uri = _buildUri('reports', {
        'view': view,
        'startDate': startDate,
        'endDate': endDate,
        'currency': currency,
        if (branchId != null) 'branchId': branchId, // 🔥 ADDED
      });
      final response = await http.get(uri, headers: await _getHeaders());
      return _handleResponse(response);
    }

    // 2. Run all requests in parallel
    final results = await Future.wait([
      fetchView('sales'), // Index 0
      fetchView('finance'), // Index 1
      fetchView('inventory'), // Index 2
      fetchView('debts'), // Index 3
      fetchView('customers'), // Index 4
      fetchView('hr'), // Index 5
    ]);

    // --- ADDED FILTER FOR SLOW MOVING LOGIC ---
    var inventoryData = results[2] as Map<String, dynamic>;
    if (inventoryData['tables'] != null &&
        inventoryData['tables']['slowMoving'] != null) {
      List slowItems = inventoryData['tables']['slowMoving'];
      // Keep only items that have sold fewer than 5 units to ensure accuracy
      inventoryData['tables']['slowMoving'] = slowItems.where((item) {
        double sold = SafeParser.numVal(
            item['unitsSold'] ?? item['sold'] ?? item['count']);
        return sold < 5;
      }).toList();
    }
    // ------------------------------------------

    // 3. Return combined data
    return AnalyticsPageData(
      salesData: results[0],
      financeData: results[1],
      inventoryData: inventoryData, // Use the filtered data
      debtsData: results[3],
      customersData: results[4],
      hrData: results[5],
    );
  }

  Future<List<StaffPerformance>> getStaffPerformance(
      DateTime startDate, DateTime endDate, String currency) async {
    final uri = _buildUri('reports', {
      'view': 'hr',
      'startDate': startDate,
      'endDate': endDate,
      'currency': currency,
    });
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    final staffList = (json['tables']?['staffIncomes'] as List? ?? []);
    return staffList
        .map<StaffPerformance>(
            (item) => StaffPerformance.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<TransactionDetail>> getDetailedTransactions(String type,
      DateTime startDate, DateTime endDate, String currency) async {
    if (type == 'revenue') {
      final data =
          await getFinanceIncomeData(startDate, endDate, currency, limit: 100);
      return data.recentIncomes
          .map((tx) => TransactionDetail(
              description: tx.description,
              amount: tx.amount,
              timestamp: tx.createdAt))
          .toList();
    } else if (type == 'expenses') {
      final data = await getFinanceExpensesData(startDate, endDate, currency,
          limit: 100);
      return data.recentExpenses
          .map((tx) => TransactionDetail(
              description: tx.description,
              amount: tx.amount,
              timestamp: tx.createdAt))
          .toList();
    }
    return [];
  }

// ---
  // --- INVOICES (Fixed: Uses Sales API)
  // ---

  Future<InvoicesPageData> getInvoices(String status, String search) async {
    // FIX: Use the 'sales' endpoint because Invoices are just Sales.
    // We map 'status' to the API's expected format (lowercase).
    final uri = _buildUri('sales', {
      'view':
          'invoices', // Helps backend optimize if needed, or just standard list
      'status': status.toLowerCase() == 'all' ? '' : status.toLowerCase(),
      'searchQuery': search,
      'page': '1',
      'limit': '20', // Fetch reasonable chunk
    });

    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);

    // Map the 'salesList' from the API to 'Invoice' objects
    final List<dynamic> salesList = json['salesList'] ?? [];
    final List<Invoice> invoices = salesList.map((saleJson) {
      return Invoice(
        id: saleJson['id'] ?? '',
        customerName: saleJson['customerName'] ?? 'Unknown',
        invoiceNumber: saleJson['invoiceId'] ?? 'INV-???',
        invoiceDate: _timestampFromJson(saleJson['createdAt']),
        totalAmount: (saleJson['totalAmount'] as num?)?.toDouble() ?? 0.0,
        currency: saleJson['invoiceCurrency'] ?? 'USD',
        status: saleJson['paymentStatus'] ?? 'unpaid',
        saleIds: [saleJson['id']],
      );
    }).toList();

    return InvoicesPageData(
      invoices: invoices,
      pendingSales: [], // Not needed for this view
      pagination: PaginationData.fromJson(json['pagination'] ?? {}),
    );
  }

  Future<Invoice> createInvoiceFromSale(String saleId) async {
    final uri = _buildUri('sales/$saleId');
    final response = await http.get(uri, headers: await _getHeaders());
    final saleJson = _handleResponse(response);

    return Invoice(
      id: saleJson['id'],
      customerName: saleJson['customerName'] ?? 'Unknown',
      invoiceNumber: saleJson['invoiceId'] ?? 'INV-???',
      invoiceDate: _timestampFromJson(saleJson['createdAt']),
      totalAmount: (saleJson['totalAmount'] as num?)?.toDouble() ?? 0.0,
      currency: saleJson['invoiceCurrency'] ?? 'USD',
      status: saleJson['paymentStatus'] ?? 'unpaid',
      saleIds: [saleJson['id']],
    );
  }

  // ---
  // --- HR / TEAM
  // ---
  Future<HRPageData> getTeamMembers() async {
    final uri = _buildUri('hr', {'view': 'employees'});
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return HRPageData.fromJson(json);
  }

  Future<void> updateTeamMember(
      String memberId, Map<String, dynamic> data) async {
    final uri = _buildUri('hr/employees/$memberId');
    final body = jsonEncode(data);
    final response =
        await http.put(uri, headers: await _getHeaders(), body: body);
    _handleResponse(response);
  }

  Future<Map<String, dynamic>> addTeamMember(Map<String, dynamic> data) async {
    final uri = _buildUri('hr');
    final body = jsonEncode(data);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  Future<void> deleteTeamMember(String memberId) async {
    final uri = _buildUri('hr/employees/$memberId');
    await http.delete(uri, headers: await _getHeaders());
  }

  // ---
  // --- SETTINGS
  // ---
  Future<StoreSettings> getSettings() async {
    final uri = _buildUri('settings');
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return StoreSettingsFromMap.fromMap(json);
  }

  // inside ApiService class

  Stream<StoreSettings> getSettingsStream() async* {
    // 1. Yield an initial empty/default setting immediately so the UI shows something
    // yield StoreSettings(); // Optional: Uncomment if you want instant load with defaults

    while (true) {
      try {
        final settings = await getSettings();
        yield settings;
      } catch (e) {
        print("Error fetching settings: $e");
        // Do NOT yield error here, just keep the previous state valid.
        // If this is the FIRST attempt, the UI is still waiting.
        // We can yield a default object on failure if needed:
        // yield StoreSettings();
      }
      // Wait before next poll
      await Future.delayed(
          const Duration(minutes: 5)); // Increased to 5 mins to save resources
    }
  }

  Future<Map<String, dynamic>> getStoreDetails() async {
    final uri = _buildUri('settings');
    final response = await http.get(uri, headers: await _getHeaders());
    return _handleResponse(response);
  }

  Future<void> updateSettings(Map<String, dynamic> data) async {
    final uri = _buildUri('settings');
    final body = jsonEncode(data);
    await http.put(uri, headers: await _getHeaders(), body: body);
  }

  Future<void> updateUserProfile(Map<String, dynamic> data) async {
    final uri = _buildUri('settings');
    final body = jsonEncode(data);
    await http.put(uri, headers: await _getHeaders(), body: body);
  }

  Future<DateTime?> getLastBackupDate() async {
    final uri = _buildUri('settings/backup');
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    if (json['lastBackupDate'] == null) return null;
    return DateTime.parse(json['lastBackupDate']);
  }

  Future<void> createBackup() async {
    final uri = _buildUri('settings/backup');
    await http.post(uri, headers: await _getHeaders());
  }

  Future<void> restoreBackup() async {
    final uri = _buildUri('settings/backup');
    await http.put(uri, headers: await _getHeaders());
  }

  Future<String> uploadStoreLogo(File imageFile) async {
    final uri = _buildUri('settings/logo-upload');
    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer ${await _getAuthToken()}'
      ..files.add(await http.MultipartFile.fromPath(
        'logo',
        imageFile.path,
      ));

    final response = await request.send();
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(responseBody);
      return json['logoUrl'];
    } else {
      throw Exception('Failed to upload logo: $responseBody');
    }
  }

  // ---
  // --- ACTIVITY LOG
  // ---
// Inside getActivityLogs method
  Future<List<ActivityLog>> getActivityLogs({
    String? userId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final uri = _buildUri('settings/activity-log', {
      if (userId != null) 'userId': userId,
      if (startDate != null) 'startDate': startDate.toIso8601String(),
      if (endDate != null) 'endDate': endDate.toIso8601String(),
    });

    final response = await http.get(uri, headers: await _getHeaders());

    // --- ADD THIS DEBUG PRINT ---
    print("Activity Logs Response: ${response.body}");
    // ---------------------------

    final json = _handleResponse(response);

    // Ensure 'logs' matches the key in the print output above
    final logsList = (json['logs'] as List? ?? [])
        .map<ActivityLog>(
            (item) => ActivityLog.fromJson(item as Map<String, dynamic>))
        .toList();
    return logsList;
  }

  // ---
  // --- MESSAGES
  // ---
  Future<MessagesPageData> getMessages() async {
    final [notificationsJson, announcementsJson] = await Future.wait<dynamic>([
      _handleResponse(await http.get(
          _buildUri('messages', {'tab': 'notifications'}),
          headers: await _getHeaders())),
      _handleResponse(await http.get(
          _buildUri('messages', {'tab': 'announcements'}),
          headers: await _getHeaders())),
    ]);

    return MessagesPageData(
      notifications: (notificationsJson as List? ?? [])
          .map<AppNotification>(
              (item) => AppNotification.fromJson(item as Map<String, dynamic>))
          .toList(),
      announcements: (announcementsJson as List? ?? [])
          .map<AppNotification>(
              (item) => AppNotification.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> markNotificationAsRead(String notificationId) async {
    final uri = _buildUri('messages');
    final body = jsonEncode({
      'type': 'mark_notification_read',
      'notificationId': notificationId,
    });
    await http.put(uri, headers: await _getHeaders(), body: body);
  }

  Future<void> createSupportTicket(String subject, String message) async {
    final uri = _buildUri('support');
    final body = jsonEncode({
      'type': 'new_support_ticket',
      'subject': subject,
      'message': message,
    });
    await http.post(uri, headers: await _getHeaders(), body: body);
  }

  // =========================================================================
  // == NEWLY ADDED: DRAFTS MANAGEMENT (Moving Logic Out of UI)
  // =========================================================================

// =========================================================================
  // == NEWLY ADDED: PRINTER SUPPORT
  // =========================================================================

  /// Sends receipt commands to a connected printer.
  Future<void> printReceipt(SaleTransaction sale) async {
    // TODO: Implement Bluetooth/Thermal printing here.
    print("Printing receipt for sale: ${sale.saleId} (Feature Placeholder)");
    await Future.delayed(
        const Duration(milliseconds: 500)); // Simulate printing
  }

  // =========================================================================
  // == NEWLY ADDED: DRAFTS MANAGEMENT (HTTP / ONE TRUTH)
  // =========================================================================

  /// Saves a sale draft to the API (Web & Mobile share this).
  Future<void> saveDraft(Map<String, dynamic> draftData,
      {String? draftId}) async {
    final uri = _buildUri('drafts');

    // The API route expects the ID inside the body to know it's an update
    if (draftId != null) {
      draftData['id'] = draftId;
    }

    final body = jsonEncode(draftData);
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    _handleResponse(response); // Checks for errors automatically
  }

  // NEW: Fetch drafts from API
  Future<List<dynamic>> getDrafts() async {
    final uri = _buildUri('drafts');
    final response = await http.get(uri, headers: await _getHeaders());
    final json = _handleResponse(response);
    return json['drafts'] ?? [];
  }

  // NEW: Delete draft via API
  Future<void> deleteDraft(String id) async {
    final uri = _buildUri('drafts', {'id': id});
    await http.delete(uri, headers: await _getHeaders());
  }

  /// Fetches drafts from the API.
  Future<List<Map<String, dynamic>>> getDraftsLegacy() async {
    // Kept for backward compatibility if needed, or redirect to getDrafts
    final result = await getDrafts();
    return result.map((e) => e as Map<String, dynamic>).toList();
  }

  Future<Map<String, dynamic>> registerStore({
    required String phone,
    required String password,
    required String name,
    required String businessName,
    required String address,
    required String businessType,
    required String uid,
    required List<String> currencies,
  }) async {
    final uri = _buildUri('register');
    final body = jsonEncode({
      'phone': phone,
      'password': password,
      'name': name,
      'businessName': businessName,
      'address': address,
      'businessType': businessType,
      'uid': uid,
      'currencies': currencies,
    });
    final response =
        await http.post(uri, headers: await _getHeaders(), body: body);
    return _handleResponse(response);
  }

  // lib/services/api_service.dart

  // 👇 PASTE IT HERE, JUST BEFORE THE END OF THE CLASS
  // Inside ApiService class
} // <--- This is the end of the class

// =========================================================================
// == MODEL FIXES & UTILS
// =========================================================================

class AnalyticsOverview {
  final double totalIncome;
  final double totalExpenses;
  final double netProfit;
  final double salesGrowth;
  final double outstandingDebits;

  AnalyticsOverview({
    required this.totalIncome,
    required this.totalExpenses,
    required this.netProfit,
    required this.salesGrowth,
    required this.outstandingDebits,
  });

  factory AnalyticsOverview.fromJson(Map<String, dynamic> json) {
    final pnl = json['pnl'] ?? {};
    return AnalyticsOverview(
      totalIncome: (pnl['totalIncome'] as num?)?.toDouble() ?? 0.0,
      totalExpenses: (pnl['totalExpenses'] as num?)?.toDouble() ?? 0.0,
      netProfit: (pnl['netProfit'] as num?)?.toDouble() ?? 0.0,
      salesGrowth: (json['salesGrowth'] as num?)?.toDouble() ?? 0.0,
      outstandingDebits: (json['outstandingDebits'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

extension StoreSettingsFromMap on StoreSettings {
  static StoreSettings fromMap(Map<String, dynamic> data) {
    return StoreSettings(
      currencies: List<String>.from(data['currencies'] ?? ['USD', 'SLSH']),
      language: data['language'] ?? 'en',
      logoUrl: data['logoUrl'],
      invoiceTemplate: data['invoiceTemplate'] ?? 'default',
      isDarkMode: data['isDarkMode'] ?? false,
      primaryColorValue: data['primaryColorValue'] ?? 0xFF0b65dd,
    );
  }
}

class FinancialTransaction {
  final String id;
  final String description;
  final String category;
  final double amount;
  final String type;
  final Timestamp createdAt;

  FinancialTransaction({
    required this.id,
    required this.description,
    required this.category,
    required this.amount,
    required this.type,
    required this.createdAt,
  });

  factory FinancialTransaction.fromJson(Map<String, dynamic> json,
      {required String type}) {
    String desc = 'N/A';

    if (json['description'] != null &&
        json['description'].toString().isNotEmpty) {
      desc = json['description'];
    } else if (json['notes'] != null && json['notes'].toString().isNotEmpty) {
      desc = json['notes'];
    } else if (json['customerName'] != null &&
        json['customerName'].toString().isNotEmpty) {
      desc = json['customerName'];
    } else {
      desc = json['category'] ?? 'Unknown Transaction';
    }

    return FinancialTransaction(
      id: json['id'] ?? '',
      description: desc,
      category: json['category'] ?? 'Uncategorized',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      type: type,
      createdAt: _timestampFromJson(json['createdAt']),
    );
  }
}

/// Custom exception to handle API errors.
class ApiException implements Exception {
  final String message;
  final int statusCode;

  ApiException(this.message, this.statusCode);

  @override
  String toString() {
    return 'ApiException: $message (Status $statusCode)';
  }
}

class InventoryStats {
  final String? topCategory;
  final double highestPrice;

  InventoryStats({this.topCategory, required this.highestPrice});

  factory InventoryStats.fromJson(Map<String, dynamic> json) {
    return InventoryStats(
      topCategory: json['topCategory'],
      highestPrice: (json['highestPrice'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
// =============================================================================
// PASTE AT THE VERY BOTTOM OF api_service.dart
// =============================================================================

class SafeParser {
  /// Fixes "Unknown" by checking multiple possible name keys from the API
  static String str(dynamic value, [String fallback = 'Unknown']) {
    if (value == null) return fallback;
    if (value is String && value.trim().isEmpty) return fallback;
    if (value is Map) {
      // Look for any key that represents a name
      return value['userName'] ??
          value['name'] ??
          value['customerName'] ??
          fallback;
    }
    return value.toString();
  }

  /// Fixes "0" by stripping currency symbols and handling nested JSON objects
  static double numVal(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      // Strips symbols like '$', 'Sh', or ',' before parsing
      String clean = value.replaceAll(RegExp(r'[^0-9.]'), '');
      return double.tryParse(clean) ?? 0.0;
    }
    if (value is Map) {
      // If the API sends a currency map {"USD": 10}, take the first value
      return numVal(value.values.first);
    }
    return 0.0;
  }
}

class StaffPerformance {
  final String userName;
  final double total;
  final int count;
  StaffPerformance(
      {required this.userName, required this.total, required this.count});
  factory StaffPerformance.fromJson(Map<String, dynamic> json) =>
      StaffPerformance(
          userName: SafeParser.str(json['name']),
          total: SafeParser.numVal(json['total']),
          count: 0);
}

class TransactionDetail {
  final String description;
  final double amount;
  final Timestamp timestamp;
  TransactionDetail(
      {required this.description,
      required this.amount,
      required this.timestamp});
}

class ProductInsight {
  final String name;
  final double value;
  ProductInsight({required this.name, required this.value});
}

class AnalyticsMetric {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isGrowth;
  final String type;
  AnalyticsMetric(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color,
      required this.isGrowth,
      required this.type});
}
