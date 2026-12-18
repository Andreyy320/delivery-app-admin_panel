import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'api.dart';

// ---------- палитра ----------
// такие же цвета, как на экране «Меню»
const _bg = Color(0xFFF5F5F3); // фон страницы
const _card = Colors.white; // карточки
const _ink = Color(0xFF16181D); // текст и тёмные кнопки
const _muted = Color(0xFF7B808A); // подписи
const _line = Color(0xFFE2E3E6); // тонкие границы
const _field = Color(0xFFF3F3F4); // фон полей ввода
const _accent = Color(0xFFF26B1D); // оранжевая главная кнопка
const _red = Color(0xFFD64545);

const double _maxWidth = 1360;
const double _radius = 20;
const double _wideFrom = 1000; // с этой ширины — две колонки

// Пропорции фото на карточке товара (ширина / высота).
// 1 = квадрат, 4 / 3 = горизонтальное, 3 / 4 = вертикальное.
const double _cardAspect = 1.0;

/// Открывает страницу товара. Возвращает 'created', 'saved', 'delete'
/// или null (закрыли без изменений).
Future<String?> showProductForm(
    BuildContext context, {
      required dynamic shopId,
      Map<String, dynamic>? product,
      List<String> categories = const [],
    }) {
  return Navigator.of(context).push<String>(MaterialPageRoute(
    builder: (_) => _ProductForm(
        shopId: shopId, product: product, categories: categories),
  ));
}

// ---------- мелкие помощники ----------
String _str(dynamic v) => v == null ? '' : v.toString().trim();

double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

String _fmt(num? v) {
  if (v == null) return '';
  return v == v.toInt() ? v.toInt().toString() : v.toString();
}

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

/// Строка «название + цена» (размер или опция модификации).
class _Row {
  final TextEditingController name;
  final TextEditingController price;
  _Row({String n = '', String p = ''})
      : name = TextEditingController(text: n),
        price = TextEditingController(text: p);
  void dispose() {
    name.dispose();
    price.dispose();
  }
}

