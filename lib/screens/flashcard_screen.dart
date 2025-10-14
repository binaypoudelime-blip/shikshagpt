import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart'; // Added for HapticFeedback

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
  String? _selectedSubjectName;
  String? _selectedSubjectSlug;
  bool _isLoadingUnits = false;
  String? _unitsError;

  String? _selectedUnitId;
  String? _selectedUnitName;
  int? _selectedQuestionCount;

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
  bool get isLoadingUnits => _isLoadingUnits;
  String? get unitsError => _unitsError;

  String? get selectedUnitId => _selectedUnitId;
  int? get selectedQuestionCount => _selectedQuestionCount;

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
    _selectedSubjectId = id;
    _selectedSubjectName = name;
    _selectedSubjectSlug = slug;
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

  // Combined reset for navigation back to unit selection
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
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('$topicsUrl/$subjectId/topics'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _units = data.map((json) => Unit.fromJson(json)).toList();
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

            if (flashcardState.selectedSubjectId == null) {
              return _SubjectSelection(
                subjects: flashcardState.subjects,
                onSubjectSelected: (id, name, slug) => flashcardState.selectSubject(id, name, slug),
              );
            }

            if (flashcardState.selectedUnitId == null) {
              return _UnitSelection(
                units: flashcardState.units,
                isLoadingUnits: flashcardState.isLoadingUnits,
                unitsError: flashcardState.unitsError,
                onUnitSelected: (id, name) => flashcardState.selectUnit(id, name),
                onBack: flashcardState.goBackToSubjectSelection,
              );
            }

            if (flashcardState.selectedQuestionCount == null) {
              return _QuestionCountSelection(
                onCountSelected: (count) {
                  flashcardState.selectQuestionCount(count);
                  flashcardState.generateFlashcards();
                },
                onBack: flashcardState.goBackToUnitSelection,
              );
            }

            if (flashcardState.isLoadingQuiz) {
              return const Center(child: CircularProgressIndicator());
            }

            if (flashcardState.quizError != null) {
              return Center(child: Text('Error: ${flashcardState.quizError}'));
            }

            if (flashcardState.questions.isNotEmpty) {
              // Directly use the Flashcard view since there's no result screen
              return _FlashcardView(
                question: flashcardState.currentQuestion!,
                onFlip: flashcardState.toggleCardFlip,
                onNext: flashcardState.nextCard,
                onPrev: flashcardState.prevCard,
                isFlipped: flashcardState.isCardFlipped,
                currentIndex: flashcardState.currentQuestionIndex,
                totalCards: flashcardState.questions.length,
              );
            }

            return Center(
              child: ElevatedButton(
                onPressed: flashcardState.generateFlashcards,
                child: const Text('Generate Flashcards'),
              ),
            );
          },
        ),
      ),
    );
  }
}

// --- Individual Screen Widgets ---

class _SubjectSelection extends StatelessWidget {
  final List<Subject> subjects;
  final Function(String, String, String) onSubjectSelected;

  const _SubjectSelection({
    required this.subjects,
    required this.onSubjectSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final random = Random();
      final startIndex = random.nextInt(subjectColors.length);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiary, // 🔹 background color
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 16.0, right: 16.0, top: 26.0, bottom: 16.0),
            child: Text(
              'Select a Subject',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w300),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 1.5,
              ),
              itemCount: subjects.length,
              itemBuilder: (context, index) {
                final colorIndex = (startIndex + index) % subjectColors.length;
                final color = subjectColors[colorIndex];
                final subject = subjects[index];
                return Card(
                  color: color, // optional: card color
                  elevation: 2, // shadow for card
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: InkWell(
                    onTap: () => onSubjectSelected(
                      subject.id,
                      subject.name,
                      subject.slug,
                    ),
                    child: Center(
                      child: Text(
                        subject.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitSelection extends StatelessWidget {
  final List<Unit> units;
  final bool isLoadingUnits;
  final String? unitsError;
  final Function(String, String) onUnitSelected;
  final VoidCallback onBack;

  const _UnitSelection({
    required this.units,
    required this.isLoadingUnits,
    required this.unitsError,
    required this.onUnitSelected,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    
    if (isLoadingUnits) {
      return const Center(child: CircularProgressIndicator());
    }
    if (unitsError != null) {
      return Center(child: Text('Error: $unitsError'));
    }
    final theme = Theme.of(context);
    final random = Random();
      final startIndex = random.nextInt(subjectColors.length);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiary, // 🔹 background color
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 26.0, bottom: 16.0),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Center Title
              const Text(
                'Select a Unit',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w300,
                ),
              ),

              // Left-aligned Button
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    //backgroundColor: Colors.blue, // 🔹 background color
                    foregroundColor: Colors.blue, // 🔹 text color
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Colors.blue, width: 1),
                    ),
                  ),
                  child: const Text(
                    'Select Subject',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
            itemCount: units.length,
            itemBuilder: (context, index) {
              final colorIndex = (startIndex + index) % subjectColors.length;
              final color = subjectColors[colorIndex];
              final unit = units[index];

              return Card(
                elevation: 2,
                margin: const EdgeInsets.symmetric(vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onUnitSelected(unit.id, unit.name),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: color,
                      child: Text(
                        "${index + 1}", // SN
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    title: Text(
                      unit.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

      ],
      ),
    );
  }
}

class _QuestionCountSelection extends StatelessWidget {
  final ValueChanged<int> onCountSelected;
  final VoidCallback onBack;

  const _QuestionCountSelection({required this.onCountSelected, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const List<int> questionCounts = [5, 10, 15, 20];

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiary, // 🔹 background color
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      child:Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 26.0, bottom: 16.0),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Center Title
              const Text(
                'Select Number of Flashcards',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w300,
                ),
              ),

              // Left-aligned Button
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    //backgroundColor: Colors.blue, // 🔹 background color
                    foregroundColor: Colors.blue, // 🔹 text color
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Colors.blue, width: 1),
                    ),
                  ),
                  child: const Text(
                    'Select Unit',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.5,
            ),
            itemCount: questionCounts.length,
            itemBuilder: (context, index) {
              final count = questionCounts[index];
              return Card(
                child: InkWell(
                  onTap: () => onCountSelected(count),
                  child: Center(
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: DefaultTextStyle.of(context).style.copyWith(
                          fontSize: 14, // base size
                        ),
                        children: [
                          TextSpan(
                            text: '$count ', // 🔹 bold count
                            style: const TextStyle(fontWeight: FontWeight.w500,fontSize: 20),
                          ),
                          const TextSpan(
                            text: 'Flashcards', // 🔹 normal
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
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
