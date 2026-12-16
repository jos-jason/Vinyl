import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../navidrome/server.dart';
import '../../settings/settings.dart';
import '../ceramic.dart';
import '../glaze.dart';
import '../theme.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final style = ref.watch(styleProvider);
    final mode = ref.watch(themeModeProvider);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          _Header('Appearance', c),
          if (c.rich)
            _Card(
              children: [
                GlazeChoice<VinylStyle>(
                  options: {for (final s in VinylStyle.values) s: s.label},
                  selected: style,
                  onChanged: ref.read(styleProvider.notifier).set,
                ),
                const SizedBox(height: 12),
                GlazeChoice<ThemeMode>(
                  options: const {ThemeMode.system: 'System', ThemeMode.light: 'Light', ThemeMode.dark: 'Dark'},
                  selected: mode,
                  onChanged: ref.read(themeModeProvider.notifier).set,
                ),
                const SizedBox(height: 12),
                MergeSemantics(
                  child: Row(
                    children: [
                      const Expanded(child: _TintLabel()),
                      const SizedBox(width: 8),
                      GlazeSwitch(value: ref.watch(artTintProvider), onChanged: ref.read(artTintProvider.notifier).set),
                    ],
                  ),
                ),
              ],
            )
          else ...[
            SegmentedButton<VinylStyle>(
              showSelectedIcon: false,
              segments: [for (final s in VinylStyle.values) ButtonSegment(value: s, label: Text(s.label))],
              selected: {style},
              onSelectionChanged: (v) => ref.read(styleProvider.notifier).set(v.first),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (v) => ref.read(themeModeProvider.notifier).set(v.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Color from album art'),
              subtitle: Text('Tint Now Playing with the cover’s color', style: TextStyle(color: c.secondary)),
              value: ref.watch(artTintProvider),
              onChanged: ref.read(artTintProvider.notifier).set,
            ),
          ],
          const SizedBox(height: 28),
          _Header('Navidrome', c),
          if (c.rich) const _Card(children: [_ServerSection()]) else const _ServerSection(),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text, this.c);
  final String text;
  final VinylPalette c;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text.toUpperCase(), style: TextStyle(fontSize: 13, color: c.secondary, letterSpacing: 0.5)),
  );
}

/// Connect to a Navidrome server, sync from it, or disconnect.
class _ServerSection extends ConsumerStatefulWidget {
  const _ServerSection();

  @override
  ConsumerState<_ServerSection> createState() => _ServerSectionState();
}

class _ServerSectionState extends ConsumerState<_ServerSection> {
  late final _url = TextEditingController(text: ref.read(serverStoreProvider).lastUrl);
  late final _user = TextEditingController(text: ref.read(serverStoreProvider).lastUser);
  final _password = TextEditingController();
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      await ref
          .read(serverProvider.notifier)
          .connect(ServerConfig(url: _url.text.trim(), user: _user.text.trim(), password: _password.text));
      _password.clear();
      ref.read(syncProvider.notifier).sync();
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _connecting = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final config = ref.watch(serverProvider);
    final sync = ref.watch(syncProvider);

    if (config != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(config.url, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          Text('Signed in as ${config.user}', style: TextStyle(color: c.secondary)),
          const SizedBox(height: 8),
          if (sync.status != null) Text(sync.status!, style: TextStyle(color: c.secondary)),
          if (sync.running) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
          const SizedBox(height: 12),
          Row(
            children: [
              _Action('Sync now', sync.running ? null : () => ref.read(syncProvider.notifier).sync()),
              const SizedBox(width: 12),
              TextButton(
                onPressed: sync.running ? null : () => ref.read(serverProvider.notifier).disconnect(),
                child: Text('Disconnect', style: TextStyle(color: c.red)),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Server address', hintText: 'http://nas.local:4533'),
        ),
        TextField(
          controller: _user,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'User name'),
        ),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!, style: TextStyle(color: c.red)),
          ),
        _Action(_connecting ? 'Connecting…' : 'Connect', _connecting ? null : _connect),
      ],
    );
  }
}

/// A cream card with a sketched edge, holding one group of settings.
class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Ceramic(
    radius: 20,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

class _TintLabel extends StatelessWidget {
  const _TintLabel();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Color from album art', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      Text('Tint Now Playing with the cover’s color', style: TextStyle(color: context.palette.secondary)),
    ],
  );
}

/// The section's main button: glazed in cream & teal.
class _Action extends StatelessWidget {
  const _Action(this.label, this.onPressed);
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    if (c.rich) {
      return Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: GlazeButton(label: label, onPressed: onPressed),
      );
    }
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
