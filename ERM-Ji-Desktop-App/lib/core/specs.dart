import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tStakeholder = 'stakeholder';
const tContact = 'contact';
const tInteraction = 'interaction';
const tAgreement = 'agreement';
const tTask = 'task';
const tEvent = 'event';
const tFeedback = 'feedback';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tStakeholder, tContact, tInteraction, tAgreement, tTask, tEvent, tFeedback, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tStakeholder, tEvent};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const stakeholderKind = ['Customer', 'Partner', 'Supplier', 'Investor', 'Authority'];
const stakeholderRisk = ['Low', 'Medium', 'High'];
const stakeholderKeyaccount = ['No', 'Yes'];
const interactionKind = ['Meeting', 'Call', 'Email', 'Note'];
const interactionStatus = ['Follow-up pending', 'Closed'];
const agreementStatus = ['Active', 'Renewal due', 'Expired', 'Terminated'];
const taskStatus = ['Open', 'In progress', 'Done'];
const eventKind = ['Invitation', 'Newsletter', 'Event'];
const eventStatus = ['Planned', 'Sent', 'Held'];
const feedbackRating = ['1', '2', '3', '4', '5'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specStakeholder = Spec(
  type: tStakeholder, title: 'Stakeholder', plural: 'Stakeholders', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('kind', 'Kind', FT.choice, opts: stakeholderKind, def: 'Customer'),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('ownerName', 'Relationship owner', FT.text),
    Fld('score', 'Relationship score (0-100)', FT.number, def: '70'),
    Fld('risk', 'Risk', FT.choice, opts: stakeholderRisk, def: 'Low'),
    Fld('keyAccount', 'Key account', FT.choice, opts: stakeholderKeyaccount, def: 'No'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), r.s('score'), r.s('risk')]),
  alert: (r) => stakeholderAlert(r),
  beforeSave: stakeholderBefore,
  children: [ChildDef(tContact, 'stakeholderId', 'Contacts'), ChildDef(tInteraction, 'stakeholderId', 'Interactions'), ChildDef(tAgreement, 'stakeholderId', 'Agreements'), ChildDef(tFeedback, 'stakeholderId', 'Feedback')],
);

final specContact = Spec(
  type: tContact, title: 'Contact', plural: 'Contacts', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('stakeholderId', 'Stakeholder', FT.ref, ref: tStakeholder, req: true),
    Fld('name', 'Name', FT.text, req: true),
    Fld('role', 'Role', FT.text),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('role'), r.s('mobile')]),
  
);

final specInteraction = Spec(
  type: tInteraction, title: 'Interaction', plural: 'Interactions', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('stakeholderId', 'Stakeholder', FT.ref, ref: tStakeholder, req: true),
    Fld('intDate', 'Int date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: interactionKind, def: 'Meeting'),
    Fld('outcome', 'Outcome', FT.text),
    Fld('nextStep', 'Next step', FT.text),
    Fld('nextDate', 'Next date', FT.date),
    Fld('status', 'Status', FT.choice, opts: interactionStatus, def: 'Follow-up pending'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('stakeholderName'), r.s('kind')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('intDate')), r.s('outcome'), fmtDate(r.s('nextDate'))]),
  statusKey: 'status',
  dateKey: 'intDate',
  descending: true,
  alert: (r) => interactionAlert(r),
  actions: [
      RecAction('Close', Icons.task_alt, (r) => r.s('status') == 'Follow-up pending', (r) => {'status': 'Closed'}, roles: {'org_admin', 'head', 'rm', 'exec'}, ),
    ],
);

