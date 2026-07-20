import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/auth/registration_screen.dart';

// --- COUNTRY MODEL ---
class CountryConfig {
  final String name;
  final String dialCode;
  final String flag;
  final String? flagUrl;
  final int digits;

  CountryConfig({
    required this.name,
    required this.dialCode,
    required this.flag,
    this.flagUrl,
    required this.digits,
  });

  factory CountryConfig.somalia() {
    return CountryConfig(
      name: "Somalia",
      dialCode: "252",
      flag: "🇸🇴",
      digits: 9,
      flagUrl: null,
    );
  }

  factory CountryConfig.fromMap(Map<String, dynamic> data) {
    return CountryConfig(
      name: data['name'] ?? '',
      dialCode: data['dial_code'] ?? '',
      flag: data['flag'] ?? '🌍',
      flagUrl: data['flag_url'],
      digits: data['digits'] ?? 9,
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  // State
  int _step = 0; // 0 = Phone Input, 1 = Password Input
  bool _isLoading = false;
  String? _inlineError;
  bool _isPasswordVisible = false;

  // Country State
  List<CountryConfig> _countries = [];
  late CountryConfig _selectedCountry;

  // Branding Colors
  final Color _primaryColor = const Color(0xFF0D47A1);
  final Color _accentColor = const Color(0xFF1565C0);

  @override
  void initState() {
    super.initState();
    _selectedCountry = CountryConfig.somalia();
    _countries = [_selectedCountry];

    _fetchCountriesFast();

    // 🛡️ THE BUSY STATE UNLOCKER (Busy-Flag Safety)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AppAuthProvider>(context, listen: false);
      if (auth.status != AuthStatus.unauthenticated) {
        auth.retryLoading();
      }
    });
  }

