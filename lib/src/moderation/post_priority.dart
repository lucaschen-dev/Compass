final _impact = RegExp(
  r'\b(?:school|campus|classes|class|bus|exam|assembly|deadline|registration)\b',
  caseSensitive: false,
);
final _change = RegExp(
  r'\b(?:closed|closure|cancell?ed|rescheduled|postponed|evacuation|lockdown|(?:due|closes?|ends?) (?:today|tomorrow))\b',
  caseSensitive: false,
);
final _hypothetical = RegExp(
  r'\b(?:if|maybe|rumou?r|practice|drill|hypothetical)\b',
  caseSensitive: false,
);

// The Firebase function applies the same classification to published posts.
String postPriority(String title, String body) {
  final content = '$title $body';
  return !_hypothetical.hasMatch(content) &&
          !title.contains('?') &&
          _impact.hasMatch(content) &&
          _change.hasMatch(content)
      ? 'Important'
      : 'Normal';
}
