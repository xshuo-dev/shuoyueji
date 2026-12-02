import 'package:characters/characters.dart';

String displayInitial(String? name, {required String fallback}) {
  final trimmed = name?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return fallback.trim().characters.first;
  }
  final parts = trimmed.split(RegExp(r'\s+'));
  if (parts.length > 1) {
    return parts.last.characters.first;
  }
  final characters = trimmed.characters;
  final first = characters.first;
  final last = characters.last;
  if (characters.length > 1 &&
      _isAsciiUppercase(last) &&
      _containsAsciiLowercase(characters)) {
    return last;
  }
  return first;
}

bool _isAsciiUppercase(String value) {
  final code = value.codeUnitAt(0);
  return code >= 0x41 && code <= 0x5A;
}

bool _containsAsciiLowercase(Characters characters) {
  for (final character in characters) {
    final code = character.codeUnitAt(0);
    if (code >= 0x61 && code <= 0x7A) return true;
  }
  return false;
}
