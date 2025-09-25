// //main.dart

// import 'package:flutter/material.dart';

// import 'package:flutter/services.dart';

// import 'package:shared_preferences/shared_preferences.dart';

// import 'dart:convert';

// import 'package:fluttertoast/fluttertoast.dart';

// import 'package:shiksha_gpt/screens/login_screen.dart';

// import 'package:shiksha_gpt/screens/splash_screen.dart';

// import 'package:shiksha_gpt/screens/chat_screen.dart'; // New import

// import 'package:shiksha_gpt/screens/settings_screen.dart';



// // Define the possible screen types

// enum ScreenType { splash, login, chat, settings }



// enum ThemeType { light, dark }



// class UserProfile {

//   final String id;

//   final String name;

//   final String email;

//   final String contact;

//   final String grade;

//   final EntityInfo entityInfo;



//   UserProfile({

//     required this.id,

//     required this.name,

//     required this.email,

//     required this.contact,

//     required this.grade,

//     required this.entityInfo,

//   });



//   factory UserProfile.fromJson(Map<String, dynamic> json) {

//     return UserProfile(

//       id: json['_id'],

//       name: json['name'],

//       email: json['email'],

//       contact: json['contact'],

//       grade: json['grade'],

//       entityInfo: EntityInfo.fromJson(json['entity_info']),

//     );

//   }



//   Map<String, dynamic> toJson() {

//     return {

//       '_id': id,

//       'name': name,

//       'email': email,

//       'contact': contact,

//       'grade': grade,

//       'entity_info': entityInfo.toJson(),

//     };

//   }

// }



// class EntityInfo {

//   final String id;

//   final String name;



//   EntityInfo({required this.id, required this.name});



//   factory EntityInfo.fromJson(Map<String, dynamic> json) {

//     return EntityInfo(

//       id: json['_id'],

//       name: json['name'],

//     );

//   }



//   Map<String, dynamic> toJson() {

//     return {

//       '_id': id,

//       'name': name,

//     };

//   }

// }



// // --- Theme Data ---

// ThemeData lightThemeData = ThemeData(

//   brightness: Brightness.light,

//   colorScheme: const ColorScheme.light(

//     primary: Color(0xFF3B82F6),

//     onPrimary: Color.fromARGB(255, 224, 230, 243),

//     secondary: Color.fromARGB(255, 240, 240, 241),

//     onSecondary: Color(0xFF4E4D4D),

//     surface: Color.fromARGB(255, 247, 246, 246),

//     onSurface: Color(0xFF151515),

//     

//   ),

//  //scaffoldBackgroundColor: const Color(0xFFF3F4F6),

//   // inputDecorationTheme: InputDecorationTheme(

//   //   border: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     borderSide: const BorderSide(color: Color(0xFFD1D5DB)),

//   //   ),

//   //   enabledBorder: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     borderSide: const BorderSide(color: Color(0xFFD1D5DB)),

//   //   ),

//   //   focusedBorder: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     borderSide: const BorderSide(color: Color(0xFF153166)),

//   //   ),

//   //   fillColor: Color.fromARGB(255, 242, 243, 244),

//   //   filled: true,

//   // ),

// );



// ThemeData darkThemeData = ThemeData(

//   brightness: Brightness.dark,

//   colorScheme: const ColorScheme.dark(

//     primary: Color(0xFF3B82F6),

//     onPrimary: Color.fromARGB(255, 70, 70, 71),

//     secondary: Color.fromARGB(255, 31, 31, 31),

//     onSecondary: Color(0xFFE5E6E7),

//     surface: Color.fromARGB(255, 21, 21, 21),

//     onSurface: Color(0xFFF3F4F6),

//     

//   ),

//   //scaffoldBackgroundColor: const Color(0xFF151515),

//   // inputDecorationTheme: InputDecorationTheme(

//   //     border: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     borderSide: const BorderSide(color: Color(0xFF4B5563)),

//   //   ),

//   //    enabledBorder: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     borderSide: const BorderSide(color: Color(0xFF4B5563)),

//   //   ),

//   //   focusedBorder: OutlineInputBorder(

//   //     borderRadius: BorderRadius.circular(9999),

//   //     //borderSide: const BorderSide(color: Color(0xFF3B82F6)),

//   //   ),

//   //   fillColor: Color.fromARGB(255, 31, 31, 31),

//   //   filled: true,

//   // ),

// );



// // --- Main Application Widget ---

// void main() {

//   runApp(const MyApp());

// }



// class MyApp extends StatefulWidget {

//   const MyApp({super.key});



//   @override

//   State<MyApp> createState() => _MyAppState();

// }



// class _MyAppState extends State<MyApp> {

//   ScreenType _currentScreen = ScreenType.splash;

//   ThemeType? _theme;

//   String? _accessToken;

//   UserProfile? _userProfile;



//   // State variables for LoginScreen

//   String _school = '';

//   String _username = '';

//   String _password = '';

//   String _loginError = '';



//   // State variables for ChatScreen

//   bool _isSidebarOpen = false;



//   @override

//   void initState() {

//     super.initState();

//     // Use Future.delayed to simulate a splash screen delay

//     Future.delayed(const Duration(seconds: 2), _loadSettings);