final specAgreement = Spec(
  type: tAgreement, title: 'Agreement', plural: 'Agreements and commitments', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('stakeholderId', 'Stakeholder', FT.ref, ref: tStakeholder, req: true),
    Fld('title', 'Title', FT.text, req: true),
    Fld('value', 'Value', FT.money),
    Fld('startDate', 'Start date', FT.date),
    Fld('renewalDate', 'Renewal date', FT.date),
    Fld('obligations', 'Obligations', FT.multiline),
    Fld('status', 'Status', FT.choice, opts: agreementStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('title'), r.s('stakeholderName')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('value').isEmpty ? '' : money(num_(r, 'value'))), fmtDate(r.s('renewalDate')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'renewalDate',
  descending: true,
  alert: (r) => agreementAlert(r),
  actions: [
      RecAction('Renewal due', Icons.autorenew, (r) => r.s('status') == 'Active', (r) => {'status': 'Renewal due'}, roles: {'org_admin', 'head', 'rm'}, ),
      RecAction('Renewed', Icons.task_alt, (r) => r.s('status') == 'Renewal due' || r.s('status') == 'Expired', (r) => {'status': 'Active'}, roles: {'org_admin', 'head', 'rm'}, ),
      RecAction('Terminate', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Active' || r.s('status') == 'Renewal due', (r) => {'status': 'Terminated'}, roles: {'org_admin', 'head'}, confirm: 'Terminate this agreement?', ),
    ],
);

final specTask = Spec(
  type: tTask, title: 'Follow-up task', plural: 'Tasks and follow-ups', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('action', 'Action', FT.text, req: true),
    Fld('stakeholderId', 'Stakeholder', FT.ref, ref: tStakeholder),
    Fld('dueDate', 'Due date', FT.date, req: true),
    Fld('ownerName', 'Owner', FT.text),
    Fld('status', 'Status', FT.choice, opts: taskStatus, def: 'Open'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('action')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('dueDate')), r.s('ownerName'), r.s('status')]),
  statusKey: 'status',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => taskAlert(r),
  actions: [
      RecAction('Start', Icons.play_arrow_rounded, (r) => r.s('status') == 'Open', (r) => {'status': 'In progress'}, roles: {'org_admin', 'head', 'rm', 'exec'}, ),
      RecAction('Done', Icons.task_alt, (r) => r.s('status') == 'Open' || r.s('status') == 'In progress', (r) => {'status': 'Done'}, roles: {'org_admin', 'head', 'rm', 'exec'}, ),
    ],
);

final specEvent = Spec(
  type: tEvent, title: 'Event / communication', plural: 'Events and communication', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('title', 'Title', FT.text, req: true),
    Fld('evDate', 'Ev date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: eventKind, def: 'Event'),
    Fld('audience', 'Audience', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('status', 'Status', FT.choice, opts: eventStatus, def: 'Planned'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('title')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('evDate')), r.s('kind'), r.s('status')]),
  statusKey: 'status',
  dateKey: 'evDate',
  descending: true,
);

final specFeedback = Spec(
  type: tFeedback, title: 'Feedback', plural: 'Feedback', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('stakeholderId', 'Stakeholder', FT.ref, ref: tStakeholder, req: true),
    Fld('fbDate', 'Fb date', FT.date, req: true),
    Fld('rating', 'Rating', FT.choice, opts: feedbackRating, def: '4'),
    Fld('comment', 'Comment', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('stakeholderName'), r.s('rating')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('fbDate')), r.s('comment')]),
  dateKey: 'fbDate',
  descending: true,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tStakeholder: specStakeholder,
  tContact: specContact,
  tInteraction: specInteraction,
  tAgreement: specAgreement,
  tTask: specTask,
  tEvent: specEvent,
  tFeedback: specFeedback,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int stakeholderAlert(Rec r) => r.s('risk') == 'High' || (num_(r, 'score') > 0 && num_(r, 'score') < 40) ? 3 : (r.s('risk') == 'Medium' || (num_(r, 'score') > 0 && num_(r, 'score') < 60) ? 2 : 1);

Future<Map<String, dynamic>?> stakeholderBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tStakeholder)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

int interactionAlert(Rec r) {
  if ({'Closed'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('nextDate'), 3);
}

int agreementAlert(Rec r) {
  if ({'Expired', 'Terminated'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('renewalDate'), 30);
}

int taskAlert(Rec r) {
  if ({'Done'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 2);
}