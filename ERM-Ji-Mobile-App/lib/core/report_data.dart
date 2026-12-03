import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Stakeholders', 'Stakeholders by kind', 'Overdue stakeholders', 'Contacts', 'Interactions', 'Interactions by status', 'Overdue interactions', 'Agreements and commitments', 'Agreements and commitments by status', 'Overdue agreements and commitments', 'Tasks and follow-ups', 'Tasks and follow-ups by status', 'Overdue tasks and follow-ups', 'Events and communication', 'Events and communication by status', 'Feedback'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Stakeholders':
      final rows = [for (final x in await Store.sorted(tStakeholder)) if (true) [x.s('name'), x.s('kind'), x.s('mobile'), x.s('email'), x.s('ownerName'), x.s('score')]];
      return ReportTable(name, ['Name', 'Kind', 'Mobile', 'Email', 'Relationship owner', 'Relationship score (0-100)'], rows, notes: []);
    case 'Stakeholders by kind':
      final rs = [for (final x in await Store.list(tStakeholder)) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('kind').isEmpty ? '(none)' : x.s('kind'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('score')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Kind', 'Count', 'Score'], rows, notes: [r.label]);
    case 'Overdue stakeholders':
      final rows = [for (final x in await Store.sorted(tStakeholder)) if ((stakeholderAlert(x) == 3)) [x.s('name'), x.s('kind'), x.s('mobile'), x.s('email'), x.s('ownerName'), x.s('score')]];
      return ReportTable(name, ['Name', 'Kind', 'Mobile', 'Email', 'Relationship owner', 'Relationship score (0-100)'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Contacts':
      final rows = [for (final x in await Store.sorted(tContact)) if (true) [x.s('stakeholderName'), x.s('name'), x.s('role'), x.s('mobile'), x.s('email')]];
      return ReportTable(name, ['Stakeholder', 'Name', 'Role', 'Mobile', 'Email'], rows, notes: []);
    case 'Interactions':
      final rows = [for (final x in await Store.sorted(tInteraction)) if (r.has(x.s('intDate'))) [x.s('stakeholderName'), d(x, 'intDate'), x.s('kind'), x.s('outcome'), x.s('nextStep'), d(x, 'nextDate')]];
      return ReportTable(name, ['Stakeholder', 'Int date', 'Kind', 'Outcome', 'Next step', 'Next date'], rows, notes: []);
    case 'Interactions by status':
      final rs = [for (final x in await Store.list(tInteraction)) if (r.has(x.s('intDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue interactions':
      final rows = [for (final x in await Store.sorted(tInteraction)) if (r.has(x.s('intDate')) && (interactionAlert(x) == 3)) [x.s('stakeholderName'), d(x, 'intDate'), x.s('kind'), x.s('outcome'), x.s('nextStep'), d(x, 'nextDate')]];
      return ReportTable(name, ['Stakeholder', 'Int date', 'Kind', 'Outcome', 'Next step', 'Next date'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Agreements and commitments':
      final rows = [for (final x in await Store.sorted(tAgreement)) if (r.has(x.s('renewalDate'))) [x.s('stakeholderName'), x.s('title'), x.s('value'), d(x, 'startDate'), d(x, 'renewalDate'), x.s('status')]];
      return ReportTable(name, ['Stakeholder', 'Title', 'Value', 'Start date', 'Renewal date', 'Status'], rows, notes: []);
    case 'Agreements and commitments by status':
      final rs = [for (final x in await Store.list(tAgreement)) if (r.has(x.s('renewalDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue agreements and commitments':
      final rows = [for (final x in await Store.sorted(tAgreement)) if (r.has(x.s('renewalDate')) && (agreementAlert(x) == 3)) [x.s('stakeholderName'), x.s('title'), x.s('value'), d(x, 'startDate'), d(x, 'renewalDate'), x.s('status')]];
      return ReportTable(name, ['Stakeholder', 'Title', 'Value', 'Start date', 'Renewal date', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Tasks and follow-ups':
      final rows = [for (final x in await Store.sorted(tTask)) if (r.has(x.s('dueDate'))) [x.s('action'), x.s('stakeholderName'), d(x, 'dueDate'), x.s('ownerName'), x.s('status')]];
      return ReportTable(name, ['Action', 'Stakeholder', 'Due date', 'Owner', 'Status'], rows, notes: []);
    case 'Tasks and follow-ups by status':
      final rs = [for (final x in await Store.list(tTask)) if (r.has(x.s('dueDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue tasks and follow-ups':
      final rows = [for (final x in await Store.sorted(tTask)) if (r.has(x.s('dueDate')) && (taskAlert(x) == 3)) [x.s('action'), x.s('stakeholderName'), d(x, 'dueDate'), x.s('ownerName'), x.s('status')]];
      return ReportTable(name, ['Action', 'Stakeholder', 'Due date', 'Owner', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Events and communication':
      final rows = [for (final x in await Store.sorted(tEvent)) if (r.has(x.s('evDate'))) [x.s('title'), d(x, 'evDate'), x.s('kind'), x.s('audience'), x.s('note'), x.s('status')]];
      return ReportTable(name, ['Title', 'Ev date', 'Kind', 'Audience', 'Note', 'Status'], rows, notes: []);
    case 'Events and communication by status':
      final rs = [for (final x in await Store.list(tEvent)) if (r.has(x.s('evDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Feedback':
      final rows = [for (final x in await Store.sorted(tFeedback)) if (r.has(x.s('fbDate'))) [x.s('stakeholderName'), d(x, 'fbDate'), x.s('rating'), x.s('comment')]];
      return ReportTable(name, ['Stakeholder', 'Fb date', 'Rating', 'Comment'], rows, notes: []);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
