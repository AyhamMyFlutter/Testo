import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';
import '../models/course.dart';
import '../models/category.dart';
import '../models/lesson.dart';
import '../models/section.dart';

class CourseProvider with ChangeNotifier {
  List<Category> _categories = [];
  String? _coursesPath;
  Map<String, bool> _lessonCompletion = {};
  Map<String, double> _lessonResumePositions = {};
  Database? _database;

  List<Category> get categories => _categories;
  String? get coursesPath => _coursesPath;
  Map<String, bool> get lessonCompletion => _lessonCompletion;
  Map<String, double> get lessonResumePositions => _lessonResumePositions;

  Future<void> initialize() async {
    await _initDatabase();
    await _loadSettings();
    if (_coursesPath != null) {
      await loadCourses();
    }
  }

  Future<String?> getDatabasesPath() async {
    return await getApplicationDocumentsDirectory().then((dir) => dir.path);
  }

  Future<void> _initDatabase() async {
    String dbPath = await getDatabasesPath() ?? '';
    String path = dbPath + '/course_manager.db';
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (Database db, int version) async {
        await db.execute('''
          CREATE TABLE lesson_progress (
            id TEXT PRIMARY KEY,
            completed BOOLEAN,
            resume_position REAL
          )
        ''');
        
        await db.execute('''
          CREATE TABLE course_settings (
            id TEXT PRIMARY KEY,
            value TEXT
          )
        ''');
      },
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _coursesPath = prefs.getString('courses_path');
    
    // Load lesson completion status
    if (_database != null) {
      final List<Map<String, dynamic>> records = await _database!.query('lesson_progress');
      for (var record in records) {
        _lessonCompletion[record['id'] as String] = record['completed'] == 1;
        _lessonResumePositions[record['id'] as String] = record['resume_position']?.toDouble() ?? 0.0;
      }
    }
  }

  Future<void> setCoursesPath(String newPath) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('courses_path', newPath);
    _coursesPath = newPath;
    await loadCourses();
    notifyListeners();
  }

  Future<void> loadCourses() async {
    if (_coursesPath == null) return;
    
    _categories.clear();
    
    final directory = Directory(_coursesPath!);
    if (!await directory.exists()) return;
    
    await for (final entity in directory.list()) {
      if (entity is Directory) {
        final categoryName = path.basename(entity.path);
        final category = Category(categoryName);
        
        await for (final courseEntity in entity.list()) {
          if (courseEntity is Directory) {
            final courseName = path.basename(courseEntity.path);
            final course = Course(courseName, categoryName);
            
            await _loadCourseContent(courseEntity, course);
            category.addCourse(course);
          }
        }
        
        if (category.courses.isNotEmpty) {
          _categories.add(category);
        }
      }
    }
    
    notifyListeners();
  }

  Future<void> _loadCourseContent(Directory courseDir, Course course) async {
    await for (final sectionEntity in courseDir.list()) {
      if (sectionEntity is Directory) {
        final sectionName = path.basename(sectionEntity.path);
        final section = Section(sectionName);
        
        await _loadSectionContent(sectionEntity, section, course);
        course.addSection(section);
      }
    }
  }

  Future<void> _loadSectionContent(Directory sectionDir, Section section, Course course) async {
    final List<File> files = [];
    await for (final entity in sectionDir.list()) {
      if (entity is File) {
        final fileName = path.basename(entity.path);
        final extension = path.extension(entity.path).toLowerCase();
        
        if (_isValidLessonExtension(extension)) {
          files.add(entity);
        }
      }
    }
    
    // Sort files alphabetically
    files.sort((a, b) => path.basename(a.path).compareTo(path.basename(b.path)));
    
    for (final file in files) {
      final fileName = path.basename(file.path);
      final extension = path.extension(file.path).toLowerCase();
      
      final lessonPath = path.relative(file.path, from: _coursesPath!);
      final lesson = Lesson(
        fileName: fileName,
        filePath: file.path,
        relativePath: lessonPath,
        extension: extension,
      );
      
      section.addLesson(lesson);
    }
  }

  bool _isValidLessonExtension(String ext) {
    const validExtensions = ['.mp4', '.pdf', '.html', '.htm', '.txt'];
    return validExtensions.contains(ext);
  }

  bool isLessonCompleted(String lessonId) {
    return _lessonCompletion[lessonId] ?? false;
  }

  double getLessonResumePosition(String lessonId) {
    return _lessonResumePositions[lessonId] ?? 0.0;
  }

  Future<void> toggleLessonCompletion(String lessonId) async {
    final currentValue = _lessonCompletion[lessonId] ?? false;
    _lessonCompletion[lessonId] = !currentValue;
    
    if (_database != null) {
      await _database!.rawInsert('''
        INSERT OR REPLACE INTO lesson_progress (id, completed, resume_position)
        VALUES (?, ?, ?)
      ''', [lessonId, _lessonCompletion[lessonId] ? 1 : 0, _lessonResumePositions[lessonId] ?? 0.0]);
    }
    
    notifyListeners();
  }

  Future<void> updateLessonResumePosition(String lessonId, double position) async {
    _lessonResumePositions[lessonId] = position;
    
    if (_database != null) {
      // Update both completion and resume position in case the lesson wasn't in DB yet
      final completed = _lessonCompletion[lessonId] ?? false;
      await _database!.rawInsert('''
        INSERT OR REPLACE INTO lesson_progress (id, completed, resume_position)
        VALUES (?, ?, ?)
      ''', [lessonId, completed ? 1 : 0, position]);
    }
  }

  // Calculate progress statistics
  int getTotalLessonsCount() {
    int count = 0;
    for (final category in _categories) {
      for (final course in category.courses) {
        for (final section in course.sections) {
          count += section.lessons.length;
        }
      }
    }
    return count;
  }

  int getCompletedLessonsCount() {
    return _lessonCompletion.values.where((completed) => completed).length;
  }

  int getCompletedCoursesCount() {
    int count = 0;
    for (final category in _categories) {
      for (final course in category.courses) {
        bool allLessonsCompleted = true;
        for (final section in course.sections) {
          for (final lesson in section.lessons) {
            if (!_lessonCompletion[lesson.relativePath] ?? false) {
              allLessonsCompleted = false;
              break;
            }
          }
          if (!allLessonsCompleted) break;
        }
        if (allLessonsCompleted && course.getTotalLessonsCount() > 0) {
          count++;
        }
      }
    }
    return count;
  }

  double getCourseProgress(Course course) {
    int totalLessons = course.getTotalLessonsCount();
    if (totalLessons == 0) return 0.0;
    
    int completedLessons = 0;
    for (final section in course.sections) {
      for (final lesson in section.lessons) {
        if (_lessonCompletion[lesson.relativePath] ?? false) {
          completedLessons++;
        }
      }
    }
    
    return (completedLessons / totalLessons) * 100.0;
  }
}