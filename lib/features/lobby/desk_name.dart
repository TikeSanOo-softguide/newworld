String formatDeskDisplayName({
  required String gameName,
  required String deskName,
  String suffix = '',
}) {
  final prefix = gameName.trim();
  var name = deskName.trim();
  if (prefix.isNotEmpty) {
    while (name.startsWith(prefix)) {
      name = name.substring(prefix.length);
    }
  }

  final combined = '$prefix$name';
  if (combined.isEmpty) return '';
  return suffix.isEmpty || combined.endsWith(suffix)
      ? combined
      : '$combined$suffix';
}
