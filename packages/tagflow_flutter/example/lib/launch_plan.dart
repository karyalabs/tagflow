import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';

/// A page an app builds from its own data, without ids. Only
/// `tasks` has one, because the app adds to it.
TagflowDocument launchPlan() => doc([
  heading(1, 'Launch plan'),
  paragraph([
    'Owned by ',
    link('@ada', 'user:ada'),
    ' and ',
    link('@grace', 'user:grace'),
    '. We ship when every box is ',
    bold('checked'),
    '.',
  ]),
  embed(
    'acme.chart@1',
    attributes: {
      'title': 'Beta signups per week',
      'values': [12, 19, 31, 28, 46, 64, 91],
    },
  ),
  heading(2, 'Before we ship'),
  bullets(id: 'tasks', [
    task('Freeze the public API', done: true),
    task(['Write the ', code('README')], done: true),
    task(['Load test with ', link('@grace', 'user:grace')]),
    task('Tell the beta list'),
  ]),
  callout(CalloutTone.tip, [
    'Tap a task. The app makes the change with ',
    code('edit'),
    '.',
  ]),
  heading(2, 'Rollout'),
  table(headerRows: 1, [
    ['Day', 'Audience', 'Goal'],
    ['Monday', 'Team', 'No crashes'],
    ['Tuesday', '10%', math(r'p_{95} < 200\,\text{ms}')],
    ['Friday', 'Everyone', 'Cake'],
  ]),
]);
