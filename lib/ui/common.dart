import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'theme.dart';

/// Cover art from the library folder, or a plain placeholder.
class Cover extends ConsumerWidget {
  const Cover({super.key, required this.art, this.size, this.radius = 6});

  final String? art;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final art = this.art;
    Widget child = art == null
        ? ColoredBox(
            color: c.fill,
            child: Center(
              child: Icon(Icons.music_note, color: c.tertiary, size: (size ?? 80) * 0.45),
            ),
          )
        : Image.file(
            File(ref.watch(fileStoreProvider).file(art).path),
            fit: BoxFit.cover,
            cacheWidth: 600,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => ColoredBox(color: c.fill),
          );
    child = ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
    return size == null ? AspectRatio(aspectRatio: 1, child: child) : SizedBox(width: size, height: size, child: child);
  }
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '${d.inMinutes}:$s';
}

/// Big page title, as in the Music app.
class LargeTitle extends StatelessWidget {
  const LargeTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700));
}

/// A page pushed inside a tab: back arrow, then content.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.title, required this.child, this.actions});
  final String title;
  final Widget child;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      actions: actions,
    ),
    body: child,
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.palette.secondary),
      ),
    ),
  );
}
