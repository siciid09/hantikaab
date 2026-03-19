// lib/app/screens/tutorials_screen.dart

import 'package:cloud_firestore/cloud_firestore.dart'; // Import Firestore
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

// --- Updated Data Model ---
class TutorialItem {
  final String id;
  final String title;
  final String category; // Maps to Firestore 'tag'
  final String description; // Maps to Firestore 'content'
  final String videoUrl; // Maps to Firestore 'link'
  final List<String> steps; // We will generate this from 'content'

  TutorialItem({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.videoUrl,
    required this.steps,
  });

  // Factory to convert Firestore Document to TutorialItem
  factory TutorialItem.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

    String rawContent = data['content'] ?? '';

    // Logic: If 'content' has new lines, treat them as steps.
    // Otherwise, just make the whole content step 1.
    List<String> parsedSteps = rawContent.contains('\n')
        ? rawContent.split('\n').where((s) => s.trim().isNotEmpty).toList()
        : [];

    return TutorialItem(
      id: doc.id,
      title: data['title'] ?? 'No Title',
      category: data['tag'] ?? 'General',
      description: rawContent,
      videoUrl: data['link'] ?? '',
      steps: parsedSteps,
    );
  }
}

class TutorialsScreen extends StatefulWidget {
  const TutorialsScreen({super.key});

  @override
  State<TutorialsScreen> createState() => _TutorialsScreenState();
}

class _TutorialsScreenState extends State<TutorialsScreen> {
  // We no longer need _mockTutorials. We use a Stream.
  // Change 'tutorials' to whatever your specific collection name is in Firebase
  final Stream<QuerySnapshot> _tutorialsStream = FirebaseFirestore.instance
      .collection('tutorials')
      .orderBy('date', descending: true)
      .snapshots();

  TutorialItem? _selectedTutorial; // Nullable now, as we wait for data
  bool _isLargeScreen = false;

  @override
  Widget build(BuildContext context) {
    _isLargeScreen = MediaQuery.of(context).size.width > 700;

    return Scaffold(
      appBar: AppBar(
        title: Text('Tutorials & Guides',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        titleTextStyle: const TextStyle(
            color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
        actions: [
          TextButton.icon(
            onPressed: _launchDocumentation,
            icon: const Icon(Ionicons.book_outline, size: 18),
            label: const Text("Documentation"),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).primaryColor,
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      // Wrap body in StreamBuilder to listen to DB
      body: StreamBuilder<QuerySnapshot>(
        stream: _tutorialsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Something went wrong'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator());
          }

          // Convert all docs to TutorialItems
          final tutorials = snapshot.data!.docs.map((doc) {
            return TutorialItem.fromFirestore(doc);
          }).toList();

          if (tutorials.isEmpty) {
            return Center(child: Text("No tutorials found."));
          }

          // Set initial selected item for desktop view if none selected
          if (_isLargeScreen &&
              _selectedTutorial == null &&
              tutorials.isNotEmpty) {
            _selectedTutorial = tutorials.first;
          }

          return _isLargeScreen
              ? _buildSplitView(tutorials)
              : _buildMobileView(tutorials);
        },
      ),
      floatingActionButton: !_isLargeScreen
          ? FloatingActionButton.extended(
              onPressed: _launchDocumentation,
              icon: const Icon(Ionicons.open_outline),
              label: const Text("Full Docs"),
              backgroundColor: Theme.of(context).primaryColor,
            )
          : null,
    );
  }

  Future<void> _launchDocumentation() async {
    final Uri url = Uri.parse('https://hantikaab.hiigsitech.com/documentation');
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open documentation link')),
        );
      }
    }
  }

  // --- Desktop/Tablet View ---
  Widget _buildSplitView(List<TutorialItem> tutorials) {
    // Ensure selected tutorial is valid (e.g. if list updates)
    final displayTutorial = _selectedTutorial ?? tutorials.first;

    return Row(
      children: [
        // Sidebar
        SizedBox(
          width: 300,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.grey[50],
              border: Border(right: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text("Topics",
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey)),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: tutorials.length,
                    itemBuilder: (context, index) {
                      final item = tutorials[index];
                      final isSelected = item.id == displayTutorial.id;
                      return ListTile(
                        title: Text(item.title,
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal)),
                        subtitle: Text(item.category, // This is 'tag' from DB
                            style: GoogleFonts.poppins(
                                fontSize: 11, color: Colors.grey)),
                        selected: isSelected,
                        selectedTileColor:
                            Theme.of(context).primaryColor.withOpacity(0.1),
                        onTap: () => setState(() => _selectedTutorial = item),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        // Content
        Expanded(
          child: _buildDetailContent(displayTutorial),
        ),
      ],
    );
  }

  // --- Mobile View ---
  Widget _buildMobileView(List<TutorialItem> tutorials) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: tutorials.length,
      itemBuilder: (context, index) {
        final item = tutorials[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    appBar: AppBar(title: Text(item.title)),
                    body: _buildDetailContent(item),
                  ),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Ionicons.play_circle_outline,
                        color: Colors.indigo),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title,
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 4),
                        // Shows 'content' preview
                        Text(item.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                  const Icon(Ionicons.chevron_forward, color: Colors.grey),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailContent(TutorialItem item) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Video Placeholder
          InkWell(
            onTap: item.videoUrl.isNotEmpty
                ? () => launchUrl(Uri.parse(item.videoUrl))
                : null,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(12),
                    image: item.videoUrl.isNotEmpty
                        ? null // You could add a thumbnail logic here later
                        : null),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Ionicons.play_circle,
                          color: item.videoUrl.isNotEmpty
                              ? Colors.white
                              : Colors.grey,
                          size: 64),
                      const SizedBox(height: 16),
                      Text(
                          item.videoUrl.isNotEmpty
                              ? "Tap to Watch Tutorial"
                              : "No Video Available",
                          style: GoogleFonts.poppins(color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(item.title,
              style: GoogleFonts.poppins(
                  fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Chip(
              label: Text(item.category),
              backgroundColor: Colors.indigo.shade50,
              labelStyle: TextStyle(color: Colors.indigo)),
          const SizedBox(height: 16),

          // Display the main content block
          Text(item.description,
              style: GoogleFonts.poppins(
                  fontSize: 16, color: Colors.grey[800], height: 1.5)),
          const SizedBox(height: 32),

          // Only show 'Steps' if we successfully split the content by newlines
          if (item.steps.isNotEmpty) ...[
            Text("Summary Points",
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ...item.steps.asMap().entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: Theme.of(context).primaryColor,
                      child: Text("${entry.key + 1}",
                          style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                        child: Text(entry.value,
                            style: GoogleFonts.poppins(
                                fontSize: 15, height: 1.4))),
                  ],
                ),
              );
            }).toList(),
          ]
        ],
      ),
    );
  }
}
