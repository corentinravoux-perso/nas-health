import 'package:flutter/material.dart';

import '../controller.dart';
import '../look/look.dart';
import '../nas_client.dart';
import 'parts.dart';
import 'setup_page.dart';

class SettingsPage extends StatelessWidget {
  final NasController nas;
  const SettingsPage(this.nas, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings'), titleSpacing: 0),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, LookSpace.s, 22, LookSpace.xxl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Settings(nas, onDone: () => Navigator.pop(context)),
              ),
            ),
          ),
        ),
      );
}

/// The same on a phone, on its page, and on a computer, beside the menu.
class Settings extends StatefulWidget {
  final NasController nas;

  /// Saved or forgotten: back to the state of the NAS.
  final VoidCallback onDone;
  const Settings(this.nas, {super.key, required this.onDone});

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late final _address = TextEditingController(text: widget.nas.setup?.address);
  late final _away = TextEditingController(text: widget.nas.setup?.away);
  late final _key = publicLine(widget.nas.setup!.key);
  late final _hostKey = widget.nas.setup?.hostKey ?? '';
  String? _error, _awayError;

  @override
  void dispose() {
    _address.dispose();
    _away.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final address = NasAddress.tryParse(_address.text);
    final away = NasAddress.tryParse(_away.text);
    if (address == null || (away == null && _away.text.trim().isNotEmpty)) {
      return setState(() {
        _error = address == null ? addressHelp : null;
        _awayError = away == null && _away.text.trim().isNotEmpty ? addressHelp : null;
      });
    }
    try {
      final done = widget.nas.changeAddresses(address, away);
      widget.onDone();
      await done;
    } catch (_) {
      if (mounted) setState(() => _error = storageLocked);
    }
  }

  Future<void> _forget() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget this NAS?'),
        content: const SizedBox(
            width: 380,
            child: Text('The key of this device is deleted. To use the app again, you will add a new key on the NAS.')),
        actions: [
          ElevatedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Forget', style: TextStyle(color: context.look.bad))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    widget.onDone();
    await widget.nas.forget();
  }

  @override
  Widget build(BuildContext context) {
    final words = context.words, muted = words.bodyMedium!.copyWith(color: context.look.muted);
    Widget field(TextEditingController c, String label, String? error) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: LookSpace.xs,
          children: [
            Text(label, style: words.bodySmall),
            Semantics(
              label: label,
              child: TextField(
                controller: c,
                autocorrect: false,
                keyboardType: TextInputType.url,
                style: words.bodyMedium,
                decoration: InputDecoration(errorText: error, errorMaxLines: 4),
                onChanged: (_) => setState(() => _error = _awayError = null),
                onSubmitted: (_) => _save(),
              ),
            ),
          ],
        );
    final saved = widget.nas.setup;
    final same = _address.text.trim() == saved?.address && _away.text.trim() == (saved?.away ?? '');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: LookSize.pageTop, children: [
      Section(
        'Addresses of the NAS',
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.m, children: [
          field(_address, 'At home', _error),
          field(_away, 'Away from home, if it has one', _awayError),
          Text(
              'The one Tailscale gives it, for example. From there, the app shows its state and switches it off, but '
              'cannot wake it up.',
              style: muted),
          FilledButton(onPressed: same ? null : _save, child: const Text('Save')),
        ]),
      ),
      Section('Fingerprint of the NAS', Code(_hostKey)),
      Section('Key of this device', KeyBox(_key)),
      Section(
        'Start again',
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.m, children: [
          Text('Forgetting this NAS deletes the key of this device.', style: muted),
          ElevatedButton(
              onPressed: _forget, child: Text('Forget this NAS', style: TextStyle(color: context.look.bad))),
        ]),
      ),
    ]);
  }
}
