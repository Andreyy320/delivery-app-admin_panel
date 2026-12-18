import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'admin_products_screen.dart';
import 'api.dart';

class AdminShopsScreen extends StatefulWidget {
  final String currentAdminName;

  const AdminShopsScreen({
    super.key,
    required this.currentAdminName,
  });

  @override
  State<AdminShopsScreen> createState() => _AdminShopsScreenState();
}

class _AdminShopsScreenState extends State<AdminShopsScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _green = Color(0xFF3FA66B);
  static const _red = Color(0xFFD64545);
  static const _accent = Color(0xFFF26B1D);
  static const _accentText = Color(0xFFB94A08);
  static const _field = Color(0xFFF2F1EF);

  String _searchQuery = '';
  String _filterStatus = 'all'; // 'all', 'active', 'disabled'
  String _selectedCategoryKey = 'all';
  final TextEditingController _searchController = TextEditingController();

  // веб: поля поиска под заголовками колонок
  final Map<String, TextEditingController> _colCtrl = {
    'name': TextEditingController(),
    'category': TextEditingController(),
    'address': TextEditingController(),
    'status': TextEditingController(),
  };
  bool get _hasColQuery => _colCtrl.values.any((c) => c.text.trim().isNotEmpty);

  List<Map<String, dynamic>> _shops = [];
  bool _loading = true;
  String? _error;

  // Полные названия (для карточек)
  final Map<String, String> _translations = {
    'restaurant': 'Ресторан',
    'product': 'Продуктовый магазин',
    'svetok': 'Цветочный магазин',
    'electronika': 'Магазин электроники и техники',
    'apteka': 'Аптека',
    'odejda': 'Магазин одежды',
    'stroimaterial': 'Строй магазины',
  };

  // Короткие названия (для фильтров)
  final Map<String, String> _shortLabels = {
    'restaurant': 'Рестораны',
    'product': 'Продукты',
    'svetok': 'Цветы',
    'electronika': 'Электроника',
    'apteka': 'Аптеки',
    'odejda': 'Одежда',
    'stroimaterial': 'Стройматериалы',
  };

  String _translateCategory(String rawCategory) {
    final lowerKey = rawCategory.toLowerCase().trim();
    return _translations[lowerKey] ??
        (rawCategory.isNotEmpty
            ? rawCategory[0].toUpperCase() + rawCategory.substring(1)
            : 'Категория');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final c in _colCtrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- СЕРВЕР ----------
  String _errText(http.Response r) {
    String msg = 'Ошибка сервера (${r.statusCode})';
    try {
      final b = jsonDecode(r.body);
      if (b is Map && b['error'] != null) msg = b['error'].toString();
    } catch (_) {}
    return msg;
  }

  Future<void> _load({bool spinner = true}) async {
    if (spinner) setState(() => _loading = true);
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/shops'), headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception(_errText(r));
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final list = (body['shops'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _shops = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _toggle(Map<String, dynamic> shop, bool value) async {
    final old = shop['is_active'] == true;
    setState(() => shop['is_active'] = value); // сразу показываем
    try {
      final r = await http
          .patch(Uri.parse('${Api.baseUrl}/api/admin/shops/${shop['id']}/active'),
          headers: Api.headers, body: jsonEncode({'is_active': value}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception(_errText(r));
    } catch (e) {
      if (!mounted) return;
      setState(() => shop['is_active'] = old); // откат
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: _red,
        content: Text(e.toString().replaceFirst('Exception: ', '')),
      ));
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: _ink,
      content: Text(text),
    ));
  }

  InputDecoration _fieldDecoration(String label, {String? hint}) {
    final b = UnderlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: _muted),
      floatingLabelStyle: const TextStyle(color: _accentText),
      hintStyle: const TextStyle(color: _muted, fontSize: 13),
      filled: true,
      fillColor: _field,
      contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      border: b,
      enabledBorder: b,
      disabledBorder: b,
      focusedBorder: b,
    );
  }

  // Строка формы: название слева, рядом плашка со значением
  Widget _editRow(String label, Widget field, {bool last = false}) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 8),
    child: Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(label,
              style: const TextStyle(fontSize: 14, color: _muted)),
        ),
        Expanded(child: field),
      ],
    ),
  );

  InputDecoration _rowDecoration([String hint = 'Не указано']) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
          color: _muted, fontSize: 14, fontWeight: FontWeight.w400),
      filled: true,
      fillColor: _field,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: b(Colors.transparent),
      enabledBorder: b(Colors.transparent),
      disabledBorder: b(Colors.transparent),
      focusedBorder: b(_accent),
    );
  }

  // Белый блок внутри шторки
  Widget _sheetBlock(String title, List<Widget> children) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );

  // ---------- ДОСТУП ВЛАДЕЛЬЦА БРЕНДА ----------
  String _randomPassword() {
    const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    return List.generate(10, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _snack('Скопировано');
  }

  Widget _copyRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: _muted, size: 20),
            onPressed: () => _copyText(value),
          ),
        ],
      ),
    );
  }

  Future<void> _showOwnerAccessDialog(Map<String, dynamic> shop) async {
    final brandId = shop['brand_id'];
    String currentLogin = '';
    String brandName = (shop['name'] ?? '').toString();
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/brands'), headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final list = (jsonDecode(r.body)['brands'] as List? ?? []);
        for (final b in list) {
          if (b is Map && b['id'] == brandId) {
            currentLogin = (b['login'] ?? '').toString();
            brandName = (b['name'] ?? brandName).toString();
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;

    final loginC = TextEditingController(text: currentLogin);
    final passC = TextEditingController(text: _randomPassword());
    bool saving = false;
    String? err;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setD) {
          Future<void> submit() async {
            final login = loginC.text.trim();
            final pass = passC.text.trim();
            if (currentLogin.isEmpty && login.isEmpty) {
              setD(() => err = 'У владельца ещё нет логина, введите его');
              return;
            }
            if (login.isNotEmpty &&
                (login.length < 3 || login.contains(RegExp(r'\s')))) {
              setD(() => err = 'Логин: от 3 символов, без пробелов');
              return;
            }
            if (pass.length < 8) {
              setD(() => err = 'Пароль: минимум 8 символов');
              return;
            }
            setD(() {
              saving = true;
              err = null;
            });
            try {
              final r = await http
                  .post(
                  Uri.parse('${Api.baseUrl}/api/admin/brands/$brandId/credentials'),
                  headers: Api.headers,
                  body: jsonEncode({
                    'password': pass,
                    if (login.isNotEmpty && login != currentLogin) 'login': login,
                  }))
                  .timeout(const Duration(seconds: 15));
              if (r.statusCode != 200) throw Exception(_errText(r));
              if (dctx.mounted) Navigator.pop(dctx);
              _showOwnerAccessIssued(
                  brandName, login.isNotEmpty ? login : currentLogin, pass);
            } catch (e) {
              if (dctx.mounted) {
                setD(() {
                  saving = false;
                  err = e.toString().replaceFirst('Exception: ', '');
                });
              }
            }
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text('Доступ владельца',
                style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(brandName,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: loginC,
                    enabled: !saving,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) {
                      if (err != null) setD(() => err = null);
                    },
                    decoration: _fieldDecoration('Логин владельца'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passC,
                    enabled: !saving,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) {
                      if (err != null) setD(() => err = null);
                    },
                    decoration: _fieldDecoration('Новый пароль'),
                  ),
                  TextButton.icon(
                    onPressed:
                    saving ? null : () => setD(() => passC.text = _randomPassword()),
                    icon: const Icon(Icons.autorenew_rounded, size: 18, color: _ink),
                    label: const Text('Сгенерировать пароль',
                        style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    child: err == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(err!,
                          style: const TextStyle(
                              fontSize: 13, color: _red, height: 1.3)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Старый пароль перестанет работать, а владелец выйдет из приложения. '
                        'После сохранения пароль не показывается, передайте его заранее.',
                    style: TextStyle(fontSize: 12, color: _muted, height: 1.3),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dctx),
                child: const Text('Отмена',
                    style: TextStyle(color: _muted, fontWeight: FontWeight.w600)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  disabledBackgroundColor: _accent.withAlpha(130),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: saving ? null : submit,
                child: saving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
                    : const Text('Сохранить',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showOwnerAccessIssued(String brandName, String login, String pass) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Доступ обновлён',
            style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Передайте данные. Пароль больше не покажется.',
                style: TextStyle(color: _muted)),
            const SizedBox(height: 14),
            _copyRow('Логин', login),
            const SizedBox(height: 8),
            _copyRow('Пароль', pass),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _copyText('$brandName\nЛогин: $login\nПароль: $pass'),
            child: const Text('Скопировать всё',
                style: TextStyle(color: _muted, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: const Text('Готово',
                style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // Телефон: шторка снизу. Веб: окно по центру экрана.
  Future<T?> _showAdaptiveSheet<T>({required WidgetBuilder builder}) {
    if (!_wide) {
      return showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: builder,
      );
    }
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: builder(ctx),
          ),
        ),
      ),
    );
  }

  Future<void> _showEditSheet(Map<String, dynamic> shop) {
    String s(dynamic v) => v == null ? '' : v.toString().trim();

    final nameC = TextEditingController(text: s(shop['name']));
    final phoneC = TextEditingController(text: s(shop['phone']));
    final timeC = TextEditingController(text: s(shop['time']));
    final latC = TextEditingController(text: s(shop['lat']));
    final lngC = TextEditingController(text: s(shop['lng']));
    final branchC = TextEditingController(text: s(shop['branch_name']));
    final addressC = TextEditingController(text: s(shop['address']));

    final currentCat = s(shop['category']).toLowerCase();
    final catKeys = [..._translations.keys];
    if (currentCat.isNotEmpty && !catKeys.contains(currentCat)) {
      catKeys.add(currentCat); // тип, которого нет в словаре, не теряем
    }
    String? category = currentCat.isEmpty ? null : currentCat;

    bool saving = false;
    String? formError;

    return _showAdaptiveSheet(
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          Future<void> submit() async {
            final name = nameC.text.trim();
            if (name.isEmpty) {
              setSheet(() => formError = 'Введите название заведения');
              return;
            }

            double? lat, lng;
            final latT = latC.text.trim().replaceAll(',', '.');
            final lngT = lngC.text.trim().replaceAll(',', '.');
            if (latT.isNotEmpty || lngT.isNotEmpty) {
              lat = double.tryParse(latT);
              lng = double.tryParse(lngT);
              if (lat == null || lng == null) {
                setSheet(() =>
                formError = 'Координаты: введите два числа, широту и долготу');
                return;
              }
            }

            // отправляем только то, что реально изменилось
            final body = <String, dynamic>{};
            if (name != s(shop['name'])) body['name'] = name;
            if (phoneC.text.trim() != s(shop['phone'])) {
              body['phone'] = phoneC.text.trim();
            }
            if (branchC.text.trim() != s(shop['branch_name'])) {
              body['branch_name'] = branchC.text.trim();
            }
            if (addressC.text.trim() != s(shop['address'])) {
              body['address'] = addressC.text.trim();
            }
            if (timeC.text.trim() != s(shop['time'])) {
              body['time'] = timeC.text.trim();
            }
            if (category != null && category != currentCat) {
              body['category'] = category;
            }
            if (lat != null && lng != null) {
              final oldLat = double.tryParse(s(shop['lat']));
              final oldLng = double.tryParse(s(shop['lng']));
              if (lat != oldLat || lng != oldLng) {
                body['lat'] = lat;
                body['lng'] = lng;
              }
            }

            if (body.isEmpty) {
              Navigator.pop(sheetCtx); // менять нечего
              return;
            }

            setSheet(() {
              saving = true;
              formError = null;
            });

            try {
              final r = await http
                  .patch(Uri.parse('${Api.baseUrl}/api/admin/shops/${shop['id']}'),
                  headers: Api.headers, body: jsonEncode(body))
                  .timeout(const Duration(seconds: 15));
              if (r.statusCode != 200) throw Exception(_errText(r));
              if (!mounted) return;
              setState(() => shop.addAll(body));
              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
              _snack('Сохранено');
            } catch (e) {
              if (sheetCtx.mounted) {
                setSheet(() {
                  saving = false;
                  formError = e.toString().replaceFirst('Exception: ', '');
                });
              }
            }
          }

          void clearError() {
            if (formError != null) setSheet(() => formError = null);
          }

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetCtx).size.height * 0.9,
              ),
              decoration: const BoxDecoration(
                color: _bg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_wide) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                            color: _line, borderRadius: BorderRadius.circular(10)),
                      ),
                    ] else
                      const SizedBox(height: 14),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Изменить заведение',
                                      style: TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                          color: _ink),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Закрыть',
                                    onPressed: saving ? null : () => Navigator.pop(sheetCtx),
                                    icon: const Icon(Icons.close_rounded, color: _muted),
                                  ),
                                ],
                              ),
                            ),
                            _sheetBlock('Основное', [
                              _editRow('Название', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: nameC,
                                enabled: !saving,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              )),
                              _editRow('Тип', DropdownButtonFormField<String>(
                                value: category,
                                isExpanded: true,
                                dropdownColor: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                icon: const Icon(Icons.keyboard_arrow_down_rounded,
                                    color: _muted),
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                decoration: _rowDecoration(),
                                items: catKeys
                                    .map((k) => DropdownMenuItem(
                                  value: k,
                                  child: Text(_translateCategory(k),
                                      overflow: TextOverflow.ellipsis),
                                ))
                                    .toList(),
                                onChanged: saving
                                    ? null
                                    : (v) => setSheet(() {
                                  category = v;
                                  formError = null;
                                }),
                              ), last: true),
                            ]),
                            _sheetBlock('Точка', [
                              _editRow('Район', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: branchC,
                                enabled: !saving,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration('Например: Балка'),
                              )),
                              _editRow('Адрес', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: addressC,
                                enabled: !saving,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              )),
                              _editRow('Телефон', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: phoneC,
                                enabled: !saving,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              )),
                              _editRow('Время работы', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: timeC,
                                enabled: !saving,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              )),
                              _editRow('Широта', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: latC,
                                enabled: !saving,
                                keyboardType: const TextInputType
                                    .numberWithOptions(decimal: true, signed: true),
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              )),
                              _editRow('Долгота', TextField(
                                cursorColor: _accent,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
                                controller: lngC,
                                enabled: !saving,
                                keyboardType: const TextInputType
                                    .numberWithOptions(decimal: true, signed: true),
                                onChanged: (_) => clearError(),
                                decoration: _rowDecoration(),
                              ), last: true),
                            ]),
                            if (shop['brand_id'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Material(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    enabled: !saving,
                                    leading: const Icon(Icons.key_rounded, color: _ink, size: 20),
                                    title: const Text('Доступ владельца бренда',
                                        style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: _ink)),
                                    trailing: const Icon(Icons.chevron_right_rounded, color: _muted),
                                    onTap: () => _showOwnerAccessDialog(shop),
                                  ),
                                ),
                              ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              child: formError == null
                                  ? const SizedBox(width: double.infinity)
                                  : Padding(
                                padding:
                                const EdgeInsets.only(top: 14, left: 2),
                                child: Text(
                                  formError!,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: _red,
                                      height: 1.3),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: saving ? null : submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            disabledBackgroundColor: _accent.withAlpha(130),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: saving
                              ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2.5),
                          )
                              : const Text('Сохранить',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------- ХЕЛПЕРЫ ----------
  int get _activeCount => _shops.where((s) => s['is_active'] == true).length;

  int _statusCount(String id) {
    if (id == 'all') return _shops.length;
    if (id == 'active') return _activeCount;
    return _shops.length - _activeCount;
  }

  // широкий режим (веб / десктоп)
  bool get _wide => MediaQuery.of(context).size.width >= 900;
  double get _hPad => _wide ? 32 : 20;

  // значение колонки для поиска (в нижнем регистре)
  String _colValue(Map<String, dynamic> shop, String col) {
    switch (col) {
      case 'name':
        return (shop['name'] ?? '').toString().toLowerCase();
      case 'category':
        final raw = (shop['category'] ?? '').toString().toLowerCase().trim();
        return '${_translateCategory(raw)} ${_shortLabels[raw] ?? ''} $raw'
            .toLowerCase();
      case 'address':
        return '${shop['branch_name'] ?? ''} ${shop['address'] ?? ''}'
            .toLowerCase();
      default:
        return shop['is_active'] == true
            ? 'работает работают активно'
            : 'отключено отключён';
    }
  }

  List<Map<String, dynamic>> _filtered() {
    return _shops.where((data) {
      final name = (data['name'] ?? 'Без названия').toString().toLowerCase();
      final bool isActive = data['is_active'] == true;
      final rawCategory = (data['category'] ?? '').toString().toLowerCase().trim();

      if (_filterStatus == 'active' && !isActive) return false;
      if (_filterStatus == 'disabled' && isActive) return false;
      if (_selectedCategoryKey != 'all' && rawCategory != _selectedCategoryKey) {
        return false;
      }
      final branch = (data['branch_name'] ?? '').toString().toLowerCase();
      final addr = (data['address'] ?? '').toString().toLowerCase();
      final matchesTop = name.contains(_searchQuery) ||
          branch.contains(_searchQuery) ||
          addr.contains(_searchQuery);
      if (!matchesTop) return false;
      for (final e in _colCtrl.entries) {
        final raw = e.value.text.trim().toLowerCase();
        if (raw.isEmpty) continue;
        if (!_colValue(data, e.key).contains(raw)) return false;
      }
      return true;
    }).toList();
  }

  // Группировка точек по бренду. Точки без brand_id остаются отдельными.
  List<List<Map<String, dynamic>>> _groupByBrand(List<Map<String, dynamic>> shops) {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final s in shops) {
      final bid = s['brand_id'];
      final key = bid == null ? 'solo_${s['id']}' : 'brand_$bid';
      map.putIfAbsent(key, () => []).add(s);
    }
    return map.values.toList();
  }

  String _pointsWord(int n) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return '$n точка';
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return '$n точки';
    return '$n точек';
  }

  Future<void> _toggleAll(List<Map<String, dynamic>> group, bool value) async {
    for (final p in group) {
      if ((p['is_active'] == true) != value) await _toggle(p, value);
    }
  }

  // ---------- ЭКРАН ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
            BoxConstraints(maxWidth: _wide ? double.infinity : 760),
            child: Column(
              children: [
                _buildHeader(),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _squareButton({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _line),
      ),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: _ink, size: 21),
        onPressed: onTap,
      ),
    );
  }

  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );

  Widget _buildHeader() {
    final subtitle = _loading
        ? 'Управление заведениями'
        : 'Работают: $_activeCount из ${_shops.length}';

    return Padding(
      padding: EdgeInsets.fromLTRB(_hPad, 16, _hPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (Navigator.canPop(context))
                _squareButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Назад',
                  onTap: () => Navigator.maybePop(context),
                ),
              const Spacer(),
              _squareButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Обновить',
                onTap: () => _load(),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Заведения',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: _ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(fontSize: 15, color: _muted)),
          const SizedBox(height: 16),
          if (!_wide)
            TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 15, color: _ink),
              onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Название, район или адрес',
                hintStyle: const TextStyle(color: _muted),
                prefixIcon: const Icon(Icons.search_rounded, color: _muted),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.close_rounded, color: _muted, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
                border: _border(_line),
                enabledBorder: _border(_line),
                focusedBorder: _border(_ink, 1.5),
              ),
            ),
          const SizedBox(height: 12),
          _buildStatusChips(),
          const SizedBox(height: 8),
          _wide
              ? Row(
            children: [
              Expanded(child: _buildCategoryChips()),
              if (_hasColQuery)
                TextButton.icon(
                  onPressed: () => setState(() {
                    for (final c in _colCtrl.values) {
                      c.clear();
                    }
                  }),
                  icon: const Icon(Icons.close_rounded,
                      size: 16, color: _muted),
                  label: const Text('Сбросить фильтры',
                      style: TextStyle(
                          color: _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          )
              : _buildCategoryChips(),
        ],
      ),
    );
  }

  Widget _buildStatusChips() {
    final types = [
      {'id': 'all', 'name': 'Все'},
      {'id': 'active', 'name': 'Активные'},
      {'id': 'disabled', 'name': 'Отключённые'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: types.map((t) {
          final id = t['id']!;
          final isSel = _filterStatus == id;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _filterStatus = id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 20, 4),
              child: IntrinsicWidth(
                child: Column(
                  children: [
                    Text(
                      '${t['name']} ${_statusCount(id)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isSel ? _ink : _muted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 2,
                      color: isSel ? _accent : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryChips() {
    final entries = <MapEntry<String, String>>[
      const MapEntry('all', 'Все типы'),
      ..._translations.keys.map(
            (k) => MapEntry(k, _shortLabels[k] ?? _translations[k]!),
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: entries.map((e) {
          final isSel = _selectedCategoryKey == e.key;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedCategoryKey = e.key),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 18, 4),
              child: IntrinsicWidth(
                child: Column(
                  children: [
                    Text(
                      e.value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isSel ? _ink : _muted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      height: 2,
                      color: isSel ? _accent : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _ink, strokeWidth: 2.5));
    }
    if (_error != null && _shops.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 40, color: _muted),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 15)),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => _load(),
                child: const Text('Повторить',
                    style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );
    }
    final list = RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: _buildShopsList(_filtered()),
    );
    if (!_wide) return list;
    return Column(
      children: [
        _buildColumnHeader(),
        Expanded(child: list),
      ],
    );
  }

  Widget _buildShopsList(List<Map<String, dynamic>> filtered) {
    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Icon(Icons.storefront_outlined, size: 40, color: _muted),
          SizedBox(height: 12),
          Center(
            child: Text('Заведения не найдены',
                style: TextStyle(color: _muted, fontSize: 15)),
          ),
        ],
      );
    }

    final groups = _groupByBrand(filtered);
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(_hPad, _wide ? 4 : 8, _hPad, 32),
      itemCount: groups.length,
      itemBuilder: (context, index) => _wide
          ? _buildBrandRow(groups[index])
          : _buildBrandCard(groups[index]),
    );
  }

  // ---------- ВЕБ: ШАПКА ТАБЛИЦЫ С ПОЛЯМИ ПОИСКА ----------
  static const double _wStatus = 150;

  Widget _buildColumnHeader() {
    // подпись колонки сверху, под ней поле поиска с линией
    Widget filterCell(String col, String title) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: _muted),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 40,
          child: TextField(
            controller: _colCtrl.putIfAbsent(col, () => TextEditingController()),
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            cursorColor: _accent,
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: const InputDecoration(
              hintText: 'Поиск',
              hintStyle: TextStyle(color: _muted, fontSize: 14),
              suffixIcon: Icon(Icons.search_rounded, size: 18, color: _muted),
              suffixIconConstraints:
              BoxConstraints(minWidth: 24, minHeight: 24),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: _accent, width: 1.5)),
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(_hPad, 4, _hPad, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: filterCell('name', 'Заведение')),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: filterCell('category', 'Тип')),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: filterCell('address', 'Район и адрес')),
            const SizedBox(width: 12),
            SizedBox(width: _wStatus, child: filterCell('status', 'Статус')),
            const SizedBox(width: 12),
            const SizedBox(width: 24), // место под стрелку в строке
          ],
        ),
      ),
    );
  }

  // ---------- ВЕБ: СТРОКА ТАБЛИЦЫ (тот же бренд, что и карточка) ----------
  Widget _buildBrandRow(List<Map<String, dynamic>> group) {
    final first = group.first;
    final name = (first['name'] ?? 'Заведение без имени').toString();
    final category = _translateCategory((first['category'] ?? 'general').toString());
    final activeCount = group.where((s) => s['is_active'] == true).length;
    final anyActive = activeCount > 0;

    String address;
    if (group.length == 1) {
      final branch = (first['branch_name'] ?? '').toString().trim();
      final addr = (first['address'] ?? '').toString().trim();
      address = [branch, addr].where((t) => t.isNotEmpty).join(', ');
    } else {
      address = _pointsWord(group.length);
    }
    final status = group.length == 1
        ? (anyActive ? 'Работает' : 'Отключено')
        : 'Работают $activeCount из ${group.length}';

    Widget cell(String t, {Color? color}) => Text(
      t.isEmpty ? '—' : t,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: 14, color: t.isEmpty ? _muted : (color ?? _ink)),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showBrandSheet(group),
          child: SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Opacity(
                      opacity: anyActive ? 1 : 0.6,
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: _bg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.storefront_rounded,
                                color: _ink, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Opacity(
                        opacity: anyActive ? 1 : 0.6, child: cell(category)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Opacity(
                        opacity: anyActive ? 1 : 0.6, child: cell(address)),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: _wStatus,
                    child: cell(status, color: anyActive ? _green : _muted),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.chevron_right_rounded, color: _muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- КАРТОЧКА БРЕНДА В СПИСКЕ ----------
  Widget _buildBrandCard(List<Map<String, dynamic>> group) {
    final first = group.first;
    final name = (first['name'] ?? 'Заведение без имени').toString();
    final category = _translateCategory((first['category'] ?? 'general').toString());
    final activeCount = group.where((s) => s['is_active'] == true).length;
    final anyActive = activeCount > 0;

    String sub;
    if (group.length == 1) {
      final branch = (first['branch_name'] ?? '').toString().trim();
      final addr = (first['address'] ?? '').toString().trim();
      sub = [branch, addr].where((t) => t.isNotEmpty).join(', ');
      if (!anyActive) {
        sub = sub.isEmpty ? 'Отключено' : '$sub, отключено';
      }
    } else {
      sub = '${_pointsWord(group.length)}, работают $activeCount';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: _line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showBrandSheet(group),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              children: [
                Opacity(
                  opacity: anyActive ? 1 : 0.5,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.storefront_rounded, color: _ink, size: 24),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Opacity(
                    opacity: anyActive ? 1 : 0.6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _ink)),
                        const SizedBox(height: 3),
                        Text(category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: _muted)),
                        if (sub.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _ink)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: _muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- ШТОРКА БРЕНДА: ТОЧКИ-АККОРДЕОН ----------
  void _showBrandSheet(List<Map<String, dynamic>> group) {
    final first = group.first;
    final name = (first['name'] ?? 'Заведение').toString();
    final category = _translateCategory((first['category'] ?? 'general').toString());
    dynamic openId = group.length == 1 ? first['id'] : null;

    _showAdaptiveSheet(
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          Widget block({required Widget child}) => Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
            ),
            child: child,
          );

          Widget row(String label, String value) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 90,
                  child: Text(label,
                      style: const TextStyle(fontSize: 14, color: _muted)),
                ),
                Expanded(
                  child: Text(
                    value.isEmpty ? 'Не указано' : value,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: value.isEmpty ? _red : _ink,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          );

          Widget softButton(String text, IconData icon, VoidCallback onTap) {
            return Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: onTap,
                  icon: Icon(icon, size: 18),
                  label: Text(text,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _ink,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            );
          }

          Widget pointTile(Map<String, dynamic> p) {
            final isOpen = openId == p['id'];
            final active = p['is_active'] == true;
            final branch = (p['branch_name'] ?? '').toString().trim();
            final addr = (p['address'] ?? '').toString().trim();
            final rawPhone = (p['phone'] ?? '').toString().trim();
            final title = branch.isNotEmpty
                ? branch
                : (addr.isNotEmpty ? addr : 'Точка №${p['id']}');

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: _field,
                borderRadius: BorderRadius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  InkWell(
                    onTap: () =>
                        setSheet(() => openId = isOpen ? null : p['id']),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title,
                                    maxLines: isOpen ? 3 : 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: _ink)),
                                if (branch.isNotEmpty && addr.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(addr,
                                      maxLines: isOpen ? 3 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 13, color: _muted)),
                                ],
                              ],
                            ),
                          ),
                          if (!active)
                            const Text('Отключено',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _muted)),
                          AnimatedRotation(
                            turns: isOpen ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: const Icon(Icons.keyboard_arrow_down_rounded,
                                color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isOpen)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: Column(
                        children: [
                          const Divider(
                              height: 1, thickness: 1.5, color: Colors.white),
                          const SizedBox(height: 8),
                          if (addr.isEmpty) row('Адрес', addr),
                          row('Телефон',
                              rawPhone.isEmpty ? '' : formatPhone(rawPhone)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Expanded(
                                child: Text('Заведение работает',
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: _ink)),
                              ),
                              Switch(
                                value: active,
                                onChanged: (v) async {
                                  final f = _toggle(p, v);
                                  setSheet(() {});
                                  await f;
                                  if (sheetCtx.mounted) setSheet(() {});
                                },
                                activeColor: Colors.white,
                                activeTrackColor: _green,
                                inactiveThumbColor: Colors.white,
                                inactiveTrackColor: _line,
                                trackOutlineColor:
                                WidgetStateProperty.all(Colors.transparent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              softButton('Меню', Icons.menu_book_outlined, () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AdminProductsScreen(
                                      shopId: p['id'],
                                      shopName: (p['name'] ?? name).toString(),
                                    ),
                                  ),
                                );
                              }),
                              const SizedBox(width: 10),
                              softButton('Изменить', Icons.edit_outlined,
                                      () async {
                                    await _showEditSheet(p);
                                    if (sheetCtx.mounted) setSheet(() {});
                                  }),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          }

          final anyOn = group.any((s) => s['is_active'] == true);

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.92,
            ),
            decoration: const BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_wide) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: _line, borderRadius: BorderRadius.circular(10)),
                  ),
                ] else
                  const SizedBox(height: 14),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(
                        12, 0, 12, MediaQuery.of(sheetCtx).padding.bottom + 16),
                    children: [
                      block(
                        child: Row(
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: _bg,
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: const Icon(Icons.storefront_rounded,
                                  color: _muted, size: 26),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Заведение',
                                      style: TextStyle(
                                          fontSize: 13, color: _muted)),
                                  const SizedBox(height: 2),
                                  Text(name,
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        color: _ink,
                                        letterSpacing: -0.8,
                                        height: 1.1,
                                      )),
                                  const SizedBox(height: 4),
                                  Text(
                                      '$category, ${_pointsWord(group.length)}',
                                      style: const TextStyle(
                                          fontSize: 14, color: _muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      block(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Точки',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: _ink,
                                  letterSpacing: -0.5,
                                  height: 1.1,
                                )),
                            const SizedBox(height: 14),
                            for (final p in group) pointTile(p),
                            if (group.length > 1)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () async {
                                    if (anyOn) {
                                      final ok = await showDialog<bool>(
                                        context: sheetCtx,
                                        builder: (dctx) => AlertDialog(
                                          backgroundColor: Colors.white,
                                          surfaceTintColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                              BorderRadius.circular(22)),
                                          title: const Text(
                                              'Отключить все точки?',
                                              style: TextStyle(
                                                  fontWeight:
                                                  FontWeight.w800,
                                                  color: _ink)),
                                          content: Text(
                                            '«$name» перестанет принимать заказы на всех точках.',
                                            style: const TextStyle(
                                                color: _muted),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dctx, false),
                                              child: const Text('Нет',
                                                  style: TextStyle(
                                                      color: _ink,
                                                      fontWeight:
                                                      FontWeight.w600)),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dctx, true),
                                              child: const Text('Отключить',
                                                  style: TextStyle(
                                                      color: _red,
                                                      fontWeight:
                                                      FontWeight.w700)),
                                            ),
                                          ],
                                        ),
                                      ) ??
                                          false;
                                      if (!ok) return;
                                    }
                                    final f = _toggleAll(group, !anyOn);
                                    setSheet(() {});
                                    await f;
                                    if (sheetCtx.mounted) setSheet(() {});
                                  },
                                  child: Text(
                                    anyOn
                                        ? 'Отключить все точки'
                                        : 'Включить все точки',
                                    style: TextStyle(
                                        color: anyOn ? _red : _ink,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}