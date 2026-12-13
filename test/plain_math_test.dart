import 'package:cmf_mobile/core/util/plain_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the sums of a reply read as text', () {
    expect(plainMath(r'$17 \times 20 = 340$ and'), '17 × 20 = 340 and');
    expect(plainMath(r'**Answer:** $\boxed{391}$'), '**Answer:** 391');
    expect(plainMath(r'\(x^2 + y_1 \leq 10^{-3}\)'), 'x² + y₁ ≤ 10⁻³');
    expect(plainMath(r'$$\frac{a+b}{2}$$'), '(a+b)/2');
    expect(plainMath(r'\[\frac{1}{\sqrt{2}}\]'), '1/(√2)');
    expect(plainMath(r'mostly $\text{CO}_2$'), 'mostly CO₂');
    expect(plainMath(r'a $x$ b'), 'a x b');
  });

  test('money and code stay as they are', () {
    for (final s in [
      r'It costs $5 today and $9 tomorrow.',
      r'From $5 to $9.',
      'Use `\$HOME` and `\$PATH`.',
      '```bash\necho \$A = \$B\n```',
      '```\nstill \$a = 1\$ open',
      r'C:\new\table',
      'plain text',
    ]) {
      expect(plainMath(s), s);
    }
  });
}
