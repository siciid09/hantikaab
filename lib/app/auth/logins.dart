// lib/screens/auth/logins.dart
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hantikaab/maindash.dart';
import 'package:url_launcher/url_launcher.dart';

// =========================================================================
// == ADEEGA XAQIIRINTA (AUTH SERVICE)
// =========================================================================

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<String> signInWithEmail(
      {required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      return "Guul";
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          return 'Isticmaale iimaylkan leh lama helin.';
        case 'wrong-password':
          return 'Erayga sirta ah waa qalad.';
        case 'invalid-email':
          return 'Ciwaanka iimaylku waa qalad.';
        default:
          return 'Qalad aan la aqoon ayaa dhacay.';
      }
    }
  }

  Future<String> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return "Guul";
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        return 'Iimaylkan akoon laguma diiwaan gelin.';
      }
      return 'Qalad ayaa dhacay, fadlan isku day mar kale.';
    }
  }

  Future<String> _generateNextReadableId() async {
    final counterRef = _firestore.collection('counters').doc('storeCounter');
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      if (!snapshot.exists) {
        transaction.set(counterRef, {'currentNumber': 1});
        return 'STR-0001';
      }
      final currentNumber = (snapshot.data()?['currentNumber'] as int?) ?? 0;
      final newNumber = currentNumber + 1;
      transaction.update(counterRef, {'currentNumber': newNumber});
      final formattedNumber = newNumber.toString().padLeft(4, '0');
      return 'STR-$formattedNumber';
    });
  }

  Future<String> signUpAndCreateBusiness({
    required String businessName,
    required String email,
    required String phone,
    required String password,
    required String? industry,
    required String location,
    required List<String> currencies,
  }) async {
    try {
      UserCredential userCredential =
          await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      User? user = userCredential.user;
      if (user == null) {
        return "Abuurista isticmaalaha way fashilantay. Fadlan isku day mar kale.";
      }

      DocumentReference storeDocRef = _firestore.collection('stores').doc();
      String uniqueStoreId = storeDocRef.id;
      String readableId = await _generateNextReadableId();
      await storeDocRef.set({
        'storeId': uniqueStoreId,
        'readableId': readableId,
        'name': businessName,
        'category': industry,
        'contactInfo': email,
        'phone': phone,
        'address': location,
        'currencies': currencies.isEmpty ? ['USD', 'SLSH'] : currencies,
        'primaryCurrency': currencies.isNotEmpty ? currencies.first : 'USD',
        'ownerId': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'subscriptionType': 'trial',
        'subscriptionExpiryDate':
            Timestamp.fromDate(DateTime.now().add(const Duration(days: 14))),
        'status': 'trial',
      });
      await _firestore.collection('users').doc(user.uid).set({
        'name': 'Maamule',
        'email': user.email,
        'phone': phone,
        'role': 'admin',
        'storeId': uniqueStoreId,
        'status': 'approved',
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
      });
      await _firestore.collection('settings').add({
        'storeId': uniqueStoreId,
        'currency': 'USD',
        'businessName': businessName,
        'address': location,
        'phone': phone,
        'isDarkMode': false,
        'primaryColorValue': 0xFF0955BA,
        'currencies': currencies.isEmpty ? ['USD', 'SLSH'] : currencies,
        'language': 'English',
        'pushNotifications': true,
        'emailNotifications': false,
      });
      return "Guul";
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return 'Iimaylkan hore ayaa loo diiwaan geliyey.';
      }
      return 'Qalad ayaa dhacay xilligii diiwaan gelinta.';
    } catch (e) {
      return "Qalad aan la fileyn ayaa dhacay: ${e.toString()}";
    }
  }
}

