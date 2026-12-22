import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_math/parser.dart';

/// Source, and the tree it reads as.
const _formulas = {
  // Scripts and primes.
  'x^2 + y_i^n': '{x^2 + y_i^n}',
  "f''_n": r'{f_n^{\prime \prime}}',
  '{}^{14}_6C': '{{}_6^{1 4} C}',

  // Fractions and roots.
  r'\frac12 \dfrac{a}{b} \binom{n}{k}':
      '{frac(1, 2) frac.display(a, b) binom(n, k)}',
  r'\sqrt[3]{x+1}': '{sqrt[3]({x + 1})}',
  r'a \over b': '{frac({a}, {b})}',

  // Delimiters.
  r'\left( \frac{a}{b} \middle| c \right.':
      '{delimited(( {frac(a, b) middle(∣) c} .)}',
  r'\bigl[ \Biggr\}': '{big1.open([) big4.close(})}',

  // Operators.
  r'\sum_{i=1}^n \int\limits_0^1': r'{\sum_{i = 1}^n \int.always_0^1}',
  r'\lim_{x \to 0} \sin \operatorname{softmax}':
      r'{fn.auto(text(lim))_{x \to 0} fn(text(sin)) fn(text(softmax))}',

  // Alphabets and words.
  r'\mathbb{R} \mathrm{d}x': '{blackboard(R) roman(d) x}',
  r"\text{if $x$ is caf\'e}": '{{text(if ) {x} text( is café)}}',

  // Tables.
  r'\begin{pmatrix} a & b \\ c & d \end{pmatrix}':
      r'{delimited(( table[c]({a} & {b} \\ {c} & {d}) ))}',
  r'\begin{array}{l|r} a & b \\ \hline c \end{array}':
      r'{table[l|r]({a} & {b} \\ - {c})}',
  r'a &= b \\ &= c': r'table[rl]({a} & {{} = b} \\ {} & {{} = c})',

  // Decoration.
  r'\hat{y} \overline{AB} \boxed{x} \cancel{y} \not=':
      '{hat(y) overline({A B}) box(x) cancel(y) not(=)}',
  r'\color{red}{x} \textcolor{#0000ff}{y}':
      '{color(#ffff0000, x) color(#ff0000ff, y)}',
  r'\xrightarrow[g]{f} \underbrace{a}_{b} \overset{!}{=}':
      '{arrow.right(f, g) underbrace(a)_b stack(=, above: !)}',
  r'x \, y \tag{1}': 'tagged({x space(3.0mu) y}, {text(() text(1) text())})',
  '100% a % gone\n b': '{1 0 0 text(%) a b}',

  // Malformed source keeps what it can.
  '': '{}',
  r'\foo x': r'{error(\foo) x}',
  r'\frac{a}': r'{error(\frac{a})}',
  '{a': '{{a}}',
  'a } b': '{a error(}) b}',
  'x^': '{x^error(^)}',
  r'\left( a': '{delimited(( {a} .)}',
  r'\begin{matrix} a': '{table[c]({a})}',
  r'\begin{nope} a \end{nope}': r'{error(\begin{nope} a \end{nope})}',
  r'\': r'{error(\)}',
};

void main() {
  for (final MapEntry(key: source, value: tree) in _formulas.entries) {
    test('should read ${source.isEmpty ? 'nothing' : source}', () {
      expect(parseMath(source).toString(), tree);
    });
  }

  test('should read hostile source quickly and without throwing', () {
    const patterns = [
      '{', '}', '^', 'x_{', "x'", '&', r'\\', r'\', r'\foo', r'\frac', //
      r'\sqrt{', r'\left(', r'\right)', r'\text{', r'\over', r'\color{red}',
      r'\begin{matrix}', r'\begin{cases} a \\', r'\underbrace{', r'\not', '距',
    ];
    final time = Stopwatch()..start();
    for (final pattern in patterns) {
      describeMath(parseMath(pattern * 20000));
    }
    expect(time.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
