@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_math/tagflow_math.dart';

import '../math_fonts.dart';

// The strings below are broken only to fit the line.
// ignore_for_file: no_adjacent_strings_in_list

const _display = [
  r'x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}',
  r'\int_{-\infty}^{\infty} e^{-x^2} \, dx = \sqrt{\pi}',
  r'''
\begin{aligned}
  \nabla \cdot \mathbf{E} &= \frac{\rho}{\varepsilon_0} \\
  \nabla \cdot \mathbf{B} &= 0 \\
  \nabla \times \mathbf{E} &= -\frac{\partial \mathbf{B}}{\partial t} \\
  \nabla \times \mathbf{B} &= \mu_0 \left( \mathbf{J}
    + \varepsilon_0 \frac{\partial \mathbf{E}}{\partial t} \right)
\end{aligned}''',
  r'''
A = \begin{pmatrix}
  a_{11} & \cdots & a_{1n} \\
  \vdots & \ddots & \vdots \\
  a_{m1} & \cdots & a_{mn}
\end{pmatrix}''',
  r'''
f(x) = \begin{cases}
  x^2 & \text{if } x \ge 0 \\
  -x & \text{otherwise}
\end{cases}''',
  r'\sqrt{1 + \sqrt[3]{1 + \cfrac{1}{1 + \cfrac{1}{x}}}}',
  r'\operatorname{Attention}(Q, K, V) = '
      r'\operatorname{softmax}\left( \frac{QK^\top}{\sqrt{d_k}} \right) V',
  r'\sum_{\substack{i=1 \\ i \ne j}}^{n} i = \binom{n+1}{2} - j \tag{1}',
  r'\lim_{x \to 0} \frac{\sin x}{x} = 1',
  r'\underbrace{a + b + \cdots + z}_{26} \xrightarrow[\text{a.s.}]{n \to '
      r"\infty} \boxed{\widehat{ABC} + \vec{v} + f''(x)}",
  r'\oiint_{\partial V} \mathcal{F} \notin \mathbb{R}^3 \iff '
      r'\left\| \cancel{x} \right\| \le \left. \frac{dy}{dx} \right|_{x=0}',
  r'\left[ \begin{array}{cc|c} 1 & 2 & 3 \\ \hline 4 & 5 & 6 \end{array} '
      r'\right] \textcolor{#2563eb}{\Gamma^{\alpha}_{\beta\gamma}} \foo',
];

/// `$` marks the formulas.
const _sentence =
    r'The model predicts $\hat{y}$ from $x_i^2$, where $\alpha \in [0, 1)$ and '
    r'$\frac{a}{b}$ sits on the line, as does $\binom{n}{k}$. The loss is '
    r'$\mathcal{L}(\theta) = \sum_{i=1}^n (y_i - \hat{y}_i)^2 + \lambda '
    r'\|\theta\|^2$, which may wrap.';

void main() {
  testWidgets('should typeset formulas', (tester) async {
    await loadMathFonts();
    tester.view
      ..physicalSize = const Size(1600, 1740)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    const style = TextStyle(
      fontFamily: 'packages/tagflow_math/KaTeX_SansSerif-Regular',
      fontSize: 17,
      height: 1.6,
      color: Color(0xFF1F2328),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: DefaultTextStyle(
              style: style,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < _display.length; i += 2)
                      Row(
                        children: [
                          for (final tex in _display.skip(i).take(2))
                            Expanded(child: TagflowMath(tex, display: true)),
                        ],
                      ),
                    Text.rich(
                      TextSpan(
                        children: [
                          for (final (i, part) in _sentence.split(r'$').indexed)
                            if (i.isOdd)
                              TagflowMath.span(part, style: style)
                            else
                              TextSpan(text: part),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await expectLater(
      find.byType(ColoredBox),
      matchesGoldenFile('baselines/math.png'),
    );
  });
}
