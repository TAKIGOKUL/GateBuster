import 'package:url_launcher/url_launcher.dart';

import '../models/content.dart';
import '../ui.dart';
import '../utils/answer_check.dart';
import '../utils/text_utils.dart';

/// Opens a URL outside the app (browser tab on the web).
Future<void> openExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  var ok = false;
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    } catch (_) {
      ok = false;
    }
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open $url')));
  }
}

/// Google Search "AI Mode" link (udm=50) that asks for the answer first, then a
/// reusable step-by-step approach for this type of problem and its traps.
String googleAiModeUrl(Question q) {
  var plain = markdownToPlain(q.q);
  if (plain.length > 1500) plain = '${plain.substring(0, 1500)}…';
  final b = StringBuffer();
  if (q.kind == QKind.pyq && q.year != null) {
    b.write('GATE ${q.year} question: ');
  } else {
    b.write('GATE practice question: ');
  }
  b.write(plain);
  if (q.options.isNotEmpty) {
    b.write(' Options: ');
    for (var i = 0; i < q.options.length && i < optionLetters.length; i++) {
      b.write('(${optionLetters[i]}) ${markdownToPlain(q.options[i])} ');
    }
  }
  if (q.type == QType.msq) b.write(' (More than one option may be correct.)');
  if (q.type == QType.nat) b.write(' (Numerical answer.)');
  b.write(' First give the correct answer. Then explain the general step-by-step approach for this type of problem, '
      'so it works when the numbers or variables change, and the common traps.');
  return 'https://www.google.com/search?udm=50&q=${Uri.encodeQueryComponent(b.toString())}';
}
