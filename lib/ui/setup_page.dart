import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../nas_client.dart';
import 'theme.dart';

/// First start: show the key, reach the NAS, compare its fingerprint.
class SetupPage extends StatefulWidget {
  final NasController nas;

  /// For the rendered screens only.
  final String? initialAddress, initialFingerprint;
  const SetupPage(this.nas, {super.key, this.initialAddress, this.initialFingerprint});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  late final _address = TextEditingController(text: widget.initialAddress);
  late String? _fingerprint = widget.initialFingerprint;
  String? _error;
  bool _busy = false;
  final _compare = GlobalKey();

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final address = NasAddress.tryParse(_address.text);
    setState(() {
      _fingerprint = null;
      _error = address == null ? addressHelp : null;
      _busy = address != null;
    });
    if (address == null) return;
    FocusScope.of(context).unfocus();
    String? found, error;
    try {
      found = await widget.nas.fingerprintOf(address);
    } on NasException catch (e) {
      error = e.trouble == Trouble.silent
          ? 'No answer at this address. The NAS may be off, or its firewall does not let this device in.'
          : 'Something answers at this address, but not as the NAS should. Try again in a minute.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _fingerprint = found;
      _error = error;
    });
    if (found == null) return;
    // The last step can be below the edge of a small screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_compare.currentContext case final step?) {
        Scrollable.ensureVisible(step, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _accept() async {
    try {
      await widget.nas.accept(NasAddress.tryParse(_address.text)!, _fingerprint!);
    } catch (_) {
      if (mounted) setState(() => _error = 'The key storage of this device is locked. Unlock it and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Connect this device to your NAS', style: text.headlineMedium),
              const SizedBox(height: 28),
              _Step(1, 'Add this key on the NAS', [
                Text('It can only read the state of the NAS and switch it off.', style: text.bodyMedium),
                const SizedBox(height: 12),
                KeyBox(publicLine(widget.nas.setup!.key)),
              ]),
              _Step(2, 'Enter the address of the NAS', [
                TextField(
                  controller: _address,
                  enabled: !_busy,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  style: text.bodyLarge!.copyWith(fontFeatures: tabular),
                  decoration: InputDecoration(hintText: '10.0.0.5', errorText: _error),
                  onChanged: (_) => setState(() => _fingerprint = _error = null),
                  onSubmitted: (_) => _connect(),
                ),
                const SizedBox(height: 12),
                if (_fingerprint == null)
                  FilledButton(onPressed: _busy ? null : _connect, child: Text(_busy ? 'Connecting' : 'Connect')),
              ]),
              _Step(3, 'Compare the fingerprint', [
                if (_fingerprint == null)
                  Text('It appears here once the NAS answers.', style: text.bodyMedium)
                else ...[
                  _Boxed(child: SelectableText(_fingerprint!, style: mono(context.palette, size: 17))),
                  const SizedBox(height: 12),
                  Text('In a session on the NAS, this command must give the same one:', style: text.bodyMedium),
                  const SizedBox(height: 4),
                  SelectableText('ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub',
                      style: mono(context.palette, size: 13)),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _accept, child: const Text('It is the same')),
                  const SizedBox(height: 10),
                  OutlinedButton(
                      onPressed: () => setState(() {
                            _fingerprint = null;
                            _error = 'Another machine answers at this address. Check the address before you try again.';
                          }),
                      child: const Text('It is different')),
                ],
              ], key: _compare, last: true),
            ])),
          ),
        ),
      ),
    );
  }
}

const addressHelp = 'Enter four numbers separated by dots, for example 10.0.0.5';

class _Step extends StatelessWidget {
  final int number;
  final String title;
  final List<Widget> children;
  final bool last;
  const _Step(this.number, this.title, this.children, {super.key, this.last = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.only(top: 18, bottom: last ? 0 : 26),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: context.palette.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('$number. $title', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          ...children,
        ]),
      );
}

class _Boxed extends StatelessWidget {
  final Widget child;
  const _Boxed({required this.child});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: context.palette.field,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: context.palette.line)),
      child: child);
}

/// The public key, with a button to copy it.
class KeyBox extends StatelessWidget {
  final String line;
  const KeyBox(this.line, {super.key});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Boxed(child: SelectableText(line, style: mono(context.palette))),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.copy, size: 19),
          label: const Text('Copy the key'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: line));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Key copied')));
            }
          },
        ),
      ]);
}
