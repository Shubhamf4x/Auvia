typedef AiTurn = ({bool fromUser, String text});

class AiRequest {
  final String instructions;
  final List<AiTurn> turns;
  final int maxReplyTokens;

  const AiRequest({
    required this.instructions,
    required this.turns,
    this.maxReplyTokens = 700,
  });
}

enum AiFailure { notReady, failed }

class AiException implements Exception {
  final AiFailure reason;
  const AiException(this.reason);
}

abstract class AiEngine {
  int get promptBudget;

  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  });
}

String withoutThinking(String raw) {
  final closed = raw.lastIndexOf('</think>');
  if (closed >= 0) return raw.substring(closed + 8).trim();
  return raw.trimLeft().startsWith('<think>') ? '' : raw.trim();
}

int estimateTokens(String text) {
  var quarters = 0;
  for (final unit in text.codeUnits) {
    quarters += unit < 128 ? 1 : 4;
  }
  return quarters ~/ 4 + 1;
}
