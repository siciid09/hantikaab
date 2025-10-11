import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'package:provider/provider.dart';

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

  factory ActivityLog.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return ActivityLog(
      id: doc.id,
      description: data['description'] ?? 'No description',
      userName: data['userName'] ?? 'Unknown User',
      userId: data['userId'] ?? '',
      timestamp: data['timestamp'] ?? Timestamp.now(),
    );
  }
}

/// Model for a team member (used for the filter dropdown).
class TeamMember {
  final String id;
  final String name;

  TeamMember({required this.id, required this.name});

  factory TeamMember.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return TeamMember(
      id: doc.id,
      name: data['name'] ?? 'Unnamed User',
    );
  }
}

// =========================================================================
// == FIREBASE SERVICES
// =========================================================================

/// Service to handle fetching team members.
class TeamService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  TeamService({required this.storeId});

  Stream<List<TeamMember>> getTeamMembers() {
    if (storeId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => TeamMember.fromFirestore(doc)).toList());
  }
}

/// Service to handle fetching activity logs with filtering and pagination.
class ActivityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  ActivityService({required this.storeId});

  Future<Map<String, dynamic>> getActivities({
    int limit = 20,
    DocumentSnapshot? startAfter,
    String? filterByUserId,
    DateTimeRange? dateRange,
  }) async {
    if (storeId.isEmpty) {
      return {'activities': [], 'lastDoc': null};
    }

    Query query = _firestore
        .collection('activities')
        .where('storeId', isEqualTo: storeId)
        .orderBy('timestamp', descending: true);

    // Apply user filter if one is selected
    if (filterByUserId != null) {
      query = query.where('userId', isEqualTo: filterByUserId);
    }

    // Apply date range filter if one is selected
    if (dateRange != null) {
      query = query
          .where('timestamp', isGreaterThanOrEqualTo: dateRange.start)
          .where('timestamp', isLessThanOrEqualTo: dateRange.end);
    }

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    query = query.limit(limit);

    final snapshot = await query.get();
    final activities =
        snapshot.docs.map((doc) => ActivityLog.fromFirestore(doc)).toList();

    return {
      'activities': activities,
      'lastDoc': snapshot.docs.isNotEmpty ? snapshot.docs.last : null,
    };
  }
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
  late ActivityService _activityService;
  late TeamService _teamService;
  Stream<List<TeamMember>>? _teamMembersStream;

  List<ActivityLog> _activities = [];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _hasMore = true;
  DocumentSnapshot? _lastDoc;
  String? _errorMessage;

  // Filter state variables
  TeamMember? _selectedUser;
  DateTimeRange? _dateFilter;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent * 0.9 &&
          _hasMore &&
          !_isLoading) {
        _fetchActivities();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final storeId = authProvider.storeId ?? '';

    if (storeId.isNotEmpty) {
      _activityService = ActivityService(storeId: storeId);
      _teamService = TeamService(storeId: storeId);
      _teamMembersStream = _teamService.getTeamMembers();
      _fetchActivities(isInitial: true);
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = "Could not identify your store. Please log in again.";
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchActivities({bool isInitial = false}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      if (isInitial) _errorMessage = null;
    });

    if (isInitial) {
      _activities = [];
      _lastDoc = null;
      _hasMore = true;
    }

    try {
      final result = await _activityService.getActivities(
        startAfter: _lastDoc,
        filterByUserId: _selectedUser?.id,
        dateRange: _dateFilter,
      );

      final List<ActivityLog> fetchedActivities = result['activities'];
      if (mounted) {
        setState(() {
          _activities.addAll(fetchedActivities);
          _lastDoc = result['lastDoc'];
          if (fetchedActivities.length < 20) {
            _hasMore = false;
          }
        });
      }
    } catch (e) {
      // This will print the detailed error to the console, including the
      // link to create a Firestore index if that's the problem.
      print("Error fetching activities: $e");
      if (mounted) {
        setState(() {
          _errorMessage =
              "An error occurred. Please check your connection or app's debug console for details.";
        });
      }
    } finally {
      // This block ensures the loading indicator is always turned off.
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onFilterChanged() {
    _fetchActivities(isInitial: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Activity Log", style: GoogleFonts.poppins()),
      ),
      body: Column(
        children: [
          // Use a StreamBuilder for the filters to react to user list changes
          StreamBuilder<List<TeamMember>>(
            stream: _teamMembersStream,
            builder: (context, snapshot) {
              final users = snapshot.data ?? [];
              final isLoadingUsers =
                  snapshot.connectionState == ConnectionState.waiting;
              return _buildFilterSection(users, isLoadingUsers);
            },
          ),
          Expanded(child: _buildActivityList()),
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
          if (_dateFilter != null)
            IconButton(
              icon: const Icon(Ionicons.close, color: Colors.red),
              onPressed: () {
                setState(() => _dateFilter = null);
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
    if (_isLoading && _activities.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(_errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red, fontSize: 16)),
        ),
      );
    }

    if (_activities.isEmpty) {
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
              "Try adjusting the filters or check back later.",
              style: GoogleFonts.poppins(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      itemCount: _activities.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _activities.length) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final activity = _activities[index];
        return ListTile(
          leading: CircleAvatar(
            child: Icon(_getActivityIcon(activity.description)),
          ),
          title: Text(activity.description),
          subtitle: Text(
              '${activity.userName} • ${DateFormat.yMMMd().add_jm().format(activity.timestamp.toDate())}'),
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
