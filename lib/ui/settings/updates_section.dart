import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/ui_format.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../updates/update_service.dart';
import '../helpers.dart';
import '../widgets/app_card.dart';

/// Android-only Settings section for checking, downloading and installing
/// newer GitHub Releases of Sweet Whisk.
class UpdatesSection extends StatefulWidget {
  const UpdatesSection({super.key});

  @override
  State<UpdatesSection> createState() => _UpdatesSectionState();
}

class _UpdatesSectionState extends State<UpdatesSection>
    with WidgetsBindingObserver {
  static const _permissionInk = Color(0xFF6F470B);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AppState>().refreshInstallPermission();
    }
  }

  Future<void> _setAutoCheck(bool value) async {
    final state = context.read<AppState>();
    try {
      await state.setAutoCheckUpdates(value);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.device.supportsInAppUpdates) return const SizedBox.shrink();
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final phase = state.updatePhase;
    final update = state.availableUpdate;
    final checking = phase == UpdatePhase.checking || state.updateCheckInFlight;
    final downloading = phase == UpdatePhase.downloading;
    final lastChecked = state.lastUpdateCheckAt;
    final canCheck =
        !checking &&
        !downloading &&
        phase != UpdatePhase.readyToInstall &&
        phase != UpdatePhase.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          l10n.tr('updates.section_title'),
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
                      Icons.system_update_alt_rounded,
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
                          l10n.tr('updates.installed', {
                            'version': state.appVersion,
                            'build': state.appBuildNumber,
                          }),
                          style: theme.textTheme.titleSmall!.copyWith(
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lastChecked == null
                              ? l10n.tr('updates.never_checked')
                              : l10n.tr('updates.last_checked', {
                                  'date': formatDateTime(lastChecked, locale),
                                }),
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                l10n.tr('updates.description'),
                style: theme.textTheme.bodySmall!.copyWith(height: 1.45),
              ),
              if (update != null) ...[
                const SizedBox(height: 12),
                _UpdateBox(update: update, state: state),
              ] else ...[
                if (checking) ...[
                  const SizedBox(height: 12),
                  _CheckingRow(text: l10n.tr('updates.checking')),
                ] else if (phase == UpdatePhase.upToDate) ...[
                  const SizedBox(height: 12),
                  _UpToDateRow(text: l10n.tr('updates.up_to_date')),
                ] else if (phase == UpdatePhase.error) ...[
                  const SizedBox(height: 12),
                  InlineError(
                    localizedError(
                      l10n,
                      state.updateError ?? StateError('update'),
                    ),
                    margin: EdgeInsets.zero,
                  ),
                ],
              ],
              if (phase == UpdatePhase.error && update == null) ...[
                const SizedBox(height: 10),
                _FullWidthFilledButton(
                  key: const ValueKey('updates-retry-button'),
                  icon: Icons.refresh_rounded,
                  label: l10n.tr('updates.try_again'),
                  onPressed: state.retryUpdate,
                ),
              ],
              if (canCheck) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('updates-check-button'),
                    onPressed: () => state.checkForUpdate(),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                    label: Text(l10n.tr('updates.check')),
                  ),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr('updates.auto_check'),
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          l10n.tr('updates.auto_check_hint'),
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    key: const ValueKey('updates-auto-switch'),
                    value: state.autoCheckUpdates,
                    onChanged: _setAutoCheck,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UpdateBox extends StatelessWidget {
  const _UpdateBox({required this.update, required this.state});

  final AppUpdate update;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final phase = state.updatePhase;
    final notes = update.notes.trim();
    final size = update.apkSizeBytes;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('updates.available_title'),
                      style: theme.textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr('updates.version_available', {
                        'version': update.versionName,
                      }),
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: AppColors.sageDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (size != null && size > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 2),
                  child: Text(
                    l10n.tr('updates.download_size', {
                      'size': formatMegabytes(size, locale),
                    }),
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                  ),
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Eyebrow(l10n.tr('updates.release_notes'), color: AppColors.muted),
            const SizedBox(height: 4),
            Text(
              notes,
              style: theme.textTheme.bodySmall!.copyWith(
                color: AppColors.cocoaSoft,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 12),
          ..._buildActions(context, phase, l10n, locale, theme),
        ],
      ),
    );
  }

  List<Widget> _buildActions(
    BuildContext context,
    UpdatePhase phase,
    AppLocalizations l10n,
    String locale,
    ThemeData theme,
  ) {
    switch (phase) {
      case UpdatePhase.checking:
        return [_CheckingRow(text: l10n.tr('updates.checking'))];
      case UpdatePhase.available:
        return [
          _FullWidthFilledButton(
            key: const ValueKey('updates-download-button'),
            icon: Icons.download_rounded,
            label: l10n.tr('updates.download_and_install'),
            onPressed: state.downloadAndInstallUpdate,
          ),
        ];
      case UpdatePhase.downloading:
        final total = state.downloadTotalBytes;
        final receivedText = formatMegabytes(state.downloadedBytes, locale);
        final text = total != null && total > 0
            ? l10n.tr('updates.downloading', {
                'received': receivedText,
                'total': formatMegabytes(total, locale),
              })
            : l10n.tr('updates.downloading_received', {
                'received': receivedText,
              });
        return [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: state.updateDownloadProgress,
              minHeight: 6,
              backgroundColor: AppColors.creamDeep,
              color: AppColors.sage,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            text,
            style: theme.textTheme.bodySmall!.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.cocoaSoft,
            ),
          ),
        ];
      case UpdatePhase.readyToInstall:
        return [
          Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                size: 18,
                color: AppColors.sageDark,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.tr('updates.downloaded_verified'),
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: AppColors.sageDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (state.needsInstallPermission) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.honeyLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: _UpdatesSectionState._permissionInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('updates.permission_needed'),
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: _UpdatesSectionState._permissionInk,
                        fontSize: 12.8,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (state.installerOpened) ...[
            const SizedBox(height: 8),
            Text(
              l10n.tr('updates.installer_opened'),
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 12.8,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 10),
          _FullWidthFilledButton(
            key: const ValueKey('updates-install-button'),
            icon: state.needsInstallPermission
                ? Icons.lock_open_rounded
                : Icons.system_update_alt_rounded,
            label: l10n.tr(
              state.needsInstallPermission
                  ? 'updates.allow_installs'
                  : 'updates.install',
            ),
            onPressed: state.installUpdate,
          ),
        ];
      case UpdatePhase.error:
        return [
          InlineError(
            localizedError(l10n, state.updateError ?? StateError('update')),
            margin: EdgeInsets.zero,
          ),
          const SizedBox(height: 10),
          _FullWidthFilledButton(
            key: const ValueKey('updates-retry-button'),
            icon: Icons.refresh_rounded,
            label: l10n.tr('updates.try_again'),
            onPressed: state.retryUpdate,
          ),
        ];
      case UpdatePhase.idle:
      case UpdatePhase.upToDate:
        return const [];
    }
  }
}

class _FullWidthFilledButton extends StatelessWidget {
  const _FullWidthFilledButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

class _CheckingRow extends StatelessWidget {
  const _CheckingRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppColors.cocoaSoft,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _UpToDateRow extends StatelessWidget {
  const _UpToDateRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 18,
          color: AppColors.sageDark,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: AppColors.sageDark,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
