// lib/app/screens/settings.dart
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';
import 'package:hantikaab/main.dart'; // For LocaleProvider
import 'package:hantikaab/theme.dart'; // For ThemeProvider
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

// =========================================================================
// == DATA MODEL & SERVICE (COMBINED & COMPLETE)
// =========================================================================

class StoreSettings {
  final List<String> currencies;
  final String language;
  final String? logoUrl;
  final String invoiceTemplate;
  final bool isDarkMode;
  final int primaryColorValue;

  StoreSettings({
    this.currencies = const ['USD', 'SLSH'],
    this.language = 'en',
    this.logoUrl,
    this.invoiceTemplate = 'default',
    this.isDarkMode = false,
    this.primaryColorValue = 0xFF0b65dd,
  });

  factory StoreSettings.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSettings(
      currencies: List<String>.from(data['currencies'] ?? ['USD', 'SLSH']),
      language: data['language'] ?? 'en',
      logoUrl: data['logoUrl'],
      invoiceTemplate: data['invoiceTemplate'] ?? 'default',
      isDarkMode: data['isDarkMode'] ?? false,
      primaryColorValue: data['primaryColorValue'] ?? 0xFF0b65dd,
    );
  }
}

class SettingsService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final String? storeId;
  final String? userId;

  SettingsService({required this.storeId, this.userId});

  Stream<StoreSettings> get settingsStream {
    if (storeId == null || storeId!.isEmpty) {
      return Stream.value(StoreSettings());
    }
    return _firestore
        .collection('settings')
        .where('storeId', isEqualTo: storeId)
        .limit(1)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        return StoreSettings.fromFirestore(snapshot.docs.first);
      }
      return StoreSettings();
    });
  }

  Future<void> updateSettings(Map<String, dynamic> data) async {
    if (storeId == null || storeId!.isEmpty) return;
    final querySnapshot = await _firestore
        .collection('settings')
        .where('storeId', isEqualTo: storeId)
        .limit(1)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      await querySnapshot.docs.first.reference.update(data);
    } else {
      data['storeId'] = storeId;
      await _firestore.collection('settings').add(data);
    }
  }

  Future<void> updateUserProfile(Map<String, dynamic> data) async {
    if (userId == null || userId!.isEmpty) return;
    await _firestore.collection('users').doc(userId).update(data);
  }

  Future<String?> uploadLogo(File imageFile) async {
    if (storeId == null || storeId!.isEmpty) return null;
    try {
      final ref = _storage.ref().child('company_logos').child('$storeId.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      print("Logo Upload Error: $e");
      return null;
    }
  }
}