/// Группа модификаций («Соус», «Прожарка»...) с опциями.
class _Group {
  final TextEditingController title;
  final List<_Row> options;
  _Group({String t = '', List<_Row>? opts})
      : title = TextEditingController(text: t),
        options = opts ?? [];
  void dispose() {
    title.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

class _ProductForm extends StatefulWidget {
  final dynamic shopId;
  final Map<String, dynamic>? product;
  final List<String> categories;
  const _ProductForm(
      {required this.shopId, this.product, this.categories = const []});

  @override
  State<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<_ProductForm> {
  late final _title = TextEditingController(text: _s('title'));
  late final _price =
  TextEditingController(text: _fmt(double.tryParse(_s('price'))));
  late final _category = TextEditingController(text: _s('category'));
  late final _weight = TextEditingController(text: _s('weight'));
  late final _desc = TextEditingController(text: _s('description'));

  // размеры: [{name, price}]
  late final List<_Row> _sizes = _maps(widget.product?['sizes'])
      .map((m) => _Row(
      n: _str(m['name'] ?? m['title']),
      p: _fmt(double.tryParse(_str(m['price'])))))
      .toList();

  // модификации: [{title, options: [{name, price}]}]
  late final List<_Group> _groups =
  _maps(widget.product?['modifier_groups'] ?? widget.product?['modifiers'])
      .map((g) => _Group(
    t: _str(g['title'] ?? g['name']),
    opts: _maps(g['options'])
        .map((o) => _Row(
        n: _str(o['name'] ?? o['title']),
        p: _fmt(double.tryParse(
            _str(o['price'] ?? o['extra_price'])))))
        .toList(),
  ))
      .toList();

  String _initSizes = '';
  String _initGroups = '';

  // удалённые строки гасим при закрытии страницы, а не сразу
  final List<VoidCallback> _toDispose = [];

  final FocusNode _catFocus = FocusNode(); // поле «Категория»

  Uint8List? _photo; // кадр для карточки (уже обрезан), ещё не загружен
  Uint8List? _photoSource; // исходник — для повторной правки кадра
  bool _sourceIsNew = false; // исходник выбран сейчас → его тоже грузим
  bool _loadingSource = false; // скачиваем оригинал для правки
  String _photoName = 'photo.jpg';
  bool _removePhoto = false;
  bool _saving = false;
  bool _wide = true;
  String? _error;

  bool get _isNew => widget.product == null;
  String _s(String key) => (widget.product?[key] ?? '').toString().trim();

  @override
  void initState() {
    super.initState();
    _initSizes = _sizesSig();
    _initGroups = _groupsSig();
  }

  @override
  void dispose() {
    for (final c in [_title, _price, _category, _weight, _desc]) {
      c.dispose();
    }
    for (final r in _sizes) {
      r.dispose();
    }
    for (final g in _groups) {
      g.dispose();
    }
    for (final d in _toDispose) {
      d();
    }
    _catFocus.dispose();
    super.dispose();
  }

  void _touch() => setState(() => _error = null);

  // ---------- подписи для сравнения «что изменилось» ----------
  String _sizesSig() => jsonEncode([
    for (final r in _sizes)
      if (r.name.text.trim().isNotEmpty)
        {'name': r.name.text.trim(), 'price': _parse(r.price.text) ?? 0.0}
  ]);

  String _groupsSig() => jsonEncode([
    for (final g in _groups)
      if (g.title.text.trim().isNotEmpty)
        {
          'title': g.title.text.trim(),
          'options': [
            for (final o in g.options)
              if (o.name.text.trim().isNotEmpty)
                {
                  'name': o.name.text.trim(),
                  'price': _parse(o.price.text) ?? 0.0
                }
          ]
        }
  ]);

  // ---------- фото ----------
  /// Выбрать новое фото и сразу выставить кадр.
  Future<void> _pickPhoto() async {
    if (_saving) return;
    try {
      final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 92);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final cropped = await _openEditor(bytes);
      if (cropped == null || !mounted) return;
      setState(() {
        _photoSource = bytes;
        _sourceIsNew = true;
        _photo = cropped;
        _photoName = file.name;
        _removePhoto = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось выбрать фото');
    }
  }

  /// Поправить кадр у текущего фото (берём оригинал, если он есть).
  Future<void> _editPhoto() async {
    if (_saving || _loadingSource) return;
    Uint8List? src = _photoSource;
    if (src == null) {
      final url = _s('image_original_url').isNotEmpty
          ? _s('image_original_url')
          : _s('image_url');
      if (url.isEmpty) return;
      setState(() => _loadingSource = true);
      try {
        final r = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 30));
        if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
        src = r.bodyBytes;
      } catch (_) {
        if (mounted) {
          setState(() {
            _loadingSource = false;
            _error =
            'Не удалось загрузить фото для правки. Выберите фото заново (значок камеры)';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() => _loadingSource = false);
    }
    final cropped = await _openEditor(src);
    if (cropped == null || !mounted) return;
    setState(() {
      _photoSource = src;
      _photo = cropped;
      _error = null;
    });
  }

  Future<Uint8List?> _openEditor(Uint8List bytes) => showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PhotoEditor(
      bytes: bytes,
      title:
      _title.text.trim().isEmpty ? 'Название товара' : _title.text.trim(),
      price: _priceFrom(),
    ),
  );

  void _clearPhoto() => setState(() {
    _photo = null;
    _photoSource = null;
    _sourceIsNew = false;
    _removePhoto = true;
    _error = null;
  });

  // ---------- сервер ----------
  Map<String, dynamic> _decode(int code, String body) {
    Map<String, dynamic> data = {};
    try {
      data = Map<String, dynamic>.from(jsonDecode(body) as Map);
    } catch (_) {}
    if (code < 200 || code >= 300) {
      throw Exception(data['error'] ?? 'Ошибка сервера ($code)');
    }
    return data;
  }

  Future<String> _upload(String kind, Uint8List bytes, String filename) async {
    final req = http.MultipartRequest(
        'POST', Uri.parse('${Api.baseUrl}/api/upload?kind=$kind'));
    req.headers.addAll(Map<String, String>.from(Api.headers)
      ..removeWhere((k, _) => k.toLowerCase() == 'content-type'));
    req.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final r = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 60)));
    try {
      return _decode(r.statusCode, r.body)['url'] as String;
    } catch (e) {
      throw Exception(
          'Загрузка фото (${r.statusCode}): ${e.toString().replaceFirst('Exception: ', '')}');
    }
  }

  void _fail(String message) => setState(() => _error = message);

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _fail('Введите название товара');
      return;
    }

