// lib/app/screens/settings.dart

import 'dart:io';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hantikaab/app/auth/wrapper.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hantikaab/app/auth/authprovider.dart';
import 'package:hantikaab/app/screens/subscribtion.dart';
import 'package:hantikaab/main.dart';
import 'package:hantikaab/theme.dart';

// =========================================================================
// == 1. DATA MODEL & SERVICE
// =========================================================================

class StoreSettings {
  final List<String> currencies;
  final String? logoUrl;
  final String? storeName;
  final String? address;
  final String? phone;
  final String language;
  final String invoiceTemplate;
  final bool isDarkMode;
  final int primaryColorValue;

  StoreSettings({
    this.currencies = const ['USD', 'SLSH'],
    this.logoUrl,
    this.storeName,
    this.address,
    this.phone,
    this.language = 'en',
    this.invoiceTemplate = 'default',
    this.isDarkMode = false,
    this.primaryColorValue = 0xFF0b65dd,
  });

  factory StoreSettings.fromFirestore(DocumentSnapshot doc) {
    Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
    return StoreSettings.fromMap(data);
  }

  factory StoreSettings.fromMap(Map<String, dynamic> data) {
    return StoreSettings(
      currencies: List<String>.from(data['currencies'] ?? ['USD', 'SLSH']),
      logoUrl: data['logoUrl'],
      storeName: data['name'] ?? data['storeName'] ?? 'My Store',
      address: data['address'] ?? data['storeAddress'],
      phone: data['phone'] ?? data['storePhone'],
      language: data['language'] ?? 'en',
      invoiceTemplate: data['invoiceTemplate'] ?? 'default',
      isDarkMode: data['isDarkMode'] ?? false,
      primaryColorValue: data['primaryColorValue'] ?? 0xFF0b65dd,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'currencies': currencies,
      'logoUrl': logoUrl,
      'name': storeName,
      'address': address,
      'phone': phone,
      'language': language,
      'invoiceTemplate': invoiceTemplate,
      'isDarkMode': isDarkMode,
      'primaryColorValue': primaryColorValue,
    };
  }
}

class SettingsService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final String? storeId;
  final String? userId;

  SettingsService({required this.storeId, this.userId});

  String get _settingsKey => 'cached_settings_$storeId';
  String get _storeInfoKey => 'cached_store_info_$storeId';

  // --- FIXED: ADDED THIS BACK FOR COMPATIBILITY ---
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
        final settings = StoreSettings.fromFirestore(snapshot.docs.first);
        _saveSettingsToLocal(settings); // Cache passively
        return settings;
      }
      return StoreSettings();
    });
  }

  Future<StoreSettings> getSettings() async {
    if (storeId == null) return StoreSettings();

    final prefs = await SharedPreferences.getInstance();
    final String? cachedJson = prefs.getString(_settingsKey);

    if (cachedJson != null) {
      try {
        return StoreSettings.fromMap(jsonDecode(cachedJson));
      } catch (e) {
        // ignore
      }
    }
    return await _fetchAndCacheSettings();
  }

  Future<StoreSettings> _fetchAndCacheSettings() async {
    try {
      final snapshot = await _firestore
          .collection('settings')
          .where('storeId', isEqualTo: storeId)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final settings = StoreSettings.fromFirestore(snapshot.docs.first);
        await _saveSettingsToLocal(settings);
        return settings;
      }
    } catch (e) {
      print("Network Error fetching settings: $e");
    }
    return StoreSettings();
  }

  Future<void> _saveSettingsToLocal(StoreSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toMap()));
  }

  Future<void> updateSettings(Map<String, dynamic> data) async {
    if (storeId == null) return;
    data['updatedAt'] = FieldValue.serverTimestamp();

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

    final currentSettings = await getSettings();
    final currentMap = currentSettings.toMap();
    final newMap = {...currentMap, ...data};
    await _saveSettingsToLocal(StoreSettings.fromMap(newMap));
  }

  Future<Map<String, dynamic>> getStoreInfo() async {
    if (storeId == null) return {};

    final prefs = await SharedPreferences.getInstance();
    final String? cachedJson = prefs.getString(_storeInfoKey);

    if (cachedJson != null) {
      try {
        return jsonDecode(cachedJson) as Map<String, dynamic>;
      } catch (e) {
        // ignore
      }
    }

    final doc = await _firestore.collection('stores').doc(storeId).get();
    if (doc.exists && doc.data() != null) {
      final data = doc.data()!;
      await prefs.setString(_storeInfoKey, jsonEncode(data));
      return data;
    }
    return {};
  }

  Future<void> updateStoreInfo(Map<String, dynamic> data) async {
    if (storeId == null) return;
    await _firestore.collection('stores').doc(storeId).update(data);

    final currentData = await getStoreInfo();
    final newData = {...currentData, ...data};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storeInfoKey, jsonEncode(newData));
  }

  Future<void> updateUserProfile(Map<String, dynamic> data) async {
    if (userId == null) return;
    await _firestore.collection('users').doc(userId).update(data);
  }

  Future<String?> uploadLogo(File imageFile) async {
    if (storeId == null) return null;
    try {
      final ref = _storage.ref().child('company_logos').child('$storeId.jpg');
      UploadTask uploadTask = ref.putFile(imageFile);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }
}

