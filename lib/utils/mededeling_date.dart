/// Utilities for optionally appending the local current date to a payment
/// communication.
///
/// Belgian structured communications (for example +++123/4567/89012+++)
/// must remain unchanged, so they cannot have a date appended to them.
bool isBelgianStructuredCommunication(String value) {
  final String trimmed = value.trim();
  final String digits = trimmed.replaceAll(RegExp(r'\D'), '');
  final bool hasStructuredMarkers =
      trimmed.startsWith('+++') && trimmed.endsWith('+++');
  final bool isUnformattedReference = RegExp(r'^\d{12}$').hasMatch(trimmed);

  return digits.length == 12 &&
      (hasStructuredMarkers || isUnformattedReference);
}

String formatMededelingDate(DateTime date) {
  final String day = date.day.toString().padLeft(2, '0');
  final String month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year.toString().padLeft(4, '0')}';
}

String appendDateToMededeling(String mededeling, DateTime date) {
  final String trimmed = mededeling.trim();
  final String dateText = formatMededelingDate(date);

  if (trimmed.isEmpty || trimmed.endsWith(dateText)) {
    return trimmed;
  }

  return '$trimmed - $dateText';
}
