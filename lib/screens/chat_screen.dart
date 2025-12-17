import 'package:flutter/material.dart';
//import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:async';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';


// --- Placeholder for API Kit's post function ---
Future<http.Response> post(String url, Map<String, dynamic> body, String accessToken) async {
  return http.post(
    Uri.parse(url),
    headers: <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Authorization': 'Bearer $accessToken',
    },
    body: jsonEncode(body),
  );
}

// --- Models and Enums ---
class ChatHistoryItem {
  final String id;
  final String title;

  ChatHistoryItem({required this.id, required this.title});

  factory ChatHistoryItem.fromJson(Map<String, dynamic> json) {
    return ChatHistoryItem(
      id: json['_id'],
      title: json['title'],
    );
  }
}

class Message {
  final String id;
  final String text;
  final String sender;

  Message({required this.id, required this.text, required this.sender});
}

class ChatState with ChangeNotifier {
  final String accessToken;
  final UserProfile userProfile;

  ChatState({required this.accessToken, required this.userProfile}) {
    _fetchChatHistory();
  }

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _newMessage = '';
  List<Message> _messages = [];
  String _searchQuery = '';
  List<ChatHistoryItem> _allChatHistory = []; // Store the unfiltered list
  bool _isLoadingHistory = true;
  String? _errorFetchingHistory;
  String? _selectedChatId;
  bool _isLoadingMessages = false;
  String? _errorFetchingMessages;
  bool _isSendingMessage = false;
  bool _isDeepResearchActive = false;
  bool _isListening = false;
  bool _isTranscribing = false;
  bool _isSelectTextModalVisible = false;
  String _selectedMessageText = '';
  String? _copiedMessageId;

  Timer? _copiedMessageTimer;

  TextEditingController get messageController => _messageController;
  ScrollController get scrollController => _scrollController;
  String get newMessage => _newMessage;
  List<Message> get messages => _messages;
  String get searchQuery => _searchQuery;

