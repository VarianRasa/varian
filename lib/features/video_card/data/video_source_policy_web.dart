bool isPublicVideoHost(String host) {
  final normalized = host.toLowerCase();
  return normalized != 'localhost' &&
      normalized != '127.0.0.1' &&
      normalized != '::1' &&
      !normalized.startsWith('10.') &&
      !normalized.startsWith('192.168.');
}
