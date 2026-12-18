import 'package:dart_mcp_core/dart_mcp_core.dart';

/// Callback that presents structured multiple-choice questions to the user
/// (interactive clickable card in IDE or terminal selector in CLI) and returns
/// a map of `question -> selected answer string`, or `null` if dismissed.
typedef AskUserQuestionHandler = Future<Map<String, String>?> Function(
  List<Map<String, dynamic>> questions,
);

/// Built-in structured clarifying question tool (`ask_user_question`).
///
/// Mirrors Claude Code's `AskUserQuestion` schema so the shared IDE WebView
/// (`renderAskUserQuestionCard`) renders clickable radio/checkbox options plus
/// custom free-text answers seamlessly in both TealKit and Claude Code modes.
class AskUserQuestionTool extends McpLocalTool {
  final AskUserQuestionHandler onAsk;

  AskUserQuestionTool({required this.onAsk});

  @override
  String get name => 'ask_user_question';

  @override
  String get description =>
      'Ask the user 1–4 structured multiple-choice questions (with clickable options and an optional custom text field) to clarify requirements, architecture choices, or scope before implementing.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.read;

  @override
  Map<String, dynamic> get inputSchema => {
        'type': 'object',
        'properties': {
          'questions': {
            'type': 'array',
            'description': 'List of 1 to 4 structured questions to present to the user.',
            'items': {
              'type': 'object',
              'properties': {
                'question': {
                  'type': 'string',
                  'description': 'The clear, specific question to ask the user.',
                },
                'header': {
                  'type': 'string',
                  'description': 'Short 1–2 word label/badge for the question.',
                },
                'multiSelect': {
                  'type': 'boolean',
                  'description': 'Set true to allow selecting multiple checkboxes instead of a single radio option.',
                },
                'options': {
                  'type': 'array',
                  'description': '2–4 concrete choices.',
                  'items': {
                    'type': 'object',
                    'properties': {
                      'label': {'type': 'string'},
                      'description': {'type': 'string'},
                    },
                    'required': ['label'],
                  },
                },
              },
              'required': ['question', 'options'],
            },
          },
        },
        'required': ['questions'],
      };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final raw = arguments['questions'];
    if (raw is! List || raw.isEmpty) {
      return MCPToolResult.error(
        'Parameter "questions" must be a non-empty array of question objects.',
      );
    }

    final normalized = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final qText = (item['question'] ?? '').toString().trim();
      if (qText.isEmpty) continue;
      final rawOpts = item['options'] is List ? item['options'] as List : const [];
      final opts = <Map<String, dynamic>>[];
      for (final o in rawOpts) {
        if (o is Map) {
          final lbl = (o['label'] ?? o['value'] ?? '').toString().trim();
          if (lbl.isNotEmpty) {
            opts.add({
              'label': lbl,
              if (o['description'] != null &&
                  o['description'].toString().trim().isNotEmpty)
                'description': o['description'].toString().trim(),
            });
          }
        } else if (o is String && o.trim().isNotEmpty) {
          opts.add({'label': o.trim()});
        }
      }
      normalized.add({
        'question': qText,
        if (item['header'] != null && item['header'].toString().trim().isNotEmpty)
          'header': item['header'].toString().trim(),
        'multiSelect': item['multiSelect'] == true || item['multi_select'] == true,
        'options': opts,
      });
    }

    if (normalized.isEmpty) {
      return MCPToolResult.error('No valid questions found in "questions".');
    }

    final answers = await onAsk(normalized);
    if (answers == null) {
      return MCPToolResult.text(
        'The user dismissed the structured question card and may reply in chat instead.',
      );
    }

    final sb = StringBuffer('User answers:\n');
    for (final q in normalized) {
      final qText = q['question'] as String;
      final header = q['header']?.toString();
      final ans = answers[qText] ?? '(no answer)';
      sb.writeln('- ${header != null ? "[$header] " : ""}$qText => $ans');
    }
    return MCPToolResult.text(sb.toString().trim());
  }
}
