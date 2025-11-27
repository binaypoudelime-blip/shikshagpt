import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart'; 

const String subjectsUrl = 'http://shiksha-gpt.com/api/subjects';
const String topicsUrl = 'https://shiksha-gpt.com/api/subjects';
// Keep original URL, but will generate flashcards from the quiz endpoint
const String generateQuizUrl = 'https://shiksha-gpt.com/api/generate/quiz';


final List<Color> subjectColors = [
  const Color.fromARGB(139, 240, 107, 67),
  Colors.teal,
  Colors.indigo,
  Colors.deepPurple,
  Colors.blue,
  Colors.green,
  Colors.pink,
  Colors.cyan,
];

// Models
class Subject {
  final String id;
  final String name;
  final String slug;

  Subject({required this.id, required this.name, required this.slug});

  // Factory constructor to handle the '_id' key from the API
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

  // Factory constructor to handle the '_id' key from the API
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
  // The API returns the correct option as a string index, e.g., "0"
  final String correctOptionIndex;

  QuizQuestion({
    required this.question,
    required this.options,
    required this.correctOptionIndex,
  });

  // Factory constructor to parse the quiz question from the API response
  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    return QuizQuestion(
      question: json['question'] as String,
      options: List<String>.from(json['options']),
      correctOptionIndex: json['correct_option'] as String,
    );
  }

  // Helper getter to determine the correct answer string for the flashcard back
  String get correctOptionText {
    final int index = int.tryParse(correctOptionIndex) ?? -1;
    if (index >= 0 && index < options.length) {
      return options[index];
    }
    return "Error: Answer not found.";
  }
}

// Flashcard State Management (Renamed from QuizState)
class FlashcardState with ChangeNotifier {
  final String accessToken;
  final String userId;

  FlashcardState({required this.accessToken, required this.userId}) {
    fetchSubjects();
  }

  // --- State Variables ---
  List<Subject> _subjects = [];
  bool _isLoadingSubjects = true;
  String? _subjectsError;

  List<Unit> _units = [];
  String? _selectedSubjectId;
  String? _selectedSubjectName; // This variable holds the subject name
  String? _selectedSubjectSlug;
  bool _isLoadingUnits = false;
  String? _unitsError;

  String? _selectedUnitId;
  String? _selectedUnitName;
  // Default to 5 questions
  int _selectedQuestionCount = 5; 

  List<QuizQuestion> _questions = [];
  int _currentQuestionIndex = 0;
  bool _isLoadingQuiz = false;
  String? _quizError;
  
  // Flashcard-specific state
  bool _isCardFlipped = false;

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
  int get selectedQuestionCount => _selectedQuestionCount;

  List<QuizQuestion> get questions => _questions;
  int get currentQuestionIndex => _currentQuestionIndex;
  QuizQuestion? get currentQuestion =>
      _questions.isNotEmpty && _currentQuestionIndex < _questions.length
          ? _questions[_currentQuestionIndex]
          : null;
  bool get isLoadingQuiz => _isLoadingQuiz;
  String? get quizError => _quizError;
  
  // Flashcard getter
  bool get isCardFlipped => _isCardFlipped;

  // --- Actions ---

  void toggleCardFlip() {
    _isCardFlipped = !_isCardFlipped;
    notifyListeners();
  }

  void nextCard() {
    _isCardFlipped = false; // Reset flip status
    if (_currentQuestionIndex < _questions.length - 1) {
      _currentQuestionIndex++;
    } else {
      // Wrap around to the first card
      _currentQuestionIndex = 0; 
    }
    notifyListeners();
  }

  void prevCard() {
    _isCardFlipped = false; // Reset flip status
    if (_currentQuestionIndex > 0) {
      _currentQuestionIndex--;
    } else {
      // Wrap around to the last card
      _currentQuestionIndex = _questions.length - 1;
    }
    notifyListeners();
  }