    // --- размеры ---
    final sizes = <Map<String, dynamic>>[];
    for (final r in _sizes) {
      final n = r.name.text.trim();
      final pt = r.price.text.trim();
      if (n.isEmpty && pt.isEmpty) continue;
      if (n.isEmpty) {
        _fail('Размеры: введите название размера');
        return;
      }
      final p = _parse(pt);
      if (p == null || p < 0) {
        _fail('Размер «$n»: введите цену числом');
        return;
      }
      sizes.add({'name': n, 'price': p});
    }

    // --- модификации ---
    final groups = <Map<String, dynamic>>[];
    for (final g in _groups) {
      final gt = g.title.text.trim();
      final opts = <Map<String, dynamic>>[];
      for (final o in g.options) {
        final n = o.name.text.trim();
        final pt = o.price.text.trim();
        if (n.isEmpty && pt.isEmpty) continue;
        if (n.isEmpty) {
          _fail('Модификации: введите название опции');
          return;
        }
        final p = pt.isEmpty ? 0.0 : _parse(pt);
        if (p == null || p < 0) {
          _fail('Опция «$n»: доплата должна быть числом');
          return;
        }
        opts.add({'name': n, 'price': p});
      }
      if (gt.isEmpty && opts.isEmpty) continue;
      if (gt.isEmpty) {
        _fail('Модификации: введите название группы (например «Соус»)');
        return;
      }
      if (opts.isEmpty) {
        _fail('В группе «$gt» нет ни одной опции');
        return;
      }
      groups.add({'title': gt, 'options': opts});
    }

    // --- цена ---
    double? price = _parse(_price.text);
    if (price == null && sizes.isNotEmpty) {
      price = sizes
          .map((s) => s['price'] as double)
          .reduce((a, b) => a < b ? a : b);
    }
    if (price == null || price < 0) {
      _fail('Цена: введите число');
      return;
    }

    // при правке отправляем только то, что изменилось
    final body = <String, dynamic>{};
    if (_isNew || title != _s('title')) body['title'] = title;
    if (_isNew || price != double.tryParse(_s('price'))) body['price'] = price;
    void addText(String key, TextEditingController c) {
      final v = c.text.trim();
      if (v != _s(key)) body[key] = v.isEmpty ? null : v;
    }

    addText('category', _category);
    addText('weight', _weight);
    addText('description', _desc);

    if (_isNew) {
      body['is_available'] = true;
      if (sizes.isNotEmpty) body['sizes'] = sizes;
      if (groups.isNotEmpty) body['modifier_groups'] = groups;
    } else {
      if (_sizesSig() != _initSizes) body['sizes'] = sizes;
      if (_groupsSig() != _initGroups) body['modifier_groups'] = groups;
    }

    final removeOld =
        _removePhoto && _photo == null && _s('image_url').isNotEmpty;
    if (removeOld) {
      body['image_url'] = null;
      body['image_original_url'] = null;
    }

