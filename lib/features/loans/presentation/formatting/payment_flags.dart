import 'package:micro_lending_app/l10n/app_localizations.dart';

/// A server review flag in words.
String paymentFlagLabel(AppLocalizations l, String flag) => switch (flag) {
  'WEEK_ALREADY_PAID' => l.flagWeekAlreadyPaid,
  'OTHER_COLLECTOR_THIS_WEEK' => l.flagOtherCollector,
  _ => l.flagOther(flag),
};

/// Several flags as one sentence.
String paymentFlagsText(AppLocalizations l, List<String> flags) =>
    [for (final f in flags) paymentFlagLabel(l, f)].join(' · ');