  // This getter now returns the filtered list based on the search query
  List<ChatHistoryItem> get filteredChatHistory {
    if (_searchQuery.isEmpty) {
      return _allChatHistory;
    } else {
      return _allChatHistory.where((chat) {
        return chat.title.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }
  }

  bool get isLoadingHistory => _isLoadingHistory;
  String? get errorFetchingHistory => _errorFetchingHistory;
  String? get selectedChatId => _selectedChatId;
  bool get isLoadingMessages => _isLoadingMessages;
  bool get isSendingMessage => _isSendingMessage;
  String? get errorFetchingMessages => _errorFetchingMessages;
  bool get isDeepResearchActive => _isDeepResearchActive;
  bool get isListening => _isListening;
  bool get isTranscribing => _isTranscribing;
  bool get isSelectTextModalVisible => _isSelectTextModalVisible;
  String get selectedMessageText => _selectedMessageText;
  String? get copiedMessageId => _copiedMessageId;

  void updateNewMessage(String text) {
    _newMessage = text;
    notifyListeners();
  }

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void toggleDeepResearch() {
    _isDeepResearchActive = !_isDeepResearchActive;
    notifyListeners();
  }

  void toggleIsListening(bool value) {
    _isListening = value;
    notifyListeners();
  }

  void toggleIsTranscribing(bool value) {
    _isTranscribing = value;
    notifyListeners();
  }

  void toggleIsSelectTextModalVisible(bool value) {
    _isSelectTextModalVisible = value;
    notifyListeners();
  }

  void setSelectedMessageText(String text) {
    _selectedMessageText = text;
    notifyListeners();
  }

  void setCopiedMessageId(String? id) {
    _copiedMessageId = id;
    notifyListeners();
  }

  String getUserInitials(String name) {
    if (name.isEmpty) return 'GU';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return (parts[0][0] + parts.last[0]).toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  String getSelectedChatTitle() {
    if (_selectedChatId != null) {
      final chat = _allChatHistory.firstWhere(
        (item) => item.id == _selectedChatId,
        orElse: () => ChatHistoryItem(id: 'new', title: 'New chat'),
      );
      return chat.title;
    }
    return 'New chat';
  }

  Future<void> _fetchChatHistory() async {
    if (accessToken.isEmpty || userProfile.id.isEmpty) {
      _isLoadingHistory = false;
      _errorFetchingHistory = 'User not authenticated or profile ID is missing.';
      notifyListeners();
      return;
    }

    _isLoadingHistory = true;
    _errorFetchingHistory = null;
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('https://shiksha-gpt.com/api/conversations/${userProfile.id}'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _allChatHistory = data.map((item) => ChatHistoryItem.fromJson(item)).toList();
      } else {
        throw Exception('Failed to fetch chat history: ${response.statusCode}');
      }
    } catch (e) {
      _errorFetchingHistory = e.toString();
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> _fetchChatMessages(String chatId) async {
    if (accessToken.isEmpty) {
      _errorFetchingMessages = 'Access token is missing.';
      notifyListeners();
      return;
    }

    _isLoadingMessages = true;
    _errorFetchingMessages = null;
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('https://shiksha-gpt.com/api/conversation/$chatId'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> apiMessages = data['messages'];
        _messages = apiMessages
            .map((msg) => Message(
                  id: msg['created_at'].toString(),
                  text: msg['content'],
                  sender: msg['role'] == 'user' ? 'user' : 'ai',
                ))
            .toList();
      } else {
        throw Exception('Failed to fetch messages: ${response.statusCode}');
      }
    } catch (e) {
      _errorFetchingMessages = e.toString();
    } finally {
      _isLoadingMessages = false;
      notifyListeners();
      _scrollToBottom();
    }
  }

  Future<void> handleSendMessage() async {
    final prompt = _messageController.text.trim();
    if (prompt.isEmpty || _isSendingMessage) return;

    _isSendingMessage = true;
    _messageController.clear();
    _messages = [..._messages, Message(id: DateTime.now().toString(), text: prompt, sender: 'user')];
    notifyListeners();
    _scrollToBottom();

    final payload = {
      'user_id': userProfile.id,
      'prompt': prompt,
      if (_selectedChatId != null) 'conversation_id': _selectedChatId,
    };

    try {
      final response = await post('https://shiksha-gpt.com/api/message', payload, accessToken);
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final aiResponse = (data['messages'] as List<dynamic>).firstWhere(
          (msg) => msg['role'] == 'assistant' && msg['content'].isNotEmpty,
          orElse: () => null,
        );
        if (aiResponse != null) {
          _messages = [..._messages, Message(id: aiResponse['created_at'].toString(), text: aiResponse['content'], sender: 'ai')];
        } else {
          _messages = [..._messages, Message(id: DateTime.now().toString(), text: "I couldn't get a response. Please try again.", sender: 'ai')];
        }

        if (_selectedChatId == null) {
          if (data['conversation_id'] != null) {
            _selectedChatId = data['conversation_id'];
            final newChatTitle = (data['messages'] as List<dynamic>).firstWhere(
              (msg) => msg['role'] == 'user',
              orElse: () => {'content': 'New Chat'},
            )['content'];
            final newChatHistoryItem = ChatHistoryItem(id: data['conversation_id'], title: newChatTitle);
            _allChatHistory = [newChatHistoryItem, ..._allChatHistory];
          }
        }
      } else {
        throw Exception('Failed to send message: ${response.statusCode}');
      }
    } catch (e) {
      _messages = [..._messages, Message(id: DateTime.now().toString(), text: 'An error occurred: ${e.toString()}', sender: 'ai')];
    } finally {
      _isSendingMessage = false;
      notifyListeners();
      _scrollToBottom();
    }
  }

  void handleSelectChat(String chatId) {
    _selectedChatId = chatId;
    _fetchChatMessages(chatId);
  }

  void startNewChat() {
    _messages = [];
    _selectedChatId = null;
    notifyListeners();
  }

  void handleCopy(String textToCopy, String messageId) {
    Clipboard.setData(ClipboardData(text: textToCopy));
    _copiedMessageId = messageId;
    notifyListeners();
    // Fluttertoast.showToast(msg: "Copied!");
    _copiedMessageTimer?.cancel();
    _copiedMessageTimer = Timer(const Duration(seconds: 2), () {
      _copiedMessageId = null;
      notifyListeners();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _copiedMessageTimer?.cancel();
    super.dispose();
  }
}

class ChatScreen extends StatefulWidget {
  final bool isSidebarOpen;
  final ValueChanged<bool> onSidebarToggled;
  final ValueChanged<ScreenType> setCurrentScreen;
  final String accessToken;
  final UserProfile userProfile;

  const ChatScreen({
    super.key,
    required this.isSidebarOpen,
    required this.onSidebarToggled,
    required this.setCurrentScreen,
    required this.accessToken,
    required this.userProfile,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  void _showContextMenu(BuildContext context, String text, Offset position, ChatState chatState) {
    showMenu( 
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(10, 10),
        Offset.zero & MediaQuery.of(context).size,
      ),
      items: <PopupMenuEntry>[
        PopupMenuItem(
          value: 'copy',
          child: const ListTile(
            leading: Icon(Icons.copy),
            title: Text('Copy'),
          ),
          onTap: () {
            Clipboard.setData(ClipboardData(text: text));
            //Fluttertoast.showToast(msg: "Copied!");
          },
        ),
        PopupMenuItem(
          value: 'select_text',
          child: const ListTile(
            leading: Icon(Icons.text_fields),
            title: Text('Select text'),
          ),
          onTap: () {
            chatState.setSelectedMessageText(text);
            chatState.toggleIsSelectTextModalVisible(true);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.of(context).size.width;

    return ChangeNotifierProvider(
      create: (context) => ChatState(accessToken: widget.accessToken, userProfile: widget.userProfile),
      child: Stack(
        children: [
          // Main chat view
          Consumer<ChatState>(
            builder: (context, chatState, child) {
              return Column(
                children: [
                  _ChatHeader(
                    selectedChatTitle: chatState.getSelectedChatTitle(),
                    onToggleSidebar: () {
                      FocusScope.of(context).unfocus();
                      widget.onSidebarToggled(!widget.isSidebarOpen);
                    },
                    onStartNewChat: () {
                      chatState.startNewChat();
                      widget.onSidebarToggled(false);
                      
                    
                    },
                  ),
                  Expanded(
                    child: _ChatContent(
                      isChatSelected: chatState.selectedChatId != null,
                      isLoadingMessages: chatState.isLoadingMessages,
                      errorFetchingMessages: chatState.errorFetchingMessages,
                      messages: chatState.messages,
                      isSendingMessage: chatState.isSendingMessage,
                      userProfile: widget.userProfile,
                      scrollController: chatState.scrollController,
                      onLongPress: (BuildContext ctx, String text, Offset pos) {
                        chatState.setSelectedMessageText(text);
                        _showContextMenu(ctx, text, pos, chatState);
                      },
                      copiedMessageId: chatState.copiedMessageId,
                      onCopy: chatState.handleCopy,
                    ),
                  ),
                  _InputContainer(
                    messageController: chatState.messageController,
                    isSendingMessage: chatState.isSendingMessage,
                    isTranscribing: chatState.isTranscribing,
                    isListening: chatState.isListening,
                    isDeepResearchActive: chatState.isDeepResearchActive,
                    onDeepResearchToggle: chatState.toggleDeepResearch,
                    onMicPress: () async { final chatState = Provider.of<ChatState>(context, listen: false);
                      chatState.toggleIsListening(!chatState.isListening);},
                    onSendMessage: chatState.handleSendMessage,
                  ),
                ],
              );
            },
          ),

          // Overlay to close sidebar
          if (widget.isSidebarOpen)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => widget.onSidebarToggled(false),
                child: Container(
                  color: Colors.black54,
                ),
              ),
            ),

          // Sidebar
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            left: widget.isSidebarOpen ? 0 : -width * 0.75,
            top: 0,
            bottom: 0,
            width: width * 0.75,
            child: Material(
              color: theme.colorScheme.surface,
              child: Consumer<ChatState>(
                builder: (context, chatState, child) {
                  return _Sidebar(
                    isSidebarOpen: widget.isSidebarOpen,
                    onClose: () => widget.onSidebarToggled(false),
                    onSelectChat: (id) {
                      FocusScope.of(context).unfocus();
                      chatState.handleSelectChat(id);
                      widget.onSidebarToggled(false);
                    },
                    onStartNewChat: () { 
                      chatState.startNewChat();
                      widget.onSidebarToggled(false);
                    },
                    onSettingsPressed: () {
                      widget.onSidebarToggled(false);
                      widget.setCurrentScreen(ScreenType.settings);
                    },
                    onQuizGeneratorPressed: () {
                      widget.onSidebarToggled(false);
                      widget.setCurrentScreen(ScreenType.quizGenerator);
                    },
                    onFlashCardPressed: () {
                      widget.onSidebarToggled(false);
                      widget.setCurrentScreen(ScreenType.flashcard);
                    },
                    onSummarizerPressed: () {
                      widget.onSidebarToggled(false);
                      widget.setCurrentScreen(ScreenType.summarizer);
                    },
                    onExplainerPressed: () {
                      widget.onSidebarToggled(false);
                      widget.setCurrentScreen(ScreenType.explainer);
                    },
                    
                    userProfile: widget.userProfile,
                    // Use the filtered list here
                    fetchedChatHistory: chatState.filteredChatHistory,
                    isLoadingHistory: chatState.isLoadingHistory,
                    errorFetchingHistory: chatState.errorFetchingHistory,
                    selectedChatId: chatState.selectedChatId,
                    onSearchChanged: chatState.updateSearchQuery,
                  );
                },
              ),
            ),
          ),
          
          // Select Text Modal
          Consumer<ChatState>(
            builder: (context, chatState, child) {
              if (chatState.isSelectTextModalVisible) {
                return SelectTextModal(
                  text: chatState.selectedMessageText,
                  onClose: () => chatState.toggleIsSelectTextModalVisible(false),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}

class _ChatHeader extends StatelessWidget {
  final String selectedChatTitle;
  final VoidCallback onToggleSidebar;
  final VoidCallback onStartNewChat;

  const _ChatHeader({
    required this.selectedChatTitle,
    required this.onToggleSidebar,
    required this.onStartNewChat,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.colorScheme.surface, width: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.menu),
            color: theme.colorScheme.onSurface,
            onPressed: onToggleSidebar,
          ),
          Flexible(
            child: Text(
              selectedChatTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w400,
                color: theme.colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            color: theme.colorScheme.onSurface,
            onPressed: onStartNewChat,
          ),
        ],
      ),
    );
  }
}

class _ChatContent extends StatelessWidget {
  final bool isChatSelected;
  final bool isLoadingMessages;
  final String? errorFetchingMessages;
  final List<Message> messages;
  final bool isSendingMessage;
  final UserProfile userProfile;
  final ScrollController scrollController;
  final Function(BuildContext, String, Offset) onLongPress;
  final String? copiedMessageId;
  final void Function(String, String) onCopy;

  const _ChatContent({
    required this.isChatSelected,
    required this.isLoadingMessages,
    required this.errorFetchingMessages,
    required this.messages,
    required this.isSendingMessage,
    required this.userProfile,
    required this.scrollController,
    required this.onLongPress,
    required this.copiedMessageId,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isLoadingMessages) {
      return Center(child: Text('Loading messages...', style: TextStyle(color: theme.colorScheme.onSurface)));
    }

    if (errorFetchingMessages != null) {
      return Center(child: Text('Error: $errorFetchingMessages', style: TextStyle(color: Colors.red)));
    }

    if (!isChatSelected && messages.isEmpty && !isSendingMessage) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/icon.png', width: 90, height: 90),
            const SizedBox(height: 12),
            Text('Hi${userProfile.name.isNotEmpty ? ', ${userProfile.name.split(' ')[0]}' : ''}, I\'m ShikshaGPT.',
                style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurface)),
            const SizedBox(height: 8),
            Text('How can I help you today?', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface)),
          ],
        ),
      );
    }
    return GestureDetector(
      onTap: () {
        // This empty onTap handler prevents the focus from being lost.
        FocusScope.of(context).unfocus();
      },
      child: ListView.builder(
        controller: scrollController,
        itemCount: messages.length + (isSendingMessage ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < messages.length) {
            final message = messages[index];
            final isUser = message.sender == 'user';
            final isAi = message.sender == 'ai';
            return Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: GestureDetector(
                onLongPressStart: (details){
                  HapticFeedback.vibrate(); 
                  onLongPress(context, message.text, details.globalPosition);
                },
                child: Container(
                  constraints: BoxConstraints(
                      maxWidth: isAi
                      ? MediaQuery.of(context).size.width // full width
                      : MediaQuery.of(context).size.width * 0.7, // 70% for user
                    ),
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                  decoration: BoxDecoration(
                    color: isUser ? theme.colorScheme.onPrimary : theme.colorScheme.surface,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: isUser ? const Radius.circular(4) : const Radius.circular(16),
                      bottomLeft: isUser ? const Radius.circular(16) : const Radius.circular(4),
                      bottomRight: isUser ? const Radius.circular(16) : const Radius.circular(16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isAi)
                        Row(
                          children: [
                            Image.asset('assets/icon.png', width: 50, height: 50),
                          ],
                        ),
                      GptMarkdown(
                          message.text,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w400,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      if (isAi && index == messages.length - 1)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            icon: Icon(copiedMessageId == message.id ? Icons.check : Icons.copy, size: 16),
                            color: theme.colorScheme.onSurface.withValues(alpha:0.7),
                            onPressed: () => onCopy(message.text, message.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          } else {
            return const Center(child: CircularProgressIndicator());
          }
        },
      ),
    );
  }
}

class _InputContainer extends StatefulWidget {
  final TextEditingController messageController;
  final bool isSendingMessage;
  final bool isTranscribing;
  final bool isListening;
  final bool isDeepResearchActive;
  final VoidCallback onDeepResearchToggle;
  final VoidCallback onMicPress;
  final VoidCallback onSendMessage;

  const _InputContainer({
    required this.messageController,
    required this.isSendingMessage,
    required this.isTranscribing,
    required this.isListening,
    required this.isDeepResearchActive,
    required this.onDeepResearchToggle,
    required this.onMicPress,
    required this.onSendMessage,
  });

  @override
  State<_InputContainer> createState() => _InputContainerState();
}

class _InputContainerState extends State<_InputContainer> {
  final _audioRecorder = AudioRecorder();
  String? _audioFilePath;

  @override
  void initState() {
    super.initState();
    widget.messageController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _audioRecorder.dispose();
    super.dispose();
  }

  /// Handles the microphone button press to start, stop, or cancel recording.
  Future<void> _onMicPressed() async {
    final chatState = Provider.of<ChatState>(context, listen: false);
    if (chatState.isListening) {
      // If already listening, stop and transcribe.
      _stopRecording(chatState);
    } else {
      // If not listening, start recording.
      _startRecording(chatState);
    }
  }

  /// Starts the audio recording process.
  Future<void> _startRecording(ChatState chatState) async {
    try {
      if (await _audioRecorder.hasPermission()) {
        final directory = await getTemporaryDirectory();
        _audioFilePath = '${directory.path}/shiksha_gpt_audio.wav';

        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
            echoCancel: true,
            autoGain: true,
            noiseSuppress: true,
          ),
          path: _audioFilePath!,
        );
        print('Started ------------------------------------recording: $_audioFilePath');

        chatState.toggleIsListening(true);
      } else {
        // Handle case where permission is denied
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Microphone permission not granted.'),
                duration: Duration(seconds: 2)),
          );
        }
      }
    } catch (e) {
      print('Error starting recording: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Failed to start recording.'),
              duration: Duration(seconds: 2)),
        );
      }
    }
  }

  /// Stops the audio recording and initiates the transcription process.
  Future<void> _stopRecording(ChatState chatState) async {
    try {
      final path = await _audioRecorder.stop();
      chatState.toggleIsListening(false);
      chatState.toggleIsTranscribing(true); // Start the transcription process and show the overlay

      if (path != null) {
        final file = File(path);
        final fileSize = await file.length();
        print("✅ File exists at--------------: $path");
        print("✅ File size is--------------: $fileSize bytes");
        await _transcribeAudio(path, chatState);
      }
    } catch (e) {
      print('Error stopping recording: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Failed to stop recording.'),
              duration: Duration(seconds: 2)),
        );
      }
    }
  }

  /// Transcribes the recorded audio file by sending it to the API.
  Future<void> _transcribeAudio(String filePath, ChatState chatState) async {
    try {
      final file = File(filePath);
      final fileSize = await file.length();
      print("✅ File size is \\\\\\\\\\\\\\: $fileSize bytes");
      if (!await file.exists()) {
        throw Exception('Audio file not found.');
      }

      final uri = Uri.parse('http://shiksha-gpt.com/api/transcribe/');
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer ${chatState.accessToken}'
        //..fields['type'] = 'audio/wav'
        ..files.add(
          await http.MultipartFile.fromPath(
            'file',
            filePath,
          ),
        );

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      print('Transcription response: $responseBody');
      print('Transcription response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final transcribedData = jsonDecode(responseBody);
        final transcript = transcribedData['results'][0]['transcript'] as String?;

        if (transcript != null && transcript.isNotEmpty) {
          // Populate the input container with the transcribed text.
          chatState.messageController.text = transcript;
        } else {
          throw Exception('No transcript found in the API response.');
        }
      } else {
        final errorBody = await response.stream.bytesToString();
        throw Exception('API request failed with status ${response.statusCode}: $errorBody');
      }
    } catch (e) {
      print('Transcription error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Transcription failed: ${e.toString()}'),
              duration: const Duration(seconds: 3)),
        );
      }
    } finally {
      chatState.toggleIsTranscribing(false);
      // Clean up the temporary file after transcription.
      if (await File(filePath).exists()) {
        File(filePath).delete();
      }
    }
  }

  /// Cancels the current recording and deletes the temporary file.
  Future<void> _cancelRecording() async {
    await _audioRecorder.stop();
    if (_audioFilePath != null && await File(_audioFilePath!).exists()) {
      await File(_audioFilePath!).delete();
    }
    _audioFilePath = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isInputEmpty = widget.messageController.text.trim().isEmpty;

    return Container(
      padding: const EdgeInsets.only(left: 10, top: 10, right: 10, bottom: 25),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondary,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The regular input UI, always present in the stack
          Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: TextField(
                  controller: widget.messageController,
                  decoration: const InputDecoration(
                    hintText: 'Ask ShikshaGPT',
                    hintStyle: TextStyle(color: Color.fromARGB(255, 98, 97, 97)),
                    border: InputBorder.none,
                  ),
                  maxLines: 6,
                  minLines: 1,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      FloatingActionButton(
                        onPressed: () {},
                        mini: true,
                        elevation: 0, // 🔹 removes normal shadow
                        highlightElevation: 0, // 🔹 removes pressed shadow
                        backgroundColor: theme.colorScheme.secondary,
                        child: Text('+',
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(color: theme.colorScheme.onSecondary)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: widget.onDeepResearchToggle,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.isDeepResearchActive
                              ? theme.colorScheme.primary.withAlpha(30)
                              : theme.colorScheme.secondary,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                              side: BorderSide(
                                width: 1.4,
                                color: widget.isDeepResearchActive
                                    ? theme.colorScheme.primary.withAlpha(80)
                                    : theme.colorScheme.onSecondary.withAlpha(70),
                              ),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 7),
                          elevation: 0, // 🔹 removes shadow
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(
                          'Deep Research',
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.isDeepResearchActive
                                ?theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      // Mic button with logic to start/stop recording.
                      ElevatedButton(
                        onPressed: _onMicPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.isListening
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onPrimary,
                          shape: const CircleBorder(), // 🔹 makes it circular
                          padding: const EdgeInsets.all(5), // 🔹 adjust size
                          elevation: 0, // 🔹 removes shadow
                        ),
                        child: widget.isListening
                            ? const Icon(Icons.stop, color: Colors.white, size: 20)
                            : Icon(Icons.mic, color: theme.colorScheme.onSurface, size: 20),
                      ),
                      const SizedBox(width: 5),
                      // Send message button.
                      FloatingActionButton(
                        onPressed: isInputEmpty ? null : widget.onSendMessage,
                        mini: true,
                        elevation: 0, // 🔹 removes normal shadow
                        highlightElevation: 0, // 🔹 removes pressed shadow
                        backgroundColor: isInputEmpty
                            ? theme.colorScheme.primary.withOpacity(0.5)
                            : theme.colorScheme.primary,
                        child: Icon(Icons.arrow_upward,
                            color: theme.colorScheme.secondary,size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          
          // Transcription overlay that covers the entire input area
          if (widget.isTranscribing)
            _TranscribingOverlay(),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final bool isSidebarOpen;
  final VoidCallback onClose;
  final Function(String) onSelectChat;
  final VoidCallback onStartNewChat;
  final VoidCallback onSettingsPressed;
  final VoidCallback onQuizGeneratorPressed;
  final VoidCallback onFlashCardPressed;
  final VoidCallback onExplainerPressed;
  final VoidCallback onSummarizerPressed;
  final UserProfile userProfile;
  final List<ChatHistoryItem> fetchedChatHistory;
  final bool isLoadingHistory;
  final String? errorFetchingHistory;
  final ValueChanged<String> onSearchChanged;
  final String? selectedChatId; // Added selectedChatId

  const _Sidebar({
    required this.isSidebarOpen,
    required this.onClose,
    required this.onSelectChat,
    required this.onStartNewChat,
    required this.onSettingsPressed,
    required this.onQuizGeneratorPressed,
    required this.onFlashCardPressed,
    required this.onExplainerPressed,
    required this.onSummarizerPressed,
    required this.userProfile,
    required this.fetchedChatHistory,
    required this.isLoadingHistory,
    required this.errorFetchingHistory,
    required this.onSearchChanged,
    required this.selectedChatId, // Added selectedChatId
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.of(context).size.width;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      left: isSidebarOpen ? 0 : -width * 0.75,
      top: 0,
      bottom: 0,
      width: width * 0.75,
      child: Material(
        color: theme.colorScheme.surface,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.only(left: 10, right: 10, top: 6, bottom: 2),
              child: TextField(
                onChanged: onSearchChanged,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: theme.colorScheme.onPrimary,
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(vertical: 0,horizontal: 0),
                children: [
                  _SidebarButton(icon: Icons.add,text: 'New Chat',onPressed: onStartNewChat,iconColor: theme.colorScheme.onSecondary,),
                  _SidebarButton(icon: Icons.file_present, text: 'Summarizer', onPressed: onSummarizerPressed, iconColor: Color.fromRGBO(170, 49, 231, 1)),
                  _SidebarButton(icon: Icons.quiz, text: 'Quiz Generator', onPressed: onQuizGeneratorPressed, iconColor: Color.fromARGB(255, 204, 90, 32)),
                  _SidebarButton(icon: Icons.file_copy, text: 'Flash Card', onPressed: onFlashCardPressed, iconColor: Color(0xFF3B82F6)),
                  _SidebarButton(icon: Icons.video_collection_outlined, text: 'Explainer', onPressed: onExplainerPressed, iconColor: Color.fromARGB(255, 53, 216, 61)),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10.0),
                    child: Text('RECENT', style: TextStyle(fontWeight: FontWeight.w300, fontSize: 10, color: theme.colorScheme.onSecondary)),
                  ),
                  if (isLoadingHistory) const Center(child: CircularProgressIndicator()),
                  if (errorFetchingHistory != null) Center(child: Text('Error: $errorFetchingHistory', style: const TextStyle(color: Colors.red))),
                  if (!isLoadingHistory && fetchedChatHistory.isEmpty) const Center(child: Text('No conversations found.')),
                  ...fetchedChatHistory.map((chat) => _ChatHistoryItem(
                    chat: chat,
                    onTap: () => onSelectChat(chat.id),
                    isSelected: chat.id == selectedChatId,
                  )),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
              margin: const EdgeInsets.only(bottom: 25),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: theme.colorScheme.surface)),
              ),
              child: InkWell(
                onTap: onSettingsPressed,
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: theme.colorScheme.primary,
                      child: Text(
                        _getUserInitials(userProfile.name),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(userProfile.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                    const SizedBox(width: 2),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getUserInitials(String name) {
    if (name.isEmpty) return 'GU';
    final parts = name.trim().split(' ');
    if (parts.length > 1) {
      return (parts[0][0] + parts.last[0]).toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }
}

class _SidebarButton extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onPressed;
  final Color iconColor;
  const _SidebarButton({required this.icon, required this.text, required this.onPressed, required this.iconColor});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: Icon(icon,color: iconColor,),
      title: Text(text,style: const TextStyle(fontWeight: FontWeight.bold,fontSize: 16),),
      onTap: onPressed,
    );
  }
}

class _ChatHistoryItem extends StatelessWidget {
  final ChatHistoryItem chat;
  final VoidCallback onTap;
  final bool isSelected;

  const _ChatHistoryItem({
    required this.chat,
    required this.onTap,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.surface,
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        title: Text(
          chat.title,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isSelected ? theme.colorScheme.onSurface : theme.colorScheme.onSurface,
            fontSize: 18,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

class SelectTextModal extends StatefulWidget {
  final String text;
  final VoidCallback onClose;

  const SelectTextModal({
    super.key,
    required this.text,
    required this.onClose,
  });

  @override
  State<SelectTextModal> createState() => _SelectTextModalState();
}

class _SelectTextModalState extends State<SelectTextModal> {
  late FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(20), // prevents full width
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.secondary,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.primary,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.9,
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header stays fixed
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Select Text",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 0.2), // optional separator

              // Scrollable content
              Expanded(
                child: SelectableRegion(
                  focusNode: _focusNode,
                  selectionControls: materialTextSelectionControls, // Material toolbar
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      widget.text,
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TranscribingOverlay extends StatelessWidget {
  const _TranscribingOverlay({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned.fill(
      child: Container(
        color: theme.colorScheme.secondary,
        padding: const EdgeInsets.only(left: 10, top: 10, right: 10, bottom: 30),
        child: const _TranscribingVisualizer(),
      ),
    );
  }
}

class _TranscribingVisualizer extends StatefulWidget {
  const _TranscribingVisualizer();

  @override
  State<_TranscribingVisualizer> createState() => _TranscribingVisualizerState();
}

class _TranscribingVisualizerState extends State<_TranscribingVisualizer> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    )..repeat();

    _animations = List.generate(
      20,
      (index) => Tween<double>(begin: 0.2, end: 0.8).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Interval(
            (index / 20),
            (index + 1) / 20,
            curve: Curves.easeInOut,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 48, // Match the typical height of a TextField
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                20,
                (index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: Container(
                    width: 4,
                    height: 24 * _animations[index].value,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
