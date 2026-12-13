import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/location/location_service.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../../widgets/jaenan_bottom_sheet.dart';
import 'emergency_sms.dart';
import 'external_launcher.dart';
import 'find_me_screen.dart';

/// Shows the tools that work without any mesh peer.
///
/// After an SOS, pass its outcome as [status] and the fix it used as
/// [position] with [locationResolved] true, so the SMS reuses that fix
/// (or its absence) instead of waiting for GPS again. [sosFailed] turns
/// "Text 119" into the primary action: it is the one thing that still works.
Future<void> showEmergencyToolsSheet(
  BuildContext context, {
  String? status,
  Color? statusColor,
  bool sosFailed = false,
  Position? position,
  bool locationResolved = false,
}) {
  return showJaenanBottomSheet<void>(
    context: context,
    builder: (_) => EmergencyToolsSheet(
      status: status,
      statusColor: statusColor,
      sosFailed: sosFailed,
      position: position,
      locationResolved: locationResolved,
    ),
  );
}

class EmergencyToolsSheet extends StatefulWidget {
  const EmergencyToolsSheet({
    super.key,
    this.status,
    this.statusColor,
    this.sosFailed = false,
    this.position,
    this.locationResolved = false,
  });

  final String? status;
  final Color? statusColor;
  final bool sosFailed;
  final Position? position;
  final bool locationResolved;

  @override
  State<EmergencyToolsSheet> createState() => _EmergencyToolsSheetState();
}

class _EmergencyToolsSheetState extends State<EmergencyToolsSheet> {
  bool _openingSms = false;
  bool _smsFailed = false;
  bool _callFailed = false;

  Future<void> _textEmergencyServices() async {
    if (_openingSms) return;
    setState(() {
      _openingSms = true;
      _smsFailed = false;
      _callFailed = false;
    });
    final position = widget.position ??
        (widget.locationResolved
            ? null
            : await LocationService.instance.getCurrentPosition());
    final opened =
        await openExternalUrl(emergencySmsUri(emergencySmsBody(position)));
    if (!mounted) return;
    setState(() {
      _openingSms = false;
      _smsFailed = !opened;
    });
  }

  Future<void> _callEmergencyServices() async {
    final opened = await openExternalUrl(emergencyCallUri());
    if (mounted) setState(() => _callFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = widget.status;
    final statusColor = widget.statusColor;
    final sheetColor =
        theme.bottomSheetTheme.backgroundColor ?? colors.surfaceContainerLow;
    const gutter = EdgeInsets.symmetric(horizontal: JSpacing.lg);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            JSpacing.lg,
            JSpacing.xs,
            JSpacing.lg,
            JSpacing.sm,
          ),
          child: Semantics(
            header: true,
            child: Text(
              status ?? l.emergencyToolsTitle,
              style: JTextStyle.titleMedium.copyWith(
                // Brand red alone misses 4.5:1 on the sheet surface.
                color: status == null || statusColor == null
                    ? null
                    : JColors.legibleOn(statusColor, sheetColor),
              ),
            ),
          ),
        ),
        if (widget.sosFailed) ...[
          Padding(
            padding: gutter,
            child: FilledButton.icon(
              // Stays enabled while opening so it does not turn grey; the
              // handler ignores repeat taps.
              onPressed: _textEmergencyServices,
              style: FilledButton.styleFrom(
                backgroundColor: JColors.emergency,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
                textStyle: JTextStyle.bodyLargeSemibold,
              ),
              icon: _openingSms
                  ? const SizedBox(
                      width: JIconSize.md,
                      height: JIconSize.md,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sms_outlined),
              label: Text(l.text119Action),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              JSpacing.lg,
              JSpacing.sm,
              JSpacing.lg,
              JSpacing.sm,
            ),
            child: Text(
              l.text119Description,
              style: JTextStyle.bodyMedium.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ] else
          ListTile(
            titleAlignment: ListTileTitleAlignment.top,
            leading: const Icon(Icons.sms_outlined, color: JColors.emergency),
            title: Text(l.text119Action, style: JTextStyle.bodyLargeSemibold),
            subtitle: Text(l.text119Description),
            trailing: _openingSms
                ? const SizedBox(
                    width: JIconSize.md,
                    height: JIconSize.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _openingSms ? null : _textEmergencyServices,
          ),
        if (_smsFailed)
          // Shown inside the sheet: a snackbar would sit behind it.
          Padding(
            padding: gutter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _callFailed ? l.call119Failed : l.text119Failed,
                    style: JTextStyle.bodyMedium.copyWith(color: colors.error),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _callEmergencyServices,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(color: colors.error),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.call_outlined, size: JIconSize.md),
                  label: Text(l.call119Action),
                ),
              ],
            ),
          ),
        ListTile(
          titleAlignment: ListTileTitleAlignment.top,
          leading: const Icon(
            Icons.campaign_outlined,
            color: JColors.emergency,
          ),
          title: Text(l.findMeAction, style: JTextStyle.bodyLargeSemibold),
          subtitle: Text(l.findMeDescription),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            // Replace the sheet with the full-screen signal.
            final navigator = Navigator.of(context);
            navigator.pop();
            navigator.push(FindMeScreen.route());
          },
        ),
      ],
    );
  }
}
