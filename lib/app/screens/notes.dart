import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';

// Note Model (Unchanged)
class Note {
  final String noteId;
  final String ownerId;
  final String storeId;
  final String? role;
  final bool isPrivate;
  final String title;
  final String content;
  final List<String> tags;
  final String priority;
  final bool isPinned;
  final bool isArchived;
  final String color;
  final Timestamp createdAt;
  final Timestamp updatedAt;

  Note({
    required this.noteId,
    required this.ownerId,
    required this.storeId,
    this.role,
    this.isPrivate = true,
    required this.title,
    required this.content,
    this.tags = const [],
    this.priority = 'medium',
    this.isPinned = false,
    this.isArchived = false,
    this.color = '#FFFFFF',
    required this.createdAt,
    required this.updatedAt,
    required category,
  });

  factory Note.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return Note(
      noteId: doc.id,
      ownerId: data['ownerId'] ?? '',
      storeId: data['storeId'] ?? '',
      role: data['role'],
      isPrivate: data['isPrivate'] ?? true,
      title: data['title'] ?? '',
      content: data['content'] ?? '',
      tags: List<String>.from(data['tags'] ?? []),
      category: data['category'] ?? 'General',
      priority: data['priority'] ?? 'medium',
      isPinned: data['isPinned'] ?? false,
      isArchived: data['isArchived'] ?? false,
      color: data['color'] ?? '#FFFFFF',
      createdAt: data['createdAt'] ?? Timestamp.now(),
      updatedAt: data['updatedAt'] ?? Timestamp.now(),
    );
  }

  Note copyWith({
    String? noteId,
    String? ownerId,
    String? storeId,
    String? role,
    bool? isPrivate,
    String? title,
    String? content,
    List<String>? tags,
    String? priority,
    bool? isPinned,
    bool? isArchived,
    String? color,
    Timestamp? createdAt,
    Timestamp? updatedAt,
  }) {
    return Note(
      noteId: noteId ?? this.noteId,
      ownerId: ownerId ?? this.ownerId,
      storeId: storeId ?? this.storeId,
      role: role ?? this.role,
      isPrivate: isPrivate ?? this.isPrivate,
      title: title ?? this.title,
      content: content ?? this.content,
      tags: tags ?? this.tags,
      priority: priority ?? this.priority,
      isPinned: isPinned ?? this.isPinned,
      isArchived: isArchived ?? this.isArchived,
      color: color ?? this.color,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      category: null,
    );
  }

  Map<String, dynamic> toMap() {
    // Helper function to generate keywords
    Set<String> keywords = {};
    keywords.addAll(title.toLowerCase().split(' '));
    keywords.addAll(content.toLowerCase().split(' '));
    keywords.addAll(tags.map((tag) => tag.toLowerCase()));
    keywords.removeWhere((element) => element.isEmpty);

    return {
      'ownerId': ownerId,
      'storeId': storeId,
      'role': role,
      'isPrivate': isPrivate,
      'title': title,
      'content': content,
      'tags': tags,
      'priority': priority,
      'isPinned': isPinned,
      'isArchived': isArchived,
      'color': color,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'searchKeywords': keywords.toList(),
    };
  }
}

// Notes Service
class NotesService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<Note>> getNotes(String ownerId, String storeId) {
    return _firestore
        .collection('notes')
        .where('storeId', isEqualTo: storeId)
        .where('ownerId', isEqualTo: ownerId)
        .where('isArchived', isEqualTo: false)
        .orderBy('isPinned', descending: true)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Note.fromFirestore(doc)).toList());
  }

  Future<void> addNote(Note note) async {
    await _firestore.collection('notes').add(note.toMap());
  }

  Future<void> updateNote(Note note) async {
    await _firestore.collection('notes').doc(note.noteId).update(note.toMap());
  }

  Future<void> deleteNote(String noteId) async {
    await _firestore.collection('notes').doc(noteId).delete();
  }
}

