// import 'package:flutter/material.dart';
// import 'package:gpt_markdown/gpt_markdown.dart';


// // Theme Color for Summarizer (Vibrant Green)
// const Color _activeColor = Color.fromARGB(160, 94, 15, 164);

// class SummaryDisplayScreen extends StatelessWidget {
//   final String summary;
//   final String unitName;
//   final VoidCallback onBackToSummarizer;

//   const SummaryDisplayScreen({
//     super.key,
//     required this.summary,
//     required this.unitName,
//     required this.onBackToSummarizer,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
    
//     return Scaffold(
//       backgroundColor: theme.colorScheme.secondary, // Use theme secondary color
//       appBar: AppBar(
//         backgroundColor: theme.colorScheme.secondary,
//         elevation: 0,
//         leading: IconButton(
//           icon: const Icon(Icons.arrow_back),
//           onPressed: onBackToSummarizer,
//           color: theme.colorScheme.onSecondary,
//         ),
//         title: Text(
//           unitName,
//           style: theme.textTheme.titleLarge?.copyWith(
//             fontWeight: FontWeight.bold,
//             color: theme.colorScheme.onSecondary,
//           ),
//         ),
//       ),
//       body: Column(
//         children: [
//           // Scrollable Summary Content
//           Expanded(
//             child: SingleChildScrollView(
//               padding: const EdgeInsets.all(16.0),
//               child: GptMarkdown(
//                 summary,
//                 style: theme.textTheme.bodyMedium?.copyWith(
//                   color: theme.colorScheme.onSecondary, // Use theme text color
//                   fontSize: 16,
//                 ),
//                 // // Custom styles for markdown elements
//                 // code: TextStyle(color: _activeColor),
//                 // h1: theme.textTheme.headlineSmall?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
//                 // h2: theme.textTheme.titleLarge?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
//                 // h3: theme.textTheme.titleMedium?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
//               ),
//             ),
//           ),
          
//           // Chat Input Area Placeholder
//           _ChatInputPlaceholder(activeColor: _activeColor, theme: theme),
//         ],
//       ),
//     );
//   }
// }

// class _ChatInputPlaceholder extends StatelessWidget {
//   final Color activeColor;
//   final ThemeData theme;
  
//   const _ChatInputPlaceholder({required this.activeColor, required this.theme});

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
//       decoration: BoxDecoration(
//         color: theme.colorScheme.surface, // Use theme surface color
//         border: Border(top: BorderSide(color: activeColor.withOpacity(0.3))),
//       ),
//       child: SafeArea(
//         top: false,
//         child: Row(
//           children: [
//             // Placeholder for chat input field
//             Expanded(
//               child: Container(
//                 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
//                 decoration: BoxDecoration(
//                   color: theme.colorScheme.secondary,
//                   borderRadius: BorderRadius.circular(24),
//                   border: Border.all(color: activeColor),
//                 ),
//                 child: Text(
//                   'Ask a follow-up question...',
//                   style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSecondary.withOpacity(0.5)),
//                 ),
//               ),
//             ),
//             const SizedBox(width: 8),
//             // Send Button Placeholder
//             FloatingActionButton(
//               onPressed: () {
//                 ScaffoldMessenger.of(context).showSnackBar(
//                   const SnackBar(content: Text('Follow-up chat is enabled!'))
//                 );
//               },
//               mini: true,
//               backgroundColor: activeColor,
//               child: const Icon(Icons.arrow_upward, color: Colors.black),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }