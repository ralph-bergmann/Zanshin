// SPDX-License-Identifier: MIT

import '../../l10n/strings.dart';

/// The forms of a relative time.
enum _RelativeTime { now, minutes, hours, yesterday, days, weeks, months, years }

/// When a project was last opened, as the Projects tree's second line shows it in [strings] (Claude's proposal; the
/// floating export's "now" and "2h ago", design/data.js:305-338): under a minute "now", under an hour "‹n›m ago",
/// under a day "‹n›h ago"; from then on it counts calendar days: the day before [now] "yesterday", then "‹n›d ago"
/// under a week, "‹n›w ago" under 30 days, "‹n›mo ago" under 365 days and "‹n›y ago" beyond. A time after [now] reads
/// "now". Both are compared in local time. The list of messages and the Undo Timeline show their times the same way.
String lastOpenedLabel(AppLocalizations strings, DateTime at, DateTime now) {
  final (_RelativeTime form, int n) = _relativeTime(at, now);
  return switch (form) {
    _RelativeTime.now => strings.lastOpenedNow,
    _RelativeTime.minutes => strings.lastOpenedMinutes(n),
    _RelativeTime.hours => strings.lastOpenedHours(n),
    _RelativeTime.yesterday => strings.lastOpenedYesterday,
    _RelativeTime.days => strings.lastOpenedDays(n),
    _RelativeTime.weeks => strings.lastOpenedWeeks(n),
    _RelativeTime.months => strings.lastOpenedMonths(n),
    _RelativeTime.years => strings.lastOpenedYears(n),
  };
}

/// [lastOpenedLabel] as VoiceOver speaks it: the same number with its unit in words, "‹n› minutes ago".
String spokenLastOpenedLabel(AppLocalizations strings, DateTime at, DateTime now) {
  final (_RelativeTime form, int n) = _relativeTime(at, now);
  return switch (form) {
    _RelativeTime.now => strings.lastOpenedNow,
    _RelativeTime.minutes => strings.spokenMinutesAgo(n),
    _RelativeTime.hours => strings.spokenHoursAgo(n),
    _RelativeTime.yesterday => strings.lastOpenedYesterday,
    _RelativeTime.days => strings.spokenDaysAgo(n),
    _RelativeTime.weeks => strings.spokenWeeksAgo(n),
    _RelativeTime.months => strings.spokenMonthsAgo(n),
    _RelativeTime.years => strings.spokenYearsAgo(n),
  };
}

/// [path] for display: the [home] folder at its start abbreviated to `~` (Claude's proposal; DS
/// components/content/ProjectRow.prompt.md:5 shows `~/code/work/mobile/myapp`).
String displayPath(String path, String home) {
  final String base = home.endsWith('/') && home.length > 1 ? home.substring(0, home.length - 1) : home;
  if (base.isEmpty || base == '/') {
    return path;
  }
  if (path == base) {
    return '~';
  }
  return path.startsWith('$base/') ? '~${path.substring(base.length)}' : path;
}

/// How long [at] lies before [now], by the rules of [lastOpenedLabel], with the number its form shows.
(_RelativeTime, int) _relativeTime(DateTime at, DateTime now) {
  final DateTime local = at.toLocal();
  final DateTime today = now.toLocal();
  final Duration ago = today.difference(local);
  if (ago < const Duration(minutes: 1)) {
    return (_RelativeTime.now, 0);
  }
  if (ago < const Duration(hours: 1)) {
    return (_RelativeTime.minutes, ago.inMinutes);
  }
  if (ago < const Duration(days: 1)) {
    return (_RelativeTime.hours, ago.inHours);
  }
  // The dates as UTC midnights: a daylight saving change cannot shift the count.
  final int days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(local.year, local.month, local.day)).inDays;
  // A 25-hour fall-back day holds times 24 hours apart on the same date.
  if (days < 1) {
    return (_RelativeTime.hours, ago.inHours);
  }
  if (days == 1) {
    return (_RelativeTime.yesterday, 1);
  }
  if (days < 7) {
    return (_RelativeTime.days, days);
  }
  if (days < 30) {
    return (_RelativeTime.weeks, days ~/ 7);
  }
  if (days < 365) {
    return (_RelativeTime.months, days ~/ 30);
  }
  return (_RelativeTime.years, days ~/ 365);
}
