import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_math/parser.dart';

const _spoken = {
  'x^2 + y^2': 'x squared plus y squared',
  r'\frac{a}{b}': 'fraction a over b',
  r'\frac{1}{x+1}': 'fraction 1 over x plus 1 end fraction',
  r'\sqrt{x}': 'square root of x',
  r'\sqrt[3]{x+1}': 'cube root of x plus 1 end root',
  r'\sum_{i=1}^n x_i': 'sum from i equals 1 to n of x sub i',
  r'\int_0^\infty f(x)\,dx':
      'integral from 0 to infinity of f open paren x close paren d x',
  r'\lim_{x \to 0} \sin x': 'limit as x approaches 0 of sine of x',
  r'\log_2 n': 'log base 2 of n',
  'x^{n+1} y': 'x to the power of n plus 1 end power y',
  r'\hat{y} = A^{-1} A^T': 'y hat equals A inverse A transpose',
  "f''(x)": 'f double prime open paren x close paren',
  r'\binom{n}{k}': 'n choose k',
  r'10{,}000.5 \ne 90^\circ': '10,000.5 does not equal 90 degrees',
  r'\begin{pmatrix} a & b \\ c & d \end{pmatrix}':
      '2 by 2 matrix, row 1: a, b; row 2: c, d, end matrix',
  r'\begin{cases} x & x > 0 \\ 0 & \text{otherwise} \end{cases}':
      'cases: x, x is greater than 0; 0, otherwise',
  '': '',
};

void main() {
  for (final MapEntry(key: source, value: words) in _spoken.entries) {
    test('should say "$words"', () {
      expect(describeMath(parseMath(source)), words);
    });
  }
}
