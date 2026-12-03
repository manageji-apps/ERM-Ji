import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Stakeholders', const Color(0xFF2F6AE0), () => Perms.canRead(tStakeholder), () => EntityListScreen(spec: specStakeholder)),
      Module(Icons.receipt_long_rounded, 'Contacts', const Color(0xFF2EA66B), () => Perms.canRead(tContact), () => EntityListScreen(spec: specContact)),
      Module(Icons.inventory_2_rounded, 'Interactions', const Color(0xFFF08A24), () => Perms.canRead(tInteraction), () => EntityListScreen(spec: specInteraction, prefill: {'intDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Agreements and commitments', const Color(0xFF8B6CF0), () => Perms.canRead(tAgreement), () => EntityListScreen(spec: specAgreement)),
      Module(Icons.assignment_rounded, 'Tasks and follow-ups', const Color(0xFFE5484D), () => Perms.canRead(tTask), () => EntityListScreen(spec: specTask, prefill: {'dueDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Events and communication', const Color(0xFF0EA5C6), () => Perms.canRead(tEvent), () => EntityListScreen(spec: specEvent, prefill: {'evDate': dateStr(today())})),
      Module(Icons.build_rounded, 'Feedback', const Color(0xFFF0668F), () => Perms.canRead(tFeedback), () => EntityListScreen(spec: specFeedback, prefill: {'fbDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tStakeholder)) (Icons.people_alt_rounded, 'Add stakeholder', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specStakeholder)),
      if (Perms.canWrite(tContact)) (Icons.receipt_long_rounded, 'Add contact', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specContact)),
      if (Perms.canWrite(tInteraction)) (Icons.inventory_2_rounded, 'Add interaction', const Color(0xFFF08A24), () => EntityEditScreen(spec: specInteraction, prefill: {'intDate': dateStr(today())})),
      if (Perms.canWrite(tAgreement)) (Icons.event_note_rounded, 'Add agreement', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specAgreement)),
      if (Perms.canWrite(tTask)) (Icons.assignment_rounded, 'Add follow-up task', const Color(0xFFE5484D), () => EntityEditScreen(spec: specTask, prefill: {'dueDate': dateStr(today())})),
      if (Perms.canWrite(tEvent)) (Icons.payments_rounded, 'Add event / communication', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specEvent, prefill: {'evDate': dateStr(today())})),
      if (Perms.canWrite(tFeedback)) (Icons.build_rounded, 'Add feedback', const Color(0xFFF0668F), () => EntityEditScreen(spec: specFeedback, prefill: {'fbDate': dateStr(today())})),

    ];
