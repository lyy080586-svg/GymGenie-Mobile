/// GymGenie — Photo Type Enum
///
/// Represents the classification of a trainee progress photo.
/// Matches the database ENUM `public.photo_type` ('before', 'after').
library;

/// The type of progress photo.
enum PhotoType {
  /// Progress photo taken at the beginning of the training cycle/month.
  before,

  /// Progress photo taken after completing the training cycle/month.
  after;

  /// Parses a string from the database or API into a [PhotoType].
  static PhotoType fromString(String value) {
    switch (value.toLowerCase().trim()) {
      case 'before':
        return PhotoType.before;
      case 'after':
        return PhotoType.after;
      default:
        throw ArgumentError(
          'Invalid photo type: "$value". Supported types are "before" and "after".',
        );
    }
  }

  /// Converts the enum to its database representation string.
  String toDbString() => name;

  @override
  String toString() => name;
}
