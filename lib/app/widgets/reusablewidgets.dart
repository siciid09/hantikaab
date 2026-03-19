// lib/app/widgets/reusablewidgets.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/screens/settings.dart';

// =========================================================================
// == LAYOUT WIDGETS
// =========================================================================

/// A standardized card with a title and consistent padding.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final Widget child;
  final EdgeInsets padding;

  const SectionCard({
    super.key,
    this.title,
    this.titleWidget,
    required this.child,
    this.padding = const EdgeInsets.all(16.0),
  }) : assert(title == null || titleWidget == null,
            'Cannot provide both a title and a titleWidget');

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shadowColor: Colors.black.withOpacity(0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (titleWidget != null)
              titleWidget!
            else if (title != null)
              Text(
                title!,
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).textTheme.titleLarge?.color,
                ),
              ),
            const Divider(height: 24),
            child,
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// == FORM WIDGETS
// =========================================================================

/// A standardized, modern text form field for the entire app.
class AppTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final TextInputType keyboardType;
  final bool isOptional;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final Widget? prefix;
  // --- ADDED THESE TWO PARAMETERS ---
  final bool readOnly;
  final VoidCallback? onTap;

  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.keyboardType = TextInputType.text,
    this.isOptional = false,
    this.maxLines = 1,
    this.inputFormatters,
    this.validator,
    this.prefix,
    // --- ADDED HERE WITH DEFAULTS ---
    this.readOnly = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      inputFormatters: inputFormatters,
      // --- PASSED TO WIDGET ---
      readOnly: readOnly,
      onTap: onTap,
      style: GoogleFonts.poppins(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon != null ? Icon(icon) : null,
        prefix: prefix,
        filled: true,
        fillColor: Theme.of(context).scaffoldBackgroundColor.withOpacity(0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: Theme.of(context).primaryColor, width: 2.0),
        ),
      ),
      validator: validator ??
          (value) {
            if (!isOptional && (value == null || value.isEmpty)) {
              return '$label waa loo baahan yahay';
            }
            return null;
          },
    );
  }
}

/// A primary action button used for saving forms or confirming actions.
class PrimaryButton extends StatelessWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isLoading;

  const PrimaryButton({
    super.key,
    required this.text,
    this.icon,
    required this.onPressed,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: isLoading ? null : onPressed,
        icon: isLoading
            ? Container(
                width: 24,
                height: 24,
                padding: const EdgeInsets.all(2.0),
                child: const CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              )
            : (icon != null ? Icon(icon) : const SizedBox.shrink()),
        label: Text(
          isLoading ? "KAYDINAYA..." : text.toUpperCase(),
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).primaryColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              Theme.of(context).primaryColor.withOpacity(0.7),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

/// A generic widget for displaying a list of categories as choice chips.
class CategorySelector extends StatelessWidget {
  final Stream<List<String>> categoryStream;
  final String? selectedCategory;
  final ValueChanged<String?> onCategorySelected;
  final VoidCallback onAddCategory;

  const CategorySelector({
    super.key,
    required this.categoryStream,
    required this.selectedCategory,
    required this.onCategorySelected,
    required this.onAddCategory,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<String>>(
      stream: categoryStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final categories = snapshot.data ?? [];
        return Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: [
            ...categories.map((cat) => ChoiceChip(
                  label: Text(cat),
                  selected: selectedCategory == cat,
                  onSelected: (selected) =>
                      onCategorySelected(selected ? cat : null),
                )),
            ActionChip(
              avatar: const Icon(Icons.add, size: 16),
              label: const Text("Mid Cusub"),
              onPressed: onAddCategory,
            ),
          ],
        );
      },
    );
  }
}
