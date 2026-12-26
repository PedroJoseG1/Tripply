enum PhotoSourceKind { camera, screenshot, downloaded, received }

/// Classifies a gallery asset from metadata/folder/name patterns without
/// requesting any extra permission. Received/downloaded photos may still be
/// shown in WhatsApp/date suggestions, but their GPS is never trusted.
PhotoSourceKind classifyPhotoSource({
  String? title,
  String? relativePath,
  Iterable<String> albumNames = const [],
}) {
  final haystack = [
    title ?? '',
    relativePath ?? '',
    ...albumNames,
  ].join(' ').toLowerCase();

  final screenshotPattern = RegExp(
    r'(^|[/\\\s_.-])(screenshots?|screen[ _-]?shots?|capturas?[ _-]?de[ _-]?pantalla|screen[ _-]?recording)([/\\\s_.-]|$)',
  );
  if (screenshotPattern.hasMatch(haystack)) {
    return PhotoSourceKind.screenshot;
  }

  final receivedPattern = RegExp(
    r'(^|[/\\\s_.-])(whatsapp|telegram|signal|messenger|instagram|facebook|snapchat|tiktok|twitter|reddit|pinterest|received|recibida[s]?)([/\\\s_.-]|$)|img-\d{8}-wa\d|whatsapp[ _-]?image',
  );
  if (receivedPattern.hasMatch(haystack)) {
    return PhotoSourceKind.received;
  }

  final downloadedPattern = RegExp(
    r'(^|[/\\\s_.-])(downloads?|descargas?|saved[ _-]?images?|imagenes?[ _-]?guardadas?)([/\\\s_.-]|$)',
  );
  if (downloadedPattern.hasMatch(haystack)) {
    return PhotoSourceKind.downloaded;
  }

  return PhotoSourceKind.camera;
}