    if (body.isEmpty && _photo == null) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_photo != null) {
        body['image_url'] = await _upload('product', _photo!, 'card.png');
        if (_sourceIsNew && _photoSource != null) {
          body['image_original_url'] =
          await _upload('original', _photoSource!, _photoName);
        }
      }
      final base = '${Api.baseUrl}/api/admin';
      final headers = Api.headers;
      final r = await (_isNew
          ? http.post(Uri.parse('$base/shops/${widget.shopId}/products'),
          headers: headers, body: jsonEncode(body))
          : http.patch(
          Uri.parse('$base/products/${widget.product!['id']}'),
          headers: headers,
          body: jsonEncode(body)))
          .timeout(const Duration(seconds: 15));
      try {
        _decode(r.statusCode, r.body);
      } catch (e) {
        throw Exception(
            'Сохранение товара (${r.statusCode}): ${e.toString().replaceFirst('Exception: ', '')}');
      }
      if (mounted) Navigator.pop(context, _isNew ? 'created' : 'saved');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ---------- «Цена от» ----------
  String _priceFrom() {
    double? v;
    for (final r in _sizes) {
      final p = _parse(r.price.text);
      if (p != null && (v == null || p < v)) v = p;
    }
    v ??= _parse(_price.text);
    if (v == null) return '—';
    return '${_fmt(v)} Руб';
  }

  // =====================================================================
  //                              ВИДЖЕТЫ
  // =====================================================================

  /// Одна общая ширина для шапки и блоков с формой.
  Widget _centered(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: child,
    ),
  );

  /// Белый блок-карточка.
  Widget _panel(Widget child) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(_wide ? 28 : 18),
    decoration: BoxDecoration(
      color: _card,
      borderRadius: BorderRadius.circular(_radius),
    ),
    child: child,
  );

  double get _labelWidth => _wide ? 108 : 96;

  /// Поле ввода: серая заливка, чёрная рамка в фокусе. Подпись — слева (см. _labeled).
  Widget _input(
      TextEditingController c, {
        String? hint,
        TextInputType? type,
        int lines = 1,
        String? suffix,
        FocusNode? focus,
        Widget? suffixIcon,
      }) {
    OutlineInputBorder border(Color color, [double w = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: w),
        );
    return TextField(
      controller: c,
      focusNode: focus,
      enabled: !_saving,
      keyboardType: type,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 8,
      onChanged: (_) => _touch(),
      style: const TextStyle(fontSize: 15, color: _ink),
      decoration: InputDecoration(
        hintText: hint,
        suffixText: suffix,
        suffixIcon: suffixIcon,
        isDense: true,
        filled: true,
        fillColor: _field,
        hintStyle: const TextStyle(color: _muted, fontSize: 15),
        suffixStyle: const TextStyle(color: _muted, fontSize: 14),
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        disabledBorder: border(Colors.transparent),
        focusedBorder: border(_accent, 1.5),
      ),
    );
  }

  /// Строка «Подпись:  [поле]» — подпись слева, поле справа.
  Widget _labeled(String label, Widget child,
      {bool top = false, double bottom = 18}) =>
      Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Row(
          crossAxisAlignment:
          top ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: _labelWidth,
              child: Padding(
                padding: EdgeInsets.only(top: top ? 15 : 0),
                child: Text('$label:',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: _ink)),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );

  /// Заголовок секции внутри блока.
  Widget _heading(String title, [String? hint]) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 19, fontWeight: FontWeight.w700, color: _ink)),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(hint,
                style: const TextStyle(
                    fontSize: 13, color: _muted, height: 1.3)),
          ),
      ],
    ),
  );

  Widget _addButton(String text, VoidCallback onTap) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: _saving ? null : onTap,
      style: TextButton.styleFrom(
        foregroundColor: _ink,
        backgroundColor: _field,
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(text,
          style:
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    ),
  );

  Widget _priceFromBlock() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Цена от',
          style: TextStyle(fontSize: 12, color: _muted)),
      Text(_priceFrom(),
          style: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
    ],
  );

  /// Главная кнопка — жёлтая, с чёрным текстом.
  Widget _saveButton() => ElevatedButton(
    onPressed: _saving ? null : _submit,
    style: ElevatedButton.styleFrom(
      backgroundColor: _accent,
      foregroundColor: Colors.white,
      disabledBackgroundColor: _accent.withAlpha(120),
      disabledForegroundColor: Colors.white70,
      elevation: 0,
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    child: _saving
        ? const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
            color: Colors.white, strokeWidth: 2.5))
        : Text(_isNew ? 'Добавить товар' : 'Сохранить',
        style: const TextStyle(
            fontSize: 14, fontWeight: FontWeight.w700)),
  );

  Widget _errorText() => Text(_error!,
      style: const TextStyle(fontSize: 13, color: _red, height: 1.3));

  // ---------- шапка (на сером фоне, по ширине блоков) ----------
  Widget _header() => Padding(
    padding: EdgeInsets.fromLTRB(_wide ? 32 : 8, _wide ? 24 : 8,
        _wide ? 32 : 8, _wide ? 8 : 0),
    child: _centered(Row(
      children: [
        Material(
          color: _card,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: 'Назад',
            icon: const Icon(Icons.arrow_back_rounded, color: _ink),
            onPressed: _saving ? null : () => Navigator.pop(context),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(_isNew ? 'Новый товар' : 'Редактирование товара',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: _wide ? 26 : 18,
                  fontWeight: FontWeight.w800,
                  color: _ink)),
        ),
        if (_wide) ...[
          if (_error != null)
            Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: _errorText(),
                )),
          _priceFromBlock(),
          const SizedBox(width: 24),
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            style: TextButton.styleFrom(
                foregroundColor: _ink, minimumSize: const Size(80, 46)),
            child: const Text('Отмена',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 180, height: 46, child: _saveButton()),
        ],
      ],
    )),
  );

  // ---------- фото: нажатие = заменить, крестик = убрать ----------
  bool get _hasImage =>
      _photo != null || (!_removePhoto && _s('image_url').isNotEmpty);

  Widget _photoPlaceholder() => const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_photo_alternate_outlined, size: 32, color: _muted),
          SizedBox(height: 6),
          Text('Загрузить', style: TextStyle(fontSize: 12, color: _muted)),
        ],
      ));

  Widget _photoThumb() {
    const size = 180.0;
    final Widget img;
    if (_photo != null) {
      img = Image.memory(_photo!, fit: BoxFit.cover);
    } else if (_hasImage) {
      img = Image.network(_s('image_url'),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _photoPlaceholder());
    } else {
      img = _photoPlaceholder();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: size,
          height: size / _cardAspect,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Material(
                  color: _field,
                  child: InkWell(
                    // есть фото — поправить кадр, нет — выбрать
                    onTap: _saving
                        ? null
                        : (_hasImage ? _editPhoto : _pickPhoto),
                    child: img,
                  ),
                ),
              ),
              if (_loadingSource)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white70,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                          color: _accent, strokeWidth: 2.5),
                    ),
                  ),
                ),
              if (_hasImage) ...[
                // заменить фото
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Tooltip(
                    message: 'Выбрать другое фото',
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 1,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _saving ? null : _pickPhoto,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.photo_camera_outlined,
                              size: 17, color: _ink),
                        ),
                      ),
                    ),
                  ),
                ),
                // убрать фото
                Positioned(
                  right: 10,
                  top: 10,
                  child: Tooltip(
                    message: 'Убрать фото',
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 1,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _saving ? null : _clearPhoto,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child:
                          Icon(Icons.close_rounded, size: 17, color: _ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _deleteButton() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: _saving ? null : () => Navigator.pop(context, 'delete'),
      style: TextButton.styleFrom(
        foregroundColor: _red,
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: const Icon(Icons.delete_outline_rounded, size: 18),
      label: const Text('Удалить товар',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    ),
  );

  // ---------- блок «Товар» ----------
  /// Категория: выпадающий список с поиском. Можно выбрать готовую
  /// или просто вписать новую — она создастся при сохранении.
  Widget _categoryField() {
    final typed = _category.text.trim();
    final exists = widget.categories
        .any((c) => c.toLowerCase() == typed.toLowerCase());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, box) {
          return RawAutocomplete<String>(
            textEditingController: _category,
            focusNode: _catFocus,
            optionsBuilder: (value) {
              final q = value.text.trim().toLowerCase();
              // пусто или категория уже выбрана — показываем весь список
              final showAll = q.isEmpty ||
                  widget.categories.any((c) => c.toLowerCase() == q);
              return widget.categories
                  .where((c) => showAll || c.toLowerCase().contains(q));
            },
            onSelected: (_) => _touch(),
            fieldViewBuilder: (context, ctrl, focus, onSubmit) => _input(
              ctrl,
              focus: focus,
              hint: 'Выберите или впишите новую',
              suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded,
                  color: _muted),
            ),
            optionsViewBuilder: (context, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  elevation: 6,
                  shadowColor: Colors.black26,
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints:
                    BoxConstraints(maxHeight: 280, maxWidth: box.maxWidth),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (context, i) {
                        final o = options.elementAt(i);
                        final highlighted =
                            AutocompleteHighlightedOption.of(context) == i;
                        final selected =
                            o.toLowerCase() == typed.toLowerCase();
                        return InkWell(
                          onTap: () => onSelected(o),
                          child: Container(
                            color: highlighted ? _field : null,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(o,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 15, color: _ink)),
                                ),
                                if (selected)
                                  const Icon(Icons.check_rounded,
                                      size: 18, color: _accent),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
        if (typed.isNotEmpty && !exists)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text('Будет создана новая категория «$typed»',
                style: const TextStyle(fontSize: 12, color: _muted)),
          ),
      ],
    );
  }

  Widget _productPanel() {
    final priceField = _labeled(
        'Цена',
        _input(_price,
            type: const TextInputType.numberWithOptions(decimal: true),
            suffix: 'Руб'));
    final weightField =
    _labeled('Вес / объём', _input(_weight, hint: '350 г'));

    // название + категория (+ кнопки категорий)
    final mainFields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labeled('Название', _input(_title, hint: 'Например: Маргарита')),
        _labeled('Категория', _categoryField(), top: true, bottom: 0),
      ],
    );

    return _panel(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Товар'),
        // фото слева, название и категория справа
        if (_wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _photoThumb(),
              const SizedBox(width: 28),
              Expanded(child: mainFields),
            ],
          )
        else ...[
          Align(alignment: Alignment.centerLeft, child: _photoThumb()),
          const SizedBox(height: 18),
          mainFields,
        ],
        const SizedBox(height: 24),
        const Divider(height: 1, color: _line),
        const SizedBox(height: 24),
        // цена и вес — в одну строку
        if (_wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: priceField),
              const SizedBox(width: 28),
              Expanded(child: weightField),
            ],
          )
        else ...[
          priceField,
          weightField,
        ],
        _labeled(
          'Описание',
          _input(_desc,
              hint: 'Состав, особенности...',
              type: TextInputType.multiline,
              lines: 4),
          top: true,
          bottom: _isNew ? 0 : 14,
        ),
        if (!_isNew) _deleteButton(),
      ],
    ));
  }

  // ---------- блоки «Размеры» и «Добавки» ----------
  /// Заголовки колонок таблицы — один раз над списком строк.
  Widget _pairHeader(String a, String b) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Row(
      children: [
        Expanded(
            flex: 3,
            child: Text(a,
                style: const TextStyle(fontSize: 13, color: _muted))),
        const SizedBox(width: 10),
        Expanded(
            flex: 2,
            child: Text(b,
                style: const TextStyle(fontSize: 13, color: _muted))),
        const SizedBox(width: 40),
      ],
    ),
  );

  Widget _pairRow(
      _Row r, {
        String? nameHint,
        String? priceHint,
        required VoidCallback onRemove,
      }) =>
      Padding(
        key: ObjectKey(r),
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(flex: 3, child: _input(r.name, hint: nameHint)),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _input(r.price,
                  hint: priceHint,
                  type: const TextInputType.numberWithOptions(decimal: true),
                  suffix: 'Руб'),
            ),
            SizedBox(
              width: 40,
              child: IconButton(
                tooltip: 'Убрать',
                padding: EdgeInsets.zero,
                onPressed: _saving ? null : onRemove,
                icon: const Icon(Icons.close_rounded, color: _muted, size: 20),
              ),
            ),
          ],
        ),
      );

  Widget _sizesBlock() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('Размеры'),
      if (_sizes.isNotEmpty) _pairHeader('Название', 'Цена'),
      for (final r in _sizes)
        _pairRow(
          r,
          nameHint: 'Например: Большая',
          priceHint: '0',
          onRemove: () => setState(() {
            _sizes.remove(r);
            _toDispose.add(r.dispose);
          }),
        ),
      const SizedBox(height: 2),
      _addButton(
          'Добавить размер', () => setState(() => _sizes.add(_Row()))),
    ],
  );

  Widget _groupBlock(_Group g) => Container(
    key: ObjectKey(g),
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(
              width: 76,
              child: Text('Группа:',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: _ink)),
            ),
            Expanded(child: _input(g.title, hint: 'Например: Соус')),
            SizedBox(
              width: 40,
              child: IconButton(
                tooltip: 'Удалить группу',
                padding: EdgeInsets.zero,
                onPressed: _saving
                    ? null
                    : () => setState(() {
                  _groups.remove(g);
                  _toDispose.add(g.dispose);
                }),
                icon: const Icon(Icons.delete_outline_rounded,
                    color: _muted, size: 21),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (g.options.isNotEmpty) _pairHeader('Опция', 'Доплата'),
        for (final o in g.options)
          _pairRow(
            o,
            nameHint: 'Например: Острый',
            priceHint: '0',
            onRemove: () => setState(() {
              g.options.remove(o);
              _toDispose.add(o.dispose);
            }),
          ),
        const SizedBox(height: 2),
        _addButton(
            'Добавить опцию', () => setState(() => g.options.add(_Row()))),
      ],
    ),
  );

  Widget _modsBlock() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading('Добавки и соусы'),
      for (final g in _groups) _groupBlock(g),
      _addButton('Добавить группу',
              () => setState(() => _groups.add(_Group(opts: [_Row()])))),
    ],
  );

  /// Правая колонка: два отдельных блока друг под другом.
  Widget _optionsColumn() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _panel(_sizesBlock()),
      const SizedBox(height: 20),
      _panel(_modsBlock()),
    ],
  );

  // ---------- нижняя панель (узкий экран) ----------
  Widget _bottomBar() => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    decoration: const BoxDecoration(
      color: _card,
      border: Border(top: BorderSide(color: _line)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _errorText()),
        Row(
          children: [
            _priceFromBlock(),
            const SizedBox(width: 16),
            Expanded(child: SizedBox(height: 48, child: _saveButton())),
          ],
        ),
      ],
    ),
  );

  // ---------- страница ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          _wide = c.maxWidth >= _wideFrom;
          final pad = _wide ? 32.0 : 12.0;

          // широкий экран: слева «Товар», справа «Размеры» и «Добавки»
          final Widget content = _wide
              ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 11, child: _productPanel()),
              const SizedBox(width: 20),
              Expanded(flex: 10, child: _optionsColumn()),
            ],
          )
              : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _productPanel(),
              const SizedBox(height: 16),
              _optionsColumn(),
            ],
          );

          return Column(
            children: [
              _header(),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 40),
                  child: _centered(content),
                ),
              ),
              if (!_wide) _bottomBar(),
            ],
          );
        }),
      ),
    );
  }
}


