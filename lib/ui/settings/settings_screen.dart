import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_exception.dart';
import '../../core/ui_format.dart';
import '../../l10n/app_localizations.dart';
import '../../reminders/order_reminder_service.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../widgets/app_card.dart';
import '../widgets/brand.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import 'updates_section.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _reminderBusy = false;

  Future<void> _setLanguage(String setting) async {
    final state = context.read<AppState>();
    if (state.languageSetting == setting) return;
    try {
      await state.setLanguage(setting);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Future<void> _setRemindersEnabled(bool enabled) async {
    if (_reminderBusy) return;
    final l10n = context.l10n;
    final state = context.read<AppState>();
    setState(() => _reminderBusy = true);
    try {
      final ok = await state.setOrderRemindersEnabled(enabled);
      if (!mounted) return;
      if (!ok) {
        showAppSnack(
          context,
          l10n.tr('settings.reminders_denied'),
          isError: true,
        );
      } else {
        showAppSnack(
          context,
          l10n.tr(
            enabled
                ? 'settings.reminders_enabled_snack'
                : 'settings.reminders_disabled_snack',
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  Future<void> _pickReminderTime(ReminderKind kind) async {
    if (_reminderBusy) return;
    final l10n = context.l10n;
    final state = context.read<AppState>();
    final minutes = kind == ReminderKind.dayBefore
        ? state.reminderDayBeforeMinutes
        : state.reminderDueDayMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: l10n.tr(
        kind == ReminderKind.dayBefore
            ? 'settings.reminders_day_before'
            : 'settings.reminders_due_day',
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _reminderBusy = true);
    try {
      await state.setReminderTime(
        kind: kind,
        minutesFromMidnight: picked.hour * 60 + picked.minute,
      );
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  Future<void> _createBackup() async {
    if (_busy) return;
    final l10n = context.l10n;
    final state = context.read<AppState>();
    setState(() => _busy = true);
    try {
      await state.createBackup();
      if (!mounted) return;
      showAppSnack(context, l10n.tr('settings.backup_ready'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    final l10n = context.l10n;
    final state = context.read<AppState>();
    final locale = context.intlLocale;
    setState(() => _busy = true);
    try {
      final document = await state.device.pickBackupFile();
      if (document == null || !mounted) return;
      final String raw;
      try {
        raw = utf8.decode(document.bytes);
      } catch (_) {
        showAppSnack(
          context,
          l10n.tr('settings.restore_invalid'),
          isError: true,
        );
        return;
      }
      final preview = state.inspectBackup(raw);
      if (!mounted) return;
      final confirmed = await showConfirmDialog(
        context,
        title: l10n.tr('settings.restore_confirm_title'),
        message: l10n.tr('settings.restore_confirm_body', {
          'date': formatDateTime(preview.exportedAt.toLocal(), locale),
          'items': l10n.trn('count.items', preview.itemCount),
          'recipes': l10n.trn('count.recipes', preview.recipeCount),
          'orders': l10n.trn('count.orders', preview.orderCount),
          'deliveries': l10n.trn('count.deliveries', preview.fulfillmentCount),
        }),
        confirmLabel: l10n.tr('settings.restore_confirm_ok'),
        cancelLabel: l10n.tr('common.cancel'),
        destructive: true,
      );
      if (!confirmed || !mounted) return;
      await state.restoreBackup(raw);
      if (!mounted) return;
      showAppSnack(context, context.l10n.tr('settings.restore_success'));
    } on AppException catch (error) {
      if (!mounted) return;
      if (error.code == 'invalid_backup') {
        showAppSnack(
          context,
          l10n.tr('settings.restore_invalid'),
          isError: true,
        );
      } else {
        showErrorSnack(context, error);
      }
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export(
    Future<void> Function(AppLocalizations l10n) action,
  ) async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await action(l10n);
      if (!mounted) return;
      showAppSnack(context, context.l10n.tr('settings.export_ready'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<AppState>();
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final lastBackup = state.lastBackupAt;

    return Scaffold(
      appBar: brandAppBar(context, l10n.tr('nav.settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand / About card
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const BrandLogo(size: 82),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.tr('app_name'),
                                  style: theme.textTheme.headlineSmall!
                                      .copyWith(fontSize: 25),
                                ),
                                const SizedBox(height: 1),
                                DottedText(l10n.tr('app_tagline')),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.tr('settings.version', {
                                    'version': state.appVersion,
                                    'build': state.appBuildNumber,
                                  }),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.tr('settings.about_body'),
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 13.2,
                          height: 1.45,
                          color: AppColors.cocoaSoft,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 16,
                            color: AppColors.sageDark,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l10n.tr('settings.local_only'),
                              style: theme.textTheme.bodySmall!.copyWith(
                                color: AppColors.sageDark,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Android in-app updates
                const UpdatesSection(),

                // Language
                SectionHeader(
                  l10n.tr('settings.language'),
                  padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                ),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _LanguageRow(
                        label: l10n.tr('settings.language_system'),
                        icon: Icons.phone_iphone_rounded,
                        selected: state.languageSetting == 'system',
                        enabled: !_busy,
                        onTap: () => _setLanguage('system'),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _LanguageRow(
                        label: l10n.tr('settings.language_en'),
                        icon: Icons.translate_rounded,
                        selected: state.languageSetting == 'en',
                        enabled: !_busy,
                        onTap: () => _setLanguage('en'),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _LanguageRow(
                        label: l10n.tr('settings.language_pt'),
                        icon: Icons.translate_rounded,
                        selected: state.languageSetting == 'pt_PT',
                        enabled: !_busy,
                        onTap: () => _setLanguage('pt_PT'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(
                    l10n.tr('settings.language_note'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),

                // Order reminders
                SectionHeader(
                  l10n.tr('settings.reminders_section'),
                  padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                ),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: state.remindersEnabled,
                        onChanged: _reminderBusy ? null : _setRemindersEnabled,
                        contentPadding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                        secondary: const Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.cocoa,
                        ),
                        title: Text(
                          l10n.tr('settings.reminders_switch'),
                          style: theme.textTheme.titleSmall,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            l10n.tr('settings.reminders_body'),
                            style: theme.textTheme.bodySmall!.copyWith(
                              height: 1.4,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _ReminderTimeRow(
                        label: l10n.tr('settings.reminders_day_before'),
                        time: _formatMinutes(state.reminderDayBeforeMinutes),
                        enabled: !_reminderBusy,
                        onTap: () => _pickReminderTime(ReminderKind.dayBefore),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _ReminderTimeRow(
                        label: l10n.tr('settings.reminders_due_day'),
                        time: _formatMinutes(state.reminderDueDayMinutes),
                        enabled: !_reminderBusy,
                        onTap: () => _pickReminderTime(ReminderKind.dueDay),
                      ),
                    ],
                  ),
                ),

                // Backup
                SectionHeader(
                  l10n.tr('settings.backup_section'),
                  padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                ),
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppColors.creamDeep,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.backup_outlined,
                              size: 22,
                              color: AppColors.cocoa,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.tr('settings.backup_title'),
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.tr('settings.backup_body'),
                                  style: theme.textTheme.bodySmall!.copyWith(
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              lastBackup == null
                                  ? l10n.tr('settings.never_backed_up')
                                  : l10n.tr('settings.last_backup', {
                                      'date': formatDateTime(
                                        lastBackup,
                                        locale,
                                      ),
                                    }),
                              style: theme.textTheme.bodySmall!.copyWith(
                                fontSize: 12.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _createBackup,
                        icon: const Icon(Icons.save_alt_rounded, size: 19),
                        label: Text(l10n.tr('settings.create_backup')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _restoreBackup,
                        icon: const Icon(
                          Icons.settings_backup_restore_rounded,
                          size: 19,
                        ),
                        label: Text(l10n.tr('settings.restore_backup')),
                      ),
                    ],
                  ),
                ),

                // CSV exports
                SectionHeader(
                  l10n.tr('settings.export_section'),
                  padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Text(
                    l10n.tr('settings.export_hint'),
                    style: theme.textTheme.bodySmall!.copyWith(height: 1.45),
                  ),
                ),
                AppCard(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _ExportRow(
                        icon: Icons.receipt_long_outlined,
                        title: l10n.tr('settings.export_orders'),
                        description: l10n.tr('settings.export_orders_desc'),
                        enabled: !_busy,
                        onTap: () => _export((l) => state.exportOrdersCsv(l)),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _ExportRow(
                        icon: Icons.inventory_2_outlined,
                        title: l10n.tr('settings.export_inventory'),
                        description: l10n.tr('settings.export_inventory_desc'),
                        enabled: !_busy,
                        onTap: () =>
                            _export((l) => state.exportInventoryCsv(l)),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _ExportRow(
                        icon: Icons.insights_outlined,
                        title: l10n.tr('settings.export_monthly'),
                        description: l10n.tr('settings.export_monthly_desc'),
                        enabled: !_busy,
                        onTap: () => _export((l) => state.exportMonthlyCsv(l)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderTimeRow extends StatelessWidget {
  const _ReminderTimeRow({
    required this.label,
    required this.time,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String time;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 20,
                color: AppColors.muted,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: AppColors.cocoa,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.creamDeep,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  time,
                  style: theme.textTheme.titleSmall!.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: AppColors.cocoa,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.sageDark : AppColors.muted,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge!.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: AppColors.cocoa,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: selected ? AppColors.sageDark : AppColors.mutedLight,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportRow extends StatelessWidget {
  const _ExportRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.creamDeep,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 20, color: AppColors.cocoa),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall!.copyWith(
                        height: 1.4,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Icon(
                  Icons.file_download_outlined,
                  size: 21,
                  color: AppColors.cocoa,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
