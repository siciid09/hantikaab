// lib/app/screens/teamusers.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/services/api_service.dart';
import 'package:hantikaab/app/auth/authprovider.dart';

// --- TeamMember Model ---
class TeamMember {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String status;

  TeamMember({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.status,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json, {String? id}) {
    return TeamMember(
      id: id ?? json['id'] ?? '',
      name: json['name'] ?? 'Magac la’aan',
      email: json['email'] ?? 'Iimayl la’aan',
      phone: json['phone'] ?? 'Taleefan la’aan',
      role: json['role'] ?? 'user',
      status: json['status'] ?? 'pending',
    );
  }
}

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Role updated to $newRole')),
      );
      _refreshMembers();
    } on ApiException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Error: ${e.message}'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _handleRemoveMember(String memberId) async {
    try {
      final bool? shouldDelete = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Xaqiijin', style: GoogleFonts.poppins()),
          content: Text('Ma hubtaa inaad tirtirto xubintan?',
              style: GoogleFonts.poppins()),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child:
                  Text('Maya', style: GoogleFonts.poppins(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Haa', style: GoogleFonts.poppins()),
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
    final canManage =
        currentUserRole == 'admin' || currentUserRole == 'manager';

    if (!canManage) {
      return Scaffold(
        appBar: AppBar(title: const Text('Access Denied')),
        body: const Center(
            child: Text("Only Admins or Managers can view this page.")),
      );
    }

    return Scaffold(
      appBar:
          AppBar(title: Text('Team Management', style: GoogleFonts.poppins())),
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
    final safeRole = roles.contains(member.role.toLowerCase())
        ? member.role.toLowerCase()
        : 'user';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
          child: Text(
            member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).primaryColor),
          ),
        ),
        title: Text(member.name,
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (member.phone.isNotEmpty)
              Text(member.phone,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.grey[600])),
            if (member.email.isNotEmpty &&
                !member.email.endsWith("@hantikaab.com"))
              Text(member.email,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.grey[600])),
          ],
        ),
        trailing: canManage
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: safeRole,
                      items: roles.map((r) {
                        return DropdownMenuItem(
                          value: r,
                          child: Text(r.toUpperCase(),
                              style: GoogleFonts.poppins(
                                  fontSize: 12, fontWeight: FontWeight.w600)),
                        );
                      }).toList(),
                      onChanged: onRoleChanged,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Ionicons.trash_outline,
                        color: Colors.red, size: 20),
                    onPressed: onRemove,
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: Text(
                  member.role.toUpperCase(),
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, color: Colors.grey),
                ),
              ),
      ),
    );
  }
}

Future<bool?> _showAddMemberSheet(BuildContext context, ApiService apiService) {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();

  String selectedRole = 'user';
  bool isSaving = false;
  bool obscurePassword = true;

  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setModalState) {
          Future<void> saveMember() async {
            if (!formKey.currentState!.validate()) return;
            setModalState(() => isSaving = true);

            try {
              // --- FIX: Logic to handle Phone Auth for Team Members ---
              // If email is empty, we generate a placeholder email using the phone number
              // This ensures the backend (Firebase Auth) has an "email" to create the account with.
              String finalEmail = emailController.text.trim();
              if (finalEmail.isEmpty) {
                finalEmail = "${phoneController.text.trim()}@hantikaab.com";
              }

              await apiService.addTeamMember({
                'name': nameController.text.trim(),
                'email': finalEmail,
                'phone': phoneController.text.trim(),
                'role': selectedRole,
                'password': passwordController.text.trim(),
              });

              if (context.mounted) {
                Navigator.of(context).pop(true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Member added successfully!'),
                      backgroundColor: Colors.green),
                );
              }
            } on ApiException catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.message)));
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.toString())));
              }
            } finally {
              if (context.mounted) setModalState(() => isSaving = false);
            }
          }

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    Text('Add New Team Member',
                        style: GoogleFonts.poppins(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: const Icon(Ionicons.person_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Phone (Required)',
                        prefixIcon: const Icon(Ionicons.call_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email (Optional)',
                        hintText: 'Leave empty to use Phone for login',
                        prefixIcon: const Icon(Ionicons.mail_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Ionicons.lock_closed_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        suffixIcon: IconButton(
                          icon: Icon(obscurePassword
                              ? Ionicons.eye_off_outline
                              : Ionicons.eye_outline),
                          onPressed: () => setModalState(
                              () => obscurePassword = !obscurePassword),
                        ),
                      ),
                      validator: (v) => (v != null && v.length < 6)
                          ? 'Must be 6+ chars'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: InputDecoration(
                        labelText: 'Role',
                        prefixIcon:
                            const Icon(Ionicons.shield_checkmark_outline),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      items: ['admin', 'manager', 'hr', 'cashier', 'user']
                          .map((r) => DropdownMenuItem(
                              value: r, child: Text(r.toUpperCase())))
                          .toList(),
                      onChanged: (v) => setModalState(() => selectedRole = v!),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: isSaving ? null : saveMember,
                      icon: isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Ionicons.add),
                      label: Text(isSaving ? 'SAVING...' : 'ADD MEMBER'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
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
