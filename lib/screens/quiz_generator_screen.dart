import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart';
import 'dart:convert';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart'; // Added for HapticFeedback

const String subjectsUrl = 'http://shiksha-gpt.com/api/subjects';
const String topicsUrl = 'https://shiksha-gpt.com/api/subjects';
const String generateQuizUrl = 'https://shiksha-gpt.com/api/generate/quiz';

// Colors for the Subject Grid (Orange Gradient from image)
const Color _orangeStart = Color.fromARGB(255, 193, 110, 68);
const Color _orangeEnd = Color.fromARGB(255, 183, 122, 70);
// Set aspect ratio to 1.0 (square) for smaller cards
const double _subjectGridAspect = 1.0; 

// Models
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

class QuizQuestion {
  final String question;
  final List<String> options;
  final String correctOptionIndex;

  QuizQuestion({
    required this.question,
    required this.options,
    required this.correctOptionIndex,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    return QuizQuestion(
      question: json['question'] as String,
      options: List<String>.from(json['options']),
      correctOptionIndex: json['correct_option'] as String,
    );
  }
}

// Quiz State Management
class QuizState with ChangeNotifier {
  final String accessToken;
  final String userId;

  QuizState({required this.accessToken, required this.userId}) {
    fetchSubjects();
  }

  // --- State Variables ---
  List<Subject> _subjects = [];
  bool _isLoadingSubjects = true;
  String? _subjectsError;

  List<Unit> _units = [];
  String? _selectedSubjectId;
  String? _selectedSubjectName; 
  String? _selectedSubjectSlug;
  bool _isLoadingUnits = false;
  String? _unitsError;

  String? _selectedUnitId;
  String? _selectedUnitName; 
  // Default question count to 5
  int _selectedQuestionCount = 5; 

  List<QuizQuestion> _questions = [];
  int _currentQuestionIndex = 0;
  String? _selectedAnswer; 
  bool _isAnswerSubmitted = false;
  bool _isLoadingQuiz = false;
  String? _quizError;
  
  // New State for Score and Completion
  int _score = 0;
  bool _isQuizFinished = false;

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
  int get selectedQuestionCount => _selectedQuestionCount; // Updated getter type

  List<QuizQuestion> get questions => _questions;
  int get currentQuestionIndex => _currentQuestionIndex;
  QuizQuestion? get currentQuestion =>
      _questions.isNotEmpty && _currentQuestionIndex < _questions.length
          ? _questions[_currentQuestionIndex]
          : null;
  String? get selectedAnswer => _selectedAnswer;
  bool get isAnswerSubmitted => _isAnswerSubmitted;
  bool get isLoadingQuiz => _isLoadingQuiz;
  String? get quizError => _quizError;
  
  // New Getters
  int get score => _score;
  bool get isQuizFinished => _isQuizFinished;

  // --- Actions ---
  void selectSubject(String id, String name, String slug) {
    if (_selectedSubjectId == id) return;
    
    _selectedSubjectId = id;
    _selectedSubjectName = name;
    _selectedSubjectSlug = slug;
    
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0; 
    _isQuizFinished = false; 
    notifyListeners();
    fetchUnits(id);
  }

  void selectUnit(String id, String name) {
    _selectedUnitId = id;
    _selectedUnitName = name;
    notifyListeners();
  }

  void selectQuestionCount(int count) {
    _selectedQuestionCount = count;
    notifyListeners();
  }

  void selectAnswer(String answer) {
    _selectedAnswer = answer;
    notifyListeners();
  }

  void submitAnswer() {
    if (_selectedAnswer != null && !_isAnswerSubmitted) {
      final currentQ = currentQuestion!;
      final int correctIndex = int.tryParse(currentQ.correctOptionIndex) ?? -1;
      final String correctOption = correctIndex >= 0 && currentQ.options.length > correctIndex ? currentQ.options[correctIndex] : '';

      // Score Calculation
      if (_selectedAnswer == correctOption) {
        _score++;
      }
      
      _isAnswerSubmitted = true;
      notifyListeners();
    }
  }

