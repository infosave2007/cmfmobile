/// TeX in a reply written out in plain characters.
///
/// Models answer sums with `$17 \times 20 = 340$` and `$\boxed{391}$`, and the
/// chat's Markdown has no formulas, so people read the source. The common
/// signs become characters; code is left alone, and so is a `$` that is money.
String plainMath(String text) {
  if (!text.contains(r'$') && !text.contains('\\')) return text;
  final out = StringBuffer();
  var at = 0;
  for (final code in _code.allMatches(text)) {
    out.write(_formulas(text.substring(at, code.start)));
    out.write(code[0]);
    at = code.end;
  }
  out.write(_formulas(text.substring(at)));
  return out.toString();
}

// A fenced block (closed or still being written) or an inline span.
final _code = RegExp(r'```[\s\S]*?(?:```|$)|`[^`\n]*`');

final _displayed = RegExp(r'\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\]');
final _inline = RegExp(
  r'\\\(([\s\S]+?)\\\)|(?<![\\$\w])\$(?!\s)([^$\n]+?)(?<![\s\\])\$(?![\d$])',
);

String _formulas(String text) => text
    .replaceAllMapped(_displayed, (m) => _plain(m[1] ?? m[2]!))
    .replaceAllMapped(_inline, (m) {
      final body = m[1] ?? m[2]!;
      // "from $5 to $9": no formula between two prices.
      if (m[1] == null && !_looksLikeMath.hasMatch(body)) return m[0]!;
      return _plain(body);
    });

final _looksLikeMath = RegExp(r'[\\^_=+*/<>]|^[A-Za-z]$|^[\d.,\s-]+$|\w\(');

String _plain(String tex) {
  var s = tex.trim();
  // Innermost braces first, so a fraction in a fraction comes out right.
  for (var i = 0; i < 8; i++) {
    final next = s
        .replaceAllMapped(_wrapped, (m) => m[1]!)
        .replaceAllMapped(_fraction, (m) => '${_group(m[1]!)}/${_group(m[2]!)}')
        .replaceAllMapped(_root, (m) => '√${_group(m[1]!)}')
        .replaceAllMapped(_power, (m) => _raised(m[1] ?? m[2]!))
        .replaceAllMapped(_index, (m) => _lowered(m[1] ?? m[2]!));
    if (next == s) break;
    s = next;
  }
  return s
      .replaceAllMapped(_command, (m) => _signs[m[1]] ?? m[0]!)
      .replaceAll(RegExp(r'\\[,;:! ]'), ' ')
      .replaceAllMapped(RegExp(r'\\([%$#&_{}])'), (m) => m[1]!)
      .replaceAll(RegExp(r' {2,}'), ' ');
}

final _wrapped = RegExp(
  r'\\(?:boxed|text|textbf|mathrm|mathbf|mathit|operatorname)\{([^{}]*)\}',
);
final _fraction = RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}');
final _root = RegExp(r'\\sqrt\{([^{}]*)\}');
final _power = RegExp(r'\^(?:\{([^{}]*)\}|([\w+-]))');
final _index = RegExp(r'_(?:\{([^{}]*)\}|(\w))');
final _command = RegExp(r'\\([A-Za-z]+)');

String _group(String s) =>
    RegExp(r'^(?:\d+(?:[.,]\d+)?|\w)$').hasMatch(s.trim())
    ? s.trim()
    : '(${s.trim()})';

String _raised(String s) => _shift(s, _high) ?? '^${_group(s)}';
String _lowered(String s) =>
    _shift(s, _low) ?? (s.length == 1 ? '_$s' : '_($s)');

String? _shift(String s, Map<String, String> to) {
  final chars = s.split('');
  if (chars.isEmpty || !chars.every(to.containsKey)) return null;
  return chars.map((c) => to[c]!).join();
}

final _high = _table('0123456789+-n', '⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻ⁿ');
final _low = _table('0123456789+-', '₀₁₂₃₄₅₆₇₈₉₊₋');

Map<String, String> _table(String from, String to) =>
    Map.fromIterables(from.split(''), to.split(''));

const _signs = {
  'times': '×', 'cdot': '·', 'div': '÷', 'pm': '±', 'mp': '∓', //
  'le': '≤', 'leq': '≤', 'ge': '≥', 'geq': '≥', 'ne': '≠', 'neq': '≠',
  'approx': '≈', 'equiv': '≡', 'sim': '∼', 'propto': '∝', 'infty': '∞',
  'to': '→', 'rightarrow': '→', 'Rightarrow': '⇒', 'implies': '⇒',
  'leftarrow': '←', 'iff': '⇔', 'Leftrightarrow': '⇔',
  'sum': '∑', 'prod': '∏', 'int': '∫', 'partial': '∂', 'nabla': '∇',
  'in': '∈', 'notin': '∉', 'subset': '⊂', 'cup': '∪', 'cap': '∩',
  'forall': '∀', 'exists': '∃', 'therefore': '∴', 'degree': '°', 'circ': '°',
  'ldots': '…', 'dots': '…', 'cdots': '⋯', 'quad': ' ', 'qquad': ' ',
  'left': '', 'right': '', 'displaystyle': '',
  'alpha': 'α', 'beta': 'β', 'gamma': 'γ', 'delta': 'δ', 'epsilon': 'ε',
  'varepsilon': 'ε', 'theta': 'θ', 'lambda': 'λ', 'mu': 'μ', 'nu': 'ν',
  'pi': 'π', 'rho': 'ρ', 'sigma': 'σ', 'tau': 'τ', 'phi': 'φ',
  'varphi': 'φ', 'chi': 'χ', 'psi': 'ψ', 'omega': 'ω', 'eta': 'η',
  'Gamma': 'Γ', 'Delta': 'Δ', 'Theta': 'Θ', 'Lambda': 'Λ', 'Pi': 'Π',
  'Sigma': 'Σ', 'Phi': 'Φ', 'Psi': 'Ψ', 'Omega': 'Ω',
  'sin': 'sin', 'cos': 'cos', 'tan': 'tan', 'log': 'log', 'ln': 'ln',
  'min': 'min', 'max': 'max', 'lim': 'lim',
};
