import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/body_weight_entry.dart';
import '../data/xlsx_export.dart';
import '../data/models/taxonomy.dart';
import '../l10n/format.dart';
import '../l10n/strings.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';
import '../util/file_io.dart';
import 'exercise_form.dart';
import 'ai_key_dialog.dart';
import 'exercise_list_screen.dart';
import 'energy_profile_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final st = db.settings;
    final t = Strings(st.isJa);
    final bw = db.allBodyWeights()..sort((a, b) => b.date.compareTo(a.date));

    return Scaffold(
      appBar: AppBar(title: Text(t.tr('設定', 'Settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Card(
            title: t.tr('表示', 'Display'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.tr('言語', 'Language'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  key: const Key('language_toggle'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'ja', label: Text('日本語')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {st.language},
                  onSelectionChanged: (v) =>
                      db.saveSettings(st.copyWith(language: v.first)),
                ),
                const SizedBox(height: 14),
                Text(
                  t.tr('重さの単位', 'Weight unit'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
                const SizedBox(height: 6),
                SegmentedButton<WeightUnit>(
                  key: const Key('unit_toggle'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
                    ButtonSegment(value: WeightUnit.lb, label: Text('lb')),
                  ],
                  selected: {st.unit},
                  onSelectionChanged: (v) =>
                      db.saveSettings(st.copyWith(unit: v.first)),
                ),
                const SizedBox(height: 4),
                Text(
                  t.tr(
                    '記録はkgで保存され、表示だけ切り替わります。',
                    'Data is stored in kg; only the display changes.',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  t.tr('ホームのパートナー', 'Home companion'),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  key: const Key('companion_toggle'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'cat',
                      label: Text(
                        t.tr('猫', 'Cat'),
                        key: const Key('companion_cat'),
                      ),
                    ),
                    ButtonSegment(
                      value: 'dog',
                      label: Text(
                        t.tr('ブルテリア', 'Bull terrier'),
                        key: const Key('companion_dog'),
                      ),
                    ),
                  ],
                  selected: {st.companion},
                  onSelectionChanged: (v) =>
                      db.saveSettings(st.copyWith(companion: v.first)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            title: t.tr('種目', 'Exercises'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.tr(
                    '種目一覧の確認や、自分だけの種目の追加・編集ができます。',
                    'Browse every exercise and add or edit your own.',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('open_exercise_list'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ExerciseListScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.list_alt),
                        label: Text(t.tr('種目一覧', 'Exercise list')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('settings_add_exercise'),
                        onPressed: () async {
                          final created = await showExerciseForm(context, t: t);
                          if (created != null) {
                            await db.saveCustomExercise(created);
                          }
                        },
                        icon: const Icon(Icons.add),
                        label: Text(t.tr('種目を追加', 'Add exercise')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            title: t.tr('デフォルトのレスト', 'Default rest'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      key: const Key('rest_default_minus'),
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => db.saveSettings(
                        st.copyWith(
                          defaultRestSec: (st.defaultRestSec - 15).clamp(
                            15,
                            600,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        formatSeconds(st.defaultRestSec),
                        key: const Key('rest_default_value'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('rest_default_plus'),
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => db.saveSettings(
                        st.copyWith(
                          defaultRestSec: (st.defaultRestSec + 15).clamp(
                            15,
                            600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  t.tr(
                    'レスト中に±15秒で変えた種目は、その長さを覚えます。',
                    'Exercises whose rest you adjust during a set remember that length.',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            title: t.tr('体重 (任意)', 'Body weight (optional)'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FilledButton.icon(
                  key: const Key('add_bodyweight'),
                  onPressed: () => _addBodyWeight(context, t, st.unit),
                  icon: const Icon(Icons.add),
                  label: Text(t.tr('体重を記録', 'Log body weight')),
                ),
                const SizedBox(height: 8),
                if (bw.isEmpty)
                  Text(
                    t.tr('まだ記録がありません', 'No entries yet'),
                    style: const TextStyle(color: AppTheme.textMedium),
                  ),
                for (final e in bw.take(5))
                  ListTile(
                    key: Key('bw_${e.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${formatWeight(e.kg, st.unit)} ${st.unit.label}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(formatDate(e.date, st.isJa, withYear: true)),
                    trailing: IconButton(
                      key: Key('bw_del_${e.id}'),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => db.deleteBodyWeight(e.id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            title: t.tr('食事・AI', 'Meals & AI'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.tr(
                    '食事タブで写真からPFCを推定できます(あなたのOpenAI APIキーを使います)。身体情報は、消費カロリーの推定に使います。',
                    'The Meals tab estimates macros from a photo with your own OpenAI API key. Body data is used for the energy estimate.',
                  ),
                  style: const TextStyle(
                    color: AppTheme.textMedium,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('open_energy'),
                        onPressed: () =>
                            showEnergyProfileDialog(context, db: db, t: t),
                        icon: const Icon(Icons.local_fire_department_outlined),
                        label: Text(t.tr('身体情報', 'Body data')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('open_ai_key'),
                        onPressed: () =>
                            showOpenAiKeyDialog(context, db: db, t: t),
                        icon: Icon(
                          db.openAiKey == null ? Icons.key : Icons.check_circle,
                          color: db.openAiKey == null
                              ? null
                              : AppTheme.successGreen,
                        ),
                        label: Text(
                          db.openAiKey == null
                              ? t.tr('APIキー', 'API key')
                              : t.tr('キー設定済', 'Key set'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            title: t.tr('バックアップ', 'Backup'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.tr(
                    'JSON: すべての記録のバックアップ(機種変更や万一のときに読み込めます)。\n'
                        'ファイル読み込みがうまくいかないときは「コピー」→「貼り付けて読込」が使えます。\n'
                        'Excel: 閲覧・集計用です(読み込みはできません)。',
                    'JSON: full backup you can import later.\n'
                        'Excel: for viewing and analysis only (cannot be imported).',
                  ),
                  style: const TextStyle(color: AppTheme.textMedium),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('export_backup'),
                        onPressed: () => _export(context, t),
                        icon: const Icon(Icons.upload_file),
                        label: Text(t.tr('書き出し', 'Export')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('import_backup'),
                        onPressed: () => _import(context, t),
                        icon: const Icon(Icons.download),
                        label: Text(t.tr('読み込み', 'Import')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('copy_backup'),
                        onPressed: () => _copyBackup(context, t),
                        icon: const Icon(Icons.copy, size: 18),
                        label: Text(t.tr('コピー', 'Copy')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('import_paste'),
                        onPressed: () => _importPaste(context, t),
                        icon: const Icon(Icons.content_paste, size: 18),
                        label: Text(t.tr('貼り付けて読込', 'Paste import')),
                      ),
                    ),
                  ],
                ),
                if (fileIoSupported) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('export_xlsx'),
                      onPressed: () => _exportXlsx(context, t),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: Text(
                        t.tr('Excelで書き出し (.xlsx)', 'Export to Excel (.xlsx)'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t.tr(
              '種目 ${db.exerciseMap().length} 件 · 記録 ${db.finishedSessions().length} 回',
              '${db.exerciseMap().length} exercises · ${db.finishedSessions().length} workouts',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textLight, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _addBodyWeight(
    BuildContext context,
    Strings t,
    WeightUnit unit,
  ) async {
    final db = context.read<AppDatabase>();
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('体重を記録', 'Log body weight')),
        content: TextField(
          key: const Key('bw_input'),
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: unit.label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('bw_save'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.save),
          ),
        ],
      ),
    );
    final text = c.text;
    c.dispose();
    if (ok != true) return;
    final v = double.tryParse(text.replaceAll(',', '.'));
    if (v == null || v <= 0 || v > 700) return;
    await db.saveBodyWeight(
      BodyWeightEntry(
        id: newId(),
        date: DateTime.now(),
        kg: displayToKg(v, unit),
      ),
    );
  }

  Future<void> _export(BuildContext context, Strings t) async {
    final db = context.read<AppDatabase>();
    final json = db.exportBackup();
    final d = DateTime.now();
    final name =
        'winmyday-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.json';
    if (fileIoSupported) {
      await downloadTextFile(name, json);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${t.tr('書き出しました', 'Exported')}: $name')),
        );
      }
      return;
    }
    await Clipboard.setData(ClipboardData(text: json));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.tr('クリップボードにコピーしました', 'Copied to clipboard'))),
      );
    }
  }

  Future<void> _exportXlsx(BuildContext context, Strings t) async {
    final db = context.read<AppDatabase>();
    final bytes = buildTrainingWorkbook(
      sessions: db.finishedSessions(),
      exercises: db.exerciseMap(),
      bodyWeights: db.allBodyWeights(),
      steps: db.allSteps(),
      settings: db.settings,
    );
    final d = DateTime.now();
    final name =
        'winmyday-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.xlsx';
    await downloadBytesFile(
      name,
      bytes,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${t.tr('書き出しました', 'Exported')}: $name')),
      );
    }
  }

  Future<void> _import(BuildContext context, Strings t) async {
    final messenger = ScaffoldMessenger.of(context);
    String? text;
    try {
      if (fileIoSupported) {
        text = await pickTextFile();
      } else {
        text = (await Clipboard.getData('text/plain'))?.text;
      }
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(t.tr('ファイルを読み取れませんでした', 'Could not read the file')),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    if (text == null) return; // cancelled
    if (text.trim().isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(t.tr('ファイルが空です', 'The file is empty')),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    await _importText(context, t, text);
  }

  /// Fallback for browsers where the file picker misbehaves (iOS Safari):
  /// paste the backup text instead.
  Future<void> _importPaste(BuildContext context, Strings t) async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('貼り付けて読み込み', 'Import from pasted text')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t.tr(
                'バックアップ(JSON)の中身を、そのまま貼り付けてください。',
                'Paste the whole backup (JSON) text here.',
              ),
              style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('paste_json'),
              controller: c,
              minLines: 4,
              maxLines: 6,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '{"format":"strength-log-backup", ...}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('paste_json_ok'),
            onPressed: () => Navigator.pop(ctx, c.text),
            child: Text(t.tr('次へ', 'Next')),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    if (!context.mounted) return;
    await _importText(context, t, text);
  }

  Future<void> _copyBackup(BuildContext context, Strings t) async {
    final db = context.read<AppDatabase>();
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: db.exportBackup()));
    messenger.showSnackBar(
      SnackBar(
        content: Text(t.tr('バックアップをコピーしました', 'Backup copied to the clipboard')),
      ),
    );
  }

  Future<void> _importText(BuildContext context, Strings t, String text) async {
    final db = context.read<AppDatabase>();
    final ctrl = context.read<SessionController>();
    final messenger = ScaffoldMessenger.of(context);

    final replace = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('読み込み方法', 'Import mode')),
        content: Text(
          t.tr(
            '「統合」は今のデータを残して追加します(同じIDはファイル側が優先)。'
                '「置き換え」は今のデータを消してから読み込みます。',
            'Merge keeps your data and adds the file (file wins on the same id). '
                'Replace wipes your current data first.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('import_merge'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.tr('統合', 'Merge')),
          ),
          TextButton(
            key: const Key('import_replace'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              t.tr('置き換え', 'Replace'),
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        ],
      ),
    );
    if (replace == null) return;
    try {
      final r = await db.importBackup(text, replace: replace);
      ctrl.reload();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            t.tr(
              '読み込みました: トレーニング${r.sessions}件 / ルーティン${r.routines}件 / '
                  '体重${r.bodyWeights}件 / 食事${r.meals}件 / 歩数${r.steps}日分 / '
                  '自作種目${r.customExercises}件',
              'Imported: ${r.sessions} workouts / ${r.routines} routines / '
                  '${r.bodyWeights} weights / ${r.meals} meals / '
                  '${r.steps} step days / ${r.customExercises} custom exercises',
            ),
          ),
          backgroundColor: AppTheme.successGreen,
        ),
      );
    } on BackupException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${t.tr('読み込めませんでした', 'Could not import')}: ${e.message}',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: AppTheme.cardDecoration(),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}
