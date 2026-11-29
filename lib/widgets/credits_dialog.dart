import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/sound_library.dart';

/// One credited work: a sound bank or a library GrooveForge is built on.
class _Credit {
  /// Its name. Not localized: a product name.
  final String name;

  /// What it does in GrooveForge.
  final String Function(AppLocalizations loc) role;

  /// Who made it.
  final String author;

  /// Its licence, as it is usually written.
  final String license;

  /// Where it comes from.
  final String url;

  /// Whether GrooveForge ships or offers it as published.
  final bool modified;

  const _Credit({
    required this.name,
    required this.role,
    required this.author,
    required this.license,
    required this.url,
    this.modified = false,
  });
}

/// Every credit, sounds first. The downloadable packs come from
/// [kSoundLibrary], so a new pack is credited as soon as it is offered.
List<_Credit> _credits() => [
      _Credit(
        name: 'TimGM6mb',
        role: (loc) => loc.creditsRoleDefaultSoundfont,
        author: 'Tim Brechbill',
        license: 'GPL-2.0',
        url: 'https://musescore.org/',
      ),
      for (final item in kSoundLibrary)
        _Credit(
          name: item.title,
          role: (loc) => loc.creditsRoleDownloadable,
          author: item.author,
          license: item.licenseName,
          url: item.sourceUrl,
        ),
      _Credit(
        name: 'FluidSynth',
        role: (loc) => loc.creditsRoleFluidSynth,
        author: 'FluidSynth developers',
        license: 'LGPL-2.1+',
        url: 'https://www.fluidsynth.org/',
      ),
      _Credit(
        name: 'VST3 SDK',
        role: (loc) => loc.creditsRoleVst3,
        author: 'Steinberg',
        license: 'MIT',
        url: 'https://github.com/steinbergmedia/vst3sdk',
      ),
      _Credit(
        name: 'flutter_midi_pro',
        role: (loc) => loc.creditsRoleMidiPro,
        author: 'Melih Hakan Pektas',
        license: 'MIT',
        url: 'https://pub.dev/packages/flutter_midi_pro',
        modified: true,
      ),
      _Credit(
        name: 'flutter_vst3',
        role: (loc) => loc.creditsRoleFlutterVst3,
        author: 'Melbourne Developer',
        license: 'BSD-3-Clause',
        url: 'https://github.com/MelbourneDeveloper/flutter_vst3',
        modified: true,
      ),
    ];

/// Shows who made the sounds and libraries GrooveForge uses, with their
/// licences and a link to each source, and a button to the full licence
/// texts of every package in the app.
void showCreditsDialog(BuildContext context) {
  final loc = AppLocalizations.of(context)!;
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(loc.creditsTitle),
      content: SizedBox(
        width: 480,
        child: ListView(
          shrinkWrap: true,
          children: [for (final c in _credits()) _CreditTile(credit: c)],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => showLicensePage(context: context),
          child: Text(loc.creditsAllLicenses),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    ),
  );
}

/// One credit: name and role, then author, licence and whether it was
/// modified; tapping opens its source.
class _CreditTile extends StatelessWidget {
  final _Credit credit;
  const _CreditTile({required this.credit});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final change = credit.modified ? loc.creditsModified : loc.creditsUnmodified;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${credit.name} · ${credit.role(loc)}'),
      subtitle: Text('${credit.author} · ${credit.license} · $change'),
      trailing: const Icon(Icons.open_in_new, size: 18),
      onTap: () => launchUrl(Uri.parse(credit.url),
          mode: LaunchMode.externalApplication),
    );
  }
}
