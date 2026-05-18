import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  Future<void> _openEditor({NoteEntry? existing}) async {
    final titleController = TextEditingController(text: existing?.title ?? '');
    final bodyController = TextEditingController(text: existing?.body ?? '');

    final isEdit = existing != null;

    final res = await showDialog<_NoteEditorResult>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: Text(
            isEdit ? 'Edit note' : 'New note',
            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    labelStyle: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bodyController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  minLines: 6,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: 'Body',
                    labelStyle: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (isEdit)
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(const _NoteEditorResult(delete: true)),
                icon: const Icon(LucideIcons.trash2, size: 18, color: Colors.redAccent),
                label: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(
                  _NoteEditorResult(
                    title: titleController.text,
                    body: bodyController.text,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (!mounted || res == null) return;
    final notifier = ref.read(userProvider.notifier);

    if (res.delete) {
      if (existing != null) {
        notifier.deleteNote(existing.id);
      }
      return;
    }

    final title = res.title?.trim() ?? '';
    final body = res.body ?? '';

    if (existing == null) {
      // Avoid adding empty notes.
      if (title.isEmpty && body.trim().isEmpty) return;
      notifier.addNote(title: title, body: body);
      return;
    }

    notifier.updateNote(existing.id, title: title, body: body);
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(userProvider.select((s) => s.notes));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Notes', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.black,
        child: const Icon(LucideIcons.plus),
      ),
      body: PageEntrance(
        child: Padding(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingDense,
            child: notes.isEmpty
                ? const Padding(
                    padding: AppTheme.cardPaddingStandard,
                    child: Text('No notes yet. Tap + to add one.', style: TextStyle(color: AppTheme.textSecondary)),
                  )
                : ListView.separated(
                    itemCount: notes.length,
                    separatorBuilder: (context, index) => const Divider(height: 1, color: AppTheme.borderColor),
                    itemBuilder: (context, i) {
                      final n = notes[i];
                      final title = n.title.trim().isEmpty ? 'Untitled' : n.title.trim();
                      final body = n.body.trim();
                      final subtitle = body.isEmpty
                          ? '—'
                          : (body.length > 120 ? '${body.substring(0, 120)}…' : body);

                      return ListTile(
                        title: Text(title, style: const TextStyle(color: AppTheme.textPrimary)),
                        subtitle: Text(subtitle, style: const TextStyle(color: AppTheme.textSecondary)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textSecondary),
                        onTap: () => _openEditor(existing: n),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _NoteEditorResult {
  final String? title;
  final String? body;
  final bool delete;

  const _NoteEditorResult({
    this.title,
    this.body,
    this.delete = false,
  });
}