// =====================================================================
//                    РЕДАКТОР КАДРА ФОТО
// =====================================================================

/// Рисует фото в рамке: [zoom] = 1 — фото ровно закрывает рамку,
/// [offset] — сдвиг от центра.
class _PhotoPainter extends CustomPainter {
  final ui.Image image;
  final double zoom;
  final Offset offset;
  _PhotoPainter(this.image, this.zoom, this.offset);

  /// Размер фото на экране при данном размере рамки.
  static Size fitted(ui.Image img, Size frame, double zoom) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final s = math.max(frame.width / iw, frame.height / ih) * zoom;
    return Size(iw * s, ih * s);
  }

  /// Сдвиг не даёт фото отойти от краёв рамки (не будет пустых полос).
  static Offset clampOffset(ui.Image img, Size frame, double zoom, Offset o) {
    final f = fitted(img, frame, zoom);
    final mx = math.max(0.0, (f.width - frame.width) / 2);
    final my = math.max(0.0, (f.height - frame.height) / 2);
    return Offset(
        o.dx.clamp(-mx, mx).toDouble(), o.dy.clamp(-my, my).toDouble());
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = fitted(image, size, zoom);
    final center = Offset(size.width / 2, size.height / 2) + offset;
    final dst =
    Rect.fromCenter(center: center, width: f.width, height: f.height);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      old.image != image || old.zoom != zoom || old.offset != offset;
}