  Future<void> _fetchCountriesFast() async {
    try {
      // 🔥 CACHE FIRST + TIMEOUT: Prevents the app from freezing if Firebase is stuck on startup
      final docSnap = await FirebaseFirestore.instance
          .collection('wadano')
          .doc('country_list')
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(const Duration(seconds: 5)); // Fails safe if offline

      if (docSnap.exists && docSnap.data() != null) {
        final List<dynamic> allCountries =
            docSnap.data()!['all_countries'] ?? [];

        final loadedCountries = allCountries.map((data) {
          return CountryConfig.fromMap(Map<String, dynamic>.from(data));
        }).toList();

        if (mounted && loadedCountries.isNotEmpty) {
          setState(() {
            _countries = loadedCountries;
            try {
              final currentCode = _selectedCountry.dialCode;
              _selectedCountry = _countries.firstWhere(
                  (c) => c.dialCode == currentCode,
                  orElse: () => _countries[0]);
            } catch (e) {}
          });
        }
      }
    } catch (e) {
      debugPrint("Error loading countries: $e");
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _fullIdentifier {
    String rawInput = _phoneController.text.trim();
    if (rawInput.contains('@')) {
      return rawInput; // It's an email address
    }
    if (rawInput.startsWith('0')) {
      rawInput = rawInput.substring(1);
    }
    return "+${_selectedCountry.dialCode}$rawInput";
  }

  // --- ACTIONS ---

  Future<void> _openWhatsApp() async {
    final Uri url = Uri.parse("https://wa.me/252653227084");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      _showError("Could not launch WhatsApp");
    }
  }

  Future<void> _handleForgotPassword() async {
    setState(() => _isLoading = true);
    try {
      await FirebaseFirestore.instance.collection('support_requests').add({
        'identifier': _fullIdentifier,
        'type': 'forgot_password',
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Hantikaab team will contact you soon.",
                style: GoogleFonts.poppins(color: Colors.white)),
            backgroundColor: _primaryColor,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      _showError("Connection error. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleContinue() async {
    setState(() => _inlineError = null);
    final input = _phoneController.text.trim();

    if (input.isEmpty) {
      setState(() => _inlineError = "Please enter your email or mobile number");
      return;
    }

    // Only strictly validate digit length if it is NOT an email address
    if (!input.contains('@') && input.length != _selectedCountry.digits) {
      setState(() => _inlineError =
          "Number must be ${_selectedCountry.digits} digits for ${_selectedCountry.name}");
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    try {
      bool exists = await authProvider.checkUserExists(_fullIdentifier);

      if (mounted) {
        setState(() {
          _isLoading = false;
          if (exists) {
            _step = 1;
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    RegistrationScreen(initialPhone: _fullIdentifier),
              ),
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _inlineError = "Connection failed. Please try again.";
        });
      }
    }
  }

  void _handleLogin() async {
    setState(() => _inlineError = null);
    final password = _passwordController.text;

    if (password.isEmpty) {
      setState(() => _inlineError = "Please enter your password");
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);

    String? error =
        await authProvider.signInWithPhonePassword(_fullIdentifier, password);

    if (mounted) {
      if (error != null) {
        setState(() {
          _isLoading = false;
          _inlineError = "Incorrect Password. Please try again.";
        });
      } else {
        try {
          await authProvider.refreshUser();
        } catch (e) {}

        // 🔥 FIX 2: Stop the button spinner safely if the app hasn't navigated yet
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      floatingActionButton: isKeyboardOpen
          ? null
          : FloatingActionButton(
              onPressed: _openWhatsApp,
              backgroundColor: const Color(0xFF25D366),
              child: const Icon(Ionicons.logo_whatsapp,
                  color: Colors.white, size: 28),
            ),
      body: Stack(
        children: [
          Container(
            height: size.height * 0.45,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_primaryColor, _accentColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(40),
                bottomRight: Radius.circular(40),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(
                    left: 24, right: 24, top: 20, bottom: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 20),
                    Container(
                      height: 100,
                      width: 100,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          const BoxShadow(
                              color: Colors.black26,
                              blurRadius: 10,
                              offset: Offset(0, 5))
                        ],
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: ClipOval(
                        child: Padding(
                          padding: const EdgeInsets.all(15.0),
                          child: Image.asset(
                            'assets/icons/logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (c, o, s) => Icon(Ionicons.wallet,
                                size: 40, color: _primaryColor),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    Text(
                      "HANTIKAAB",
                      style: GoogleFonts.poppins(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 2.0,
                          shadows: [
                            const Shadow(
                                color: Colors.black26,
                                blurRadius: 10,
                                offset: Offset(0, 2))
                          ]),
                    ),
                    Text(
                      "Business Management Solution",
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: Colors.white.withOpacity(0.9)),
                    ),
                    const SizedBox(height: 40),
                    Container(
                      padding: const EdgeInsets.all(30),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 20,
                              offset: const Offset(0, 10))
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _step == 0 ? "Welcome!" : "Welcome Back",
                                    style: GoogleFonts.poppins(
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    _step == 0
                                        ? "Verify phone number"
                                        : "Login to continue",
                                    style: GoogleFonts.poppins(
                                        color: Colors.grey[600], fontSize: 13),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 25),
                          if (_step == 0)
                            _buildCountryPhoneInput()
                          else
                            _buildPasswordInput(),
                          if (_inlineError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline,
                                      color: Colors.red, size: 16),
                                  const SizedBox(width: 5),
                                  Expanded(
                                      child: Text(_inlineError!,
                                          style: GoogleFonts.poppins(
                                              color: Colors.red,
                                              fontSize: 12))),
                                ],
                              ),
                            ),
                          const SizedBox(height: 25),
                          SizedBox(
                            width: double.infinity,
                            height: 55,
                            child: ElevatedButton(
                              onPressed: _isLoading
                                  ? null
                                  : (_step == 0
                                      ? _handleContinue
                                      : _handleLogin),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryColor,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15)),
                                elevation: 4,
                                shadowColor: _primaryColor.withOpacity(0.4),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 24,
                                      width: 24,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2))
                                  : Text(_step == 0 ? "CONTINUE" : "LOGIN",
                                      style: GoogleFonts.poppins(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white)),
                            ),
                          ),
                          if (_step == 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 15),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                      onPressed: _openWhatsApp,
                                      child: Text("Contact Support",
                                          style: GoogleFonts.poppins(
                                              color: Colors.grey,
                                              fontSize: 12))),
                                  TextButton(
                                      onPressed: _handleForgotPassword,
                                      child: Text("Forgot Password?",
                                          style: GoogleFonts.poppins(
                                              color: _primaryColor,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13))),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    Text("© 2026 Hantikaab. All rights reserved.",
                        style: GoogleFonts.poppins(
                            color: Colors.grey[400], fontSize: 12)),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountryPhoneInput() {
    return Container(
      decoration: BoxDecoration(
          color: Colors.grey[100], borderRadius: BorderRadius.circular(15)),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
                border: Border(right: BorderSide(color: Colors.grey.shade300))),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<CountryConfig>(
                value: _selectedCountry,
                icon: const Icon(Icons.arrow_drop_down, size: 20),
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(12),
                items: _countries.map((CountryConfig country) {
                  return DropdownMenuItem<CountryConfig>(
                    value: country,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 18,
                          child: (country.flagUrl != null &&
                                  country.flagUrl!.isNotEmpty)
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: Image.network(country.flagUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (c, e, s) => Center(
                                          child: Text(country.flag,
                                              style: const TextStyle(
                                                  fontSize: 18)))))
                              : Center(
                                  child: Text(country.flag,
                                      style: const TextStyle(fontSize: 18))),
                        ),
                        const SizedBox(width: 8),
                        Text("+${country.dialCode}",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null)
                    setState(() {
                      _selectedCountry = v;
                      _inlineError = null;
                    });
                },
              ),
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                  hintText: "Email or Phone",
                  hintStyle: GoogleFonts.poppins(color: Colors.grey[400]),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordInput() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
              color: _primaryColor.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              Icon(Ionicons.phone_portrait_outline,
                  color: _primaryColor, size: 18),
              const SizedBox(width: 10),
              Text(_fullIdentifier,
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      color: _primaryColor,
                      fontSize: 15)),
              const Spacer(),
              InkWell(
                  onTap: () => setState(() {
                        _step = 0;
                        _passwordController.clear();
                        _inlineError = null;
                      }),
                  child: const Icon(Ionicons.create_outline,
                      color: Colors.grey, size: 20)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextFormField(
          controller: _passwordController,
          obscureText: !_isPasswordVisible,
          autofocus: true,
          style: GoogleFonts.poppins(fontSize: 18),
          decoration: InputDecoration(
            labelText: "Password",
            prefixIcon: const Icon(Ionicons.lock_closed_outline),
            suffixIcon: IconButton(
                icon: Icon(
                    _isPasswordVisible
                        ? Ionicons.eye_off_outline
                        : Ionicons.eye_outline,
                    color: Colors.grey),
                onPressed: () =>
                    setState(() => _isPasswordVisible = !_isPasswordVisible)),
            filled: true,
            fillColor: Colors.grey[100],
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: _primaryColor, width: 2)),
          ),
        ),
      ],
    );
  }
}
