// File: lib/widgets/custom_drawer.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hantikaab/app/screens/inc_exp.dart';

// Import the screen to navigate to. Assuming the file is in 'lib/screens/'
//import 'package:hantikaab/screens/income_expenses_screen.dart';

class CustomDrawer extends StatelessWidget {
  final Function(int) onItemSelected;
  final VoidCallback onLogout;

  const CustomDrawer({
    Key? key,
    required this.onItemSelected,
    required this.onLogout,
  }) : super(key: key);

  // Helper for building drawer list tiles with updated navigation logic
  Widget _buildDrawerItem(
    IconData icon,
    String title,
    int index,
    BuildContext context,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 16.0,
        vertical: 4.0,
      ),
      child: ListTile(
        tileColor: Colors.white,
        leading: Icon(
          icon,
          color: Theme.of(context).colorScheme.primary,
          size: 22,
        ),
        title: Text(
          title,
          style: GoogleFonts.poppins(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        onTap: () {
          // --- NAVIGATION LOGIC ---
          Navigator.pop(context); // Close the drawer on any item tap

          if (title == 'Income & Expenses') {
            // Navigate to the Income & Expenses screen
            // A slight delay to allow the drawer to close smoothly
            Future.delayed(const Duration(milliseconds: 250), () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const IncomeExpensesScreen()),
              );
            });
          } else {
            // For other items, show a placeholder message.
            // You can uncomment the line below to use the original index-based navigation
            // once you create the other pages.
            // onItemSelected(index);

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('$title page is not available yet.'),
                duration: const Duration(seconds: 2),
                backgroundColor: Colors.black87,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 4,
        ),
        minVerticalPadding: 0,
        dense: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryBlue = const Color(0xFF0b65dd);

    return Drawer(
      backgroundColor: Colors.white,
      elevation: 16.0,
      child: Column(
        children: [
          // Profile Section
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 10.0,
              left: 20.0,
              right: 10.0,
              bottom: 15.0,
            ),
            decoration: BoxDecoration(
              color: primaryBlue,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(25.0),
                bottomRight: Radius.circular(25.0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(
                      Ionicons.close_circle_outline,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Close Drawer',
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.white.withOpacity(0.9),
                      child: Icon(
                        Ionicons.person_outline,
                        size: 32,
                        color: primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Adan Balina',
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Premium User',
                            style: GoogleFonts.poppins(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Edit Profile tapped'),
                                ),
                              );
                              // TODO: Navigate to Edit Profile Page
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8.0,
                                vertical: 4.0,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Ionicons.create_outline,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Edit Profile',
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Drawer Items List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 10.0, bottom: 10.0),
              children: [
                _buildDrawerItem(
                    Ionicons.grid_outline, 'Dashboard', 0, context),
                _buildDrawerItem(
                    Ionicons.document_text_outline, 'Invoices', 1, context),
                _buildDrawerItem(
                    Ionicons.cash_outline, 'Income & Expenses', 2, context),
                _buildDrawerItem(
                    Ionicons.people_outline, 'Debtors / Customers', 3, context),
                _buildDrawerItem(
                    Ionicons.cube_outline, 'Inventory', 4, context),
                _buildDrawerItem(
                    Ionicons.bar_chart_outline, 'Reports / Export', 5, context),
                _buildDrawerItem(
                    Ionicons.notifications_outline, 'Reminders', 6, context),
                _buildDrawerItem(
                    Ionicons.time_outline, 'Activity Log', 7, context),
                _buildDrawerItem(
                    Ionicons.settings_outline, 'Settings', 8, context),
                _buildDrawerItem(
                    Ionicons.archive_outline, 'Backup & Restore', 9, context),
                _buildDrawerItem(
                    Ionicons.calendar_outline, 'Subscription', 10, context),
                _buildDrawerItem(Ionicons.people_circle_outline, 'Team / Users',
                    11, context),
              ],
            ),
          ),

          // Logout Button
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: OutlinedButton.icon(
              onPressed: onLogout,
              icon: Icon(
                Ionicons.log_out_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                'Logout',
                style: GoogleFonts.poppins(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                side: BorderSide(color: Theme.of(context).colorScheme.error),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
                backgroundColor: Colors.transparent,
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
