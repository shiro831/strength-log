import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/models/meal.dart';
import '../data/models/taxonomy.dart';
import '../l10n/strings.dart';
import '../services/meal_analyzer.dart';
import '../theme/app_theme.dart';
import '../util/image_pick.dart';
import '../util/photo_pick_area.dart';
import 'ai_key_dialog.dart';
import 'pill_chip.dart';

typedef AnalyzerBuilder = MealAnalysisService Function(AppDatabase db);

MealAnalysisService _defaultAnalyzer(AppDatabase db) =>
    OpenAiMealAnalyzer(apiKey: db.openAiKey ?? '', model: db.openAiModel);

/// Parses "12", "12.5", "12,5" and full-width digits; empty or junk is 0.
double parseGrams(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0xFF10 && r <= 0xFF19) {
      b.writeCharCode(r - 0xFEE0); // full-width digit
    } else if (r == 0xFF0E) {
      b.write('.');
    } else if (r == 0xFF0C || r == 0x2C) {
      b.write('.'); // decimal comma
    } else {
      b.writeCharCode(r);
    }
  }
  final v = double.tryParse(b.toString().trim()) ?? 0;
  return v.isNaN || v < 0 ? 0 : (v > 9999 ? 9999 : v);
}

/// Add / edit one meal. Photo analysis is optional: the numbers can always be
/// typed by hand, and the AI result lands in the same editable fields.
class MealEditScreen extends StatefulWidget {
  const MealEditScreen({
    super.key,
    required this.day,
    this.initial,
    this.initialPhoto,
    this.pickImage,
    this.analyzerBuilder = _defaultAnalyzer,
  });

  /// Calendar day the meal is logged on (date part only).
  final DateTime day;
  final Meal? initial;

  /// A photo already picked by the caller (inside the tap that opened this
  /// screen, which iOS Safari requires). It is analysed right away.
  final Uint8List? initialPhoto;

  /// Tests only: replaces the phone's photo menu.
  final Future<Uint8List?> Function()? pickImage;
  final AnalyzerBuilder analyzerBuilder;

  @override
  State<MealEditScreen> createState() => _MealEditScreenState();
}

