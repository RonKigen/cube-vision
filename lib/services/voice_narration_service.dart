import 'package:flutter_tts/flutter_tts.dart';

/// Service for text-to-speech voice narration
class VoiceNarrationService {
  final FlutterTts _tts = FlutterTts();
  bool _isEnabled = true;

  VoiceNarrationService() {
    _initializeTts();
  }

  Future<void> _initializeTts() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
  }

  /// Announce a move (e.g., "R prime", "U2")
  Future<void> announceMove(String move) async {
    if (!_isEnabled) return;

    final announcement = _formatMove(move);
    await _tts.speak(announcement);
  }

  /// Announce the start of solving
  Future<void> announceSolutionStart(int moveCount) async {
    if (!_isEnabled) return;

    await _tts.speak('Solution found with $moveCount moves. Starting now.');
  }

  /// Announce solution completion
  Future<void> announceSolutionComplete() async {
    if (!_isEnabled) return;

    await _tts.speak('Cube solved! Congratulations!');
  }

  /// Format move for speech
  String _formatMove(String move) {
    // Handle prime notation (')
    if (move.endsWith("'")) {
      final face = move.substring(0, move.length - 1);
      return '$face prime';
    }

    // Handle double moves (2)
    if (move.endsWith('2')) {
      final face = move.substring(0, move.length - 1);
      return '$face twice';
    }

    // Simple move
    return move;
  }

  /// Toggle voice narration on/off
  void setEnabled(bool enabled) {
    _isEnabled = enabled;
  }

  bool get isEnabled => _isEnabled;

  /// Stop any ongoing speech
  Future<void> stop() async {
    await _tts.stop();
  }

  /// Dispose resources
  void dispose() {
    _tts.stop();
  }
}