//   }



//   // A method to get the correct theme data

//   ThemeData get _currentThemeData {

//     return (_theme ?? ThemeType.light) == ThemeType.light ? lightThemeData : darkThemeData;

//   }



//   Future<void> _loadSettings() async {

//     final prefs = await SharedPreferences.getInstance();

//     final token = prefs.getString('accessToken');

//     final savedTheme = prefs.getString('app_theme');

//     final savedUserProfile = prefs.getString('userProfile');



//     setState(() {

//       if (savedTheme == 'light' || savedTheme == 'dark') {

//         _theme = savedTheme == 'light' ? ThemeType.light : ThemeType.dark;

//       }

//       if (token != null && savedUserProfile != null) {

//         _accessToken = token;

//         _userProfile = UserProfile.fromJson(jsonDecode(savedUserProfile));

//         _currentScreen = ScreenType.chat;

//       } else {

//         _currentScreen = ScreenType.login;

//       }

//     });

//   }



//   Future<void> _handleLogin(String token, UserProfile userProfile) async {

//     final prefs = await SharedPreferences.getInstance();

//     await prefs.setString('userProfile', jsonEncode(userProfile.toJson()));

//     await prefs.setString('accessToken', token); // Also save the access token here

//     setState(() {

//       _userProfile = userProfile;

//       _accessToken = token;

//       _currentScreen = ScreenType.chat;

//     });

//   }



//   Future<void> _handleSignOut() async {

//     try {

//       final prefs = await SharedPreferences.getInstance();

//       await prefs.remove('accessToken');

//       await prefs.remove('userProfile');

//       setState(() {

//         _accessToken = null;

//         _currentScreen = ScreenType.login;

//         _school = '';

//         _username = '';

//         _password = '';

//         _userProfile = null;

//       });

//     } catch (e) {

//       debugPrint('Failed to remove token: $e');

//       Fluttertoast.showToast(

//         msg: "Error signing out, please restart the app.",

//         toastLength: Toast.LENGTH_LONG,

//         gravity: ToastGravity.BOTTOM,

//         backgroundColor: Colors.red,

//         textColor: Colors.white,

//       );

//     }

//   }



//   void _handleSetTheme(ThemeType newTheme) async {

//     try {

//       final prefs = await SharedPreferences.getInstance();

//       await prefs.setString('app_theme', newTheme.name);

//       setState(() {

//         _theme = newTheme;

//       });

//     } catch (e) {

//       debugPrint('Failed to save theme: $e');

//     }

//   }



//   void _handleBackToChatWithSidebar() {

//     setState(() {

//       _currentScreen = ScreenType.chat;

//       _isSidebarOpen = true;

//     });

//   }



//   Widget _renderScreen() {

//     switch (_currentScreen) {

//       case ScreenType.splash:

//         return const SplashScreen();

//       case ScreenType.login:

//         return LoginScreen(

//           onLogin: _handleLogin,

//           school: _school,

//           onSchoolChanged: (s) => setState(() => _school = s),

//           username: _username,

//           onUsernameChanged: (u) => setState(() => _username = u),

//           password: _password,

//           onPasswordChanged: (p) => setState(() => _password = p),

//           loginError: _loginError,

//           onLoginErrorChanged: (e) => setState(() => _loginError = e),

//         );

//       case ScreenType.chat:

//         if (_accessToken != null && _userProfile != null) {

//           return ChatScreen(

//             isSidebarOpen: _isSidebarOpen,

//             onSidebarToggled: (isOpen) => setState(() => _isSidebarOpen = isOpen),

//             setCurrentScreen: (screen) => setState(() => _currentScreen = screen),

//             accessToken: _accessToken!,

//             userProfile: _userProfile!,

//           );

//         } else {

//           return const SizedBox.shrink();

//         }

//       case ScreenType.settings:

//         return SettingsScreen(

//           currentTheme: _theme ?? ThemeType.light,

//           onSetTheme: _handleSetTheme,

//           onBack: _handleBackToChatWithSidebar,

//           onSignOut: _handleSignOut,

//           accessToken: _accessToken,

//         );

//       default:

//         return const SizedBox.shrink();

//     }

//   }



//   @override

//   Widget build(BuildContext context) {

//     return MaterialApp(

//       title: 'ShikshaGPT',

//       theme: _currentThemeData,

//       home: AnnotatedRegion<SystemUiOverlayStyle>(

//         value: SystemUiOverlayStyle(

//           statusBarColor: _currentThemeData.colorScheme.surface, // your theme color

//           statusBarIconBrightness: _currentThemeData.brightness == Brightness.light

//               ? Brightness.dark

//               : Brightness.light,

//           statusBarBrightness: _currentThemeData.brightness == Brightness.light

//               ? Brightness.light

//               : Brightness.dark,

//         ),

//         child: Scaffold(

//           extendBodyBehindAppBar: true, // 👈 let Scaffold draw behind status bar

//           body: Container(

//             color: _currentThemeData.colorScheme.surface, // 👈 paint status bar bg

//             child: SafeArea(

//               top: true,

//               bottom: false,

//               child: _renderScreen(),

//             ),

//           ),

//         ),

//       ),

//     );

//   }

// }