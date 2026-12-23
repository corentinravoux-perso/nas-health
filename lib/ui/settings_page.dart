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

  static const _locked = 'The key storage of this device is locked. Unlock it and try again.';

  Future<void> _save() async {
    final address = NasAddress.tryParse(_address.text);
    if (address == null) return setState(() => _error = addressHelp);
    try {
      final done = widget.nas.changeAddress(address);
      Navigator.pop(context);
      await done;
    } catch (_) {
      if (mounted) setState(() => _error = _locked);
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
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Forget')),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
              Text('Address of the NAS', style: text.titleMedium),
              const SizedBox(height: 10),
              TextField(
                controller: _address,
                autocorrect: false,
                keyboardType: TextInputType.url,
                style: text.bodyLarge!.copyWith(fontFeatures: tabular),
                decoration: InputDecoration(errorText: _error),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 10),
              FilledButton(onPressed: _save, child: const Text('Save the address')),
              const SizedBox(height: 32),
              Text('Key of this device', style: text.titleMedium),
              const SizedBox(height: 10),
              KeyBox(_key),
              const SizedBox(height: 32),
              Text('Fingerprint of the NAS', style: text.titleMedium),
              const SizedBox(height: 6),
              SelectableText(_hostKey, style: mono(context.palette)),
              const SizedBox(height: 32),
              OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: context.palette.bad, side: BorderSide(color: context.palette.bad)),
                  onPressed: _forget,
                  child: const Text('Forget this NAS')),
            ]),
          ),
        ),
      ),
    );
  }
}
