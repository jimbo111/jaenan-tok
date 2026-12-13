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
/// (or its absence) instead of waiting for GPS again.
Future<void> showEmergencyToolsSheet(
  BuildContext context, {
  String? status,
  Color? statusColor,
  Position? position,
  bool locationResolved = false,
}) {
  return showJaenanBottomSheet<void>(
    context: context,
    builder: (_) => EmergencyToolsSheet(
      status: status,
      statusColor: statusColor,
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
    this.position,
    this.locationResolved = false,
  });

  final String? status;
  final Color? statusColor;
  final Position? position;
  final bool locationResolved;

  @override
  State<EmergencyToolsSheet> createState() => _EmergencyToolsSheetState();
}

class _EmergencyToolsSheetState extends State<EmergencyToolsSheet> {
  bool _openingSms = false;
  bool _smsFailed = false;

  Future<void> _textEmergencyServices() async {
    if (_openingSms) return;
    setState(() {
      _openingSms = true;
      _smsFailed = false;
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final status = widget.status;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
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
                color: status == null ? null : widget.statusColor,
              ),
            ),
          ),
        ),
        ListTile(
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
          Padding(
            padding: const EdgeInsets.fromLTRB(
              JSpacing.lg,
              0,
              JSpacing.lg,
              JSpacing.sm,
            ),
            // Shown inside the sheet: a snackbar would sit behind it.
            child: Semantics(
              liveRegion: true,
              child: Text(
                l.text119Failed,
                style: JTextStyle.bodyMedium.copyWith(color: colors.error),
              ),
            ),
          ),
        ListTile(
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
