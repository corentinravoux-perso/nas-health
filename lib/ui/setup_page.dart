import 'dart:async';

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
  late bool _copied = widget.initialFingerprint != null;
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
        Scrollable.ensureVisible(step,
            duration: MediaQuery.disableAnimationsOf(step) ? Duration.zero : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic);
      }
    });
  }

  Future<void> _accept() async {
    try {
      await widget.nas.accept(NasAddress.tryParse(_address.text)!, _fingerprint!);
    } catch (_) {
      if (mounted) setState(() => _error = storageLocked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = _fingerprint;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, Gap.xxl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Connect this device to your NAS', style: text.headlineMedium),
                const SizedBox(height: Gap.s),
                Text('The key of this device can only read the state of the NAS and switch it off.',
                    style: text.bodyLarge!.copyWith(color: Palette.muted)),
                const SizedBox(height: Gap.xl),
                _Step(1, 'Add this key on the NAS', done: _copied, [
                  KeyBox(publicLine(widget.nas.setup!.key), onCopied: () => setState(() => _copied = true)),
                ]),
                _Step(2, 'Enter the address of the NAS', done: found != null, [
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
                  if (found == null) ...[
                    const SizedBox(height: Gap.m),
                    FilledButton(onPressed: _busy ? null : _connect, child: Text(_busy ? 'Connecting' : 'Connect')),
                  ],
                ]),
                _Step(3, 'Compare the fingerprint', key: _compare, last: true, [
                  if (found == null)
                    Text('It appears here once the NAS answers.', style: text.bodyMedium)
                  else ...[
                    Panel(child: SelectableText(found, style: mono.copyWith(fontSize: 17))),
                    const SizedBox(height: Gap.m),
                    Text('In a session on the NAS, this command must give the same one:', style: text.bodyMedium),
                    const SizedBox(height: Gap.xs),
                    SelectableText('ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub', style: mono.copyWith(fontSize: 13)),
                    const SizedBox(height: Gap.l),
                    FilledButton(onPressed: _accept, child: const Text('It is the same')),
                    const SizedBox(height: Gap.s),
                    OutlinedButton(
                        onPressed: () => setState(() {
                              _fingerprint = null;
                              _error = 'Another machine answers at this address. Check the address before you try again.';
                            }),
                        child: const Text('It is different')),
                  ],
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

const addressHelp = 'Enter four numbers separated by dots, for example 10.0.0.5';
const storageLocked = 'The key storage of this device is locked. Unlock it and try again.';

/// One step of the path: a number, then a tick, and a line to the next one.
class _Step extends StatelessWidget {
  final int number;
  final String title;
  final List<Widget> children;
  final bool done, last;
  const _Step(this.number, this.title, this.children, {super.key, this.done = false, this.last = false});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(children: [
      if (!last)
        const Positioned(left: 13.5, top: 34, bottom: 6, child: SizedBox(width: 1, child: ColoredBox(color: Palette.line))),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? Palette.ink : Palette.surface,
              border: Border.all(color: done ? Palette.ink : Palette.edge)),
          child: done
              ? const Icon(Icons.check_rounded, size: 18, color: Palette.ground, semanticLabel: 'Done')
              : Text('$number',
                  textScaler: TextScaler.noScaling,
                  style: text.bodyMedium!.copyWith(height: 1, fontWeight: FontWeight.w600, color: Palette.ink)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: text.titleMedium),
              const SizedBox(height: Gap.m),
              ...children,
            ]),
          ),
        ),
      ]),
    ]);
  }
}

/// The public key, with a button to copy it.
class KeyBox extends StatefulWidget {
  final String line;
  final VoidCallback? onCopied;
  const KeyBox(this.line, {super.key, this.onCopied});

  @override
  State<KeyBox> createState() => _KeyBoxState();
}

class _KeyBoxState extends State<KeyBox> {
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.line));
    if (!mounted) return;
    widget.onCopied?.call();
    _copied?.cancel();
    setState(() => _copied = Timer(const Duration(seconds: 2), () => setState(() => _copied = null)));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(child: SelectableText(widget.line, style: mono)),
        const SizedBox(height: Gap.s),
        Semantics(
          liveRegion: true,
          child: OutlinedButton.icon(
            icon: Icon(_copied == null ? Icons.copy_rounded : Icons.check_rounded, size: 18),
            label: Text(_copied == null ? 'Copy the key' : 'Copied'),
            onPressed: _copy,
          ),
        ),
      ]);
}
