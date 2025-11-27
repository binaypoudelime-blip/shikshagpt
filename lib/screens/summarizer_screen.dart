import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart'; // Imports UserProfile, global theme data
import 'dart:convert';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:gpt_markdown/gpt_markdown.dart'; // Needed for rendering summary
import 'package:flutter/services.dart';

// API Endpoints
const String subjectsUrl = 'http://shiksha-gpt.com/api/subjects';
const String topicsUrl = 'https://shiksha-gpt.com/api/subjects';
const String generateSummaryUrl = 'https://shiksha-gpt.com/api/generate/summary';

// Theme Color for Summarizer (Vibrant Green/Purple)
const Color _activeColor = Color.fromRGBO(170, 86, 212, 1); 

// --- Models (Defined locally for self-containment) ---

class Subject {
  final String id;
  final String name;
  final String slug;

  Subject({required this.id, required this.name, required this.slug});

  factory Subject.fromJson(Map<String, dynamic> json) {
    return Subject(
      id: json['_id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String,
    );
  }
}

class Unit {
  final String id;
  final String name;
  final String slug;

  Unit({required this.id, required this.name, required this.slug});

  factory Unit.fromJson(Map<String, dynamic> json) {
    return Unit(
      id: json['_id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String,
    );
  }
}

class SummaryResponse {
  final String content;

  SummaryResponse({required this.content});

  factory SummaryResponse.fromJson(Map<String, dynamic> json) {
    return SummaryResponse(
      content: json['response'] ?? json['summary'] ?? 'Summary content unavailable.',
    );
  }
}

// --- State Management ---

class SummarizerState with ChangeNotifier {
  final String accessToken;
  final String userId;
  final VoidCallback onRootBack;

  SummarizerState({
    required this.accessToken,
    required this.userId,
    required this.onRootBack,
  }) {
    fetchSubjects();
  }

  // --- State Variables ---
  List<Subject> _subjects = [];
  bool _isLoadingSubjects = true;
  String? _subjectsError;

  List<Unit> _units = [];
  String? _selectedSubjectId;
  String? _selectedSubjectName;
  bool _isLoadingUnits = false;
  String? _unitsError;

  String? _selectedUnitId;
  String? _selectedUnitName;
  bool _isGeneratingSummary = false;
  String? _summaryError;
  
  String? _summaryContent; // Holds the generated summary content
  TextEditingController _chatController = TextEditingController();
  // --- Getters ---
  List<Subject> get subjects => _subjects;
  bool get isLoadingSubjects => _isLoadingSubjects;
  String? get subjectsError => _subjectsError;
  List<Unit> get units => _units;
  String? get selectedSubjectId => _selectedSubjectId;
  String? get selectedSubjectName => _selectedSubjectName;
  bool get isLoadingUnits => _isLoadingUnits;
  String? get unitsError => _unitsError;
  String? get selectedUnitId => _selectedUnitId;
  String? get selectedUnitName => _selectedUnitName;
  bool get isGeneratingSummary => _isGeneratingSummary;
  String? get summaryError => _summaryError;
  String? get summaryContent => _summaryContent;
  TextEditingController get chatController => _chatController;


  // --- Actions ---

  void selectSubject(String id, String name) {
    if (_selectedSubjectId == id) return;

    _selectedSubjectId = id;
    _selectedSubjectName = name;

    _selectedUnitId = null;
    _selectedUnitName = null;
    _summaryContent = null; // Clear summary when changing subject
    notifyListeners();
    fetchUnits(id);
  }

  void selectUnit(String id, String name) {
    _selectedUnitId = id;
    _selectedUnitName = name;
    _summaryContent = null; // Clear summary when changing unit
    notifyListeners();
  }
  
  // Resets state back to the selection screen
  void resetToSelection() {
    _summaryContent = null;
    _selectedUnitId = null;
    _selectedUnitName = null;
    _summaryError = null;
    _chatController.clear();
    notifyListeners();
  }

  // Action for the back button when summary is visible
  void handleBackAction() {
    if (_summaryContent != null) {
      // If summary is visible, go back to selection screen state
      resetToSelection();
    } else {
      // If selection screen is visible, go back to chat screen
      onRootBack(); 
    }
  }

