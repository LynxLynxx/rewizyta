import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import 'signup_flow.dart';
import 'waitlist_client.dart';
import 'widgets/signup_contact_step.dart';
import 'widgets/signup_question_step.dart';
import 'widgets/signup_result_step.dart';
import 'widgets/signup_styles.dart';

/// The survey, the contact step and the promo code, plus the sticky "sign up"
/// bar on phones. The one interactive part of the home page; everything else
/// is pre-rendered HTML.
@client
class SignupForm extends StatefulComponent {
  const SignupForm({super.key});

  /// The hero's call to action. While it or the form is on screen, the sticky bar hides.
  static const heroCtaId = 'zapisz-sie';

  /// The section that holds the form; every "sign up" link points here.
  static const sectionId = 'ankieta';

  @override
  State<SignupForm> createState() => SignupFormState();
}

class SignupFormState extends State<SignupForm> {
  SignupFormState();

  /// Tests cannot type into inputs on the VM, so they start from a filled-in form.
  @visibleForTesting
  SignupFormState.from(this._flow);

  final _client = WaitlistClient();

  SignupFlow _flow = const SignupFlow();
  bool _sending = false;
  SignupOutcome? _outcome;

  /// The address the last request went out with; the field may change meanwhile.
  String _submittedEmail = '';

  /// Null until "Skopiuj kod" is pressed; false when the browser refused the clipboard.
  bool? _copied;

  /// What a bot typed into the hidden decoy field; the server drops such sign-ups.
  String _decoy = '';

  bool _stickyVisible = false;
  web.IntersectionObserver? _observer;
  web.MediaQueryList? _narrow;
  JSFunction? _onNarrowChange;
  final _onScreen = <String, bool>{SignupForm.heroCtaId: true, SignupForm.sectionId: false};

  @override
  void initState() {
    super.initState();
    if (kIsWeb) _watchStickyBar();
  }

  @override
  void dispose() {
    _observer?.disconnect();
    if (_onNarrowChange != null) _narrow?.removeEventListener('change', _onNarrowChange);
    super.dispose();
  }

  /// Shows the sticky bar on narrow screens once the hero's button has
  /// scrolled away, and hides it again at the form.
  void _watchStickyBar() {
    _narrow = web.window.matchMedia('(max-width: 720px)');
    _onNarrowChange = ((web.Event _) => _syncStickyBar()).toJS;
    _narrow!.addEventListener('change', _onNarrowChange);

    _observer = web.IntersectionObserver(
      ((JSArray<web.IntersectionObserverEntry> entries, web.IntersectionObserver _) {
        for (final entry in entries.toDart) {
          _onScreen[entry.target.id] = entry.isIntersecting;
        }
        _syncStickyBar();
      }).toJS,
    );
    for (final id in _onScreen.keys) {
      final element = web.document.getElementById(id);
      if (element != null) _observer!.observe(element);
    }
  }

  void _syncStickyBar() {
    final visible = (_narrow?.matches ?? false) && !_onScreen.values.any((v) => v);
    if (visible != _stickyVisible && mounted) setState(() => _stickyVisible = visible);
  }

  Future<void> _submit() async {
    // A second click lands before the rebuild disables the button; a second
    // request would find the new address and hide its promo code.
    if (_sending) return;
    if (!_flow.canContinue) {
      setState(() => _flow = _flow.next());
      return;
    }
    setState(() {
      _sending = true;
      _outcome = null;
      _submittedEmail = _flow.email.trim();
    });
    final outcome = await _client.signup(
      email: _submittedEmail,
      answers: _flow.answersJson,
      phone: _flow.phone,
      consent: _flow.consent,
      source: Uri.base.queryParameters['utm_source'] ?? Uri.base.queryParameters['ref'],
      decoy: _decoy,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _outcome = outcome;
    });
  }

  /// A server refusal of the e-mail or phone describes the old value, not the one being typed.
  void _clearServerError() {
    if (_outcome is SignupFailed) _outcome = null;
  }

  Future<void> _copyCode(String code) async {
    bool copied;
    try {
      await web.window.navigator.clipboard.writeText(code).toDart;
      copied = true;
    } catch (_) {
      // Permission refused, or no clipboard at all outside HTTPS.
      copied = false;
    }
    if (mounted) setState(() => _copied = copied);
  }

  bool get _done => _outcome is SignupCreated || _outcome is SignupKnown || _outcome is SignupClosed;

  @override
  Component build(BuildContext context) {
    return div(classes: 'signup-card', [
      if (!_done) _progress(),
      if (_done)
        signupResultStep(outcome: _outcome, email: _submittedEmail, copied: _copied, onCopy: _copyCode)
      else if (_flow.isContact)
        signupContactStep(
          flow: _flow,
          outcome: _outcome,
          onEmail: (value) => setState(() {
            _flow = _flow.withEmail(value);
            _clearServerError();
          }),
          onPhone: (value) => setState(() {
            _flow = _flow.withPhone(value);
            _clearServerError();
          }),
          onConsent: (value) => setState(() => _flow = _flow.withConsent(value)),
          onDecoy: (value) => _decoy = value,
        )
      else
        signupQuestionStep(
          flow: _flow,
          onToggle: (key) => setState(() => _flow = _flow.toggle(key)),
          onOtherText: (value) => setState(() => _flow = _flow.withOtherText(value)),
        ),
      if (!_done) _nextButton(),
      if (_stickyVisible && _outcome is! SignupClosed) _stickyBar(),
    ]);
  }

  Component _progress() {
    return div(classes: 'signup-progress', [
      div(classes: 'signup-progress-row', [
        span([.text(_flow.progressLabel)]),
        if (_flow.canGoBack)
          button(
            type: ButtonType.button,
            classes: 'signup-back',
            onClick: () => setState(() => _flow = _flow.back()),
            [.text('Wstecz')],
          ),
      ]),
      div(
        classes: 'signup-progress-track',
        attributes: {'aria-hidden': 'true'},
        [
          div(
            classes: 'signup-progress-bar',
            styles: Styles(width: Unit.percent((_flow.progress * 100).roundToDouble())),
            [],
          ),
        ],
      ),
    ]);
  }

  Component _nextButton() {
    final label = _sending ? 'Wysyłam…' : (_flow.isContact ? 'Wyślij i odbierz kod' : 'Dalej');
    return button(
      type: ButtonType.button,
      classes: 'signup-next${_flow.canContinue && !_sending ? ' is-ready' : ''}',
      disabled: _sending,
      onClick: _flow.isContact ? _submit : () => setState(() => _flow = _flow.next()),
      [.text(label)],
    );
  }

  Component _stickyBar() {
    return div(classes: 'signup-sticky', [
      a(href: '#${SignupForm.sectionId}', [.text('Zapisz się · 3 miesiące za darmo')]),
    ]);
  }

  @css
  static List<StyleRule> get styles => signupStyles;
}
