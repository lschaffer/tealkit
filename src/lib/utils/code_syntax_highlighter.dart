import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Lightweight, fast per-line syntax tokenizer matching VS Code Dark+ / Light+ tones.
class CodeSyntaxHighlighter {
  static const _commonKeywords = <String>{
    'abstract', 'as', 'assert', 'async', 'await', 'break', 'case', 'catch',
    'class', 'const', 'continue', 'default', 'deferred', 'do', 'dynamic',
    'else', 'enum', 'export', 'extends', 'extension', 'external', 'factory',
    'false', 'final', 'finally', 'for', 'function', 'get', 'if', 'implements',
    'import', 'in', 'interface', 'is', 'late', 'let', 'library', 'mixin',
    'new', 'null', 'on', 'operator', 'override', 'part', 'private', 'protected',
    'public', 'required', 'return', 'sealed', 'set', 'show', 'hide', 'static',
    'super', 'switch', 'sync', 'this', 'throw', 'true', 'try', 'typedef',
    'var', 'void', 'while', 'with', 'yield',
    // Python / Rust / C++ / Go extras
    'def', 'elif', 'except', 'from', 'global', 'lambda', 'None', 'True',
    'False', 'pass', 'raise', 'struct', 'template', 'typename', 'namespace',
    'using', 'virtual', 'constexpr', 'auto', 'nullptr', 'bool', 'int',
    'double', 'float', 'char', 'long', 'short', 'signed', 'unsigned', 'fn',
    'pub', 'mut', 'impl', 'trait', 'match', 'package', 'func', 'defer', 'go',
  };

  static final RegExp _tokenRegex = RegExp(
    r'(\/\/.*$|#.*$|' // single-line comments
    r'"(?:\\.|[^"\\])*"|' // double-quoted string
    r"'(?:\\.|[^'\\])*'|" // single-quoted string
    r'`[^`]*`|' // template/backtick string
    r'@[A-Za-z_][A-Za-z0-9_]*|' // annotations
    r'\b0x[0-9a-fA-F]+\b|\b\d+(?:\.\d+)?\b|' // numbers
    r'\b[A-Za-z_][A-Za-z0-9_]*\b)', // identifiers / keywords / PascalCase types
  );

  static bool _isSupportedExtension(String ext) {
    const supported = {
      '.dart', '.js', '.ts', '.tsx', '.jsx', '.py', '.c', '.cc', '.cpp', '.h',
      '.hpp', '.cs', '.java', '.kt', '.go', '.rs', '.yaml', '.yml', '.json',
      '.sh', '.ps1', '.md', '.sql', '.xml', '.html', '.css',
    };
    return supported.contains(ext);
  }

  /// Builds colored [TextSpan] children for a single line of code.
  static List<TextSpan> buildSpans(
    String line, {
    required String filePath,
    required bool isDark,
    Color? baseColor,
  }) {
    final defaultColor =
        baseColor ?? (isDark ? const Color(0xFFD4D4D4) : const Color(0xFF1F2328));

    if (line.isEmpty || line.length > 600) {
      return [TextSpan(text: line, style: TextStyle(color: defaultColor))];
    }

    final ext = p.extension(filePath).toLowerCase();
    if (!_isSupportedExtension(ext)) {
      return [TextSpan(text: line, style: TextStyle(color: defaultColor))];
    }

    final commentColor =
        isDark ? const Color(0xFF6A9955) : const Color(0xFF008000);
    final stringColor =
        isDark ? const Color(0xFFCE9178) : const Color(0xFFA31515);
    final keywordColor =
        isDark ? const Color(0xFF569CD6) : const Color(0xFF0000FF);
    final controlKeywordColor =
        isDark ? const Color(0xFFC586C0) : const Color(0xFFAF00DB);
    final typeColor =
        isDark ? const Color(0xFF4EC9B0) : const Color(0xFF267F99);
    final numberColor =
        isDark ? const Color(0xFFB5CEA8) : const Color(0xFF098658);
    final annotationColor =
        isDark ? const Color(0xFFDCDCAA) : const Color(0xFF795E26);

    final isHashCommentLang =
        ext == '.py' || ext == '.yaml' || ext == '.yml' || ext == '.sh' || ext == '.ps1';

    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(TextSpan(
          text: line.substring(cursor, match.start),
          style: TextStyle(color: defaultColor),
        ));
      }

      final token = match.group(0)!;
      Color tokenColor = defaultColor;

      if (token.startsWith('//') || (isHashCommentLang && token.startsWith('#'))) {
        tokenColor = commentColor;
      } else if (token.startsWith('"') ||
          token.startsWith("'") ||
          token.startsWith('`')) {
        tokenColor = stringColor;
      } else if (token.startsWith('@')) {
        tokenColor = annotationColor;
      } else if (RegExp(r'^(0x[0-9a-fA-F]+|\d+(?:\.\d+)?)$').hasMatch(token)) {
        tokenColor = numberColor;
      } else if (_commonKeywords.contains(token)) {
        const controlWords = {
          'if', 'else', 'for', 'while', 'do', 'switch', 'case', 'break',
          'continue', 'return', 'try', 'catch', 'finally', 'throw', 'await',
          'async', 'yield', 'import', 'export', 'from', 'as', 'elif', 'raise',
          'except', 'match',
        };
        tokenColor = controlWords.contains(token)
            ? controlKeywordColor
            : keywordColor;
      } else if (token.isNotEmpty &&
          token[0].toUpperCase() == token[0] &&
          token[0].toLowerCase() != token[0]) {
        tokenColor = typeColor;
      }

      spans.add(TextSpan(
        text: token,
        style: TextStyle(color: tokenColor),
      ));
      cursor = match.end;
    }

    if (cursor < line.length) {
      spans.add(TextSpan(
        text: line.substring(cursor),
        style: TextStyle(color: defaultColor),
      ));
    }

    if (spans.isEmpty) {
      return [TextSpan(text: line, style: TextStyle(color: defaultColor))];
    }

    return spans;
  }
}
