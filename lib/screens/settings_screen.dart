//settings_screen.dart
import 'package:flutter/material.dart';
import 'package:shiksha_gpt/main.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

// --- API Endpoints ---
const String currentUserUrl = 'https://shiksha-gpt.com/api/auth/current-user';

// Define the user data interface based on the API response
class UserData {
  final String id;
  final String name;
  final String email;
  final String contact;
  final String entity;
  final String grade;
  final String createdAt;
  final String updatedAt;
  final EntityInfo entityInfo;

  UserData({
    required this.id,
    required this.name,
    required this.email,
    required this.contact,
    required this.entity,
    required this.grade,
    required this.createdAt,
    required this.updatedAt,
    required this.entityInfo,
  });

  factory UserData.fromJson(Map<String, dynamic> json) {
    return UserData(
      id: json['_id'],
      name: json['name'],
      email: json['email'],
      contact: json['contact'],
      entity: json['entity'],
      grade: json['grade'],
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
      entityInfo: EntityInfo.fromJson(json['entity_info']),
    );
  }
}

class EntityInfo {
  final String id;
  final String name;
  final String address;
  final String contact;
  final String createdAt;
  final String updatedAt;

  EntityInfo({
    required this.id,
    required this.name,
    required this.address,
    required this.contact,
    required this.createdAt,
    required this.updatedAt,
  });

  factory EntityInfo.fromJson(Map<String, dynamic> json) {
    return EntityInfo(
      id: json['_id'],
      name: json['name'],
      address: json['address'],
      contact: json['contact'],
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
    );
  }
}

// --- Placeholder for API Kit's get function ---
Future<http.Response> get(String url, String accessToken) async {
  return http.get(
    Uri.parse(url),
    headers: <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Authorization': 'Bearer $accessToken',
    },
  );
}

class SettingsScreen extends StatefulWidget {
  final ThemeType currentTheme;
  final Function(ThemeType) onSetTheme;
  final VoidCallback onBack;
  final VoidCallback onSignOut;
  final String? accessToken;

  const SettingsScreen({
    super.key,
    required this.currentTheme,
    required this.onSetTheme,
    required this.onBack,
    required this.onSignOut,
    required this.accessToken,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  UserData? _userData;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    if (widget.accessToken == null) {
      setState(() {
        _error = "No access token provided.";
        _loading = false;
      });
      return;
    }

    try {
      final response = await get(currentUserUrl, widget.accessToken!);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _userData = UserData.fromJson(data);
        });
      } else {
        throw Exception('Failed to fetch user data: ${response.statusCode}');
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  void _handleThemeChange(ThemeType newTheme) {
    widget.onSetTheme(newTheme);
  }

  String _getUserInitials(String? name) {
    if (name == null || name.isEmpty) return 'U';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return (parts.first[0] + parts.last[0]).toUpperCase();
    }
    return parts.first[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.colorScheme.onSurface),
          onPressed: widget.onBack,
        ),
        title: Text(
          'Settings',
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text('Error: $_error', style: TextStyle(color: theme.colorScheme.onSurface)))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // User Profile Section
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: widget.currentTheme == ThemeType.dark ? const Color(0xFF3C3E41) : theme.colorScheme.primary,
                            child: Text(
                              _getUserInitials(_userData?.name),
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _userData?.name ?? 'User name',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                _userData?.email ?? 'user email',
                                style: TextStyle(
                                  color: widget.currentTheme == ThemeType.dark ? const Color(0xFF6B6C6D) : const Color(0xFF6B6C6D),
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                _userData?.contact ?? 'contact',
                                style: TextStyle(
                                  color: widget.currentTheme == ThemeType.dark ? const Color(0xFF6B6C6D) : const Color(0xFF6B6C6D),
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      // Settings Menu Items
                      _buildMenuItem(context, Icons.mail, _userData?.email ?? 'user email'),
                      _buildMenuItem(context, Icons.phone, _userData?.contact ?? 'contact'),
                      _buildMenuItem(context, Icons.school, 'Grade: ${_userData?.grade ?? 'N/A'}'),
                      _buildMenuItem(context, Icons.flag, 'School: ${_userData?.entityInfo.name ?? 'N/A'}'),
                      _buildMenuItem(context, Icons.info_outline, 'About'),
                      _buildMenuItem(context, Icons.credit_card, 'Credit Usage: N/A'),
                      // Sign out button
                      ElevatedButton.icon(
                        onPressed: widget.onSignOut,
                        icon: const Icon(Icons.logout, color: Color(0xFFEF4444)),
                        label: const Text('Sign out', style: TextStyle(color: Color(0xFFEF4444))),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: const Color(0xFFEF4444),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          alignment: Alignment.centerLeft,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Theme Option
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: widget.currentTheme == ThemeType.dark ? const Color(0xFF888A8D) : const Color(0xFFD1D1D1), width: 0.2),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'App Theme',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Row(
                              children: [
                                _ThemeButton(
                                  label: 'Light',
                                  isSelected: widget.currentTheme == ThemeType.light,
                                  onPressed: () => _handleThemeChange(ThemeType.light),
                                  theme: theme,
                                ),
                                _ThemeButton(
                                  label: 'Dark',
                                  isSelected: widget.currentTheme == ThemeType.dark,
                                  onPressed: () => _handleThemeChange(ThemeType.dark),
                                  theme: theme,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildMenuItem(BuildContext context, IconData icon, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.onBackground, size: 20),
          const SizedBox(width: 26),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 16, color: theme.colorScheme.onBackground),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onPressed;
  final ThemeData theme;

  const _ThemeButton({
    required this.label,
    required this.isSelected,
    required this.onPressed,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(9999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primary : theme.colorScheme.background,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.onBackground.withOpacity(0.3),
            width: 0.3,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.onBackground,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
