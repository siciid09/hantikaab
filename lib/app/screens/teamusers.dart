import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/providers/brach.dart'; // Import your branch provider

// =========================================================================
// == 1. TEAM MEMBER MODEL (UPDATED WITH BRANCHID)
// =========================================================================
class TeamMember {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String status;
  final String branchId; // 🔥 FIX 3: Added branchId field

  TeamMember({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.status,
    required this.branchId,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json, {String? id}) {
    return TeamMember(
      id: id ?? json['id'] ?? '',
      name: json['name'] ?? 'Magac la’aan',
      email: json['email'] ?? 'Iimayl la’aan',
      phone: json['phone'] ?? 'Taleefan la’aan',
      role: json['role'] ?? 'user',
      status: json['status'] ?? 'pending',
      // 🔥 PAYLOAD PARITY: Read assignedBranchId exactly as saved by api_hr-route.ts
      branchId: json['assignedBranchId'] ?? json['branchId'] ?? 'all',
    );
  }
}

// =========================================================================
// == 2. MAIN TEAM MANAGEMENT SCREEN
// =========================================================================
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  late ApiService _apiService;
  late Future<HRPageData> _membersFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apiService = Provider.of<ApiService>(context, listen: false);
    _refreshMembers();
  }

  void _refreshMembers() {
    setState(() {
      _membersFuture = _apiService.getTeamMembers();
    });
  }

  Future<void> _handleRoleUpdate(String memberId, String newRole) async {
    try {
      await _apiService.updateTeamMember(memberId, {'role': newRole});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Role updated to ${newRole.toUpperCase()}')),
        );
      }
      _refreshMembers();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: ${e.message}'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _handleRemoveMember(String memberId) async {
    try {
      final bool? shouldDelete = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Xaqiijin',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          content: Text('Ma hubtaa inaad tirtirto xubintan?',
              style: GoogleFonts.poppins()),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child:
                  Text('Maya', style: GoogleFonts.poppins(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Haa, Tirtir',
                  style: GoogleFonts.poppins(color: Colors.white)),
            ),
          ],
        ),
      );

      if (shouldDelete == true) {
        await _apiService.deleteTeamMember(memberId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('User deleted successfully.'),
                backgroundColor: Colors.green),
          );
        }
        _refreshMembers();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context);
    final currentUserRole = authProvider.user?.role ?? 'user';

    // 🔥 FIX 2: Security check - Only Admins or Managers can enter
    final bool canManage =
        currentUserRole == 'admin' || currentUserRole == 'manager';

    if (!canManage) {
      return Scaffold(
        appBar: AppBar(title: const Text('Access Denied')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Ionicons.lock_closed_outline,
                  size: 80, color: Colors.red),
              const SizedBox(height: 16),
              Text("Security Restriction",
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const Text("Only Admins or Managers can view this page."),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Team Management',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
              onPressed: _refreshMembers,
              icon: const Icon(Ionicons.refresh_outline))
        ],
      ),
      body: FutureBuilder<HRPageData>(
        future: _membersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }

          final members = snapshot.data?.employees ?? [];

          if (members.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Ionicons.people_outline,
                      size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text("No team members yet",
                      style: GoogleFonts.poppins(color: Colors.grey[600])),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: members.length,
            padding: const EdgeInsets.only(bottom: 100),
            itemBuilder: (context, index) {
              final member = members[index];
              return _TeamMemberCard(
                member: member,
                canManage: canManage,
                onRemove: () => _handleRemoveMember(member.id),
                onRoleChanged: (newRole) {
                  if (newRole != null) _handleRoleUpdate(member.id, newRole);
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (authProvider.canAddUser()) {
            _showAddMemberSheet(context, _apiService).then((didAdd) {
              if (didAdd == true) _refreshMembers();
            });
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text("Upgrade your plan to add more users.")),
            );
          }
        },
        label: const Text('Add Member'),
        icon: const Icon(Ionicons.add),
      ),
    );
  }
}

// =========================================================================
// == 3. TEAM MEMBER CARD (WITH BRANCH RE-ASSIGNMENT)
// =========================================================================
class _TeamMemberCard extends StatelessWidget {
  final TeamMember member;
  final bool canManage;
  final VoidCallback onRemove;
  final Function(String?) onRoleChanged;

  const _TeamMemberCard({
    required this.member,
    required this.canManage,
    required this.onRemove,
    required this.onRoleChanged,
  });