// Notes Page
class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final NotesService _notesService = NotesService();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showNoteDialog({Note? note}) {
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NoteEditSheet(
        note: note,
        notesService: _notesService,
        userId: authProvider.userId!,
        storeId: authProvider.storeId!,
        userRole: authProvider.user?.role,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('My Notes',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60.0),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search notes...',
                prefixIcon: const Icon(Ionicons.search_outline),
                filled: true,
                fillColor: theme.scaffoldBackgroundColor,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30.0),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
      ),
      body: StreamBuilder<List<Note>>(
        stream:
            _notesService.getNotes(authProvider.userId!, authProvider.storeId!),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final allNotes = snapshot.data ?? [];

          final filteredNotes = _searchQuery.isEmpty
              ? allNotes
              : allNotes.where((note) {
                  final query = _searchQuery.toLowerCase();
                  return note.title.toLowerCase().contains(query) ||
                      note.content.toLowerCase().contains(query) ||
                      note.tags.any((tag) => tag.toLowerCase().contains(query));
                }).toList();

          if (filteredNotes.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Ionicons.document_text_outline,
                      size: 80, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.isEmpty ? "No Notes Yet" : "No notes found",
                    style: GoogleFonts.poppins(
                        fontSize: 18, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Tap the '+' button to add your first note.",
                    style: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return MasonryGridView.count(
            padding: const EdgeInsets.all(12.0),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            itemCount: filteredNotes.length,
            itemBuilder: (context, index) {
              final note = filteredNotes[index];
              return NoteCard(
                note: note,
                onTap: () => _showNoteDialog(note: note),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showNoteDialog(),
        label: Text("New Note",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        icon: const Icon(Ionicons.add),
      ),
    );
  }
}

// Enhanced Note Card Widget
class NoteCard extends StatelessWidget {
  final Note note;
  final VoidCallback onTap;

  const NoteCard({
    required this.note,
    required this.onTap,
    super.key,
  });

  Color _getPriorityColor(String priority) {
    switch (priority) {
      case 'high':
        return Colors.red.shade400;
      case 'medium':
        return Colors.orange.shade400;
      case 'low':
        return Colors.blue.shade400;
      default:
        return Colors.grey;
    }
  }

  void _showDeleteConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Confirm Deletion", style: GoogleFonts.poppins()),
        content: Text(
            "Are you sure you want to delete this note? This action cannot be undone.",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () {
              NotesService().deleteNote(note.noteId);
              Navigator.of(ctx).pop();
            },
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = note.color != '#FFFFFF'
        ? Color(int.parse(note.color.replaceAll('#', '0xFF'))).withOpacity(0.15)
        : Theme.of(context).cardColor;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Card(
        elevation: 1,
        color: cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold, fontSize: 16),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      final service = NotesService();
                      if (value == 'pin') {
                        service.updateNote(note.copyWith(
                            isPinned: !note.isPinned,
                            updatedAt: Timestamp.now()));
                      } else if (value == 'archive') {
                        service.updateNote(note.copyWith(
                            isArchived: true, updatedAt: Timestamp.now()));
                      } else if (value == 'delete') {
                        _showDeleteConfirmation(context);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(note.isPinned ? 'Unpin Note' : 'Pin Note'),
                      ),
                      const PopupMenuItem(
                        value: 'archive',
                        child: Text('Archive'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child:
                            Text('Delete', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                    icon: const Icon(Icons.more_vert, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(note.content,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(fontSize: 14)),
              const SizedBox(height: 12),
              if (note.tags.isNotEmpty)
                Wrap(
                  spacing: 6.0,
                  runSpacing: 6.0,
                  children: note.tags
                      .map((tag) => Chip(
                            label: Text(tag),
                            labelStyle: const TextStyle(fontSize: 10),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 4.0),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ))
                      .toList(),
                ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Ionicons.flag,
                      color: _getPriorityColor(note.priority), size: 14),
                  const Spacer(),
                  Text(
                    timeago.format(note.updatedAt.toDate()),
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Add/Edit Note Bottom Sheet
class NoteEditSheet extends StatefulWidget {
  final Note? note;
  final NotesService notesService;
  final String userId;
  final String storeId;
  final String? userRole;

  const NoteEditSheet({
    this.note,
    required this.notesService,
    required this.userId,
    required this.storeId,
    this.userRole,
    super.key,
  });

  @override
  State<NoteEditSheet> createState() => _NoteEditSheetState();
}

class _NoteEditSheetState extends State<NoteEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late TextEditingController _tagController;

  late String _selectedPriority;
  late String _selectedColor;
  final List<String> _tags = [];

  final List<String> _colorPalette = [
    '#FFFFFF',
    '#FFCDD2',
    '#E1BEE7',
    '#D1C4E9',
    '#C5CAE9',
    '#BBDEFB',
    '#B2EBF2',
    '#B2DFDB',
    '#C8E6C9'
  ];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.note?.title ?? '');
    _contentController =
        TextEditingController(text: widget.note?.content ?? '');
    _tagController = TextEditingController();
    _selectedPriority = widget.note?.priority ?? 'medium';
    _selectedColor = widget.note?.color ?? '#FFFFFF';
    if (widget.note != null) {
      _tags.addAll(widget.note!.tags);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _addTag() {
    if (_tagController.text.isNotEmpty) {
      setState(() {
        _tags.add(_tagController.text.trim());
        _tagController.clear();
      });
    }
  }

  void _saveNote() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final now = Timestamp.now();

    if (widget.note == null) {
      // Adding a new note
      final newNote = Note(
        noteId: '', // Will be generated by Firestore
        ownerId: widget.userId,
        storeId: widget.storeId,
        role: widget.userRole,
        isPrivate: true,
        title: _titleController.text,
        content: _contentController.text,
        tags: _tags,
        priority: _selectedPriority,
        isPinned: false,
        isArchived: false,
        color: _selectedColor,
        createdAt: now,
        updatedAt: now, category: null,
      );
      widget.notesService.addNote(newNote);
    } else {
      // Updating an existing note
      final updatedNote = widget.note!.copyWith(
        title: _titleController.text,
        content: _contentController.text,
        tags: _tags,
        priority: _selectedPriority,
        color: _selectedColor,
        updatedAt: now,
      );
      widget.notesService.updateNote(updatedNote);
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(20.0),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.note == null ? 'Add New Note' : 'Edit Note',
                  style: GoogleFonts.poppins(
                      fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (value) =>
                      value!.isEmpty ? 'Title cannot be empty' : null,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _contentController,
                  decoration: const InputDecoration(
                      labelText: 'Content', alignLabelWithHint: true),
                  maxLines: 4,
                  validator: (value) =>
                      value!.isEmpty ? 'Content cannot be empty' : null,
                ),
                const SizedBox(height: 20),
                // Priority Selector
                Text("Priority",
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
                Wrap(
                  spacing: 8.0,
                  children: ['low', 'medium', 'high'].map((priority) {
                    return ChoiceChip(
                      label: Text(priority),
                      selected: _selectedPriority == priority,
                      onSelected: (selected) {
                        if (selected)
                          setState(() => _selectedPriority = priority);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                // Tag Input
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _tagController,
                        decoration:
                            const InputDecoration(labelText: 'Add a tag'),
                        onFieldSubmitted: (_) => _addTag(),
                      ),
                    ),
                    IconButton(onPressed: _addTag, icon: const Icon(Icons.add)),
                  ],
                ),
                if (_tags.isNotEmpty)
                  Wrap(
                    spacing: 6.0,
                    children: _tags
                        .map((tag) => Chip(
                              label: Text(tag),
                              onDeleted: () =>
                                  setState(() => _tags.remove(tag)),
                            ))
                        .toList(),
                  ),
                const SizedBox(height: 20),
                // Color Picker
                Text("Color",
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 40,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _colorPalette.length,
                    itemBuilder: (context, index) {
                      final colorHex = _colorPalette[index];
                      final color =
                          Color(int.parse(colorHex.replaceAll('#', '0xFF')));
                      return GestureDetector(
                        onTap: () => setState(() => _selectedColor = colorHex),
                        child: Container(
                          width: 40,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _selectedColor == colorHex
                                  ? Theme.of(context).primaryColor
                                  : Colors.grey.shade300,
                              width: 2,
                            ),
                          ),
                          child: _selectedColor == colorHex
                              ? const Icon(Icons.check,
                                  color: Colors.black, size: 20)
                              : null,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saveNote,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Text("Save Note"),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
