import 'course.dart';

class Category {
  final String name;
  final List<Course> courses = [];

  Category(this.name);

  void addCourse(Course course) {
    courses.add(course);
  }
}