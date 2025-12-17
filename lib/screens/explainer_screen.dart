import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shiksha_gpt/main.dart'; // Imports UserProfile
import 'package:provider/provider.dart';
import 'dart:convert';
import 'dart:async';

const String explainerListUrl = 'http://shiksha-gpt.com/api/explainer/list';
const String explainerBaseUrl = 'http://shiksha-gpt.com'; // Base URL for video paths

// --- Models ---
class ExplainerVideo {
  final String filename;
  final int size;
  final String path;
  final String fullUrl;

  ExplainerVideo({required this.filename, required this.size, required this.path})
      : fullUrl = '$explainerBaseUrl$path';

  factory ExplainerVideo.fromJson(Map<String, dynamic> json) {
    return ExplainerVideo(
      filename: json['filename'] as String,
      size: (json['size'] as num).toInt(),
      path: json['path'] as String,
    );
  }
}

// --- State Management ---
class ExplainerState with ChangeNotifier {
  final String accessToken;
  
  ExplainerState({required this.accessToken}) {
    fetchVideos();
  }

  // --- State Variables ---
  List<ExplainerVideo> _allVideos = [];
  List<ExplainerVideo> _filteredVideos = [];
  bool _isLoading = false;
  String? _error;
  String _searchQuery = '';
  
  // Pagination State
  int _currentPage = 1;
  static const int videosPerPage = 6; // Display 6 items per page

  // --- Getters ---
  List<ExplainerVideo> get currentVideos {
    if (_filteredVideos.isEmpty) return [];
    
    final start = (_currentPage - 1) * videosPerPage;
    final end = start + videosPerPage;
    
    if (start >= _filteredVideos.length) return [];
    
    return _filteredVideos.sublist(start, end > _filteredVideos.length ? _filteredVideos.length : end);
  }

  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentPage => _currentPage;
  int get totalPages => (_filteredVideos.length / videosPerPage).ceil();

  // --- Actions ---

  void updateSearchQuery(String query) {
    _searchQuery = query;
    _filterVideos();
    _currentPage = 1; 
    notifyListeners();
  }
  
  void goToPage(int page) {
    if (page >= 1 && page <= totalPages) {
      _currentPage = page;
      notifyListeners();
    }
  }
  
  void nextPage() {
    goToPage(_currentPage + 1);
  }
  
  void previousPage() {
    goToPage(_currentPage - 1);
  }

  void _filterVideos() {
    if (_searchQuery.isEmpty) {
      _filteredVideos = _allVideos;
    } else {
      final query = _searchQuery.toLowerCase();
      _filteredVideos = _allVideos.where((video) {
        return video.filename.toLowerCase().contains(query);
      }).toList();
    }
  }

  Future<void> fetchVideos() async {
    if (accessToken.isEmpty) {
      _error = 'Authentication token is missing.';
      notifyListeners();
      return;
    }
    
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    try {
      final response = await http.get(
        Uri.parse(explainerListUrl),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> videoData = data['data'];
        _allVideos = videoData.map((json) => ExplainerVideo.fromJson(json)).toList();
        _filterVideos(); // Initialize filtered list
      } else {
        throw Exception('Failed to load explainers: ${response.statusCode}');
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

// --- Main Explainer Screen Widget ---
class ExplainerScreen extends StatelessWidget {
  final VoidCallback onBack;
  final String accessToken;
  final UserProfile userProfile;

  const ExplainerScreen({
    super.key,
    required this.onBack,
    required this.accessToken,
    required this.userProfile,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return ChangeNotifierProvider(
      create: (_) => ExplainerState(accessToken: accessToken),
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
            'Explainer Videos',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
          ),
        ),
        body: Consumer<ExplainerState>(
          builder: (context, state, child) {
            if (state.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (state.error != null) {
              return Center(child: Text('Error: ${state.error}', style: const TextStyle(color: Colors.red)));
            }
            
            return Column(
              children: [
                // Search and Create Video Button
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SearchInput(onChanged: state.updateSearchQuery),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: () { /* Handle navigation to create video screen */ },
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('Create Video'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ),

                // Video Grid List
                Expanded(
                  child: state.currentVideos.isEmpty && state._searchQuery.isNotEmpty
                      ? const Center(child: Text('No matching videos found.'))
                      : _VideoGrid(videos: state.currentVideos),
                ),
                
                // Pagination Controls
                if (state.totalPages > 1)
                  _PaginationControls(
                    currentPage: state.currentPage,
                    totalPages: state.totalPages,
                    onPageSelected: state.goToPage,
                    onNext: state.nextPage,
                    onPrevious: state.previousPage,
                  ),
                const SizedBox(height: 16), // Space at the bottom
              ],
            );
          },
        ),
      ),
    );
  }
}

// --- Helper Widgets ---

class _SearchInput extends StatelessWidget {
  final ValueChanged<String> onChanged;

  const _SearchInput({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextField(
      onChanged: onChanged,
      style: TextStyle(color: theme.colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: 'Search videos...',
        hintStyle: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.5)),
        prefixIcon: Icon(Icons.search, color: theme.colorScheme.onSurface.withOpacity(0.7)),
        filled: true,
        fillColor: theme.colorScheme.secondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 0),
      ),
    );
  }
}

class _VideoGrid extends StatelessWidget {
  final List<ExplainerVideo> videos;

