import 'section.dart';

class Course {
  final String name;
  final String category;
  final List<Section> sections = [];

  Course(this.name, this.category);

  void addSection(Section section) {
    sections.add(section);
  }

  int getTotalLessonsCount() {
    int count = 0;
    for (final section in sections) {
      count += section.lessons.length;
    }
    return count;
  }

  int getCompletedLessonsCount(Map<String, bool> lessonCompletion) {
    int count = 0;
    for (final section in sections) {
      for (final lesson in section.lessons) {
        if (lessonCompletion[lesson.relativePath] == true) {
          count++;
        }
      }
    }
    return count;
  }
}