  void selectSubject(String id, String name, String slug) {
    // Check if the subject is already selected to avoid redundant calls
    if (_selectedSubjectId == id) return;
    
    _selectedSubjectId = id;
    _selectedSubjectName = name;
    _selectedSubjectSlug = slug;
    
    // Reset unit/questions upon selecting a new subject
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _isCardFlipped = false; 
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

  // Combined reset for navigation back to subject selection
  void goBackToSubjectSelection() {
    _selectedSubjectId = null;
    _selectedSubjectName = null;
    _selectedSubjectSlug = null;
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _isCardFlipped = false; 
    notifyListeners();
  }

  // Combined reset for navigation back to unit selection (simplified, back to subject list)
  void goBackToUnitSelection() {
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _isCardFlipped = false; 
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
        
        // Auto-select the first subject if none is selected
        if (_selectedSubjectId == null && _subjects.isNotEmpty) {
          // Use Future.microtask to delay setting the subject until after notifyListeners() runs for subject loading.
          Future.microtask(() => selectSubject(_subjects.first.id, _subjects.first.name, _subjects.first.slug));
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
        
        // Auto-select the first unit if none is selected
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

  // Renamed for semantic clarity
  Future<void> generateFlashcards() async {
    if (_selectedSubjectName == null ||
        _selectedUnitName == null) {
      _quizError = 'Please select a subject and a unit.';
      notifyListeners();
      return;
    }

    _isLoadingQuiz = true;
    _quizError = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _isCardFlipped = false;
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
        throw Exception('Failed to generate flashcards: ${response.statusCode}');
      }
    } catch (e) {
      _quizError = e.toString();
    } finally {
      _isLoadingQuiz = false;
      notifyListeners();
    }
  }
}

class FlashcardScreen extends StatelessWidget {
  final VoidCallback onBack;
  final String accessToken;
  final UserProfile userProfile;

  const FlashcardScreen({super.key, required this.onBack, required this.accessToken, required this.userProfile});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => FlashcardState(accessToken: accessToken, userId: userProfile.id),
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
          ),
          title: const Text('Flashcard', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          
        ),
        body: Consumer<FlashcardState>(
          builder: (context, flashcardState, child) {
            if (flashcardState.isLoadingSubjects) {
              return const Center(child: CircularProgressIndicator());
            }
            if (flashcardState.subjectsError != null) {
              return Center(child: Text('Error: ${flashcardState.subjectsError}'));
            }

            if (flashcardState.questions.isNotEmpty) {
              if (flashcardState.isLoadingQuiz) {
                return const Center(child: CircularProgressIndicator());
              }
              // Display Flashcards
              // Added vertical padding to the top of the flashcard view
              return Padding(
                padding: const EdgeInsets.only(top: 16.0), 
                child: _FlashcardView(
                  question: flashcardState.currentQuestion!,
                  onFlip: flashcardState.toggleCardFlip,
                  onNext: flashcardState.nextCard,
                  onPrev: flashcardState.prevCard,
                  isFlipped: flashcardState.isCardFlipped,
                  currentIndex: flashcardState.currentQuestionIndex,
                  totalCards: flashcardState.questions.length,
                ),
              );
            }

            // Display selection screen if subjects are loaded but no cards generated
            return _FlashcardSelectionScreen(
              flashcardState: flashcardState,
            );
          },
        ),
      ),
    );
  }
}

// --- New Unified Selection Screen ---

class _FlashcardSelectionScreen extends StatelessWidget {
  final FlashcardState flashcardState;

  const _FlashcardSelectionScreen({required this.flashcardState});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Subject Carousel
        _SubjectCarousel(
          subjects: flashcardState.subjects,
          selectedId: flashcardState.selectedSubjectId,
          onSubjectSelected: (s) => flashcardState.selectSubject(s.id, s.name, s.slug),
        ),
        
        // Increased vertical spacing between carousel and unit section
        const SizedBox(height: 24),
        
        // 2. Unit List & Question Count
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.tertiary, 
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
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    'Select Unit from ${flashcardState.selectedSubjectName ?? 'Subject'}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ),
                
                // Unit List / Loader
                Expanded(
                  child: flashcardState.isLoadingUnits 
                      ? const Center(child: CircularProgressIndicator()) 
                      : _UnitContent(flashcardState: flashcardState),
                ),
                
                // Generate Button (Always visible at the bottom)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 32.0),
                  child: ElevatedButton(
                    onPressed: flashcardState.selectedUnitId != null
                        ? flashcardState.generateFlashcards
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 4,
                    ),
                    child: Text(
                      flashcardState.isLoadingQuiz ? 'Generating...' : 'Generate ${flashcardState.selectedQuestionCount} Flashcards',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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

// Separate widget to hold the Unit List and Count Selector, shown when not loading
class _UnitContent extends StatelessWidget {
  final FlashcardState flashcardState;
  const _UnitContent({required this.flashcardState});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _UnitList(
            units: flashcardState.units,
            selectedId: flashcardState.selectedUnitId,
            onUnitSelected: (u) => flashcardState.selectUnit(u.id, u.name),
          ),
        ),
        
        // Question Count Selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: _QuestionCountSelector(
            selectedCount: flashcardState.selectedQuestionCount,
            onCountSelected: flashcardState.selectQuestionCount,
          ),
        ),
      ],
    );
  }
}

