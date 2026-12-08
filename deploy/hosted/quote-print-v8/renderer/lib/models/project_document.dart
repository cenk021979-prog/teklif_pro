import 'project.dart';
import 'quote.dart';

class ProjectDocumentSection {
  final String title;
  final Quote quote;
  const ProjectDocumentSection({required this.title, required this.quote});
}

class ProjectDocument {
  final Project project;
  final List<ProjectDocumentSection> sections;
  const ProjectDocument({required this.project, required this.sections});

  factory ProjectDocument.fromJson(Map<String, dynamic> json) =>
      ProjectDocument(
        project: Project.fromJson(json['project']),
        sections: (json['sections'] as List)
            .map(
              (s) => ProjectDocumentSection(
                title: s['section_title'],
                quote: Quote.fromJson(s['quote']),
              ),
            )
            .toList(),
      );

  Map<String, double> get nativeTotals {
    final totals = <String, double>{};
    for (final section in sections) {
      for (final entry in section.quote.nativeTotals.entries) {
        totals.update(
          entry.key,
          (value) => value + entry.value,
          ifAbsent: () => entry.value,
        );
      }
    }
    return totals;
  }
}
