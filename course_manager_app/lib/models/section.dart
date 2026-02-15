import 'lesson.dart';

class Section {
  final String name;
  final List<Lesson> lessons = [];

  Section(this.name);

  void addLesson(Lesson lesson) {
    lessons.add(lesson);
  }
}