// =========================================================================
// == UI-GA XAQIIRINTA (AUTH UI)
// =========================================================================

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLoginView = true;

  void _toggleView() {
    setState(() {
      _isLoginView = !_isLoginView;
    });
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0955BA);
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SingleChildScrollView(
        child: Column(
          children: [
            _HeaderSection(isLogin: _isLoginView, primaryColor: primaryColor),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                              begin: const Offset(0.0, 0.3), end: Offset.zero)
                          .animate(CurvedAnimation(
                              parent: animation, curve: Curves.easeInOut)),
                      child: child,
                    ),
                  );
                },
                child: _isLoginView
                    ? LoginView(
                        key: const ValueKey('login'), onToggleView: _toggleView)
                    : SignupView(
                        key: const ValueKey('signup'),
                        onToggleView: _toggleView),
              ),
            ),
            _SupportSection(),
          ],
        ),
      ),
    );
  }
}

// --- Qaybaha UI-ga ---

class _HeaderSection extends StatelessWidget {
  final bool isLogin;
  final Color primaryColor;
  const _HeaderSection({required this.isLogin, required this.primaryColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      width: double.infinity,
      decoration: BoxDecoration(
        color: primaryColor,
        borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(50)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Ionicons.cube_outline, color: Colors.white, size: 60),
            const SizedBox(height: 16),
            Text("HantiKaab",
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(isLogin ? "Ku soo dhawoow akoonkaaga" : "Abuur akoon ganacsi",
                style:
                    GoogleFonts.poppins(color: Colors.white70, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

class LoginView extends StatefulWidget {
  final VoidCallback onToggleView;
  const LoginView({super.key, required this.onToggleView});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final authService = AuthService();
    final result = await authService.signInWithEmail(
      email: _emailController.text.trim(),
      password: _passwordController.text.trim(),
    );
    if (mounted) {
      if (result != "Guul") {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              backgroundColor: Colors.red,
              content: Text("Soo geliddu way fashilantay: $result")),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  void _showForgotPasswordDialog() {
    final emailController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Dib u deji Erayga Sirta ah", style: GoogleFonts.poppins()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Fadlan geli iimaylkaaga si aan kuugu soo dirno link-ga dib u dejinta.",
              style: GoogleFonts.poppins(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: "Iimaylka"),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("Jooji"),
          ),
          ElevatedButton(
            onPressed: () async {
              if (emailController.text.isEmpty) return;
              final authService = AuthService();
              final result = await authService.sendPasswordResetEmail(
                  email: emailController.text.trim());
              if (mounted) {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(result == "Guul"
                        ? "Iimaylka dib u dejinta waa la diray."
                        : result),
                    backgroundColor:
                        result == "Guul" ? Colors.green : Colors.red,
                  ),
                );
              }
            },
            child: const Text("Dir"),
          ),
        ],
      ),
    );
  }

  // NEW: Dialog for management login confirmation
  void _showManagementLoginDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Xaqiijin", style: GoogleFonts.poppins()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Ogeysiis: Kani maaha qaybta ganacsiga.",
              style: GoogleFonts.poppins(
                  color: Colors.red, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              "Dib u noqo haddii aad rabto inaad gasho akoonkaaga ganacsi.",
              style: GoogleFonts.poppins(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("Jooji"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop(); // Close the dialog
              Navigator.of(context).push(MaterialPageRoute(
                builder: (context) => const ManagementLoginScreen(),
              ));
            },
            child: const Text("Sii Wad"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          _AuthTextField(
              controller: _emailController,
              label: "Iimaylka",
              icon: Ionicons.mail_outline,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _AuthTextField(
              controller: _passwordController,
              label: "Erayga Sirta ah",
              icon: Ionicons.lock_closed_outline,
              isPassword: true),
          const SizedBox(height: 12),
          // MODIFIED: Wrapped in a Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _showManagementLoginDialog,
                child: const Text("Qaybta Maamulka"),
              ),
              TextButton(
                  onPressed: _showForgotPasswordDialog,
                  child: const Text("Erayga sirta ah ma illowday?")),
            ],
          ),
          const SizedBox(height: 24),
          _AuthButton(
              label: "Soo Gal", isLoading: _isLoading, onPressed: _handleLogin),
          const SizedBox(height: 24),
          _AuthToggle(isLogin: true, onToggle: widget.onToggleView),
        ],
      ),
    );
  }
}