// =========================================================================
// == 2. MAIN SETTINGS SCREEN WIDGET
// =========================================================================

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late SettingsService _settingsService;
  bool _isLoading = false;
  bool _isDataLoaded = false;

  StoreSettings _settings = StoreSettings();

  String _selectedTemplate = 'default';
  List<String> _selectedCurrencies = [];
  List<String> _availableCurrencies = [
    'USD',
    'SLSH',
    'SOS',
    'KES',
    'FRANC',
    'ETB'
  ]; // Dynamic
  File? _logoImageFile;
  Color _selectedColor = const Color(0xFF0b65dd);

  final _userNameController = TextEditingController();
  final _userPhoneController = TextEditingController();
  final _storeNameController = TextEditingController();
  final _storePhoneController = TextEditingController();
  final _storeAddressController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authProvider = Provider.of<AppAuthProvider>(context);

    // 🔥 FIX: Prevent infinite loading loop by checking !_isLoading
    if (authProvider.storeId != null && !_isDataLoaded && !_isLoading) {
      _settingsService = SettingsService(
          storeId: authProvider.storeId, userId: authProvider.userId);

      _userNameController.text = authProvider.user?.name ?? '';
      _userPhoneController.text = authProvider.user?.phone ?? '';

      _loadData();
    }
  }

  // 🔥 FIX: OPTIMIZED DATA LOADING + DYNAMIC CURRENCIES
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // Fetch settings, store info, and dynamic currencies in parallel
      final results = await Future.wait([
        _settingsService.getSettings(),
        _settingsService.getStoreInfo(),
        FirebaseFirestore.instance.collection('currencies').get(),
      ]);

      // Unpack results
      _settings = results[0] as StoreSettings;
      final storeInfo = results[1] as Map<String, dynamic>;
      final currencySnap = results[2] as QuerySnapshot;

      List<String> globalCurrencies = [];
      if (currencySnap.docs.isNotEmpty) {
        globalCurrencies = currencySnap.docs
            .map((doc) =>
                (doc.data() as Map<String, dynamic>)['code']
                    ?.toString()
                    .toUpperCase() ??
                doc.id.toUpperCase())
            .toList();
      }

      if (mounted) {
        setState(() {
          _storeNameController.text =
              storeInfo['storeName'] ?? storeInfo['name'] ?? '';
          _storePhoneController.text = storeInfo['storePhone'] ?? '';
          _storeAddressController.text = storeInfo['storeAddress'] ?? '';

          _selectedCurrencies = List.from(_settings.currencies);
          // Ensure saved currencies and database currencies are in the available list
          _availableCurrencies = {
            ..._availableCurrencies,
            ...globalCurrencies,
            ..._selectedCurrencies
          }.toList();

          _selectedColor = Color(_settings.primaryColorValue);
          _selectedTemplate = _settings.invoiceTemplate;
          _isDataLoaded = true;
          _isLoading = false;
        });

        final themeProvider =
            Provider.of<ThemeProvider>(context, listen: false);
        if (themeProvider.isDarkMode != _settings.isDarkMode) {
          themeProvider.setTheme(_settings.isDarkMode);
        }
      }
    } catch (e) {
      // 🔥 FIX: If error occurs, force load completion to stop endless spinner
      if (mounted)
        setState(() {
          _isLoading = false;
          _isDataLoaded = true;
        });
    }
  }

  @override
  void dispose() {
    _userNameController.dispose();
    _userPhoneController.dispose();
    _storeNameController.dispose();
    _storePhoneController.dispose();
    _storeAddressController.dispose();
    super.dispose();
  }

  String _getPlanId(String? rawPlanId) {
    final plan = rawPlanId?.toLowerCase() ?? 'trial';
    if (['pro', 'standard'].contains(plan)) return 'standard';
    if (['plan3', 'business'].contains(plan)) return 'business';
    return 'trial';
  }

  Future<void> _pickLogoImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (pickedFile != null) {
      setState(() => _logoImageFile = File(pickedFile.path));
    }
  }

  Future<void> _handleSaveProfile() async {
    setState(() => _isLoading = true);
    try {
      await _settingsService.updateUserProfile({
        'name': _userNameController.text.trim(),
        'phone': _userPhoneController.text.trim(),
      });
      _showSnack('Profile updated successfully!');
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSaveCompanyInfo() async {
    setState(() => _isLoading = true);
    try {
      await _settingsService.updateStoreInfo({
        'storeName': _storeNameController.text.trim(),
        'name': _storeNameController.text.trim(),
        'storePhone': _storePhoneController.text.trim(),
        'storeAddress': _storeAddressController.text.trim(),
      });
      _showSnack('Company Information saved!');
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSaveBusinessSettings() async {
    setState(() => _isLoading = true);
    try {
      final Map<String, dynamic> dataToUpdate = {
        'invoiceTemplate': _selectedTemplate,
        'currencies': _selectedCurrencies,
      };

      if (_logoImageFile != null) {
        String? logoUrl = await _settingsService.uploadLogo(_logoImageFile!);
        if (logoUrl != null) {
          dataToUpdate['logoUrl'] = logoUrl;
        }
      }

      await _settingsService.updateSettings(dataToUpdate);
      await _settingsService
          .updateStoreInfo({'currencies': _selectedCurrencies});

      await _loadData();

      _showSnack('Business settings saved!');
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AppAuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final localeProvider = Provider.of<LocaleProvider>(context);

    if (authProvider.storeId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final rawPlan = authProvider.subscription?.planId;
    final planId = _getPlanId(rawPlan);
    final bool canUploadLogo = ['standard', 'business'].contains(planId);
    final bool isAdmin = authProvider.user?.role == 'admin';

    final Map<String, List<String>> availableTemplates = {
      'trial': ['default'],
      'standard': ['default', 'modern'],
      'business': ['default', 'modern', 'premium'],
    };
    final userAllowedTemplates = availableTemplates[planId] ?? ['default'];

    return Scaffold(
      appBar: AppBar(title: Text('Settings', style: GoogleFonts.poppins())),
      body: _isLoading && !_isDataLoaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              children: [
                _buildProfileCard(),
                const SizedBox(height: 16),
                _buildSecurityCard(),
                const SizedBox(height: 16),
                _buildCompanyInfoCard(isAdmin),
                const SizedBox(height: 16),
                _buildBusinessSettingsCard(_settings, canUploadLogo,
                    userAllowedTemplates, localeProvider,
                    isAdmin: isAdmin),
                const SizedBox(height: 16),
                _buildAppearanceCard(themeProvider),
                const SizedBox(height: 16),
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
                      _buildInfoTile(context, "Contact Us",
                          Ionicons.call_outline, _showContactUs),

                      // ---------------------------------------------------
                      // 🛡️ CRITICAL FIX: SAFE LOGOUT LOGIC
                      // ---------------------------------------------------
                      ListTile(
                        leading: Icon(Ionicons.log_out_outline,
                            color: Theme.of(context).colorScheme.error),
                        title: Text('Logout',
                            style: GoogleFonts.poppins(
                                color: Theme.of(context).colorScheme.error)),
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text("Logout"),
                              content: const Text("Ma hubtaa inaad ka baxdo?"),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text("Cancel")),
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(
                                        ctx); // Close the logout dialog

                                    // 🔥 THE NUCLEAR RESET: Erase the app history and return to the gatekeeper
                                    Navigator.of(context).pushAndRemoveUntil(
                                      MaterialPageRoute(
                                          builder: (context) =>
                                              const AuthWrapper()),
                                      (route) => false,
                                    );

                                    // Deep clean the session data
                                    Provider.of<AppAuthProvider>(context,
                                            listen: false)
                                        .signOut();
                                  },
                                  child: const Text("Logout",
                                      style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          );
                        },
                      )
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildProfileCard() {
    return _buildSectionCard(
        title: "My Profile",
        child: Column(
          children: [
            TextFormField(
              controller: _userNameController,
              decoration: InputDecoration(
                labelText: "Your Name",
                prefixIcon: const Icon(Ionicons.person_outline),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _userPhoneController,
              decoration: InputDecoration(
                labelText: "Your Phone",
                prefixIcon: const Icon(Ionicons.call_outline),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleSaveProfile,
                child: Text("Save Profile", style: GoogleFonts.poppins()),
              ),
            )
          ],
        ));
  }

  Widget _buildSecurityCard() {
    return _buildSectionCard(
      title: "Security & Login",
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Ionicons.shield_checkmark_outline,
            color: Color(0xFF0b65dd)),
        title: Text("Change Password", style: GoogleFonts.poppins()),
        subtitle: Text("Update your login credentials",
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey)),
        trailing: const Icon(Ionicons.chevron_forward, size: 16),
        onTap: _showChangePasswordSheet,
      ),
    );
  }

  Widget _buildCompanyInfoCard(bool isAdmin) {
    return _buildSectionCard(
      title: "Company Information",
      child: Column(
        children: [
          TextFormField(
            controller: _storeNameController,
            enabled: isAdmin,
            decoration: InputDecoration(
              labelText: "Company Name",
              prefixIcon: const Icon(Ionicons.business_outline),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _storePhoneController,
            enabled: isAdmin,
            decoration: InputDecoration(
              labelText: "Company Phone",
              prefixIcon: const Icon(Ionicons.call_outline),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _storeAddressController,
            enabled: isAdmin,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: "Company Address",
              prefixIcon: const Icon(Ionicons.location_outline),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleSaveCompanyInfo,
                child: Text("Save Company Info", style: GoogleFonts.poppins()),
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 16.0),
              child: Text("Only the admin can edit company info.",
                  style: GoogleFonts.poppins(color: Colors.grey, fontSize: 12)),
            )
        ],
      ),
    );
  }

  Widget _buildBusinessSettingsCard(StoreSettings settings, bool canUploadLogo,
      List<String> userAllowedTemplates, LocaleProvider localeProvider,
      {required bool isAdmin}) {
    return _buildSectionCard(
      title: "Business Settings",
      child: Column(
        children: [
          _buildLogoUploader(settings.logoUrl, canUploadLogo, isAdmin),
          const SizedBox(height: 24),
          _buildTemplateSelector(userAllowedTemplates, isAdmin),
          const SizedBox(height: 16),
          _buildCurrencySelector(isAdmin),
          const SizedBox(height: 16),
          _buildLanguageSelector(localeProvider),
          const SizedBox(height: 24),
          if (isAdmin)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleSaveBusinessSettings,
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(color: Colors.white))
                    : const Text("Save Business Settings"),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard(ThemeProvider themeProvider) {
    return _buildSectionCard(
      title: "Appearance",
      child: Column(
        children: [
          SwitchListTile(
            title: Text('Dark Mode', style: GoogleFonts.poppins()),
            value: themeProvider.isDarkMode,
            onChanged: (value) {
              themeProvider.setTheme(value);
              _settingsService.updateSettings({'isDarkMode': value});
            },
            secondary: Icon(
                themeProvider.isDarkMode ? Ionicons.moon : Ionicons.sunny,
                color: Theme.of(context).primaryColor),
          ),
          const Divider(),
          ListTile(
            leading: Icon(Ionicons.color_palette_outline,
                color: Theme.of(context).primaryColor),
            title: Text("Primary Color", style: GoogleFonts.poppins()),
            trailing: CircleAvatar(backgroundColor: _selectedColor, radius: 14),
            onTap: () => _showColorPicker(context),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.only(bottom: 0),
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

  Widget _buildLogoUploader(
      String? existingLogoUrl, bool canUpload, bool isAdmin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Company Logo",
            style:
                GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 12),
        Center(
          child: InkWell(
            onTap: !isAdmin
                ? null
                : (canUpload
                    ? _pickLogoImage
                    : () => _showUpgradeDialog("Company Logo")),
            borderRadius: BorderRadius.circular(60),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.grey.shade200,
                  backgroundImage: _logoImageFile != null
                      ? FileImage(_logoImageFile!)
                      : (existingLogoUrl != null && existingLogoUrl.isNotEmpty
                          ? NetworkImage(existingLogoUrl)
                          : null) as ImageProvider?,
                  child: (_logoImageFile == null &&
                          (existingLogoUrl == null || existingLogoUrl.isEmpty))
                      ? Icon(Ionicons.business_outline,
                          size: 40, color: Colors.grey.shade500)
                      : null,
                ),
                if (isAdmin)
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
                          size: 16),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTemplateSelector(List<String> allowedTemplates, bool isAdmin) {
    return DropdownButtonFormField<String>(
      value: _selectedTemplate,
      decoration: InputDecoration(
        labelText: 'Invoice Template',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        prefixIcon: const Icon(Ionicons.document_text_outline),
      ),
      onChanged: isAdmin
          ? (newValue) {
              if (newValue != null) {
                if (allowedTemplates.contains(newValue)) {
                  setState(() => _selectedTemplate = newValue);
                } else {
                  _showUpgradeDialog("Invoice Templates");
                }
              }
            }
          : null,
      items: ['default', 'modern', 'premium'].map((String value) {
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
    );
  }

  // 🔥 Dialog to add a custom currency code
  void _showAddCurrencyDialog() {
    final customCurrController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Add Custom Currency",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: customCurrController,
          maxLength: 5,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: "e.g., GBP, AED, EUR",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white),
            onPressed: () {
              final newCurr = customCurrController.text.trim().toUpperCase();
              if (newCurr.isNotEmpty) {
                setState(() {
                  if (!_availableCurrencies.contains(newCurr)) {
                    _availableCurrencies.add(newCurr);
                  }
                  if (!_selectedCurrencies.contains(newCurr)) {
                    _selectedCurrencies.add(newCurr);
                  }
                });
                Navigator.pop(ctx);
              }
            },
            child: const Text("Add"),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrencySelector(bool isAdmin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: InputDecoration(
              labelText: 'Accepted Currencies',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
          child: Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: [
              ..._availableCurrencies.map((currency) {
                return FilterChip(
                  label: Text(currency),
                  selected: _selectedCurrencies.contains(currency),
                  onSelected: !isAdmin
                      ? null
                      : (selected) {
                          setState(() {
                            if (selected) {
                              _selectedCurrencies.add(currency);
                            } else {
                              if (_selectedCurrencies.length > 1) {
                                _selectedCurrencies.remove(currency);
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'At least one currency must be selected.'),
                                    backgroundColor: Colors.redAccent,
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              }
                            }
                          });
                        },
                );
              }),
              if (isAdmin)
                ActionChip(
                  label: const Text('+ Custom'),
                  backgroundColor:
                      Theme.of(context).primaryColor.withOpacity(0.1),
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                      color: Theme.of(context).primaryColor,
                      fontWeight: FontWeight.bold),
                  onPressed: _showAddCurrencyDialog,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLanguageSelector(LocaleProvider localeProvider) {
    return DropdownButtonFormField<Locale>(
      value: localeProvider.locale,
      decoration: InputDecoration(
        labelText: 'System Language',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        prefixIcon: const Icon(Ionicons.language_outline),
      ),
      items: L10n.all.map((locale) {
        final language = L10n.getLanguage(locale.languageCode);
        return DropdownMenuItem(value: locale, child: Text(language));
      }).toList(),
      onChanged: (locale) {
        if (locale != null) {
          localeProvider.setLocale(locale);
          _settingsService.updateSettings({'language': locale.languageCode});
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
              _settingsService
                  .updateSettings({'primaryColorValue': pickerColor.value});
            },
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(msg),
          backgroundColor: isError ? Colors.red : Colors.green),
    );
  }

  void _showUpgradeDialog(String featureName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text("Upgrade Required",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(
            "To use '$featureName', please upgrade your plan to Standard or Business.",
            style: GoogleFonts.poppins()),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SubscriptionScreen()));
            },
            child: const Text("Upgrade Now"),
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

  void _showAboutHantiKaab() {
    _showModernSheet(
      context,
      "About HantiKaab",
      "",
      customContent: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "HantiKaab is the Modern Business Operating System designed specifically for the dynamic and growing markets of the Horn of Africa...",
            style: GoogleFonts.poppins(fontSize: 15, height: 1.6),
          ),
          const SizedBox(height: 20),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: "Visit our website: ",
                  style:
                      GoogleFonts.poppins(color: Colors.black87, fontSize: 15),
                ),
                TextSpan(
                  text: "hantikaab.hiigsitech.com",
                  style: GoogleFonts.poppins(
                    color: Theme.of(context).primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    decoration: TextDecoration.underline,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () async {
                      const url = "https://hantikaab.hiigsitech.com";
                      if (!await launchUrl(Uri.parse(url),
                          mode: LaunchMode.externalApplication)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Could not launch url')));
                      }
                    },
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  void _showDeveloperInfo() {
    _showModernSheet(
      context,
      "About the Developer",
      "",
      customContent: Column(
        children: [
          Center(
            child: CircleAvatar(
              radius: 50,
              backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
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
              child: Text("Full-Stack Developer & Digital Marketing Specialist",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                      fontSize: 16, color: Colors.grey.shade600))),
          const Divider(height: 40),
          Text(
            "Passionate about building elegant, high-performance applications that solve real-world problems...",
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 16, height: 1.6),
          ),
          const SizedBox(height: 24),
          _buildContactRow(Ionicons.logo_whatsapp, "WhatsApp",
              "+252 63 3227084", "https://wa.me/252633227084"),
          _buildContactRow(Ionicons.call_outline, "Phone", "+252 65 3227084",
              "tel:+252653227084"),
        ],
      ),
    );
  }

  void _showTermsAndPrivacy() {
    _showModernSheet(
      context,
      "Terms of Service & Privacy Policy",
      "Your privacy is important to us. It is HantiKaab's policy to respect your privacy...",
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

  void _launch(String url) async {
    if (!await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not launch $url')));
      }
    }
  }

  void _showModernSheet(BuildContext context, String title, String content,
      {Widget? customContent}) {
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
              Center(
                  child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(2)))),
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
                    if (content.isNotEmpty)
                      Text(content,
                          style:
                              GoogleFonts.poppins(fontSize: 16, height: 1.6)),
                    if (customContent != null) customContent,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showChangePasswordSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: const _ChangePasswordForm(),
      ),
    );
  }
}

class _ChangePasswordForm extends StatefulWidget {
  const _ChangePasswordForm();

  @override
  State<_ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<_ChangePasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _currentPassController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final provider = Provider.of<AppAuthProvider>(context, listen: false);

    try {
      await provider.updatePassword(
        _currentPassController.text,
        _newPassController.text,
      );
      if (mounted) Navigator.of(context).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Password updated successfully!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      String errorMessage = e.toString();
      if (errorMessage.contains("Exception:")) {
        errorMessage = errorMessage.replaceAll("Exception:", "").trim();
      }
      if (mounted) {
        setState(() {
          _errorMessage = errorMessage;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendResetEmail() async {
    setState(() {
      _errorMessage = null;
    });
    final provider = Provider.of<AppAuthProvider>(context, listen: false);
    try {
      await provider.sendPasswordResetEmail();
      if (mounted) Navigator.of(context).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Password reset email sent! Check your inbox."),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = "Error: $e");
      }
    }
  }

  @override
  void dispose() {
    _currentPassController.dispose();
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Text(
                "Change Password",
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Enter your current password to verify it's you, then create a new one.",
                style:
                    GoogleFonts.poppins(color: Colors.grey[600], fontSize: 14),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _currentPassController,
                obscureText: _obscureCurrent,
                decoration: InputDecoration(
                  labelText: "Old Password",
                  prefixIcon: const Icon(Ionicons.lock_closed_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureCurrent
                        ? Ionicons.eye_off_outline
                        : Ionicons.eye_outline),
                    onPressed: () =>
                        setState(() => _obscureCurrent = !_obscureCurrent),
                  ),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val!.isEmpty ? "Enter old password" : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _newPassController,
                obscureText: _obscureNew,
                decoration: InputDecoration(
                  labelText: "New Password",
                  prefixIcon: const Icon(Ionicons.key_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureNew
                        ? Ionicons.eye_off_outline
                        : Ionicons.eye_outline),
                    onPressed: () => setState(() => _obscureNew = !_obscureNew),
                  ),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) {
                  if (val!.isEmpty) return "Enter new password";
                  if (val.length < 6) return "At least 6 characters required";
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmPassController,
                obscureText: _obscureConfirm,
                decoration: InputDecoration(
                  labelText: "Confirm New Password",
                  prefixIcon: const Icon(Ionicons.checkmark_circle_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureConfirm
                        ? Ionicons.eye_off_outline
                        : Ionicons.eye_outline),
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                  ),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) {
                  if (val != _newPassController.text) {
                    return "Passwords do not match";
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(color: Colors.white))
                      : Text("Update Password",
                          style: GoogleFonts.poppins(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: _sendResetEmail,
                  child: Text(
                    "Forgot Password? Reset via Email",
                    style: GoogleFonts.poppins(
                        color: Theme.of(context).primaryColor),
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Ionicons.alert_circle, color: Colors.red, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.poppins(
                              color: Colors.red, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

// --- REMOVED THE DUPLICATE StringExtension TO FIX CONFLICTS ---
// The one in maincont.dart will handle it if imported, or we assume it's there.
// If you need it here locally, rename it to avoid collision:
extension SettingsStringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}