// =========================================================================
// == MAIN SETTINGS SCREEN WIDGET
// =========================================================================

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late SettingsService _settingsService;
  bool _isLoading = false;
  bool _isInitialDataLoaded = false; // Flag to load initial data only once

  // State variables for user selections
  String _selectedTemplate = 'default';
  List<String> _selectedCurrencies = ['USD', 'SLSH'];
  File? _logoImageFile;
  Color _selectedColor = const Color(0xFF0b65dd);

  // New controllers for profile editing
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context, listen: false);
    _settingsService = SettingsService(
        storeId: authProvider.storeId, userId: authProvider.userId);

    // Initialize profile controllers
    _nameController.text = authProvider.user?.name ?? '';
    // Assuming the user model has a phone number
    // _phoneController.text = authProvider.user?.phone ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _showUpgradeDialog(String featureName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Qorshahaaga Horumari",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(
            "Si aad u isticmaasho '$featureName', fadlan u cusbooneysii qorshahaaga 'Pro' ama mid ka sareeya.",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Jooji")),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SubscriptionScreen()));
            },
            child: const Text("Hadda Cusbooneysii"),
          ),
        ],
      ),
    );
  }

  Future<void> _pickLogoImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (pickedFile != null) {
      setState(() => _logoImageFile = File(pickedFile.path));
    }
  }

  Future<void> _handleSave(Map<String, dynamic> data,
      {bool isProfile = false}) async {
    setState(() => _isLoading = true);
    try {
      if (isProfile) {
        await _settingsService.updateUserProfile(data);
      } else {
        await _settingsService.updateSettings(data);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(isProfile ? 'Profile updated!' : 'Settings saved!'),
              backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error saving: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final localeProvider = Provider.of<LocaleProvider>(context);
    final planId = authProvider.subscription?.planId ?? 'trial';

    final bool canUploadLogo =
        ['pro', 'unlimited', 'lifetime'].contains(planId);
    final Map<String, List<String>> availableTemplates = {
      'trial': ['default'],
      'basic': ['default'],
      'pro': ['default', 'modern'],
      'unlimited': ['default', 'modern', 'classic'],
      'lifetime': ['default', 'modern', 'classic'],
    };
    final userAllowedTemplates = availableTemplates[planId] ?? ['default'];

    return Scaffold(
      appBar: AppBar(title: Text('Settings', style: GoogleFonts.poppins())),
      body: StreamBuilder<StoreSettings>(
        stream: _settingsService.settingsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !_isInitialDataLoaded) {
            return const Center(child: CircularProgressIndicator());
          }
          final settings = snapshot.data ?? StoreSettings();

          // Only set initial state from Firestore data on the first successful load
          if (snapshot.hasData && !_isInitialDataLoaded) {
            _selectedCurrencies = List.from(settings.currencies);
            _selectedColor = Color(settings.primaryColorValue);
            if (userAllowedTemplates.contains(settings.invoiceTemplate)) {
              _selectedTemplate = settings.invoiceTemplate;
            } else {
              _selectedTemplate = 'default';
            }
            _isInitialDataLoaded = true;
          }

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (themeProvider.isDarkMode != settings.isDarkMode) {
              themeProvider.setTheme(settings.isDarkMode);
            }
          });

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            children: [
              _buildProfileCard(),
              const SizedBox(height: 16),
              _buildSectionCard(
                title: "Appearance",
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text('Dark Mode', style: GoogleFonts.poppins()),
                      value: themeProvider.isDarkMode,
                      onChanged: (value) {
                        themeProvider.toggleTheme();
                        _handleSave({'isDarkMode': value});
                      },
                      secondary: Icon(
                          themeProvider.isDarkMode
                              ? Ionicons.moon
                              : Ionicons.sunny,
                          color: Theme.of(context).primaryColor),
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(Ionicons.color_palette_outline,
                          color: Theme.of(context).primaryColor),
                      title:
                          Text("Primary Color", style: GoogleFonts.poppins()),
                      trailing: CircleAvatar(
                          backgroundColor: _selectedColor, radius: 14),
                      onTap: () => _showColorPicker(context),
                    ),
                  ],
                ),
              ),
              _buildSectionCard(
                title: "Business & Localization",
                child: Column(
                  children: [
                    _buildLogoUploader(settings.logoUrl, canUploadLogo),
                    const SizedBox(height: 24),
                    _buildTemplateSelector(userAllowedTemplates),
                    const SizedBox(height: 16),
                    _buildCurrencySelector(),
                    const SizedBox(height: 16),
                    _buildLanguageSelector(localeProvider),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _isLoading
                          ? null
                          : () async {
                              final Map<String, dynamic> dataToUpdate = {
                                'invoiceTemplate': _selectedTemplate,
                                // CURRENCIES ARE NOW SAVED WITH THEIR OWN BUTTON
                              };

                              if (_logoImageFile != null) {
                                String? logoUrl = await _settingsService
                                    .uploadLogo(_logoImageFile!);
                                if (logoUrl != null) {
                                  dataToUpdate['logoUrl'] = logoUrl;
                                }
                              }
                              _handleSave(dataToUpdate);
                            },
                      child: _isLoading
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 3,
                              ))
                          : const Text("Save Business Settings"),
                    )
                  ],
                ),
              ),
              _buildSectionCard(
                title: "Information & Support",
                child: Column(
                  children: [
                    _buildInfoTile(
                        context,
                        "About HantiKaab",
                        Ionicons.information_circle_outline,
                        _showAboutHantiKaab),
                    _buildInfoTile(context, "About the Developer",
                        Ionicons.code_slash_outline, _showDeveloperInfo),
                    _buildInfoTile(context, "Terms & Privacy",
                        Ionicons.document_text_outline, _showTermsAndPrivacy),
                    _buildInfoTile(context, "Contact Us", Ionicons.call_outline,
                        _showContactUs),
                    ListTile(
                      leading: Icon(Ionicons.log_out_outline,
                          color: Theme.of(context).colorScheme.error),
                      title: Text('Logout',
                          style: GoogleFonts.poppins(
                              color: Theme.of(context).colorScheme.error)),
                      onTap: () => FirebaseAuth.instance.signOut(),
                    )
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- WIDGET BUILDER HELPERS ---
  Widget _buildProfileCard() {
    return _buildSectionCard(
        title: "Edit Profile",
        child: Column(
          children: [
            TextFormField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: "Your Name",
                prefixIcon: const Icon(Ionicons.person_outline),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phoneController,
              decoration: InputDecoration(
                labelText: "Your Phone",
                prefixIcon: const Icon(Ionicons.call_outline),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      _handleSave({
                        'name': _nameController.text.trim(),
                        'phone': _phoneController.text.trim(),
                      }, isProfile: true);
                    },
              child: _isLoading
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ))
                  : const Text("Save Profile"),
            )
          ],
        ));
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const Divider(height: 24),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildLogoUploader(String? existingLogoUrl, bool canUpload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Company Logo",
            style:
                GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Center(
          child: InkWell(
            onTap: canUpload
                ? _pickLogoImage
                : () => _showUpgradeDialog("Company Logo"),
            borderRadius: BorderRadius.circular(60),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 60,
                  backgroundColor: Colors.grey.shade200,
                  backgroundImage: _logoImageFile != null
                      ? FileImage(_logoImageFile!)
                      : (existingLogoUrl != null && existingLogoUrl.isNotEmpty
                          ? NetworkImage(existingLogoUrl)
                          : null) as ImageProvider?,
                  child: (_logoImageFile == null &&
                          (existingLogoUrl == null || existingLogoUrl.isEmpty))
                      ? Icon(Ionicons.business_outline,
                          size: 50, color: Colors.grey.shade500)
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor,
                        shape: BoxShape.circle),
                    child: Icon(
                        canUpload
                            ? Ionicons.camera_outline
                            : Ionicons.lock_closed_outline,
                        color: Colors.white,
                        size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTemplateSelector(List<String> allowedTemplates) {
    return DropdownButtonFormField<String>(
      value: _selectedTemplate,
      decoration: InputDecoration(
        labelText: 'Invoice Template',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        prefixIcon: const Icon(Ionicons.document_text_outline),
      ),
      items: ['default', 'modern', 'classic'].map((String value) {
        final isAllowed = allowedTemplates.contains(value);
        return DropdownMenuItem<String>(
          value: value,
          child: Row(
            children: [
              Text(value.capitalize()),
              if (!isAllowed) ...[
                const SizedBox(width: 8),
                Icon(Ionicons.lock_closed,
                    size: 14, color: Colors.grey.shade600),
              ]
            ],
          ),
        );
      }).toList(),
      onChanged: (newValue) {
        if (newValue != null) {
          if (allowedTemplates.contains(newValue)) {
            setState(() => _selectedTemplate = newValue);
          } else {
            _showUpgradeDialog("Invoice Templates");
          }
        }
      },
    );
  }

  Widget _buildCurrencySelector() {
    final allCurrencies = ['USD', 'SLSH', 'SOS', 'KES', 'ETB'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: InputDecoration(
              labelText: 'Accepted Currencies (Select up to 2)',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
          child: Wrap(
            spacing: 8.0,
            children: allCurrencies.map((currency) {
              return FilterChip(
                label: Text(currency),
                selected: _selectedCurrencies.contains(currency),
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      if (_selectedCurrencies.length < 2) {
                        _selectedCurrencies.add(currency);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'You can only select a maximum of two currencies.'),
                            backgroundColor: Colors.orangeAccent,
                          ),
                        );
                      }
                    } else {
                      if (_selectedCurrencies.length > 1) {
                        _selectedCurrencies.remove(currency);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('At least one currency must be selected.'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    }
                  });
                },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton(
            onPressed: _isLoading
                ? null
                : () => _handleSave({'currencies': _selectedCurrencies}),
            child: const Text("Save Currencies"),
          ),
        )
      ],
    );
  }

  Widget _buildLanguageSelector(LocaleProvider localeProvider) {
    return DropdownButtonFormField<Locale>(
      value: localeProvider.locale,
      decoration: InputDecoration(
        labelText: 'Language',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        prefixIcon: const Icon(Ionicons.language_outline),
      ),
      // This line is modified to filter out the Somali ('so') locale
      items: L10n.all.where((l) => l.languageCode != 'so').map((locale) {
        final language = L10n.getLanguage(locale.languageCode);
        return DropdownMenuItem(value: locale, child: Text(language));
      }).toList(),
      onChanged: (locale) {
        if (locale != null) {
          localeProvider.setLocale(locale);
          _handleSave({'language': locale.languageCode});
        }
      },
    );
  }

  void _showColorPicker(BuildContext context) {
    Color pickerColor = _selectedColor;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pick a color'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: pickerColor,
            onColorChanged: (color) => pickerColor = color,
          ),
        ),
        actions: <Widget>[
          TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(context).pop()),
          ElevatedButton(
            child: const Text('Save'),
            onPressed: () {
              setState(() => _selectedColor = pickerColor);
              Navigator.of(context).pop();
              _handleSave({'primaryColorValue': pickerColor.value});
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInfoTile(
      BuildContext context, String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).primaryColor),
      title: Text(title, style: GoogleFonts.poppins()),
      trailing: const Icon(Ionicons.chevron_forward_outline, size: 16),
      onTap: onTap,
    );
  }

  // --- BOTTOM SHEET DIALOGS ---

  void _showAboutHantiKaab() {
    _showModernSheet(
      context,
      "About HantiKaab",
      "HantiKaab is your all-in-one business management powerhouse, crafted specifically for the vibrant Somali market. Effortlessly track sales and expenses, manage your complete inventory, oversee customer debts, and generate professional invoices with a single tap. Gain powerful insights with our comprehensive reports to understand your cash flow, identify best-selling products, and make smarter, data-driven decisions. From small shops to growing enterprises, HantiKaab provides the tools you need to streamline operations, boost efficiency, and drive growth. Take control of your business today.",
    );
  }

  void _showDeveloperInfo() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20))),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 50,
                  backgroundColor:
                      Theme.of(context).primaryColor.withOpacity(0.1),
                  child: Text("MO",
                      style: GoogleFonts.poppins(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).primaryColor)),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                  child: Text("Mubarik Osman",
                      style: GoogleFonts.poppins(
                          fontSize: 24, fontWeight: FontWeight.bold))),
              Center(
                  child: Text(
                      "Full-Stack Developer & Digital Marketing Specialist",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                          fontSize: 16, color: Colors.grey.shade600))),
              const Divider(height: 40),
              Text(
                "Passionate about building elegant, high-performance applications that solve real-world problems. With expertise across the full development stack and a keen eye for marketing, I create solutions that are not only technically robust but also user-friendly and commercially successful.",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 16, height: 1.6),
              ),
              const SizedBox(height: 24),
              _buildContactRow(Ionicons.logo_whatsapp, "WhatsApp",
                  "+252 63 3227084", "https://wa.me/252633227084"),
              _buildContactRow(Ionicons.call_outline, "Phone",
                  "+252 65 3227084", "tel:+252653227084"),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactRow(
      IconData icon, String label, String value, String url) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).primaryColor),
        title: Text(label, style: GoogleFonts.poppins()),
        subtitle: Text(value,
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 16)),
        trailing: const Icon(Ionicons.open_outline, size: 20),
        onTap: () => _launch(url),
      ),
    );
  }

  void _showTermsAndPrivacy() {
    _showModernSheet(
      context,
      "Terms of Service & Privacy Policy",
      "Your privacy is important to us. It is HantiKaab's policy to respect your privacy regarding any information we may collect from you across our application.\n\nWe only ask for personal information when we truly need it to provide a service to you. We collect it by fair and lawful means, with your knowledge and consent. We also let you know why we’re collecting it and how it will be used.\n\nWe only retain collected information for as long as necessary to provide you with your requested service. What data we store, we’ll protect within commercially acceptable means to prevent loss and theft, as well as unauthorized access, disclosure, copying, use or modification.\n\nWe don’t share any personally identifying information publicly or with third-parties, except when required to by law. By using our application, you hereby consent to our Privacy Policy and agree to its Terms and Conditions.",
    );
  }

  void _showContactUs() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Contact Us",
                style: GoogleFonts.poppins(
                    fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => _launch("https://wa.me/252633227084"),
              icon: const Icon(Ionicons.logo_whatsapp),
              label: const Text("Chat on WhatsApp (+252 63 3227084)"),
              style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _launch("tel:+252653227084"),
              icon: const Icon(Ionicons.call_outline),
              label: const Text("Call Us (+252 65 3227084)"),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50)),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _launch(String url) async {
    if (!await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not launch $url')));
    }
  }

  void _showModernSheet(BuildContext context, String title, String content) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Text(title,
                    style: GoogleFonts.poppins(
                        fontSize: 24, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  children: [
                    Text(content,
                        style: GoogleFonts.poppins(fontSize: 16, height: 1.6)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}