  const _VideoGrid({required this.videos});

  // Helper to format file size (B, KB, MB) - kept for potential future use, but not used in UI below
  String _formatSize(int sizeInBytes) {
    if (sizeInBytes < 1024) return '$sizeInBytes B';
    final kb = sizeInBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) {
      return const Center(child: Text('No videos available.', style: TextStyle(color: Colors.white70)));
    }
    
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16.0,
        mainAxisSpacing: 16.0,
        childAspectRatio: 0.8, // Adjusted aspect ratio for better card fit
      ),
      itemCount: videos.length,
      itemBuilder: (context, index) {
        final video = videos[index];
        return _VideoCard(video: video); // Removed formatSize argument
      },
    );
  }
}

class _VideoCard extends StatelessWidget {
  final ExplainerVideo video;
  // Removed final String Function(int) formatSize; from constructor

  const _VideoCard({required this.video}); // Simplified constructor

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Card(
      color: theme.colorScheme.secondary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 4,
      child: InkWell(
        onTap: () {
          // In a real app, this would navigate to a video player screen,
          // passing video.fullUrl
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Playing video: ${video.filename}'))
          );
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Placeholder for Video Thumbnail
              Container(
                height: 100,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface, // Placeholder background
                  borderRadius: BorderRadius.circular(8),
                  image: DecorationImage(
                     // NOTE: Using a placeholder image URL as actual thumbnails are not available.
                     image: NetworkImage("https://placehold.co/300x150/${theme.brightness == Brightness.dark ? '333333/cccccc' : 'cccccc/333333'}?text=Video+Placeholder"),
                     fit: BoxFit.cover,
                     onError: (e, s) => {},
                  )
                ),
                child: const Center(
                  child: Icon(Icons.play_circle_fill, size: 40, color: Colors.white70),
                ),
              ),
              const SizedBox(height: 8),
              
              // Filename
              Expanded(
                child: Text(
                  video.filename,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSecondary,
                  ),
                ),
              ),
              // Removed size info section
              //const SizedBox(height: 4), 
              // Added remaining space filler to ensure bottom spacing is consistent
              // if Expanded above didn't take up much space.
            ],
          ),
        ),
      ),
    );
  }
}

class _PaginationControls extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageSelected;
  final VoidCallback onNext;
  final VoidCallback onPrevious;

  const _PaginationControls({
    required this.currentPage,
    required this.totalPages,
    required this.onPageSelected,
    required this.onNext,
    required this.onPrevious,
  });

  List<int> _getPaginationNumbers() {
    if (totalPages <= 7) {
      return List.generate(totalPages, (i) => i + 1);
    }
    
    // Logic for displaying a manageable set of pages (e.g., 1, 2, ..., N-1, N)
    if (currentPage <= 4) {
      return [1, 2, 3, 4, 5, 0, totalPages]; // 0 represents ellipsis
    }
    if (currentPage >= totalPages - 3) {
      return [1, 0, totalPages - 4, totalPages - 3, totalPages - 2, totalPages - 1, totalPages];
    }
    return [1, 0, currentPage - 1, currentPage, currentPage + 1, 0, totalPages];
  }

  Widget _buildPageButton(BuildContext context, int pageNumber) {
    final theme = Theme.of(context);
    final isActive = pageNumber == currentPage;
    
    if (pageNumber == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: Text('...', style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurface)),
      );
    }
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: TextButton(
        onPressed: () => onPageSelected(pageNumber),
        style: TextButton.styleFrom(
          backgroundColor: isActive ? theme.colorScheme.primary : Colors.transparent,
          foregroundColor: isActive ? Colors.white : theme.colorScheme.onSurface,
          minimumSize: const Size(36, 36),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isActive ? Colors.transparent : theme.colorScheme.outline.withOpacity(0.5),
            ),
          ),
        ),
        child: Text(
          '$pageNumber',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Previous Button
          IconButton(
            onPressed: currentPage > 1 ? onPrevious : null,
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            color: theme.colorScheme.onSurface,
            disabledColor: theme.colorScheme.onSurface.withOpacity(0.3),
          ),
          
          const SizedBox(width: 10),
          
          // Page Numbers
          ..._getPaginationNumbers().map((pageNumber) => _buildPageButton(context, pageNumber)).toList(),
          
          const SizedBox(width: 10),

          // Next Button
          IconButton(
            onPressed: currentPage < totalPages ? onNext : null,
            icon: const Icon(Icons.arrow_forward_ios, size: 18),
            color: theme.colorScheme.onSurface,
            disabledColor: theme.colorScheme.onSurface.withOpacity(0.3),
          ),
        ],
      ),
    );
  }
}