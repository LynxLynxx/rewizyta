import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../signup_flow.dart';

/// One survey question with its options.
Component signupQuestionStep({
  required SignupFlow flow,
  required void Function(String key) onToggle,
  required void Function(String text) onOtherText,
}) {
  final question = flow.question!;
  final selected = flow.selected;
  return fieldset(classes: 'signup-step', [
    legend(classes: 'signup-heading', [
      h3([.text(question.title)]),
      span(classes: 'signup-hint', [.text(question.hint)]),
    ]),
    div(classes: 'signup-options', [
      for (final option in question.options)
        button(
          type: ButtonType.button,
          classes: 'signup-option',
          attributes: {
            'role': question.multi ? 'checkbox' : 'radio',
            'aria-checked': '${selected.contains(option.key)}',
          },
          onClick: () => onToggle(option.key),
          [
            span(
              classes: 'signup-mark ${question.multi ? 'is-square' : 'is-round'}',
              attributes: {'aria-hidden': 'true'},
              [if (selected.contains(option.key)) .text('✓')],
            ),
            span([.text(option.label)]),
          ],
        ),
    ]),
    if (flow.showsOther)
      input<String>(
        type: InputType.text,
        classes: 'signup-input',
        value: flow.otherText,
        attributes: {'placeholder': 'Wpisz, co dokładnie', 'aria-label': 'Co dokładnie', 'maxlength': '200'},
        onInput: onOtherText,
      ),
  ]);
}