// --- Helper Widgets for Selection Screen ---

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
    // Define the primary color (blue) constants
    final Color defaultColor = theme.colorScheme.primary; 

    return Container(
      height: 100,
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: subjects.length,
        itemBuilder: (context, index) {
          final subject = subjects[index];
          final isSelected = subject.id == selectedId;
          
          // 1. Box Shadow for Selected Subject (Vibrant, all-direction glow)
          final List<BoxShadow> glow = isSelected
              ? [
                  BoxShadow(
                    color: defaultColor.withOpacity(0.8), 
                    blurRadius: 18, // Increased blur for soft glow
                    spreadRadius: 4,  // Increased spread for wider glow
                  ),
                ]
              : [];
          
          // 2. Border for all subjects 
          final border = Border.all(
            color: defaultColor, // Use default color for all borders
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
                  // Use surface color for the main body
                  color: theme.colorScheme.surface, 
                  borderRadius: BorderRadius.circular(12),
                  border: border,
                  boxShadow: glow, // Apply external glow only when selected
                ),
                child: Center(
                  child: Text(
                    subject.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      // Text color changes for contrast
                      color: isSelected ? defaultColor : theme.colorScheme.onSurface,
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
    final random = Random();
    final startIndex = random.nextInt(subjectColors.length);

    if (units.isEmpty) {
      return Center(
        child: Text(
          'No units found for this subject.',
          style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: units.length,
      itemBuilder: (context, index) {
        final unit = units[index];
        final isSelected = unit.id == selectedId;
        final colorIndex = (startIndex + index) % subjectColors.length;
        final color = subjectColors[colorIndex];

        return Card(
          elevation: isSelected ? 4 : 1,
          margin: const EdgeInsets.symmetric(vertical: 8),
          //color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline.withOpacity(0.3),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onUnitSelected(unit),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: isSelected ? theme.colorScheme.primary : color,
                child: Text(
                  "${index + 1}", 
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              title: Text(
                unit.name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ?  theme.colorScheme.primary : theme.colorScheme.onSecondary, 
                ),
              ),
              trailing: isSelected ? Icon(Icons.check_circle, color: theme.colorScheme.primary) : null,
            ),
          ),
        );
      },
    );
  }
}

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
      children: [
        Text(
          'Number of Flashcards:',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Row(
          children: questionCounts.map((count) {
            final isSelected = count == selectedCount;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: _CountButton(
                count: count,
                isSelected: isSelected,
                onSelected: onCountSelected,
              ),
            );
          }).toList(),
        ),
      ],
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
    return InkWell(
      onTap: () => onSelected(count),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onPrimary,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline.withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            color: isSelected ? Colors.white : theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

// Renamed from _QuizView to _FlashcardView
class _FlashcardView extends StatelessWidget {
  final QuizQuestion question;
  final VoidCallback onFlip;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final bool isFlipped;
  final int currentIndex;
  final int totalCards;

  const _FlashcardView({
    required this.question,
    required this.onFlip,
    required this.onNext,
    required this.onPrev,
    required this.isFlipped,
    required this.currentIndex,
    required this.totalCards,
  });


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    final cardContent = isFlipped ? question.correctOptionText : question.question;
    final cardTitle = isFlipped ? 'Answer' : 'Question';
    
    return Padding(
      padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0,bottom: 35.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card Counter
          Padding(
            padding: const EdgeInsets.only(bottom: 16.0),
            child: Text(
              'Card ${currentIndex + 1} of $totalCards',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.7),
                fontWeight: FontWeight.w400,
              ),
            ),
          ),

          // Flashcard Display Area (using InkWell for the flip tap)
          Expanded(
            child: Card(
              elevation: 8,
              shadowColor: theme.colorScheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24), 
                side: BorderSide(
                  color: isFlipped ? Colors.green.withOpacity(0.7) : theme.colorScheme.primary.withOpacity(0.5),
                  width: 2
                ),
              ),
              child: InkWell(
                onTap: onFlip,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        cardTitle, 
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w300,
                          color: isFlipped ? Colors.green : theme.colorScheme.primary,
                        )
                      ),
                      const SizedBox(height: 16),
                      Flexible(
                        child: Text(
                          cardContent,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 30),

          // Navigation Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Previous Card Button
              ElevatedButton.icon(
                onPressed: onPrev,
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                label: const Text('Previous', style: TextStyle(fontSize: 16)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.secondary,
                  foregroundColor: theme.colorScheme.onSurface,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 4,
                ),
              ),
              
              // Next Card Button
              ElevatedButton.icon(
                onPressed: onNext,
                icon: const Icon(Icons.arrow_forward_ios, size: 18),
                label: const Text('Next', style: TextStyle(fontSize: 16)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 4,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}