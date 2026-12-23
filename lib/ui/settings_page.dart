import 'package:flutter/material.dart';

import '../controller.dart';
import '../nas_client.dart';
import 'setup_page.dart';
import 'theme.dart';

class SettingsPage extends StatefulWidget {
  final NasController nas;
  const SettingsPage(this.nas, {super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _address = TextEditingController(text: widget.nas.setup?.address);
  late final _key = publicLine(widget.nas.setup!.key);
  late final _hostKey = widget.nas.setup?.hostKey ?? '';
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final address = NasAddress.tryParse(_address.text);
    if (address == null) return setState(() => _error = addressHelp);
    try {
      final done = widget.nas.changeAddress(address);
      Navigator.pop(context);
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
        content: const Text('The key of this device is deleted. To use the app again, you will add a new key on the NAS.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
              style: dangerButton, onPressed: () => Navigator.pop(context, true), child: const Text('Forget')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    Navigator.pop(context);
    await widget.nas.forget();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget heading(String title) =>
        Padding(padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.m), child: Text(title, style: text.titleMedium));
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), titleSpacing: 4),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, Gap.l, 20, Gap.xxl), children: [
              Text('Address of the NAS', style: text.titleMedium),
              const SizedBox(height: Gap.m),
              TextField(
                controller: _address,
                autocorrect: false,
                keyboardType: TextInputType.url,
                style: text.bodyLarge!.copyWith(fontFeatures: tabular),
                decoration: InputDecoration(errorText: _error),
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: Gap.s),
              FilledButton(
                  onPressed: _address.text.trim() == widget.nas.setup?.address ? null : _save,
                  child: const Text('Save the address')),
              heading('Fingerprint of the NAS'),
              Panel(child: SelectableText(_hostKey, style: mono)),
              heading('Key of this device'),
              KeyBox(_key),
              heading('Start again'),
              Text('Forgetting this NAS deletes the key of this device.', style: text.bodyMedium),
              const SizedBox(height: Gap.m),
              OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Palette.bad),
                  onPressed: _forget,
                  child: const Text('Forget this NAS')),
            ]),
          ),
        ),
      ),
    );
  }
}
