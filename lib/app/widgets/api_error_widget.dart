// --- PASTE THIS INTO lib/app/widgets/api_error_widget.dart ---

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hantikaab/app/services/api_service.dart'; // Import ApiException

class ApiErrorWidget extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const ApiErrorWidget({Key? key, required this.error, required this.onRetry})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    String title = 'An Error Occurred';
    String message = 'Something went wrong. Please try again later.';
    IconData icon = Icons.error_outline;

    if (error is ApiException) {
      final apiError = error as ApiException;
      icon = Icons.cloud_off_outlined;
      if (apiError.statusCode == 403) {
        title = 'Access Denied';
        message = 'You do not have permission to view this content.';
        icon = Icons.lock_outline;
      } else if (apiError.statusCode == 404) {
        title = 'Not Found';
        message = 'The requested information could not be found.';
      } else if (apiError.statusCode >= 500) {
        title = 'Server Error';
        message = 'The server is having problems. Please try again later.';
      } else {
        message = apiError.message;
      }
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.red, size: 60),
            SizedBox(height: 16),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 16,
                color: Colors.grey.shade700,
              ),
            ),
            SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: Icon(Icons.refresh),
              label: Text("Retry"),
            ),
          ],
        ),
      ),
    );
  }
}
