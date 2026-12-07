library;

import 'package:equatable/equatable.dart';

/// Domain entity representing an exercise available to the workout engine.
class Exercise extends Equatable {
  const Exercise({
    required this.name,
    required this.muscleGroup,
  });

  final String name;
  final String muscleGroup;

  @override
  List<Object?> get props => [name, muscleGroup];
}
