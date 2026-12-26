import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../look/look.dart';
import '../nas_client.dart';
import 'parts.dart';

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
    final words = context.words, muted = words.bodyMedium!.copyWith(color: context.look.muted);
    final found = _fingerprint;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, LookSize.pageTop, 22, LookSpace.xxl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Brand(),
                const SizedBox(height: LookSize.pageTop),
                const Headline('Connect this device to your NAS',
                    'The key of this device can only read the state of the NAS and switch it off.',
                    light: false),
                const SizedBox(height: LookSize.pageTop),
                _Step(1, 'Add this key on the NAS', done: _copied, [
                  KeyBox(publicLine(widget.nas.setup!.key),
                      main: !_copied && found == null, onCopied: () => setState(() => _copied = true)),
                ]),
                _Step(2, 'Enter the address of the NAS', done: found != null, [
                  TextField(
                    controller: _address,
                    enabled: !_busy,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    style: words.bodyMedium,
                    decoration: InputDecoration(hintText: '10.0.0.5', errorText: _error, errorMaxLines: 4),
                    onChanged: (_) => setState(() => _fingerprint = _error = null),
                    onSubmitted: (_) => _connect(),
                  ),
                  if (found == null)
                    _button(main: _copied, _busy ? null : _connect, _busy ? 'Connecting' : 'Connect'),
                ]),
                _Step(3, 'Compare the fingerprint', key: _compare, last: true, [
                  if (found == null)
                    Text('It appears here once the NAS answers.', style: muted)
                  else ...[
                    Code(found),
                    Text('In a session on the NAS, this command must give the same one:', style: muted),
                    Copyable('ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub', style: context.code),
                    const SizedBox(height: LookSpace.xs),
                    Wrap(spacing: LookSpace.s, runSpacing: LookSpace.s, children: [
                      FilledButton(onPressed: _accept, child: const Text('It is the same')),
                      ElevatedButton(
                          onPressed: () => setState(() {
                                _fingerprint = null;
                                _error = 'Another machine answers at this address. Check the address before you try again.';
                              }),
                          child: const Text('It is different')),
                    ]),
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

/// The main button when it is the next thing to do: one at most on the page.
Widget _button(VoidCallback? onPressed, String text, {required bool main}) => main
    ? FilledButton(onPressed: onPressed, child: Text(text))
    : ElevatedButton(onPressed: onPressed, child: Text(text));

const addressHelp = 'Enter four numbers separated by dots, for example 10.0.0.5';
const storageLocked = 'The key storage of this device is locked. Unlock it and try again.';

/// One step of the path: a number, then a tick.
class _Step extends StatelessWidget {
  final int number;
  final String title;
  final List<Widget> children;
  final bool done, last;
  const _Step(this.number, this.title, this.children, {super.key, this.done = false, this.last = false});

  @override
  Widget build(BuildContext context) {
    final title = context.words.titleMedium!;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : LookSize.pageTop),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 30,
          child: done
              ? const Align(
                  alignment: Alignment.topLeft,
                  child: Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.check_rounded, semanticLabel: 'Done')))
              : Text('$number', style: title.copyWith(color: context.look.muted, fontWeight: LookWeight.normal)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(this.title, style: title),
            const SizedBox(height: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.m, children: children),
          ]),
        ),
      ]),
    );
  }
}

/// The public key, with a button to copy it.
class KeyBox extends StatefulWidget {
  final String line;
  final VoidCallback? onCopied;

  /// Whether copying is what to do now.
  final bool main;
  const KeyBox(this.line, {super.key, this.onCopied, this.main = false});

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
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.m, children: [
        Code(widget.line),
        Semantics(
          liveRegion: true,
          child: _button(main: widget.main, _copy, _copied == null ? 'Copy the key' : 'Copied'),
        ),
      ]);
}