  Future<void> fetchSubjects() async {
    if (accessToken.isEmpty || userId.isEmpty) {
      _isLoadingSubjects = false;
      _subjectsError = 'User not authenticated or profile ID is missing.';
      notifyListeners();
      return;
    }
    _isLoadingSubjects = true;
    _subjectsError = null;
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse(subjectsUrl),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _subjects = data.map((json) => Subject.fromJson(json)).toList();

        if (_selectedSubjectId == null && _subjects.isNotEmpty) {
          final firstSubject = _subjects.first;
          Future.microtask(() => selectSubject(firstSubject.id, firstSubject.name));
        }
      } else {
        throw Exception('Failed to load subjects: ${response.statusCode}');
      }
    } catch (e) {
      _subjectsError = e.toString();
    } finally {
      _isLoadingSubjects = false;
      notifyListeners();
    }
  }

  Future<void> fetchUnits(String subjectId) async {
    _isLoadingUnits = true;
    _unitsError = null;
    _units = [];
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('$topicsUrl/$subjectId/topics'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _units = data.map((json) => Unit.fromJson(json)).toList();

        if (_units.isNotEmpty && _selectedUnitId == null) {
          selectUnit(_units.first.id, _units.first.name);
        } else if (_units.isEmpty) {
          _selectedUnitId = null;
          _selectedUnitName = null;
        }
      } else {
        throw Exception('Failed to load units: ${response.statusCode}');
      }
    } catch (e) {
      _unitsError = e.toString();
    } finally {
      _isLoadingUnits = false;
      notifyListeners();
    }
  }

  Future<void> generateSummary() async {
    if (_selectedSubjectName == null || _selectedUnitName == null) {
      _summaryError = 'Please select both a subject and a unit.';
      notifyListeners();
      return;
    }

    _isGeneratingSummary = true;
    _summaryError = null;
    _summaryContent = null;
    notifyListeners();

    final payload = {
      'user_id': userId,
      'subject': _selectedSubjectName!,
      'unit': "Unit 1: Measurement",
     
      // 'unit': _selectedUnitName!,
      'deep_search': false, 
    };

    try {
      final response = await http.post(
        Uri.parse(generateSummaryUrl),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final summaryResponse = SummaryResponse.fromJson(data);
        
        _summaryContent = summaryResponse.content;

      } else {
        throw Exception('Failed to generate summary: ${response.statusCode}');
      }
    } catch (e) {
      _summaryError = e.toString();
    } finally {
      _isGeneratingSummary = false;
      notifyListeners();
    }
  }
  
  // Placeholder for sending follow-up chat message
  void sendFollowUpMessage(String prompt) {
    _chatController.clear();
    // In a production app, this would send the prompt along with context (user_id, subject, unit, summary/conversation_id)
    // to a different API endpoint for context-aware chat generation.
    print('Follow-up chat sent: $prompt'); 
    notifyListeners();
  }
}

// --- Main Summarizer Screen Widget (Handles both Selection and Display) ---

class SummarizerScreen extends StatelessWidget {
  final VoidCallback onBack;
  final String accessToken;
  final UserProfile userProfile;
  // Removed: final Function(Widget, VoidCallback) setCurrentWidget; 

