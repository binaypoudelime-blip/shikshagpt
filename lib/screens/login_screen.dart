import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shiksha_gpt/main.dart';


// --- API Endpoints ---
const String entitiesUrl = 'https://shiksha-gpt.com/api/entities';
const String loginUrl = 'https://shiksha-gpt.com/api/auth/login';

// --- Placeholder for API Kit's post function ---
Future<http.Response> post(String url, String username, String password, String schoolId) async {
  final response = await http.post(
    Uri.parse(url),
    headers: <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
    },
    body: jsonEncode(<String, dynamic>{
      'entity': schoolId,
      'email': username,
      'password': password,
    }),
  );
  return response;
}

// Define the structure of a school object from the API response
class SchoolEntity {
  final String id;
  final String name;
  final String address;
  final String contact;
  final String createdAt;
  final String updatedAt;

  SchoolEntity({
    required this.id,
    required this.name,
    required this.address,
    required this.contact,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SchoolEntity.fromJson(Map<String, dynamic> json) {
    return SchoolEntity(
      id: json['_id'],
      name: json['name'],
      address: json['address'],
      contact: json['contact'],
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
    );
  }
}

class LoginScreen extends StatefulWidget {
  // Corrected the type to match the signature in main.dart
  final Function(String, UserProfile) onLogin;
  final String school;
  final ValueChanged<String> onSchoolChanged;
  final String username;
  final ValueChanged<String> onUsernameChanged;
  final String password;
  final ValueChanged<String> onPasswordChanged;
  final String loginError;
  final ValueChanged<String> onLoginErrorChanged;

  const LoginScreen({
    super.key,
    required this.onLogin,
    required this.school,
    required this.onSchoolChanged,
    required this.username,
    required this.onUsernameChanged,
    required this.password,
    required this.onPasswordChanged,
    required this.loginError,
    required this.onLoginErrorChanged,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  List<SchoolEntity> _availableSchools = [];
  bool _loadingSchools = true;
  String _schoolsError = '';
  bool _isAuthenticating = false;

  @override
  void initState() {
    super.initState();
    _fetchSchools();
  }

  Future<void> _fetchSchools() async {
    setState(() {
      _loadingSchools = true;
      _schoolsError = '';
    });
    try {
      final response = await http.get(Uri.parse(entitiesUrl));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _availableSchools = data.map((json) => SchoolEntity.fromJson(json)).toList();
      } else {
        _schoolsError = 'Failed to load schools: Status code ${response.statusCode}';
      }
    } catch (e) {
      _schoolsError = 'Failed to load schools: $e';
    } finally {
      setState(() {
        _loadingSchools = false;
      });
    }
  }

  Future<void> _handleLoginAttempt() async {
    if (widget.school.isEmpty || widget.username.isEmpty || widget.password.isEmpty) {
      widget.onLoginErrorChanged('All fields are required.');
      Fluttertoast.showToast(
        msg: 'All fields are required.',
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
      );
      return;
    }

    setState(() {
      _isAuthenticating = true;
      widget.onLoginErrorChanged('');
    });

    try {
      final response = await post(loginUrl, widget.username, widget.password, widget.school);
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (data['access_token'] != null && data['user'] != null) {
          final userProfile = UserProfile.fromJson(data['user']);
          widget.onLogin(data['access_token'], userProfile); // Pass both token and userProfile
          Fluttertoast.showToast(
            msg: "Login Successful",
            toastLength: Toast.LENGTH_SHORT,
            gravity: ToastGravity.CENTER,
          );
        } else {
          Fluttertoast.showToast(
            msg: "Login successful, but no token or user data.",
            toastLength: Toast.LENGTH_LONG,
            gravity: ToastGravity.BOTTOM,
          );
        }
      } else {
        String errorMessage = 'Invalid credentials or an unknown error occurred.';
        if (data['detail'] != null) {
          errorMessage = data['detail'].toString();
        } else if (data['message'] != null) {
          errorMessage = data['message'].toString();
        }
        widget.onLoginErrorChanged(errorMessage);
        Fluttertoast.showToast(
          msg: "Login Failed: $errorMessage",
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.CENTER,
        );
      }
    } catch (e) {
      widget.onLoginErrorChanged('Could not connect to the server: $e');
      Fluttertoast.showToast(
        msg: "Network Error: Could not connect to the server.",
        toastLength: Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
      );
    } finally {
      setState(() {
        _isAuthenticating = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  offset: const Offset(0, 10),
                  blurRadius: 20,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Welcome Back!',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: theme.brightness == Brightness.dark ? const Color(0xFF6F9AEF) : const Color(0xFF153166),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                // School Picker
                Text('Select Your School', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                _loadingSchools
                    ? const Center(child: CircularProgressIndicator())
                    : _schoolsError.isNotEmpty
                        ? Text(_schoolsError, style: const TextStyle(color: Colors.red))
                        : DropdownButtonFormField<String>(
                            initialValue: widget.school.isEmpty ? null : widget.school,
                            decoration: InputDecoration(
                              hintText: 'Choose a school',
                              filled: true,
                              fillColor: theme.colorScheme.secondary,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(9999),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Choose a school', style: TextStyle(color: Colors.grey)),
                              ),
                              ..._availableSchools.map((s) {
                                return DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.name),
                                );
                              }),
                            ],
                            onChanged: (String? newValue) {
                              if (newValue != null) {
                                widget.onSchoolChanged(newValue);
                              }
                            },
                          ),
                const SizedBox(height: 20),

                // Username Input
                Text('Username', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                TextFormField(
                  decoration: InputDecoration(
                    hintText: 'Enter your username',
                    filled: true,
                    fillColor: theme.colorScheme.secondary,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9999),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  onChanged: widget.onUsernameChanged,
                  initialValue: widget.username,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                ),
                const SizedBox(height: 20),

                // Password Input
                Text('Password', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                TextFormField(
                  decoration: InputDecoration(
                    hintText: 'Enter your password',
                    filled: true,
                    fillColor: theme.colorScheme.secondary,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9999),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  onChanged: widget.onPasswordChanged,
                  initialValue: widget.password,
                  obscureText: true,
                ),
                const SizedBox(height: 20),

                if (widget.loginError.isNotEmpty)
                  Text(
                    widget.loginError,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 10),

                // Login Button
                ElevatedButton(
                  onPressed: _isAuthenticating ? null : _handleLoginAttempt,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _isAuthenticating
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text(
                          'Log In',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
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