  void nextQuestion() {
    if (_currentQuestionIndex < _questions.length - 1) {
      _currentQuestionIndex++;
      _selectedAnswer = null;
      _isAnswerSubmitted = false;
      notifyListeners();
    } else {
      _isQuizFinished = true;
      HapticFeedback.heavyImpact(); 
      notifyListeners();
    }
  }

  // Combined reset for navigation back to selection screen
  void goBackToSubjectSelection() {
    _selectedSubjectId = null;
    _selectedSubjectName = null;
    _selectedSubjectSlug = null;
    _selectedUnitId = null;
    _selectedUnitName = null;
    _selectedQuestionCount = 5; // Reset to default 5
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0;
    _isQuizFinished = false;
    notifyListeners();
    // Refetch subjects to auto-select/refresh the list on return
    fetchSubjects();
  }

  // Fallback function, currently unused in the unified screen but kept for consistency
  void goBackToUnitSelection() {
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0;
    _isQuizFinished = false;
    notifyListeners();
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
          // Auto-select the first subject immediately for UI consistency
          final firstSubject = _subjects.first;
          Future.microtask(() => selectSubject(firstSubject.id, firstSubject.name, firstSubject.slug));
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
    _units = []; // Clear units immediately
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('$topicsUrl/$subjectId/topics'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _units = data.map((json) => Unit.fromJson(json)).toList();
        
        // Auto-select the first unit
        if (_units.isNotEmpty) {
          selectUnit(_units.first.id, _units.first.name);
        } else {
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

  Future<void> generateQuiz() async {
    if (_selectedSubjectName == null ||
        _selectedUnitName == null ||
        _selectedQuestionCount == null) {
      _quizError = 'Please select a subject, unit, and number of questions.';
      notifyListeners();
      return;
    }

    _isLoadingQuiz = true;
    _quizError = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0; 
    _isQuizFinished = false; 
    _selectedAnswer = null;
    _isAnswerSubmitted = false;
    notifyListeners();

    final payload = {
      'subject': _selectedSubjectName,
      'unit': _selectedUnitName,
      'size': _selectedQuestionCount,
    };

    try {
      final response = await http.post(
        Uri.parse(generateQuizUrl),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> quizData = data['response'];
        _questions = quizData.map((json) => QuizQuestion.fromJson(json)).toList();
      } else {
        throw Exception('Failed to generate quiz: ${response.statusCode}');
      }
    } catch (e) {
      _quizError = e.toString();
    } finally {
      _isLoadingQuiz = false;
      notifyListeners();
    }
  }
}

class QuizGeneratorScreen extends StatelessWidget {
  final VoidCallback onBack;
  final String accessToken;
  final UserProfile userProfile;

  const QuizGeneratorScreen({super.key, required this.onBack, required this.accessToken, required this.userProfile});

  @override
  Widget build(BuildContext context) {
    // Ensure the entire scaffold uses the dark theme surface color
    final theme = Theme.of(context);
    
    return ChangeNotifierProvider(
      create: (_) => QuizState(accessToken: accessToken, userId: userProfile.id),
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
            color: theme.colorScheme.onSurface,
          ),
          title: Text(
            'Quiz Generator', 
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)
          ),
        ),
        body: Consumer<QuizState>(
          builder: (context, quizState, child) {
            if (quizState.isLoadingSubjects) {
              return const Center(child: CircularProgressIndicator());
            }
            if (quizState.subjectsError != null) {
              return Center(child: Text('Error: ${quizState.subjectsError}', style: TextStyle(color: Colors.red)));
            }

            // If a quiz has been generated, manage the playing/result flow
            if (quizState.questions.isNotEmpty) {
              if (quizState.isLoadingQuiz) {
                return const Center(child: CircularProgressIndicator());
              }
              if (quizState.isQuizFinished) {
                return _QuizResultScreen(
                  score: quizState.score,
                  totalQuestions: quizState.questions.length,
                  onPlayMore: quizState.goBackToSubjectSelection,
                );
              }
              return _QuizView(
                question: quizState.currentQuestion!,
                onAnswerSelected: quizState.selectAnswer,
                onAnswerSubmitted: quizState.submitAnswer,
                onNextQuestion: quizState.nextQuestion,
                selectedAnswer: quizState.selectedAnswer,
                isAnswerSubmitted: quizState.isAnswerSubmitted,
              );
            }

            // Otherwise, show the selection screen
            return _QuizSelectionScreen(
              quizState: quizState,
            );
          },
        ),
      ),
    );
  }
}

