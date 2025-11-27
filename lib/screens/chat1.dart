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
  String? _selectedSubjectName; // To be used in the final payload
  String? _selectedSubjectSlug;
  bool _isLoadingUnits = false;
  String? _unitsError;

  String? _selectedUnitId;
  String? _selectedUnitName; // To be used in the final payload
  int? _selectedQuestionCount;

  List<QuizQuestion> _questions = [];
  int _currentQuestionIndex = 0;
  String? _selectedAnswer; // This will hold the text of the selected option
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
  String? get selectedAnswer => _selectedAnswer;
  bool get isAnswerSubmitted => _isAnswerSubmitted;
  bool get isLoadingQuiz => _isLoadingQuiz;
  String? get quizError => _quizError;
  
  // New Getters
  int get score => _score;
  bool get isQuizFinished => _isQuizFinished;

  // --- Actions ---
  void selectSubject(String id, String name, String slug) {
    _selectedSubjectId = id;
    _selectedSubjectName = name;
    _selectedSubjectSlug = slug;
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0; // Reset score on new subject selection
    _isQuizFinished = false; // Reset finish status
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
      final String correctOption = correctIndex >= 0 && correctIndex < currentQ.options.length ? currentQ.options[correctIndex] : '';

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
      // Quiz finished logic
      _isQuizFinished = true;
      HapticFeedback.heavyImpact(); // Achievement/Completion feedback
      notifyListeners();
    }
  }

  void goBackToSubjectSelection() {
    _selectedSubjectId = null;
    _selectedSubjectName = null;
    _selectedSubjectSlug = null;
    _selectedUnitId = null;
    _selectedUnitName = null;
    _questions = [];
    _currentQuestionIndex = 0;
    _score = 0;
    _isQuizFinished = false;
    notifyListeners();
  }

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
      // Corrected URL to use 'topics' endpoint as per the API doc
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
    _score = 0; // Reset score before generating a new quiz
    _isQuizFinished = false; // Reset status
    _selectedAnswer = null;
    _isAnswerSubmitted = false;
    notifyListeners();

    // Corrected payload keys to match the provided API specification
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
        // Correctly parse the list from the 'response' key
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
    return ChangeNotifierProvider(
      create: (_) => QuizState(accessToken: accessToken, userId: userProfile.id),
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
          ),
          title: const Text('Quiz Generator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          
        ),
        body: Consumer<QuizState>(
          builder: (context, quizState, child) {
            if (quizState.isLoadingSubjects) {
              return const Center(child: CircularProgressIndicator());
            }
            if (quizState.subjectsError != null) {
              return Center(child: Text('Error: ${quizState.subjectsError}'));
            }

            if (quizState.selectedSubjectId == null) {
              return _SubjectSelection(
                subjects: quizState.subjects,
                onSubjectSelected: (id, name, slug) => quizState.selectSubject(id, name, slug),
              );
            }

            if (quizState.selectedUnitId == null) {
              return _UnitSelection(
                units: quizState.units,
                isLoadingUnits: quizState.isLoadingUnits,
                unitsError: quizState.unitsError,
                onUnitSelected: (id, name) => quizState.selectUnit(id, name),
                onBack: quizState.goBackToSubjectSelection,
              );
            }

            if (quizState.selectedQuestionCount == null) {
              return _QuestionCountSelection(
                onCountSelected: (count) {
                  quizState.selectQuestionCount(count);
                  quizState.generateQuiz();
                },
                onBack: quizState.goBackToUnitSelection,
              );
            }

            if (quizState.isLoadingQuiz) {
              return const Center(child: CircularProgressIndicator());
            }

            if (quizState.quizError != null) {
              return Center(child: Text('Error: ${quizState.quizError}'));
            }

            if (quizState.questions.isNotEmpty) {
              // Check if quiz is finished to show results
              if (quizState.isQuizFinished) {
                return _QuizResultScreen(
                  score: quizState.score,
                  totalQuestions: quizState.questions.length,
                  onPlayMore: quizState.goBackToSubjectSelection,
                );
              }
              
              // If not finished, show current question
              return _QuizView(
                question: quizState.currentQuestion!,
                onAnswerSelected: quizState.selectAnswer,
                onAnswerSubmitted: quizState.submitAnswer,
                onNextQuestion: quizState.nextQuestion,
                selectedAnswer: quizState.selectedAnswer,
                isAnswerSubmitted: quizState.isAnswerSubmitted,
              );
            }

            return Center(
              child: ElevatedButton(
                onPressed: quizState.generateQuiz,
                child: const Text('Generate Quiz'),
              ),
            );
          },
        ),
      ),
    );
  }
}

// --- Individual Screen Widgets (Stateless for better performance) ---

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
        borderRadius: BorderRadius.only(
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
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: 16.0, right: 16.0, top: 26.0, bottom: 16.0),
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
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24), 
          topRight: Radius.circular(24),
        ),
      ),
      child:Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: 16.0, right: 16.0, top: 26.0, bottom: 16.0),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Center Title
              const Text(
                'Select Number of Questions',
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
                            text: 'Questions', // 🔹 normal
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

  // Correctly determines the color of the option card
  Color _getOptionColor(String option, ThemeData theme) {
    // If the answer hasn't been submitted, all options are transparent
    if (!isAnswerSubmitted) {
      return theme.colorScheme.surface;
    }

    final int correctIndex = int.tryParse(question.correctOptionIndex) ?? -1;
    final int selectedIndex = question.options.indexOf(selectedAnswer ?? '');

    // Check if the current option being built is the correct answer
    if (question.options.indexOf(option) == correctIndex) {
      return Colors.green.withAlpha(31);
    }
    // Check if the current option being built is the selected but incorrect answer
    if (question.options.indexOf(option) == selectedIndex) {
      return Colors.red.withAlpha(31);
    }
    return Colors.transparent;
  }

  // Correctly determines the text color of the option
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
    return Padding(
      padding: const EdgeInsets.only(left: 16.0, right: 16.0, top: 16.0,bottom: 35.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            elevation: 4,
            shadowColor: theme.colorScheme.primary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), 
              side: BorderSide(
                color: theme.colorScheme.primary.withOpacity(0.5), // 🔹 Outline color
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
                            color: selectedAnswer == option
                                ? theme.colorScheme.primary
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
                backgroundColor: selectedAnswer != null ? theme.colorScheme.primary : theme.colorScheme.onSurface.withAlpha(20),
                foregroundColor: selectedAnswer != null ? Colors.white : null,
              ),
              child: const Text('Submit Answer', style: TextStyle(fontSize: 18)),
            ),
          if (isAnswerSubmitted)
            ElevatedButton(
              onPressed: onNextQuestion,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: selectedAnswer != null ? theme.colorScheme.primary : theme.colorScheme.onSurface.withAlpha(20),
                foregroundColor: selectedAnswer != null ? Colors.white : null,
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

// New Widget for displaying Quiz Results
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
    final isSuccess = percentage >= 70; // Define success as > 70%
    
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
            // Achievement Icon/Visual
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
            // Score Display
            Text(
              '$score / $totalQuestions',
              style: theme.textTheme.displayMedium?.copyWith(
                color: theme.colorScheme.primary,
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
            // Play More Button
            ElevatedButton(
              onPressed: onPlayMore,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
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
          ],
        ),
      ),
    );
  }
}
