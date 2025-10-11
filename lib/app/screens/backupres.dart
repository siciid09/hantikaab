// lib/app/screens/backupres.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:hantikaab/app/auth/authprovider.dart';

// UPDATE: A new service class to handle all the backend logic for backup and restore.
class BackupRestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final String storeId;

  BackupRestoreService({required this.storeId});

  /// Gets the reference to the user's backup file in Firebase Storage.
  Reference _getBackupFileRef() {
    return _storage.ref('backups/$storeId/hantikaab_backup.json');
  }

  /// Fetches metadata for the last backup, including the date it was created.
  Future<DateTime?> getLastBackupDate() async {
    if (storeId.isEmpty) return null;
    try {
      final metadata = await _getBackupFileRef().getMetadata();
      return metadata.timeCreated;
    } catch (e) {
      // If the file doesn't exist, an exception is thrown. We return null.
      print("No backup found: $e");
      return null;
    }
  }

  /// Performs the backup operation.
  Future<void> createBackup() async {
    if (storeId.isEmpty) throw Exception("Store ID is not available.");

    final collectionsToBackup = [
      'products',
      'sales',
      'debts',
      'incomes',
      'expenses',
      'notes',
      'categories',
    ];

    Map<String, List<Map<String, dynamic>>> backupData = {};

    for (String collectionName in collectionsToBackup) {
      final snapshot = await _firestore
          .collection(collectionName)
          .where('storeId', isEqualTo: storeId)
          .get();

      backupData[collectionName] = snapshot.docs.map((doc) {
        // We store the ID within the document data itself for easier restore.
        var data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    }

    // Convert the map to a JSON string.
    final jsonString = jsonEncode(backupData);
    // Convert the JSON string to bytes (Uint8List).
    final fileData = Uint8List.fromList(utf8.encode(jsonString));

    // Upload the byte data to Firebase Storage.
    await _getBackupFileRef().putData(fileData);
  }

  /// Performs the restore operation.
  Future<void> restoreFromBackup() async {
    if (storeId.isEmpty) throw Exception("Store ID is not available.");

    // Download the backup file data.
    final fileData = await _getBackupFileRef().getData();
    if (fileData == null) throw Exception("Backup file is empty or corrupted.");

    // Decode the data and parse the JSON.
    final jsonString = utf8.decode(fileData);
    final backupData = jsonDecode(jsonString) as Map<String, dynamic>;

    final WriteBatch batch = _firestore.batch();

    // Iterate through each collection in the backup data.
    for (String collectionName in backupData.keys) {
      final List<dynamic> documents = backupData[collectionName];

      // First, delete all existing documents in this collection for the store.
      final existingDocsSnapshot = await _firestore
          .collection(collectionName)
          .where('storeId', isEqualTo: storeId)
          .get();
      for (var doc in existingDocsSnapshot.docs) {
        batch.delete(doc.reference);
      }

      // Second, add the backed-up documents.
      for (var docData in documents) {
        final docId = docData['id'] as String;
        // Remove the temporary 'id' field before writing back to Firestore.
        docData.remove('id');
        final docRef = _firestore.collection(collectionName).doc(docId);
        batch.set(docRef, docData);
      }
    }

    // Commit all batched operations at once.
    await batch.commit();
  }
}

// Main Backup & Restore Screen Widget
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  // UPDATE: Use the new service class.
  late BackupRestoreService _backupService;
  DateTime? _lastBackupDate;
  bool _isBackingUp = false;
  bool _isRestoring = false;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final storeId =
          Provider.of<AppAuthProvider>(context, listen: false).storeId ?? '';
      _backupService = BackupRestoreService(storeId: storeId);
      _fetchLastBackupDate();
      _isInitialized = true;
    }
  }

  Future<void> _fetchLastBackupDate() async {
    final date = await _backupService.getLastBackupDate();
    if (mounted) {
      setState(() {
        _lastBackupDate = date;
      });
    }
  }

  // UPDATE: Replaced simulation with a real call to the service.
  Future<void> _handleBackup() async {
    setState(() => _isBackingUp = true);
    try {
      await _backupService.createBackup();
      await _fetchLastBackupDate(); // Refresh the date after backup
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Data backup completed successfully!'),
              backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Backup failed: ${e.toString()}'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBackingUp = false);
      }
    }
  }

  // UPDATE: Replaced simulation with a real call to the service.
  Future<void> _handleRestore() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Confirm Restore', style: GoogleFonts.poppins()),
        content: const Text(
            'Are you sure? This will overwrite all current data in the app with the data from your last backup. This action cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Yes, Restore Now',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isRestoring = true);
      try {
        await _backupService.restoreFromBackup();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Data has been restored successfully!'),
                backgroundColor: Colors.blue),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Restore failed: ${e.toString()}'),
                backgroundColor: Colors.red),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isRestoring = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text('Backup & Restore',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Backup Card
          Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Data Backup',
                      style: GoogleFonts.poppins(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'Create a secure backup of all your data, including sales, invoices, products, and customers, to the cloud.',
                    style: GoogleFonts.poppins(
                        color: Colors.grey.shade600, fontSize: 15),
                  ),
                  const Divider(height: 32),
                  ListTile(
                    leading: const Icon(Ionicons.calendar_outline,
                        color: Colors.grey),
                    title:
                        Text('Last Backup Date', style: GoogleFonts.poppins()),
                    subtitle: Text(
                        _lastBackupDate != null
                            ? DateFormat('dd MMM yyyy, hh:mm a')
                                .format(_lastBackupDate!)
                            : 'No backup yet',
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: _isBackingUp
                        ? const Center(child: CircularProgressIndicator())
                        : ElevatedButton.icon(
                            onPressed: _handleBackup,
                            icon: const Icon(Ionicons.cloud_upload_outline,
                                color: Colors.white),
                            label: Text('Back Up Now',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    fontSize: 16)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).primaryColor,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Restore Card
          Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Restore Data',
                      style: GoogleFonts.poppins(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade300)),
                    child: Row(
                      children: [
                        Icon(Ionicons.warning_outline,
                            color: Colors.orange.shade800),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Restoring from a backup will replace all current data.',
                            style: GoogleFonts.poppins(
                                color: Colors.orange.shade900,
                                fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: _isRestoring
                        ? const Center(child: CircularProgressIndicator())
                        // UPDATE: Button is disabled if no backup exists.
                        : OutlinedButton.icon(
                            onPressed:
                                _lastBackupDate == null ? null : _handleRestore,
                            icon: const Icon(Ionicons.cloud_download_outline),
                            label: Text('Restore from Last Backup',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side: const BorderSide(color: Colors.red),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
