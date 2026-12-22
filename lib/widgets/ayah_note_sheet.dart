import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import 'app_dialog.dart';

class AyahNoteSheet extends StatefulWidget {
  const AyahNoteSheet({
    required this.reference,
    required this.note,
    required this.onSave,
    super.key,
  });

  final String reference;
  final String? note;
  final Future<void> Function(String) onSave;

  @override
  State<AyahNoteSheet> createState() => _AyahNoteSheetState();
}

class _AyahNoteSheetState extends State<AyahNoteSheet> {
  late final _editor = TextEditingController(text: widget.note);
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _save(String value) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave(value);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline,
        title: context.ui('Remove note?'),
        content: Text(widget.reference),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.ui('Remove')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _save('');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          6,
          22,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const PreferenceIcon(Icons.edit_note_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.ui('Ayah note'),
                        style: theme.textTheme.titleLarge,
                      ),
                      Text(
                        widget.reference,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.note != null)
                  IconButton(
                    tooltip: context.ui('Remove'),
                    onPressed: _saving ? null : _remove,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _editor,
              autofocus: widget.note == null,
              readOnly: _saving,
              minLines: 3,
              maxLines: 6,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: context.ui('Write a personal note'),
                filled: true,
                fillColor: colors.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                errorText: _failed
                    ? context.ui('Could not save. Try again.')
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: _editor,
              builder: (context, value, _) {
                final body = value.text.trim();
                return FilledButton(
                  onPressed: _saving || body.isEmpty || body == widget.note
                      ? null
                      : () => _save(body),
                  child: Text(context.ui(_saving ? 'Saving…' : 'Save')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
