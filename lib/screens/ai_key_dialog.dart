import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../l10n/strings.dart';
import '../theme/app_theme.dart';

/// Lets the user paste their own OpenAI API key (and optionally a model).
/// The key is stored only in this browser and is never part of a backup.
Future<void> showOpenAiKeyDialog(
  BuildContext context, {
  required AppDatabase db,
  required Strings t,
}) => showDialog<void>(
  context: context,
  builder: (_) => _OpenAiKeyDialog(db: db, t: t),
);

class _OpenAiKeyDialog extends StatefulWidget {
  const _OpenAiKeyDialog({required this.db, required this.t});
  final AppDatabase db;
  final Strings t;

  @override
  State<_OpenAiKeyDialog> createState() => _OpenAiKeyDialogState();
}

class _OpenAiKeyDialogState extends State<_OpenAiKeyDialog> {
  late final TextEditingController _key = TextEditingController(
    text: widget.db.openAiKey ?? '',
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.db.openAiModel,
  );
  bool _show = false;

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.db.saveOpenAi(key: _key.text, model: _model.text);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await widget.db.saveOpenAi(key: '');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      title: Text(t.tr('OpenAI APIキー', 'OpenAI API key')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('openai_key_field'),
              controller: _key,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'sk-...',
                suffixIcon: IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('openai_model_field'),
              controller: _model,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: t.tr('モデル(画像対応)', 'Model (must accept images)'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.tr(
                'キーはこのブラウザの中にだけ保存されます。バックアップ(JSON/Excel)には含まれません。'
                    '解析するとき、縮小した写真がOpenAIに送られます(写真は保存しません)。'
                    '料金はあなたのOpenAIアカウントにかかります。',
                'The key is kept only in this browser and is not part of any backup. '
                    'When you analyze, a downsized photo is sent to OpenAI (photos are not saved). '
                    'Usage is billed to your OpenAI account.',
              ),
              style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.db.openAiKey != null)
          TextButton(
            key: const Key('openai_key_remove'),
            onPressed: _remove,
            child: Text(
              t.tr('キーを削除', 'Remove key'),
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        TextButton(
          key: const Key('openai_key_save'),
          onPressed: _save,
          child: Text(t.save),
        ),
      ],
    );
  }
}