class SignupView extends StatefulWidget {
  final VoidCallback onToggleView;
  const SignupView({super.key, required this.onToggleView});
  @override
  State<SignupView> createState() => _SignupViewState();
}

class _SignupViewState extends State<SignupView> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _locationController = TextEditingController();
  String? _selectedIndustry;
  List<String> _selectedCurrencies = ['USD', 'SLSH'];
  String _selectedCountryCode = '+252';
  bool _isLoading = false;

  final List<String> _businessTypes = [
    'Dharka iyo Fashion-ka',
    'Suuq-weyn / Dukaan Raashin',
    'Elektaroonig iyo Mobilada',
    'Ganacsi Jumlo ah',
    'Dukaan Tafaariiq ah',
    'Waxyaabaha la isku Qurxiyo',
    'Farmashi / Dukaan Daawo',
    'Alaabta Guriga',
    'Alaabta Carruurta',
    'Qurxinta Guriga',
    'Qalabka Dhismaha',
    'Maktabad iyo Qalabka Xafiiska',
    'Qalabka Baabuurta',
    'Suuq Yar',
    'Dukaanka Cuntada iyo Cabbitaanka',
    'Wax soo saarka Beeraha',
    'Maktabad iyo Alaab Islaami ah',
    'Dukaanka Dahabka',
    'Dukaan Badeecado Guud',
  ];

  Future<void> _handleSignup() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedIndustry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Fadlan dooro nooca ganacsigaaga.")));
      return;
    }
    setState(() => _isLoading = true);
    final authService = AuthService();
    final result = await authService.signUpAndCreateBusiness(
      businessName: _businessNameController.text.trim(),
      email: _emailController.text.trim(),
      phone: '$_selectedCountryCode${_phoneController.text.trim()}',
      password: _passwordController.text.trim(),
      industry: _selectedIndustry,
      location: _locationController.text.trim(),
      currencies: _selectedCurrencies,
    );
    if (mounted) {
      if (result != "Guul") {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              backgroundColor: Colors.red,
              content: Text("Diiwaan gelintu way fashilantay: $result")),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          _AuthTextField(
              controller: _businessNameController,
              label: "Magaca Ganacsiga",
              icon: Ionicons.business_outline),
          const SizedBox(height: 16),
          _BusinessTypeDropdown(
              selectedValue: _selectedIndustry,
              items: _businessTypes,
              onChanged: (value) => setState(() => _selectedIndustry = value)),
          const SizedBox(height: 16),
          _AuthTextField(
              controller: _emailController,
              label: "Iimaylka Ganacsiga",
              icon: Ionicons.mail_outline,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _PhoneInput(
              controller: _phoneController,
              selectedCountryCode: _selectedCountryCode,
              onCountryCodeChanged: (code) =>
                  setState(() => _selectedCountryCode = code!)),
          const SizedBox(height: 16),
          _AuthTextField(
              controller: _passwordController,
              label: "Erayga Sirta ah",
              icon: Ionicons.lock_closed_outline,
              isPassword: true),
          const SizedBox(height: 16),
          _AuthTextField(
              controller: _locationController,
              label: "Goobta (Ikhtiyaari)",
              icon: Ionicons.location_outline,
              isOptional: true),
          const SizedBox(height: 16),
          _CurrencySelector(
              selectedCurrencies: _selectedCurrencies,
              onSelectionChanged: (selected) =>
                  setState(() => _selectedCurrencies = selected)),
          const SizedBox(height: 24),
          _AuthButton(
              label: "Diiwaan Geli",
              isLoading: _isLoading,
              onPressed: _handleSignup),
          const SizedBox(height: 24),
          _AuthToggle(isLogin: false, onToggle: widget.onToggleView),
        ],
      ),
    );
  }
}

