/// Lobby codes: no letters or digits that are easily taken for another.
const String codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const int codeLength = 5;

/// What a player typed, as a code; null if it cannot be one.
String? parseCode(String text) {
  final s = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return s.length == codeLength && s.split('').every(codeAlphabet.contains) ? s : null;
}
