import 'package:haq_app/navigation/feature_routes.dart';

/// Established-user fixtures skip first-visit introductions. Dedicated guide
/// tests exercise unseen, cancelled, completed and reopened introductions.
Map<String, Object> get completedSectionGuides => {
  for (final feature in AppFeature.values)
    'section.guide.v1.${feature.name}': true,
};