  const SummarizerScreen({
    super.key, 
    required this.onBack, 
    required this.accessToken, 
    required this.userProfile,
    // Removed setCurrentWidget from constructor
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ChangeNotifierProvider(
      create: (_) => SummarizerState(
        accessToken: accessToken, 
        userId: userProfile.id,
        // Removed navigateToDisplay parameter
        onRootBack: onBack, 
      ),
      child: Consumer<SummarizerState>(
        builder: (context, summarizerState, child) {
          final isSummaryVisible = summarizerState.summaryContent != null;

          return Scaffold(
            backgroundColor: theme.colorScheme.surface, 
            appBar: AppBar(
              backgroundColor: theme.colorScheme.surface,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                // Handle navigation: back to selection if summary is visible, back to chat if selection is visible
                onPressed: summarizerState.handleBackAction, 
                color: theme.colorScheme.onSurface,
              ),
              title: Text(
                isSummaryVisible 
                    ? (summarizerState.selectedUnitName ?? 'Summary')
                    : 'Summarizer',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
              ),
              actions: [
                if (isSummaryVisible)
                  TextButton(
                    onPressed: summarizerState.resetToSelection, 
                    child: Text('New Summary', style: TextStyle(color: _activeColor)),
                  )
              ],
            ),
            body: Column(
              children: [
                // Main Content Area: Selection UI or Summary Display
                Expanded(
                  child: summarizerState.isLoadingSubjects
                      ? const Center(child: CircularProgressIndicator(color: _activeColor))
                      : _buildContent(context, summarizerState, isSummaryVisible),
                ),
                
                // ONLY show Bottom Input/Chat Area when the Summary is Visible
                if (isSummaryVisible)
                  _BottomInputArea(summarizerState: summarizerState, isSummaryVisible: isSummaryVisible),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, SummarizerState summarizerState, bool isSummaryVisible) {
    if (summarizerState.subjectsError != null) {
      return Center(child: Text('Error: ${summarizerState.subjectsError}', style: const TextStyle(color: Colors.red)));
    }
    if (summarizerState.summaryError != null) {
      return _ErrorRetryScreen(
        error: summarizerState.summaryError!,
        onRetry: summarizerState.generateSummary,
      );
    }
    
    if (isSummaryVisible) {
      return _SummaryDisplayContent(
        summary: summarizerState.summaryContent!,
      );
    } else {
      return _SummarizerSelectionContent(
        summarizerState: summarizerState,
      );
    }
  }
}


// --- UI Components ---

// 1. Selection Content UI (Fixed Bottom Button Layout)
class _SummarizerSelectionContent extends StatelessWidget {
  final SummarizerState summarizerState;

  const _SummarizerSelectionContent({required this.summarizerState});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    // Use Column/Expanded to push the button to the bottom
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Subject Carousel (Fixed Content)
        _SubjectCarousel(
          subjects: summarizerState.subjects,
          selectedId: summarizerState.selectedSubjectId,
          onSubjectSelected: (s) => summarizerState.selectSubject(s.id, s.name),
        ),
        
        const SizedBox(height: 16),
        
        // 2. Units Section (Scrollable Content)
        Expanded(
          child: Container(
            // Use only horizontal padding here
            padding: const EdgeInsets.symmetric(horizontal: 16.0), 
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary, 
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24), 
                topRight: Radius.circular(24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Unit Selection Title
                Padding(
                  padding: const EdgeInsets.only(top: 16.0), 
                  child: Text(
                    'Select Unit:',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: theme.colorScheme.onSecondary),
                  ),
                ),
                Text(
                  summarizerState.selectedSubjectName ?? 'Select a Subject',
                  style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSecondary.withOpacity(0.7)),
                ),
                
                const SizedBox(height: 16),

                // Unit List / Loader - EXPANDED to take remaining vertical space for scrolling
                Expanded(
                  child: summarizerState.isLoadingUnits 
                      ? const Center(child: CircularProgressIndicator(color: _activeColor)) 
                      : _UnitList(
                          units: summarizerState.units,
                          selectedId: summarizerState.selectedUnitId,
                          onUnitSelected: (u) => summarizerState.selectUnit(u.id, u.name),
                        ),
                ),
                
                const SizedBox(height: 32),
                
                // Generate Button (Fixed at the bottom of this Expanded section)
                Padding(
                  // Set padding at the bottom of the button container to push it up slightly from the bottom edge
                  padding: const EdgeInsets.only(bottom: 24.0), 
                  child: ElevatedButton(
                    onPressed: summarizerState.selectedUnitId != null && !summarizerState.isGeneratingSummary
                        ? () => summarizerState.generateSummary()
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _activeColor, 
                      foregroundColor: Colors.white, 
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 4,
                    ),
                    child: summarizerState.isGeneratingSummary
                        ? const SizedBox(
                            width: 20, 
                            height: 20, 
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                          )
                        : const Text(
                            'SUMMARIZE UNIT',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// 2. Summary Display Content UI
class _SummaryDisplayContent extends StatelessWidget {
  final String summary;

  const _SummaryDisplayContent({required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // This section is contained within the Expanded widget, so it fills all remaining space above the input bar.
    return SelectionArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: GptMarkdown(
          summary,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSecondary, 
            fontSize: 16,
          ),
          // Custom styles for markdown elements
          // code: TextStyle(color: _activeColor),
          // h1: theme.textTheme.headlineSmall?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
          // h2: theme.textTheme.titleLarge?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
          // h3: theme.textTheme.titleMedium?.copyWith(color: _activeColor, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

// 3. Bottom Input/Chat Area
class _BottomInputArea extends StatelessWidget {
  final SummarizerState summarizerState;
  final bool isSummaryVisible;

  const _BottomInputArea({required this.summarizerState, required this.isSummaryVisible});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isInputActive = isSummaryVisible && !summarizerState.isGeneratingSummary;
    final Color inputColor = isInputActive ? _activeColor : theme.colorScheme.onSurface.withOpacity(0.3);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface, 
        border: Border(top: BorderSide(color: inputColor.withOpacity(0.3))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: summarizerState.chatController,
                enabled: isInputActive,
                style: TextStyle(color: theme.colorScheme.onSurface),
                decoration: InputDecoration(
                  hintText: isInputActive ? 'Ask a follow-up question...' : 'Generate summary to ask questions',
                  hintStyle: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.5)),
                  filled: true,
                  fillColor: theme.colorScheme.secondary,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: inputColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: inputColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: _activeColor, width: 2),
                  ),
                ),
                onSubmitted: (prompt) {
                  if (isInputActive && prompt.isNotEmpty) {
                    summarizerState.sendFollowUpMessage(prompt);
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton(
              onPressed: isInputActive && summarizerState.chatController.text.isNotEmpty
                  ? () => summarizerState.sendFollowUpMessage(summarizerState.chatController.text)
                  : null,
              mini: true,
              backgroundColor: isInputActive && summarizerState.chatController.text.isNotEmpty ? _activeColor : Colors.grey,
              child: const Icon(Icons.arrow_upward, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}


// --- Selection Helper Widgets (Reused from quiz) ---

class _SubjectCarousel extends StatelessWidget {
  final List<Subject> subjects;
  final String? selectedId;
  final ValueChanged<Subject> onSubjectSelected;

  const _SubjectCarousel({
    required this.subjects,
    required this.selectedId,
    required this.onSubjectSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: 100,
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: subjects.length,
        itemBuilder: (context, index) {
          final subject = subjects[index];
          final isSelected = subject.id == selectedId;
          
          final List<BoxShadow> glow = isSelected
              ? [
                  BoxShadow(
                    color: _activeColor.withOpacity(0.5),
                    blurRadius: 10,
                    spreadRadius: 5,
                  ),
                ]
              : [];
          
          final border = Border.all(
            color: _activeColor,
            width: isSelected ? 3.0 : 1.5,
          );

          return Padding(
            padding: EdgeInsets.only(left: index == 0 ? 16.0 : 8.0, right: 8.0),
            child: InkWell(
              onTap: () => onSubjectSelected(subject),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 120,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                   color:  theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: border,
                  boxShadow:  glow, // Apply external glow only when selected
                ),
                child: Center(
                  child: Text(
                    subject.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? _activeColor : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _UnitList extends StatelessWidget {
  final List<Unit> units;
  final String? selectedId;
  final ValueChanged<Unit> onUnitSelected;

  const _UnitList({
    required this.units,
    required this.selectedId,
    required this.onUnitSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    if (units.isEmpty) {
      return Center(
        child: Text(
          'No units found for this subject.',
          style: TextStyle(color: theme.colorScheme.onSecondary.withOpacity(0.6)),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: units.length,
      itemBuilder: (context, index) {
        final unit = units[index];
        final isSelected = unit.id == selectedId;

        return InkWell(
          onTap: () => onUnitSelected(unit),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6.0),
            padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 8.0),
            decoration: BoxDecoration(
              color: isSelected ? _activeColor.withOpacity(0.1) : Colors.transparent, 
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? _activeColor : theme.colorScheme.onSecondary.withOpacity(0.4), 
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isSelected ? _activeColor : theme.colorScheme.onSecondary.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    unit.name,
                    style: TextStyle(
                      color: isSelected ? _activeColor : theme.colorScheme.onSecondary, 
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 16,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                if (isSelected)
                  Icon(Icons.check_circle, color: _activeColor, size: 20),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ErrorRetryScreen extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorRetryScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text(
              'Error Generating Summary',
              style: theme.textTheme.headlineSmall?.copyWith(color: theme.colorScheme.onSurface),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.7)),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: _activeColor,
                foregroundColor: Colors.black,
              ),
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}