/// Окно «Фото на карточке»: двигаем и увеличиваем фото в рамке
/// и сразу видим, как оно будет выглядеть на карточке товара.
/// Возвращает обрезанный кадр (PNG) или null, если закрыли.
class _PhotoEditor extends StatefulWidget {
  final Uint8List bytes;
  final String title;
  final String price;
  const _PhotoEditor(
      {required this.bytes, required this.title, required this.price});

  @override
  State<_PhotoEditor> createState() => _PhotoEditorState();
}

class _PhotoEditorState extends State<_PhotoEditor> {
  ui.Image? _img;
  String? _error;
  double _zoom = 1;
  double _startZoom = 1;
  Offset _offset = Offset.zero;
  Size _frame = const Size(400, 400);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _img = frame.image);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось открыть изображение');
    }
  }

  void _setZoom(double z) {
    final img = _img;
    if (img == null) return;
    _zoom = z.clamp(1.0, 5.0).toDouble();
    _offset = _PhotoPainter.clampOffset(img, _frame, _zoom, _offset);
  }

  void _reset() => setState(() {
    _zoom = 1;
    _offset = Offset.zero;
  });

  Future<void> _done() async {
    final img = _img;
    if (img == null || _busy) return;
    setState(() => _busy = true);
    try {
      const outW = 1200.0;
      final out = Size(outW, outW / _cardAspect);
      final k = outW / _frame.width;
      final rec = ui.PictureRecorder();
      _PhotoPainter(img, _zoom, _offset * k).paint(Canvas(rec), out);
      final pic = rec.endRecording();
      final res = await pic.toImage(out.width.round(), out.height.round());
      final data = await res.toByteData(format: ui.ImageByteFormat.png);
      res.dispose();
      pic.dispose();
      if (data == null) throw Exception('empty');
      if (!mounted) return;
      Navigator.pop(context, data.buffer.asUint8List());
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Не удалось сохранить кадр';
        });
      }
    }
  }

  // карточка товара — как её увидит клиент
  Widget _cardPreview(ui.Image? img) {
    const cw = 190.0;
    final k = cw / _frame.width;
    return Container(
      width: cw,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius:
            const BorderRadius.vertical(top: Radius.circular(15)),
            child: SizedBox(
              width: cw,
              height: cw / _cardAspect,
              child: img == null
                  ? const ColoredBox(color: _field)
                  : CustomPaint(
                  painter: _PhotoPainter(img, _zoom, _offset * k)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
                const SizedBox(height: 4),
                Text(widget.price,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;
    final fw = sw >= 760 ? 400.0 : math.min(sw - 96, 360.0);
    _frame = Size(fw, fw / _cardAspect);
    final img = _img;

    final Widget frame = img == null
        ? SizedBox(
      width: _frame.width,
      height: _frame.height,
      child: Center(
        child: _error != null
            ? Text(_error!,
            style: const TextStyle(color: _red, fontSize: 13))
            : const CircularProgressIndicator(
            color: _accent, strokeWidth: 2.5),
      ),
    )
        : Listener(
      // колёсико мыши — масштаб
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          setState(() =>
              _setZoom(_zoom * (e.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1)));
        }
      },
      child: GestureDetector(
        onScaleStart: (_) => _startZoom = _zoom,
        onScaleUpdate: (d) => setState(() {
          _setZoom(_startZoom * d.scale);
          _offset = _PhotoPainter.clampOffset(
              img, _frame, _zoom, _offset + d.focalPointDelta);
        }),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: _frame.width,
              height: _frame.height,
              child: CustomPaint(
                  painter: _PhotoPainter(img, _zoom, _offset)),
            ),
          ),
        ),
      ),
    );

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Фото на карточке',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: 32,
                runSpacing: 24,
                children: [
                  frame,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Так будет на карточке',
                          style: TextStyle(fontSize: 13, color: _muted)),
                      const SizedBox(height: 8),
                      _cardPreview(img),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Icon(Icons.zoom_out_rounded, color: _muted, size: 20),
                  Expanded(
                    child: Slider(
                      value: _zoom,
                      min: 1,
                      max: 5,
                      activeColor: _accent,
                      inactiveColor: _line,
                      onChanged:
                      img == null ? null : (v) => setState(() => _setZoom(v)),
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, color: _muted, size: 20),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: img == null ? null : _reset,
                    style: TextButton.styleFrom(foregroundColor: _ink),
                    child: const Text('Сбросить',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              if (_error != null && img != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_error!,
                      style: const TextStyle(fontSize: 13, color: _red)),
                ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                        foregroundColor: _ink,
                        minimumSize: const Size(80, 46)),
                    child: const Text('Отмена',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 150,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: (img == null || _busy) ? null : _done,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: _accent.withAlpha(120),
                        disabledForegroundColor: Colors.white70,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _busy
                          ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5))
                          : const Text('Готово',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}св