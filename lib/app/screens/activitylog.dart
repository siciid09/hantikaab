// lib/app/screens/activitylog.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';

// --- ADDED: ApiService and its models ---
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/screens/teamusers.dart' show TeamMember;

// =========================================================================
// == DATA MODELS
// =========================================================================

/// Model for a single activity log entry.
class ActivityLog {
  final String id;
  final String description;
  final String userName;
  final String userId;
  final Timestamp timestamp;

  ActivityLog({
    required this.id,
    required this.description,
    required this.userName,
    required this.userId,
    required this.timestamp,
  });

  factory ActivityLog.fromJson(Map<String, dynamic> json) {
    return ActivityLog(
      id: json['id'] ?? '',
      description: json['description'] ?? 'No description',
      userName: json['userName'] ?? 'Unknown User',
      userId: json['userId'] ?? '',
      timestamp: _timestampFromJson(json['timestamp']),
    );
  }
}

// --- HELPER: Parses Timestamps from API ---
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

// =========================================================================
// == MAIN ACTIVITY LOG SCREEN
// =========================================================================
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  late ApiService _apiService;
  late Future<HRPageData> _teamMembersFuture;
  late Future<List<ActivityLog>> _logsFuture;

  String? _errorMessage;

  // Filter state variables
  TeamMember? _selectedUser;
  DateTimeRange? _dateFilter;

  @override
  void initState() {
    super.initState();

    // --- FIX START ---
    // Initialize the date filter to the last 30 days.
    // This prevents the API from receiving null dates and returning empty lists.
    _dateFilter = DateTimeRange(
      start: DateTime.now().subtract(const Duration(days: 30)),
      end: DateTime.now(),
    );
    // --- FIX END ---

    // Initialize with empty futures to avoid null errors before dependency injection
    _teamMembersFuture = Future.value(HRPageData(employees: []));
    _logsFuture = Future.value([]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final storeId = authProvider.storeId ?? '';

    if (storeId.isNotEmpty) {
      _apiService = Provider.of<ApiService>(context, listen: false);
      _teamMembersFuture = _apiService.getTeamMembers();
      _fetchActivities();
    } else {
      setState(() {
        _errorMessage = "Could not identify your store. Please log in again.";
      });
    }
  }

  /// Refreshes the activity log based on current filters.
  /// Refreshes the activity log based on current filters.
  Future<void> _fetchActivities() async {
    setState(() {
      _errorMessage = null;
      _logsFuture = _apiService.getActivityLogs(
        userId: _selectedUser?.id,
        startDate: _dateFilter?.start,
        endDate: _dateFilter?.end,
      );
    });
  }

  /// Called when a filter is changed.
  void _onFilterChanged() {
    _fetchActivities();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Activity Log", style: GoogleFonts.poppins()),
      ),
      body: Column(
        children: [
          // User Filter Section
          FutureBuilder<HRPageData>(
            future: _teamMembersFuture,
            builder: (context, snapshot) {
              final users = snapshot.data?.employees ?? [];
              final isLoadingUsers =
                  snapshot.connectionState == ConnectionState.waiting;
              return _buildFilterSection(users, isLoadingUsers);
            },
          ),

          // Logs List
          Expanded(
            child: RefreshIndicator(
              onRefresh: _fetchActivities,
              child: _buildActivityList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection(List<TeamMember> users, bool isLoadingUsers) {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Row(
        children: [
          Expanded(
            child: _buildUserFilterDropdown(users, isLoadingUsers),
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(Ionicons.calendar_outline),
            tooltip: "Filter by Date",
            onPressed: () async {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 1)),
                initialDateRange: _dateFilter,
              );
              if (picked != null && picked != _dateFilter) {
                setState(() => _dateFilter = picked);
                _onFilterChanged();
              }
            },
          ),
          // Clear Date Filter Button (Only shows if filter is active)
          if (_dateFilter != null)
            IconButton(
              icon: const Icon(Ionicons.close, color: Colors.red),
              tooltip: "Clear Date Filter",
              onPressed: () {
                // When clearing, we can either set to null or reset to defaults.
                // Resetting to default (30 days) is usually safer for UX.
                setState(() {
                  _dateFilter = DateTimeRange(
                    start: DateTime.now().subtract(const Duration(days: 30)),
                    end: DateTime.now(),
                  );
                });
                _onFilterChanged();
              },
            ),
        ],
      ),
    );
  }

  Widget _buildUserFilterDropdown(List<TeamMember> users, bool isLoadingUsers) {
    if (isLoadingUsers) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: 'User',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        ),
        child: const Text("Loading users..."),
      );
    }

    return DropdownButtonFormField<TeamMember?>(
      value: _selectedUser,
      hint: const Text("All Users"),
      decoration: InputDecoration(
        labelText: 'User',
        prefixIcon: const Icon(Ionicons.person_outline),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: [
        const DropdownMenuItem<TeamMember?>(
          value: null,
          child: Text("All Users"),
        ),
        ...users.map((member) {
          return DropdownMenuItem<TeamMember?>(
            value: member,
            child: Text(member.name, overflow: TextOverflow.ellipsis),
          );
        }).toList(),
      ],
      onChanged: (TeamMember? newValue) {
        setState(() {
          _selectedUser = newValue;
        });
        _onFilterChanged();
      },
    );
  }

  Widget _buildActivityList() {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(_errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red, fontSize: 16)),
        ),
      );
    }

    return FutureBuilder<List<ActivityLog>>(
      future: _logsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                  "Error: ${snapshot.error}\n\n(This can happen if a Firestore Index is missing. Check your API logs.)",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 16)),
            ),
          );
        }

        final activities = snapshot.data ?? [];

        if (activities.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Ionicons.file_tray_outline,
                    size: 60, color: Colors.grey),
                const SizedBox(height: 16),
                Text(
                  "No Activity Found",
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  "Try adjusting the date filters or perform an action.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(color: Colors.grey.shade600),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          itemCount: activities.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final activity = activities[index];
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.blue.shade50,
                child: Icon(
                  _getActivityIcon(activity.description),
                  color: Colors.blue.shade800,
                  size: 20,
                ),
              ),
              title: Text(
                activity.description,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                '${activity.userName} • ${DateFormat.yMMMd().add_jm().format(activity.timestamp.toDate())}',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
            );
          },
        );
      },
    );
  }

  IconData _getActivityIcon(String description) {
    String descLower = description.toLowerCase();
    if (descLower.contains('sale')) return Ionicons.cart_outline;
    if (descLower.contains('product')) return Ionicons.cube_outline;
    if (descLower.contains('added')) return Ionicons.add_circle_outline;
    if (descLower.contains('updated')) return Ionicons.create_outline;
    if (descLower.contains('deleted')) return Ionicons.trash_outline;
    if (descLower.contains('login')) return Ionicons.log_in_outline;
    return Ionicons.document_text_outline;
  }
}