class _AuthTextField extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool isPassword;
  final bool isOptional;
  final TextEditingController? controller;
  final TextInputType keyboardType;

  const _AuthTextField(
      {required this.label,
      required this.icon,
      this.isPassword = false,
      this.isOptional = false,
      this.controller,
      this.keyboardType = TextInputType.text});

  @override
  State<_AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<_AuthTextField> {
  bool _isObscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.isPassword ? _isObscured : false,
      keyboardType: widget.keyboardType,
      validator: (value) {
        if (!widget.isOptional && (value == null || value.isEmpty)) {
          return "${widget.label} waa loo baahan yahay";
        }
        if (widget.keyboardType == TextInputType.emailAddress &&
            value != null &&
            !RegExp(r"^[a-zA-Z0-9.]+@[a-zA-Z0-9]+\.[a-zA-Z]+")
                .hasMatch(value)) {
          return "Fadlan geli iimayl sax ah";
        }
        if (widget.isPassword && value != null && value.length < 6) {
          return "Erayga sirta ah waa inuu ka koobnaadaa ugu yaraan 6 xaraf";
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: Icon(widget.icon, color: const Color(0xFF0955BA)),
        suffixIcon: widget.isPassword
            ? IconButton(
                icon:
                    Icon(_isObscured ? Icons.visibility_off : Icons.visibility),
                onPressed: () {
                  setState(() {
                    _isObscured = !_isObscured;
                  });
                },
              )
            : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Theme.of(context).cardColor,
      ),
    );
  }
}

class _PhoneInput extends StatelessWidget {
  final TextEditingController controller;
  final String selectedCountryCode;
  final ValueChanged<String?> onCountryCodeChanged;

  const _PhoneInput(
      {required this.controller,
      required this.selectedCountryCode,
      required this.onCountryCodeChanged});

  @override
  Widget build(BuildContext context) {
    final countryCodes = ['+252', '+251', '+254', '+1', '+44'];
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      validator: (value) => (value == null || value.isEmpty)
          ? "Lambarka taleefanka waa loo baahan yahay"
          : null,
      decoration: InputDecoration(
        labelText: "Taleefanka Ganacsiga",
        prefixIcon: SizedBox(
          width: 90,
          child: Row(
            children: [
              const SizedBox(width: 12),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedCountryCode,
                  items: countryCodes
                      .map((code) =>
                          DropdownMenuItem(value: code, child: Text(code)))
                      .toList(),
                  onChanged: onCountryCodeChanged,
                ),
              ),
            ],
          ),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Theme.of(context).cardColor,
      ),
    );
  }
}

class _BusinessTypeDropdown extends StatelessWidget {
  final String? selectedValue;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _BusinessTypeDropdown(
      {required this.selectedValue,
      required this.items,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: selectedValue,
      onChanged: onChanged,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: "Nooca Ganacsiga",
        prefixIcon:
            Icon(Ionicons.briefcase_outline, color: const Color(0xFF0955BA)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Theme.of(context).cardColor,
      ),
      items: items
          .map((String value) => DropdownMenuItem<String>(
              value: value,
              child: Text(value, overflow: TextOverflow.ellipsis)))
          .toList(),
      validator: (value) =>
          value == null ? 'Fadlan dooro nooca ganacsiga' : null,
    );
  }
}

class _CurrencySelector extends StatelessWidget {
  final List<String> selectedCurrencies;
  final ValueChanged<List<String>> onSelectionChanged;

  const _CurrencySelector(
      {required this.selectedCurrencies, required this.onSelectionChanged});

