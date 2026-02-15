import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:pdfx/pdfx.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'dart:io';
import '../providers/course_provider.dart';
import '../models/course.dart';
import '../models/section.dart';
import '../models/lesson.dart';

class CourseDetailScreen extends StatefulWidget {
  final Course course;

  const CourseDetailScreen({Key? key, required this.course}) : super(key: key);

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  Lesson? _selectedLesson;
  VideoPlayerController? _videoController;
  late WebViewController _webController;
  int? _currentIndex;

  @override
  void initState() {
    super.initState();
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted);
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<CourseProvider>(context);
    
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.name),
      ),
      body: Row(
        children: [
          // Lessons sidebar
          Expanded(
            flex: 1,
            child: Card(
              margin: const EdgeInsets.all(8.0),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.course.name,
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView.builder(
                        itemCount: widget.course.sections.length,
                        itemBuilder: (context, sectionIndex) {
                          final section = widget.course.sections[sectionIndex];
                          return Card(
                            child: ExpansionTile(
                              title: Text(
                                section.name,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              children: [
                                for (int i = 0; i < section.lessons.length; i++)
                                  CheckboxListTile(
                                    title: Row(
                                      children: [
                                        _getLessonIcon(section.lessons[i]),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            section.lessons[i].fileName,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    value: provider.isLessonCompleted(section.lessons[i].relativePath),
                                    onChanged: (bool? value) async {
                                      await provider.toggleLessonCompletion(section.lessons[i].relativePath);
                                    },
                                    secondary: IconButton(
                                      icon: Icon(
                                        _isSelected(section.lessons[i]) 
                                          ? Icons.visibility 
                                          : Icons.visibility_outlined,
                                        color: _isSelected(section.lessons[i]) 
                                          ? Colors.blue 
                                          : null,
                                      ),
                                      onPressed: () {
                                        _selectLesson(section.lessons[i], sectionIndex, i);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          
          // Content area
          Expanded(
            flex: 2,
            child: Card(
              margin: const EdgeInsets.all(8.0),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: _selectedLesson != null
                    ? _buildLessonContent(provider)
                    : const Center(
                        child: Text(
                          'اختر درساً لعرضه',
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _getLessonIcon(Lesson lesson) {
    switch (lesson.extension.toLowerCase()) {
      case '.mp4':
        return const Icon(Icons.video_file, color: Colors.red);
      case '.pdf':
        return const Icon(Icons.picture_as_pdf, color: Colors.red);
      case '.html':
      case '.htm':
        return const Icon(Icons.code, color: Colors.orange);
      case '.txt':
        return const Icon(Icons.text_snippet, color: Colors.blue);
      default:
        return const Icon(Icons.insert_drive_file, color: Colors.grey);
    }
  }

  bool _isSelected(Lesson lesson) {
    return _selectedLesson != null && _selectedLesson!.relativePath == lesson.relativePath;
  }

  void _selectLesson(Lesson lesson, int sectionIndex, int lessonIndex) {
    setState(() {
      _selectedLesson = lesson;
      _currentIndex = lessonIndex;
      for (int i = 0; i < widget.course.sections.length; i++) {
        if (i == sectionIndex) {
          // We've found the right section
        }
      }
    });

    // Initialize video player if needed
    if (lesson.extension.toLowerCase() == '.mp4') {
      _initializeVideoPlayer(lesson);
    }
  }

  void _initializeVideoPlayer(Lesson lesson) async {
    if (_videoController != null) {
      await _videoController?.dispose();
    }
    
    final controller = VideoPlayerController.file(File(lesson.filePath));
    await controller.initialize();
    
    // Seek to resume position if available
    final resumePosition = Provider.of<CourseProvider>(context, listen: false)
        .getLessonResumePosition(lesson.relativePath);
    if (resumePosition > 0) {
      controller.seekTo(Duration(seconds: resumePosition.toInt()));
    }
    
    setState(() {
      _videoController = controller;
    });
    
    // Listen to video position changes to save resume position
    _videoController?.addListener(() {
      final currentPosition = _videoController?.value.position.inSeconds.toDouble();
      if (currentPosition != null) {
        Provider.of<CourseProvider>(context, listen: false)
            .updateLessonResumePosition(lesson.relativePath, currentPosition);
      }
    });
  }

  Widget _buildLessonContent(CourseProvider provider) {
    if (_selectedLesson == null) return const SizedBox();

    switch (_selectedLesson!.extension.toLowerCase()) {
      case '.mp4':
        return _buildVideoPlayer();
      case '.pdf':
        return _buildPdfViewer();
      case '.html':
      case '.htm':
        return _buildHtmlViewer();
      case '.txt':
        return _buildTextViewer();
      default:
        return const Center(
          child: Text('نوع الملف غير مدعوم'),
        );
    }
  }

  Widget _buildVideoPlayer() {
    if (_videoController == null || !_videoController!.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        AspectRatio(
          aspectRatio: _videoController!.value.aspectRatio,
          child: VideoPlayer(_videoController!),
        ),
        const SizedBox(height: 16),
        VideoProgressIndicator(
          _videoController!,
          allowScrubbing: true,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: const Icon(Icons.replay_5),
              onPressed: () {
                final newPosition = 
                    (_videoController!.value.position - const Duration(seconds: 5)).inSeconds;
                _videoController!.seekTo(Duration(seconds: newPosition > 0 ? newPosition : 0));
              },
            ),
            IconButton(
              icon: Icon(
                _videoController!.value.isPlaying ? Icons.pause : Icons.play_arrow,
              ),
              onPressed: () {
                setState(() {
                  if (_videoController!.value.isPlaying) {
                    _videoController!.pause();
                  } else {
                    _videoController!.play();
                  }
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.forward_5),
              onPressed: () {
                final newPosition = 
                    (_videoController!.value.position + const Duration(seconds: 5)).inSeconds;
                final maxPosition = _videoController!.value.duration.inSeconds;
                _videoController!.seekTo(
                  Duration(seconds: newPosition < maxPosition ? newPosition : maxPosition),
                );
              },
            ),
            IconButton(
              icon: Icon(
                _videoController!.value.volume == 0 ? Icons.volume_mute : Icons.volume_up,
              ),
              onPressed: () {
                setState(() {
                  _videoController!.setVolume(_videoController!.value.volume == 0 ? 1.0 : 0.0);
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${_videoController!.value.position.toString().split('.')[0]} / ${_videoController!.value.duration.toString().split('.')[0]}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildPdfViewer() {
    return PdfView(
      builders: const PdfViewBuilders<DefaultBuilderOptions>(
        options: DefaultBuilderOptions(),
      ),
      document: PdfDocument.file(File(_selectedLesson!.filePath)),
    );
  }

  Widget _buildHtmlViewer() {
    _webController.loadFile(_selectedLesson!.filePath);
    return WebViewWidget(controller: _webController);
  }

  Widget _buildTextViewer() {
    return FutureBuilder<String>(
      future: File(_selectedLesson!.filePath).readAsString(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError) {
          return Center(child: Text('خطأ في قراءة الملف: ${snapshot.error}'));
        } else if (snapshot.hasData) {
          return SingleChildScrollView(
            child: Text(
              snapshot.data!,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.right,
            ),
          );
        } else {
          return const Center(child: Text('لا يوجد محتوى لعرضه'));
        }
      },
    );
  }
}