// --- New Unified Selection Screen ---

class _QuizSelectionScreen extends StatelessWidget {
  final QuizState quizState;

  const _QuizSelectionScreen({required this.quizState});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Subject Grid (3x2 layout, scrollable)
        SizedBox(
          height: 250, // Fixed height for 3x2 subject grid (adjust as needed)
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: _SubjectGrid(
              subjects: quizState.subjects,
              selectedId: quizState.selectedSubjectId,
              onSubjectSelected: (s) => quizState.selectSubject(s.id, s.name, s.slug),
            ),
          ),
        ),
        
        const SizedBox(height: 16),
        
        // 2. Units, Count, and Generate Button Section
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary, // Darker background for the selection area
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24), 
                topRight: Radius.circular(24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Unit Selection Title
                Text(
                  'Select Units:',
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: theme.colorScheme.onSecondary),
                ),
                Text(
                  quizState.selectedSubjectName ?? 'Select a Subject',
                  style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSecondary.withOpacity(0.7)),
                ),
                
                const SizedBox(height: 16),

                // Unit List / Loader (3x3 grid, scrollable)
                Expanded(
                  child: quizState.isLoadingUnits 
                      ? const Center(child: CircularProgressIndicator()) 
                      : _UnitSelector(
                          units: quizState.units,
                          selectedId: quizState.selectedUnitId,
                          onUnitSelected: (u) => quizState.selectUnit(u.id, u.name),
                        ),
                ),

                const SizedBox(height: 16),
                
                // Question Count Selector
                Text(
                  'Number of Questions:',
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: theme.colorScheme.onSecondary),
                ),
                const SizedBox(height: 10),

                _QuestionCountSelector(
                  selectedCount: quizState.selectedQuestionCount,
                  onCountSelected: quizState.selectQuestionCount,
                ),
                
                const SizedBox(height: 32),
                
                // Generate Button
                ElevatedButton(
                  onPressed: quizState.selectedUnitId != null
                      ? quizState.generateQuiz
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _orangeEnd, // Use strong orange for primary action
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 4,
                  ),
                  child: Text(
                    quizState.isLoadingQuiz ? 'Generating Quiz...' : 'START QUIZ',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                // Add space below the Start Quiz button
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// --- Subject Grid Widget (3x2) ---

class _SubjectGrid extends StatelessWidget {
  final List<Subject> subjects;
  final String? selectedId;
  final ValueChanged<Subject> onSubjectSelected;

  const _SubjectGrid({
    required this.subjects,
    required this.selectedId,
    required this.onSubjectSelected,
  });

  @override
  Widget build(BuildContext context) {
    final Color activeGlowColor = _orangeEnd; 

    return GridView.builder(
      // Enable scrolling for subjects
      shrinkWrap: true,
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        // 3 subjects per row
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: _subjectGridAspect, 
      ),
      itemCount: subjects.length,
      itemBuilder: (context, index) {
        final subject = subjects[index];
        final isSelected = subject.id == selectedId;

        final List<BoxShadow> glow = isSelected
            ? [
                BoxShadow(
                  color: activeGlowColor,
                  blurRadius: 5, // Increased blur for softer glow
                  spreadRadius: 2, // Positive spread for outward glow
                ),
              ]
            : [];
        
        // Border: Orange for all, thicker/thinner based on selection
        final border = Border.all(
          color: activeGlowColor,
          width: isSelected ? 3.0 : 1.0,
        );
        
        // Background color logic based on selection
        final Color? internalColor = isSelected ? null : Colors.transparent;
        final Gradient? internalGradient = isSelected 
            ? const LinearGradient(
                colors: [_orangeStart, _orangeEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ) 
            : null;


        return InkWell(
          onTap: () => onSubjectSelected(subject),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: internalColor, // Only set color if not selected (transparent)
              gradient: internalGradient, // Apply gradient only if selected
              borderRadius: BorderRadius.circular(12),
              border: border,
              boxShadow: glow, // Apply external glow only when selected
            ),
            child: Center(
              child: Text(
                subject.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14, 
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : activeGlowColor, // Text color is white if filled, orange if just border
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// --- Unit Selector Widget (3x3 Grid) ---

class _UnitSelector extends StatelessWidget {
  final List<Unit> units;
  final String? selectedId;
  final ValueChanged<Unit> onUnitSelected;

  const _UnitSelector({
    required this.units,
    required this.selectedId,
    required this.onUnitSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color activeColor = _orangeEnd; 
    
    if (units.isEmpty) {
      return Center(
        child: Text(
          'No units found for this subject.',
          style: TextStyle(color: theme.colorScheme.onSecondary.withOpacity(0.6)),
        ),
      );
    }

    // Use GridView.builder for 3x3 layout with scrolling
    return GridView.builder(
      padding: EdgeInsets.zero,
      itemCount: units.length,
      // Enable scrolling if more than 9 units
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(), // Allow scrolling within the Expanded region
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        // 3 units per row
        crossAxisCount: 3, 
        crossAxisSpacing: 10.0, 
        mainAxisSpacing: 10.0, 
        childAspectRatio: 2.0, // Wider cards to accommodate names
      ),
      itemBuilder: (context, index) {
        final unit = units[index];
        final isSelected = unit.id == selectedId;

        return InkWell(
          onTap: () => onUnitSelected(unit),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? activeColor.withOpacity(0.15) : Colors.transparent, 
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? activeColor : theme.colorScheme.onSecondary.withOpacity(0.4), 
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Center(
              child: Text(
                unit.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? activeColor : theme.colorScheme.onSecondary, 
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// --- Question Count Selector Widget (Horizontal Row) ---

class _QuestionCountSelector extends StatelessWidget {
  final int selectedCount;
  final ValueChanged<int> onCountSelected;

  const _QuestionCountSelector({
    required this.selectedCount,
    required this.onCountSelected,
  });

  @override
  Widget build(BuildContext context) {
    const List<int> questionCounts = [5, 10, 15, 20];
    
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: questionCounts.map((count) {
        final isSelected = count == selectedCount;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: _CountButton(
              count: count,
              isSelected: isSelected,
              onSelected: onCountSelected,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _CountButton extends StatelessWidget {
  final int count;
  final bool isSelected;
  final ValueChanged<int> onSelected;

  const _CountButton({
    required this.count,
    required this.isSelected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color activeColor = _orangeEnd; // Use orange for active count

    return InkWell(
      onTap: () => onSelected(count),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          // Use orange for selected count background
          color: isSelected ? activeColor : theme.colorScheme.secondary, 
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            // Use orange for selected count border
            color: activeColor.withOpacity(isSelected ? 1.0 : 0.4),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            '$count',
            style: TextStyle(
              // Use white text for contrast on orange background, default for others
              color: isSelected ? Colors.white : theme.colorScheme.onSecondary, 
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }
}

// --- Quiz View and Result Screens (Reused from previous context) ---

class _QuizView extends StatelessWidget {
  final QuizQuestion question;
  final ValueChanged<String> onAnswerSelected;
  final VoidCallback onAnswerSubmitted;
  final VoidCallback onNextQuestion;
  final String? selectedAnswer;
  final bool isAnswerSubmitted;

  const _QuizView({
    required this.question,
    required this.onAnswerSelected,
    required this.onAnswerSubmitted,
    required this.onNextQuestion,
    required this.selectedAnswer,
    required this.isAnswerSubmitted,
  });

  Color _getOptionColor(String option, ThemeData theme) {
    if (!isAnswerSubmitted) {
      return theme.colorScheme.surface;
    }

    final int correctIndex = int.tryParse(question.correctOptionIndex) ?? -1;
    final int selectedIndex = question.options.indexOf(selectedAnswer ?? '');

    if (question.options.indexOf(option) == correctIndex) {
      return Colors.green.withAlpha(31);
    }
    if (question.options.indexOf(option) == selectedIndex) {
      return Colors.red.withAlpha(31);
    }
    return Colors.transparent;
  }

  Color _getOptionTextColor(String option, ThemeData theme) {
    if (!isAnswerSubmitted) {
      return theme.colorScheme.onSurface;
    }
    final int correctIndex = int.tryParse(question.correctOptionIndex) ?? -1;
    final int selectedIndex = question.options.indexOf(selectedAnswer ?? '');

    if (question.options.indexOf(option) == correctIndex) {
      return Colors.green;
    }
    if (question.options.indexOf(option) == selectedIndex) {
      return Colors.red;
    }
    return theme.colorScheme.onSurface;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color activeColor = _orangeEnd; // Use orange for quiz view elements

    return Padding(
      padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0,bottom: 35.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            elevation: 4,
            shadowColor: activeColor, // Orange shadow for question card
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), 
              side: BorderSide(
                color: activeColor.withOpacity(0.5), // Orange border for question card
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'Question ${Provider.of<QuizState>(context).currentQuestionIndex + 1}/${Provider.of<QuizState>(context).questions.length}:\n${question.question}', 
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
              ),
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              children: question.options.map((option) {
                final isEnabled = !isAnswerSubmitted;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: ElevatedButton(
                    onPressed: isEnabled ? () => onAnswerSelected(option) : null,
                    style: ButtonStyle(
                      backgroundColor: MaterialStateProperty.all<Color>(
                        _getOptionColor(option, theme),
                      ),
                      foregroundColor: MaterialStateProperty.all<Color>(
                        _getOptionTextColor(option, theme),
                      ),
                      shape: MaterialStateProperty.all<RoundedRectangleBorder>(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            // Orange border for selected answer
                            color: selectedAnswer == option
                                ? activeColor
                                : theme.colorScheme.outline,
                          ),
                        ),
                      ),
                      padding: MaterialStateProperty.all<EdgeInsetsGeometry>(
                        const EdgeInsets.all(16),
                      ),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(option),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),
          if (!isAnswerSubmitted)
            ElevatedButton(
              onPressed: selectedAnswer != null ? onAnswerSubmitted : null,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                // Orange background for submit button
                backgroundColor: selectedAnswer != null ? activeColor : theme.colorScheme.onSurface.withAlpha(20),
                foregroundColor: selectedAnswer != null ? Colors.white : null,
              ),
              child: const Text('Submit Answer', style: TextStyle(fontSize: 18)),
            ),
          if (isAnswerSubmitted)
            ElevatedButton(
              onPressed: onNextQuestion,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                // Orange background for next question button
                backgroundColor: activeColor,
                foregroundColor: Colors.white,
              ),
              child: Text(
                Provider.of<QuizState>(context).currentQuestionIndex == Provider.of<QuizState>(context).questions.length - 1
                    ? 'View Results'
                    : 'Next Question', 
                style: const TextStyle(fontSize: 18)
              ),
            ),
        ],
      ),
    );
  }
}

class _QuizResultScreen extends StatelessWidget {
  final int score;
  final int totalQuestions;
  final VoidCallback onPlayMore;

  const _QuizResultScreen({
    required this.score,
    required this.totalQuestions,
    required this.onPlayMore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentage = (score / totalQuestions) * 100;
    final isSuccess = percentage >= 70; 
    final Color activeColor = _orangeEnd; // Use orange for results screen elements
    
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface, 
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSuccess ? Icons.star_rate_rounded : Icons.thumb_down_rounded,
              size: 80,
              color: isSuccess ? Colors.amber.shade700 : Colors.red.shade400,
            ),
            const SizedBox(height: 20),
            Text(
              isSuccess ? 'Quiz Completed: Great Job!' : 'Quiz Completed: Keep Practicing!',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 30),
            Text(
              '$score / $totalQuestions',
              style: theme.textTheme.displayMedium?.copyWith(
                color: activeColor, // Orange score color
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Correct Answers',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            Text(
              'Score: ${percentage.toStringAsFixed(0)}%',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: onPlayMore,
              style: ElevatedButton.styleFrom(
                backgroundColor: activeColor, // Orange Play More button
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 6,
              ),
              child: const Text(
                'Play More',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            // Added space below the Play More button
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}