  void _showCurrencyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        final allCurrencies = ['USD', 'SLSH', 'SOSH', 'BIRR', 'KSH', 'EURO'];
        List<String> tempSelected = List.from(selectedCurrencies);
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("Dooro Lacagaha"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: allCurrencies.map((currency) {
                    return CheckboxListTile(
                      title: Text(currency),
                      value: tempSelected.contains(currency),
                      onChanged: (bool? selected) {
                        setDialogState(() {
                          if (selected == true) {
                            tempSelected.add(currency);
                          } else {
                            tempSelected.remove(currency);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Jooji")),
                ElevatedButton(
                    onPressed: () {
                      onSelectionChanged(tempSelected);
                      Navigator.pop(context);
                    },
                    child: const Text("Xaqiiji")),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _showCurrencyDialog(context),
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: "Lacagaha",
          prefixIcon:
              Icon(Ionicons.cash_outline, color: const Color(0xFF0955BA)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
          fillColor: Theme.of(context).cardColor,
        ),
        child: Text(
            selectedCurrencies.isEmpty
                ? "Dooro hal ama in ka badan"
                : selectedCurrencies.join(', '),
            style: GoogleFonts.poppins(fontSize: 16)),
      ),
    );
  }
}

class _AuthButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final bool isLoading;

  const _AuthButton(
      {required this.label, required this.onPressed, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: const Color(0xFF0955BA),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: isLoading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 3))
            : Text(label,
                style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
      ),
    );
  }
}

class _AuthToggle extends StatelessWidget {
  final bool isLogin;
  final VoidCallback onToggle;

  const _AuthToggle({required this.isLogin, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(isLogin ? "Akoon ma lihid?" : "Akoon hore ma u leedahay?",
            style: GoogleFonts.poppins(color: Colors.grey.shade700)),
        TextButton(
          onPressed: onToggle,
          child: Text(isLogin ? "Is Diiwaan Geli" : "Soo Gal",
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold, color: const Color(0xFF0955BA))),
        ),
      ],
    );
  }
}

class _SupportSection extends StatelessWidget {
  Future<void> _launchWhatsApp() async {
    const String phoneNumber = "+252653227084";
    const String message =
        "Asc, Waxaan u baahanahay caawimaad ku saabsan HantiKaab app.";
    final Uri whatsappUri = Uri.parse(
        "whatsapp://send?phone=$phoneNumber&text=${Uri.encodeComponent(message)}");
    try {
      if (await canLaunchUrl(whatsappUri)) {
        await launchUrl(whatsappUri);
      } else {
        final Uri webUri = Uri.parse(
            "https://wa.me/$phoneNumber?text=${Uri.encodeComponent(message)}");
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("WhatsApp lama furi karin: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: TextButton.icon(
          onPressed: _launchWhatsApp,
          icon: const Icon(Ionicons.logo_whatsapp),
          label: const Text("Caawimaad")),
    );
  }
}

// =========================================================================
// == NEW: MANAGEMENT LOGIN SCREEN
// =========================================================================

class ManagementLoginScreen extends StatefulWidget {
  const ManagementLoginScreen({super.key});

  @override
  State<ManagementLoginScreen> createState() => _ManagementLoginScreenState();
}

class _ManagementLoginScreenState extends State<ManagementLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _handleManagementLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final auth = FirebaseAuth.instance;
      final firestore = FirebaseFirestore.instance;

      // 1. Sign in the user
      final userCredential = await auth.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      final user = userCredential.user;
      if (user == null) {
        throw Exception("Login failed, user not found.");
      }

      // 2. Check the user's role in Firestore
      final userDoc = await firestore.collection('users').doc(user.uid).get();

      if (userDoc.exists && userDoc.data()?['role'] == 'app') {
        // 3. If role is 'app', navigate to the management dashboard
        if (mounted) {
          Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (context) => const AppManagementDashboard(),
          ));
        }
      } else {
        // 4. If role is not 'app', sign out and show an error
        await auth.signOut();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("You do not have permission to access this area."),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message ?? "An authentication error occurred."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Management Login", style: GoogleFonts.poppins()),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Ionicons.shield_checkmark_outline,
                    size: 60, color: Colors.blue),
                const SizedBox(height: 16),
                Text("Management Area",
                    style: GoogleFonts.poppins(
                        fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 32),
                _AuthTextField(
                    controller: _emailController,
                    label: "Iimaylka",
                    icon: Ionicons.mail_outline,
                    keyboardType: TextInputType.emailAddress),
                const SizedBox(height: 16),
                _AuthTextField(
                    controller: _passwordController,
                    label: "Erayga Sirta ah",
                    icon: Ionicons.lock_closed_outline,
                    isPassword: true),
                const SizedBox(height: 32),
                _AuthButton(
                  label: "Soo Gal",
                  isLoading: _isLoading,
                  onPressed: _handleManagementLogin,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
