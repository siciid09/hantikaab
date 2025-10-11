// lib/app/screens/teamusers.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/firebase_options.dart';
import 'package:provider/provider.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/subscribtion.dart'; // For navigation

// =========================================================================
// == DATA MODELS & SERVICES
// =========================================================================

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

  factory TeamMember.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return TeamMember(
      id: doc.id,
      name: data['name'] ?? 'Magac la’aan',
      email: data['email'] ?? 'Iimayl la’aan',
      phone: data['phone'] ?? 'Taleefan la’aan',
      role: data['role'] ?? 'user',
      status: data['status'] ?? 'pending',
    );
  }
}

class TeamService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String storeId;

  TeamService({required this.storeId});

  Stream<List<TeamMember>> getTeamMembers() {
    return _firestore
        .collection('users')
        .where('storeId', isEqualTo: storeId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => TeamMember.fromFirestore(doc)).toList());
  }

  Future<void> removeMember(String memberId) async {
    await _firestore.collection('users').doc(memberId).delete();
  }
}

// =========================================================================
// == MAIN TEAM SCREEN WIDGET
// =========================================================================

class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    final userRole = authProvider.user?.role;
    final storeId = authProvider.storeId;

    // --- PERMISSION CHECK: ONLY ADMINS CAN ACCESS THIS PAGE ---
    if (userRole != 'admin') {
      return Scaffold(
        appBar: AppBar(
          title: Text('Access Denied', style: GoogleFonts.poppins()),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Ionicons.shield_outline, size: 80, color: Colors.red),
              const SizedBox(height: 20),
              Text(
                'Permission Required',
                style: GoogleFonts.poppins(
                    fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Only administrators can manage team members.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 16, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
      );
    }
    // --- END OF PERMISSION CHECK ---

    if (storeId == null) {
      return const Scaffold(body: Center(child: Text("Store not found.")));
    }

    final teamService = TeamService(storeId: storeId);

    return Scaffold(
      appBar: AppBar(
        title: Text('Team Management', style: GoogleFonts.poppins()),
      ),
      body: StreamBuilder<List<TeamMember>>(
        stream: teamService.getTeamMembers(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final members = snapshot.data ?? [];
          return ListView.builder(
            itemCount: members.length,
            itemBuilder: (context, index) {
              return _TeamMemberCard(
                member: members[index],
                onRemove: () => teamService.removeMember(members[index].id),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final authProvider =
              Provider.of<AppAuthProvider>(context, listen: false);

          // Subscription limit check
          if (authProvider.canAddUser()) {
            _showAddMemberSheet(context);
          } else {
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('User Limit Reached'),
                content: const Text(
                    'Please upgrade your plan to add more team members.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('OK'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const SubscriptionScreen(),
                      ));
                    },
                    child: const Text('Upgrade Plan'),
                  )
                ],
              ),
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
// == UI WIDGETS
// =========================================================================

class _TeamMemberCard extends StatelessWidget {
  final TeamMember member;
  final VoidCallback onRemove;

  const _TeamMemberCard({required this.member, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: CircleAvatar(child: Text(member.name[0])),
        title: Text(member.name,
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        subtitle: Text('${member.role.toUpperCase()} • ${member.email}'),
        trailing: IconButton(
          icon: const Icon(Ionicons.trash_outline, color: Colors.red),
          onPressed: onRemove,
        ),
      ),
    );
  }
}

void _showAddMemberSheet(BuildContext context) {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  String selectedRole = 'user';
  bool isSaving = false;

  final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
  final storeId = authProvider.storeId;

  Future<void> _saveMember() async {
    if (!formKey.currentState!.validate()) return;

    // A temporary, secondary Firebase app instance is needed to create a user
    // without logging out the current admin.
    FirebaseApp tempApp = await Firebase.initializeApp(
      name: 'temp_signup',
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseAuth tempAuth = FirebaseAuth.instanceFor(app: tempApp);

    try {
      // 1. Create the user in Firebase Auth
      UserCredential userCredential =
          await tempAuth.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: 'password123', // Set a temporary password
      );
      User? newUser = userCredential.user;

      if (newUser != null) {
        // 2. Add the user to the 'users' collection in Firestore
        await FirebaseFirestore.instance
            .collection('users')
            .doc(newUser.uid)
            .set({
          'name': nameController.text.trim(),
          'email': newUser.email,
          'phone': phoneController.text.trim(),
          'role': selectedRole,
          'storeId': storeId,
          'status': 'approved',
          'createdAt': FieldValue.serverTimestamp(),
        });

        // 3. Send them a password reset email so they can set their own password
        await tempAuth.sendPasswordResetEmail(email: newUser.email!);

        Navigator.of(context).pop(); // Close the bottom sheet
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Team member added successfully! A password setup email has been sent.')),
        );
      }
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.message}')),
      );
    } finally {
      // 4. Delete the temporary app instance
      await tempApp.delete();
    }
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setModalState) {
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
                    Text('Add New Team Member',
                        style: GoogleFonts.poppins(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Full Name'),
                      validator: (v) => v!.isEmpty ? 'Name is required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: emailController,
                      decoration:
                          const InputDecoration(labelText: 'Email Address'),
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) => v!.isEmpty ? 'Email is required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: phoneController,
                      decoration:
                          const InputDecoration(labelText: 'Phone Number'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: ['admin', 'manager', 'user'].map((String role) {
                        return DropdownMenuItem<String>(
                          value: role,
                          child: Text(role.toUpperCase()),
                        );
                      }).toList(),
                      onChanged: (newValue) {
                        setModalState(() {
                          selectedRole = newValue!;
                        });
                      },
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              setModalState(() => isSaving = true);
                              await _saveMember();
                              setModalState(() => isSaving = false);
                            },
                      icon: isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 3, color: Colors.white))
                          : const Icon(Ionicons.add),
                      label: Text(isSaving ? 'SAVING...' : 'ADD MEMBER'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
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