class _MealEditScreenState extends State<MealEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _p;
  late final TextEditingController _f;
  late final TextEditingController _c;
  late final TextEditingController _hint;
  late MealSlot _slot;
  late bool _ai;

  Uint8List? _photo;
  MealEstimate? _estimate;
  bool _busy = false;
  String? _error;

  /// True when the shown estimate / error came from the meal name (not a photo).
  bool _textMode = false;

  @override
  void initState() {
    super.initState();
    final m = widget.initial;
    _name = TextEditingController(text: m?.name ?? '');
    _p = TextEditingController(text: m == null ? '' : formatGrams(m.protein));
    _f = TextEditingController(text: m == null ? '' : formatGrams(m.fat));
    _c = TextEditingController(text: m == null ? '' : formatGrams(m.carbs));
    _hint = TextEditingController();
    _slot = m?.slot ?? MealSlot.forHour(DateTime.now().hour);
    _ai = m?.ai ?? false;
    final first = widget.initialPhoto;
    if (first != null && m == null) {
      _photo = first;
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoAnalyze());
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _p, _f, _c, _hint]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _protein => parseGrams(_p.text);
  double get _fat => parseGrams(_f.text);
  double get _carbs => parseGrams(_c.text);

  void _gotPhoto(Uint8List bytes) {
    if (!mounted) return;
    setState(() {
      _photo = bytes;
      _estimate = null;
      _error = null;
    });
    _autoAnalyze();
  }

  void _photoError(Object e) {
    if (!mounted) return;
    final t = Strings(context.read<AppDatabase>().settings.isJa);
    setState(
      () => _error = t.tr('写真を読み込めませんでした: $e', 'Could not read the photo: $e'),
    );
  }

  /// Analyse straight after a photo is taken / chosen (no extra button tap).
  Future<void> _autoAnalyze() async {
    if (!mounted || _busy || _photo == null) return;
    if (context.read<AppDatabase>().openAiKey == null) return;
    await _analyze();
  }

  /// "AI estimate" button next to the meal name: fills P / F / C from the name.
  Future<void> _analyzeName() async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final name = _name.text.trim();
    if (_busy) return;
    if (name.isEmpty) {
      setState(() {
        _textMode = true;
        _estimate = null;
        _error = t.tr(
          'メニュー名を入力してください。例: 鶏むね肉200gとご飯',
          'Type the meal name first, e.g. 200 g chicken breast and rice.',
        );
      });
      return;
    }
    if (db.openAiKey == null) {
      await showOpenAiKeyDialog(context, db: db, t: t);
      if (!mounted || db.openAiKey == null) return;
    }
    setState(() {
      _busy = true;
      _textMode = true;
      _error = null;
    });
    try {
      final est = await widget.analyzerBuilder(db).analyzeText(name, ja: t.ja);
      if (!mounted) return;
      if (!est.isFood || est.items.isEmpty) {
        setState(() {
          _busy = false;
          _estimate = null;
          _error = est.note.isNotEmpty
              ? '${t.tr('食べ物として認識できませんでした', 'No food recognised')}: ${est.note}'
              : t.tr('食べ物として認識できませんでした。', 'No food recognised.');
        });
        return;
      }
      setState(() {
        _busy = false;
        _estimate = est;
        _ai = true;
        _p.text = formatGrams(est.protein);
        _f.text = formatGrams(est.fat);
        _c.text = formatGrams(est.carbs);
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(t, e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '${t.tr('解析に失敗しました', 'Analysis failed')}: $e';
      });
    }
  }

  String _errorText(Strings t, AiException e) => switch (e.kind) {
    AiErrorKind.noKey => t.tr('APIキーが未設定です。', 'The API key is not set.'),
    AiErrorKind.badKey => t.tr(
      'APIキーが正しくないか、無効です(401)。キーを確認してください。',
      'The API key is wrong or revoked (401). Check the key.',
    ),
    AiErrorKind.quota => t.tr(
      '利用上限か残高不足です(429)。OpenAIのBilling画面を確認してください。',
      'Rate limit or no credit left (429). Check billing in OpenAI.',
    ),
    AiErrorKind.network => t.tr(
      '通信に失敗しました。電波を確認して、もう一度試してください。',
      'Network error. Check your connection and retry.',
    ),
    AiErrorKind.parse => t.tr(
      'AIの返答を読み取れませんでした。もう一度試してください。',
      'Could not read the AI reply. Try again.',
    ),
    _ =>
      '${t.tr('OpenAIからエラーが返りました', 'OpenAI returned an error')}: ${e.message}',
  };

  Future<void> _analyze() async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final photo = _photo;
    if (photo == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _textMode = false;
    });
    try {
      final est = await widget
          .analyzerBuilder(db)
          .analyze(photo, hint: _hint.text, ja: t.ja);
      if (!mounted) return;
      if (!est.isFood || est.items.isEmpty) {
        setState(() {
          _busy = false;
          _estimate = null;
          _error = est.note.isNotEmpty
              ? '${t.tr('食べ物として認識できませんでした', 'No food recognised')}: ${est.note}'
              : t.tr('食べ物として認識できませんでした。', 'No food recognised.');
        });
        return;
      }
      setState(() {
        _busy = false;
        _estimate = est;
        _ai = true;
        if (est.name.isNotEmpty) _name.text = est.name;
        _p.text = formatGrams(est.protein);
        _f.text = formatGrams(est.fat);
        _c.text = formatGrams(est.carbs);
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(t, e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '${t.tr('解析に失敗しました', 'Analysis failed')}: $e';
      });
    }
  }

  DateTime _when() {
    final i = widget.initial;
    if (i != null) {
      return DateTime(
        widget.day.year,
        widget.day.month,
        widget.day.day,
        i.date.hour,
        i.date.minute,
      );
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (widget.day == today) return now;
    final hour = switch (_slot) {
      MealSlot.breakfast => 8,
      MealSlot.lunch => 12,
      MealSlot.snack => 15,
      MealSlot.dinner => 19,
    };
    return DateTime(widget.day.year, widget.day.month, widget.day.day, hour);
  }

  Future<void> _save() async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final name = _name.text.trim().isEmpty
        ? _slot.label(t.ja)
        : _name.text.trim();
    final meal = Meal(
      id: widget.initial?.id ?? 'meal_${newId()}',
      date: _when(),
      slot: _slot,
      name: name,
      protein: _protein,
      fat: _fat,
      carbs: _carbs,
      note: widget.initial?.note ?? '',
      ai: _ai,
    );
    await db.saveMeal(meal);
    if (mounted) Navigator.pop(context, meal);
  }

  Future<void> _delete() async {
    final db = context.read<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.tr('この食事を削除しますか?', 'Delete this meal?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          TextButton(
            key: const Key('meal_delete_ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              t.delete,
              style: const TextStyle(color: AppTheme.errorRed),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await db.deleteMeal(widget.initial!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<AppDatabase>();
    final t = Strings(db.settings.isJa);
    final editing = widget.initial != null;
    final kcal = kcalOf(_protein, _fat, _carbs);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          editing ? t.tr('食事を編集', 'Edit meal') : t.tr('食事を記録', 'Log meal'),
        ),
        actions: [
          if (editing)
            IconButton(
              key: const Key('meal_delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (imagePickSupported || _photo != null) _photoCard(db, t),
          const SizedBox(height: 12),
          Container(
            decoration: AppTheme.cardDecoration(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('meal_name'),
                        controller: _name,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: t.tr('メニュー名', 'Meal name'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      key: const Key('meal_name_ai'),
                      onPressed: _busy ? null : _analyzeName,
                      icon: _busy && _textMode
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome, size: 18),
                      label: Text(
                        _busy && _textMode
                            ? t.tr('推定中…', 'Working…')
                            : t.tr('AIで推定', 'AI estimate'),
                      ),
                    ),
                  ],
                ),
                if (_textMode) ...[
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    _errorBox(),
                  ],
                  if (_estimate != null) _breakdown(_estimate!, t),
                ],
                const SizedBox(height: 10),
                Wrap(
                  children: [
                    for (final s in MealSlot.values)
                      PillChip(
                        key: Key('slot_${s.id}'),
                        label: s.label(t.ja),
                        selected: _slot == s,
                        onTap: () => setState(() => _slot = s),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _gramField(
                        'meal_p',
                        _p,
                        'P',
                        t.tr('たんぱく質', 'Protein'),
                        AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _gramField(
                        'meal_f',
                        _f,
                        'F',
                        t.tr('脂質', 'Fat'),
                        AppTheme.warningAmber,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _gramField(
                        'meal_c',
                        _c,
                        'C',
                        t.tr('炭水化物', 'Carbs'),
                        AppTheme.successGreen,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${kcal.round()} kcal',
                  key: const Key('meal_kcal'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textDark,
                  ),
                ),
                Text(
                  t.tr(
                    'カロリーは P×4 + F×9 + C×4 で計算しています。',
                    'Calories = P×4 + F×9 + C×4.',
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
          FilledButton(
            key: const Key('meal_save'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _busy ? null : _save,
            child: Text(t.save),
          ),
        ],
      ),
    );
  }

  Widget _gramField(
    String key,
    TextEditingController c,
    String letter,
    String label,
    Color color,
  ) => TextField(
    key: Key(key),
    controller: c,
    onChanged: (_) => setState(() {}),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textAlign: TextAlign.center,
    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
    decoration: InputDecoration(
      labelText: '$letter $label',
      labelStyle: TextStyle(color: color, fontSize: 11),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      suffixText: 'g',
      isDense: true,
    ),
  );

  Widget _pickButton(Strings t) {
    final label = Text(
      _photo == null
          ? t.tr('写真を撮る / 選ぶ', 'Take / choose photo')
          : t.tr('写真を変更', 'Change photo'),
    );
    const icon = Icon(Icons.photo_camera_outlined);
    if (_busy) {
      return OutlinedButton.icon(
        key: const Key('meal_pick_photo'),
        onPressed: null,
        icon: icon,
        label: label,
      );
    }
    return SizedBox(
      width: double.infinity,
      child: PhotoPickArea(
        key: const Key('meal_pick_photo'),
        testPicker: widget.pickImage,
        onPicked: _gotPhoto,
        onError: _photoError,
        child: OutlinedButton.icon(onPressed: () {}, icon: icon, label: label),
      ),
    );
  }

  Widget _photoCard(AppDatabase db, Strings t) {
    final hasKey = db.openAiKey != null;
    return Container(
      decoration: AppTheme.cardDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppTheme.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                t.tr('写真からAIで推定', 'Estimate from a photo'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                _photo!,
                key: const Key('meal_photo'),
                height: 200,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          if (_photo != null) const SizedBox(height: 10),
          _pickButton(t),
          if (_photo != null) ...[
            const SizedBox(height: 10),
            TextField(
              key: const Key('meal_hint'),
              controller: _hint,
              decoration: InputDecoration(
                labelText: t.tr('補足(任意)', 'Hint (optional)'),
                hintText: t.tr(
                  '例: ご飯は大盛り、鶏むね200g',
                  'e.g. large rice, 200 g chicken',
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (!hasKey)
              _noKey(db, t)
            else
              FilledButton.icon(
                key: const Key('meal_analyze'),
                onPressed: _busy ? null : _analyze,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  _busy
                      ? t.tr('解析中…', 'Analyzing…')
                      : _estimate != null
                      ? t.tr('補足を入れて再解析', 'Re-analyze with the hint')
                      : t.tr('AIで解析', 'Analyze'),
                ),
              ),
          ],
          if (_error != null && !_textMode) ...[
            const SizedBox(height: 10),
            _errorBox(),
          ],
          if (_estimate != null && !_textMode) _breakdown(_estimate!, t),
        ],
      ),
    );
  }

  Widget _errorBox() => Container(
    key: const Key('meal_error'),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppTheme.errorRed.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      _error!,
      style: const TextStyle(color: AppTheme.errorRed, fontSize: 13),
    ),
  );

  Widget _noKey(AppDatabase db, Strings t) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        t.tr(
          'AI解析にはOpenAIのAPIキーが必要です。',
          'Photo analysis needs your OpenAI API key.',
        ),
        style: const TextStyle(color: AppTheme.textMedium, fontSize: 13),
      ),
      const SizedBox(height: 6),
      FilledButton.tonalIcon(
        key: const Key('meal_set_key'),
        onPressed: () async {
          await showOpenAiKeyDialog(context, db: db, t: t);
          // Key just saved: analyse the photo that is already waiting.
          if (mounted && _estimate == null) await _autoAnalyze();
        },
        icon: const Icon(Icons.key),
        label: Text(t.tr('APIキーを設定', 'Set API key')),
      ),
    ],
  );

  Widget _breakdown(MealEstimate e, Strings t) {
    final conf = switch (e.confidence) {
      Confidence.high => t.tr('信頼度: 高', 'Confidence: high'),
      Confidence.medium => t.tr('信頼度: 中', 'Confidence: medium'),
      Confidence.low => t.tr('信頼度: 低', 'Confidence: low'),
    };
    return Column(
      key: const Key('meal_breakdown'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          '${t.tr('AIの推定', 'AI estimate')} · $conf',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: AppTheme.textMedium,
          ),
        ),
        const SizedBox(height: 6),
        for (final i in e.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${i.name}  ${i.grams.round()}g',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                Text(
                  'P${formatGrams(i.protein)} F${formatGrams(i.fat)} C${formatGrams(i.carbs)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMedium,
                  ),
                ),
              ],
            ),
          ),
        if (e.note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            e.note,
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 12),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          t.tr(
            'あくまで目安です。下の数字は自由に直せます。',
            'This is only an estimate. Edit the numbers below freely.',
          ),
          style: const TextStyle(color: AppTheme.textLight, fontSize: 11),
        ),
      ],
    );
  }
}