  @override
  Widget build(BuildContext context) {
    final List<String> roles = ['admin', 'manager', 'hr', 'cashier', 'user'];
    final branchProv = Provider.of<BranchProvider>(context);
    final api = Provider.of<ApiService>(context, listen: false);

    // Find assigned branch name
    String branchName = "No Branch";
    try {
      branchName =
          branchProv.branches.firstWhere((b) => b.id == member.branchId).name;
    } catch (_) {}

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor:
                      Theme.of(context).primaryColor.withOpacity(0.1),
                  child: Text(member.name[0].toUpperCase(),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).primaryColor)),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(member.name,
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      Text("${member.phone} • ${member.role.toUpperCase()}",
                          style:
                              TextStyle(fontSize: 12, color: Colors.grey[600])),
                    ],
                  ),
                ),
                if (canManage)
                  IconButton(
                      icon: const Icon(Ionicons.trash_outline,
                          color: Colors.red, size: 22),
                      onPressed: onRemove)
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            if (canManage) ...[
              Row(
                children: [
                  // ROLE PICKER
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: roles.contains(member.role) ? member.role : 'user',
                      decoration: const InputDecoration(
                          labelText: 'Change Role', border: InputBorder.none),
                      items: roles
                          .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold))))
                          .toList(),
                      onChanged: onRoleChanged,
                    ),
                  ),
                  const SizedBox(width: 15),
                  // 🔥 FIX 3: BRANCH RE-ASSIGN DROPDOWN
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: member.branchId.isEmpty ? null : member.branchId,
                      decoration: const InputDecoration(
                          labelText: 'Change Branch', border: InputBorder.none),
                      hint: const Text("Assign Branch",
                          style: TextStyle(fontSize: 12)),
                      items: branchProv.branches
                          .map((b) => DropdownMenuItem(
                              value: b.id,
                              child: Text(b.name,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold))))
                          .toList(),
                      onChanged: (newBranchId) async {
                        if (newBranchId != null) {
                          await api.updateTeamMember(
                              // 🔥 PAYLOAD PARITY
                              member.id,
                              {'assignedBranchId': newBranchId});
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text("Branch reassigned successfully!")));
                        }
                      },
                    ),
                  ),
                ],
              )
            ] else
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text("Branch: $branchName",
                      style: TextStyle(
                          color: Colors.blue[800],
                          fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// == 4. ADD MEMBER SHEET (LIFTED UI + BRANCH SELECTOR)
// =========================================================================
Future<bool?> _showAddMemberSheet(BuildContext context, ApiService apiService) {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();

  String selectedRole = 'user';
  String? selectedBranchId; // 🔥 Store branch selection
  bool isSaving = false;
  bool obscurePassword = true;

  // Get branches to populate dropdown
  final branches = Provider.of<BranchProvider>(context, listen: false).branches;

  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (context) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setModalState) {
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              // 🔥 FIX 1: LIFTED BOTTOM PADDING (80px) to clear the Main App Nav Bar
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 80),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                          width: 50,
                          height: 5,
                          decoration: BoxDecoration(
                              color: Colors.grey[300],
                              borderRadius: BorderRadius.circular(10))),
                    ),
                    const SizedBox(height: 20),
                    Text('New Team Member',
                        style: GoogleFonts.poppins(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 24),

                    // Name Field
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: const Icon(Ionicons.person_outline),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12))),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),

                    // Phone Field
                    TextFormField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                          labelText: 'Phone Number',
                          prefixIcon: const Icon(Ionicons.call_outline),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12))),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),

                    // Password Field
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Login Password',
                        prefixIcon: const Icon(Ionicons.lock_closed_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        suffixIcon: IconButton(
                            icon: Icon(obscurePassword
                                ? Ionicons.eye_off_outline
                                : Ionicons.eye_outline),
                            onPressed: () => setModalState(
                                () => obscurePassword = !obscurePassword)),
                      ),
                      validator: (v) =>
                          (v != null && v.length < 6) ? 'Min 6 chars' : null,
                    ),
                    const SizedBox(height: 16),

                    // Role Selector
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: InputDecoration(
                          labelText: 'System Role',
                          prefixIcon: const Icon(Ionicons.shield_outline),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12))),
                      items: ['admin', 'manager', 'hr', 'cashier', 'user']
                          .map((r) => DropdownMenuItem(
                              value: r, child: Text(r.toUpperCase())))
                          .toList(),
                      onChanged: (v) => setModalState(() => selectedRole = v!),
                    ),
                    const SizedBox(height: 16),

                    // 🔥 FIX 3: BRANCH SELECTOR (Mandatory)
                    DropdownButtonFormField<String>(
                      value: selectedBranchId,
                      decoration: InputDecoration(
                          labelText: 'Assign to Branch',
                          prefixIcon: const Icon(Ionicons.business_outline),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12))),
                      items: branches
                          .map((b) => DropdownMenuItem(
                              value: b.id, child: Text(b.name)))
                          .toList(),
                      hint: const Text("Select Branch"),
                      validator: (v) =>
                          v == null ? 'Please select a branch' : null,
                      onChanged: (v) =>
                          setModalState(() => selectedBranchId = v!),
                    ),

                    const SizedBox(height: 30),

                    // Save Button
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 55),
                          backgroundColor: const Color(0xFF0D47A1),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;

                              // ✅ Password length check
                              if (passwordController.text.trim().length < 6) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Password must be at least 6 characters.'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }

                              setModalState(() => isSaving = true);

                              try {
                                await apiService.addTeamMember({
                                  'name': nameController.text.trim(),
                                  'phone': phoneController.text.trim(),
                                  'email':
                                      "${phoneController.text.trim()}@hantikaab.com",
                                  'role': selectedRole,
                                  'assignedBranchId': selectedBranchId,
                                  'password': passwordController.text.trim(),
                                });

                                if (context.mounted) {
                                  Navigator.pop(context, true);
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString())),
                                  );
                                }
                              } finally {
                                if (context.mounted) {
                                  setModalState(() => isSaving = false);
                                }
                              }
                            },
                      icon: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Ionicons.add),
                      label: Text(isSaving ? 'CREATING...' : 'ADD TEAM MEMBER',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white)),
                    )
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
