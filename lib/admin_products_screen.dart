import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api.dart';
import 'admin_product_form.dart';

class AdminProductsScreen extends StatefulWidget {
  final dynamic shopId;
  final String shopName;

  const AdminProductsScreen({
    super.key,
    required this.shopId,
    required this.shopName,
  });

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _accent = Color(0xFFF26B1D);
  static const _green = Color(0xFF3FA66B);
  static const _red = Color(0xFFD64545);

  // веб: ширины колонок
  static const double _wWeight = 90;
  static const double _wPrice = 120;
  static const double _wStatus = 190;

  bool get _wide => MediaQuery.of(context).size.width >= 900;
  double get _hPad => _wide ? 32 : 20;

  // веб: поля поиска под заголовками колонок
  final Map<String, TextEditingController> _colCtrl = {
    'name': TextEditingController(),
    'category': TextEditingController(),
    'price': TextEditingController(),
  };
  bool get _hasColQuery => _colCtrl.values.any((c) => c.text.trim().isNotEmpty);

  String _searchQuery = '';
  String _filter = 'all'; // all | visible | hidden
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _products = [];
  bool _loading = true;
  String? _error;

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
          .get(
          Uri.parse('${Api.baseUrl}/api/admin/shops/${widget.shopId}/products'),
          headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception(_errText(r));
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final list = (body['products'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _products = list;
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

  Future<void> _toggle(Map<String, dynamic> p, bool value) async {
    final old = p['is_available'] != false;
    setState(() => p['is_available'] = value); // сразу показываем
    try {
      final r = await http
          .patch(Uri.parse('${Api.baseUrl}/api/admin/products/${p['id']}'),
          headers: Api.headers, body: jsonEncode({'is_available': value}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception(_errText(r));
    } catch (e) {
      if (!mounted) return;
      setState(() => p['is_available'] = old); // откат
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Удалить товар?',
            style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
        content: Text(
          '«${(p['title'] ?? 'Товар').toString()}» будет удалён из меню без возможности восстановления. Если нужно только убрать из показа, лучше скрыть.',
          style: const TextStyle(color: _muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: const Text('Отмена',
                style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: const Text('Удалить',
                style: TextStyle(color: _red, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ) ??
        false;
    if (!ok) return;

    try {
      final r = await http
          .delete(Uri.parse('${Api.baseUrl}/api/admin/products/${p['id']}'),
          headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception(_errText(r));
      if (!mounted) return;
      setState(() => _products.removeWhere((x) => x['id'] == p['id']));
      _snack('Товар удалён');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: error ? _red : _ink,
      content: Text(text),
    ));
  }

  // ---------- ФОРМА ТОВАРА (добавить / изменить) ----------
  Future<void> _openForm([Map<String, dynamic>? p]) async {
    // существующие категории — для быстрых кнопок в форме
    final cats = <String>{
      for (final x in _products) (x['category'] ?? '').toString().trim()
    }..remove('');
    final categories = cats.toList()..sort();
    final result = await showProductForm(context,
        shopId: widget.shopId, product: p, categories: categories);
    if (!mounted || result == null) return;
    if (result == 'delete') {
      if (p != null) await _delete(p);
      return;
    }
    // created / saved: перечитываем список с сервера (новые id, фото, поля)
    await _load(spinner: false);
    _snack(result == 'created' ? 'Товар добавлен' : 'Сохранено');
  }

  // ---------- ХЕЛПЕРЫ ----------
  bool _isVisible(Map<String, dynamic> p) => p['is_available'] != false;

  num? _num(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}');

  String _money(dynamic v) {
    final n = _num(v);
    if (n == null) return '—';
    final s = n == n.toInt() ? n.toInt().toString() : n.toStringAsFixed(2);
    return '${s.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}\u00A0')} Руб';
  }

  int _count(String id) {
    if (id == 'all') return _products.length;
    if (id == 'visible') return _products.where(_isVisible).length;
    return _products.where((p) => !_isVisible(p)).length;
  }

  List<Map<String, dynamic>> _filtered() {
    final q = _searchQuery.trim().toLowerCase();
    final cName = _colCtrl['name']!.text.trim().toLowerCase();
    final cCat = _colCtrl['category']!.text.trim().toLowerCase();
    final cPrice = _colCtrl['price']!.text.trim().toLowerCase();
    return _products.where((p) {
      if (_filter == 'visible' && !_isVisible(p)) return false;
      if (_filter == 'hidden' && _isVisible(p)) return false;
      if (cName.isNotEmpty &&
          !(p['title'] ?? '').toString().toLowerCase().contains(cName)) {
        return false;
      }
      if (cCat.isNotEmpty &&
          !(p['category'] ?? '').toString().toLowerCase().contains(cCat)) {
        return false;
      }
      if (cPrice.isNotEmpty &&
          !(_num(p['price'])?.toString() ?? '').contains(cPrice)) {
        return false;
      }
      if (q.isEmpty) return true;
      return (p['title'] ?? '').toString().toLowerCase().contains(q) ||
          (p['category'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );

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

  Widget _addButton() {
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Добавить',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final subtitle = _loading
        ? widget.shopName
        : '${widget.shopName} · ${_products.length} товаров';

    return Padding(
      padding: EdgeInsets.fromLTRB(_hPad, 16, _hPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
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
              const SizedBox(width: 10),
              _addButton(),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Меню',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: _ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, color: _muted),
          ),
          const SizedBox(height: 16),
          if (!_wide)
            TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 15, color: _ink),
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Название или категория',
                hintStyle: const TextStyle(color: _muted),
                prefixIcon: const Icon(Icons.search_rounded, color: _muted),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: _muted, size: 20),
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
                focusedBorder: _border(_accent, 1.5),
              ),
            ),
          const SizedBox(height: 12),
          _wide
              ? Row(
            children: [
              Expanded(child: _buildChips()),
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
              : _buildChips(),
        ],
      ),
    );
  }

  Widget _buildChips() {
    final types = [
      {'id': 'all', 'name': 'Все'},
      {'id': 'visible', 'name': 'В наличии'},
      {'id': 'hidden', 'name': 'Скрытые'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: types.map((t) {
          final id = t['id']!;
          final isSel = _filter == id;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _filter = id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 20, 4),
                child: IntrinsicWidth(
                  child: Column(
                    children: [
                      Text(
                        '${t['name']} ${_count(id)}',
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
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: _ink, strokeWidth: 2.5));
    }
    if (_error != null && _products.isEmpty) {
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

    final data = _filtered();
    final list = RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: data.isEmpty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.inventory_2_outlined, size: 40, color: _muted),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _products.isEmpty
                  ? 'В меню пока нет товаров'
                  : 'Ничего не найдено',
              style: const TextStyle(color: _muted, fontSize: 15),
            ),
          ),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(_hPad, _wide ? 4 : 8, _hPad, 32),
        itemCount: data.length,
        itemBuilder: (context, i) =>
        _wide ? _buildProductRow(data[i]) : _buildProductCard(data[i]),
      ),
    );
    if (!_wide) return list;
    return Column(
      children: [
        _buildColumnHeader(),
        Expanded(child: list),
      ],
    );
  }

  // ---------- ПЕРЕКЛЮЧАТЕЛЬ НАЛИЧИЯ ----------
  Widget _availSwitch(Map<String, dynamic> p) => Switch(
    value: _isVisible(p),
    onChanged: (v) => _toggle(p, v),
    activeColor: Colors.white,
    activeTrackColor: _green,
    inactiveThumbColor: Colors.white,
    inactiveTrackColor: const Color(0xFFD5D6DA),
    trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  // ---------- ВЕБ: ШАПКА ТАБЛИЦЫ С ПОЛЯМИ ПОИСКА ----------
  Widget _buildColumnHeader() {
    Widget cell(String title, {String? col}) => Column(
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
          child: col == null
              ? null
              : TextField(
            controller: _colCtrl[col],
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            cursorColor: _accent,
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: const InputDecoration(
              hintText: 'Поиск',
              hintStyle: TextStyle(color: _muted, fontSize: 14),
              prefixIcon:
              Icon(Icons.search_rounded, size: 18, color: _muted),
              prefixIconConstraints:
              BoxConstraints(minWidth: 26, minHeight: 24),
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
            Expanded(flex: 4, child: cell('Товар', col: 'name')),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: cell('Категория', col: 'category')),
            const SizedBox(width: 12),
            SizedBox(width: _wWeight, child: cell('Вес')),
            const SizedBox(width: 12),
            SizedBox(width: _wPrice, child: cell('Цена', col: 'price')),
            const SizedBox(width: 12),
            SizedBox(width: _wStatus, child: cell('Наличие')),
            const SizedBox(width: 12),
            const SizedBox(width: 24), // место под иконку правки
          ],
        ),
      ),
    );
  }

  // ---------- ВЕБ: СТРОКА ТАБЛИЦЫ ----------
  Widget _buildProductRow(Map<String, dynamic> p) {
    final title = (p['title'] ?? 'Без названия').toString();
    final desc = (p['description'] ?? '').toString().trim();
    final category = (p['category'] ?? '').toString().trim();
    final weight = (p['weight'] ?? '').toString().trim();
    final image = (p['image_url'] ?? '').toString();
    final visible = _isVisible(p);

    return Padding(
      key: ValueKey('${p['id']}'),
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openForm(p),
          child: SizedBox(
            height: 68,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Row(
                      children: [
                        Opacity(
                            opacity: visible ? 1 : 0.45,
                            child: _thumb(image, 44, radius: 10)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Opacity(
                            opacity: visible ? 1 : 0.6,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: _ink),
                                ),
                                if (desc.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      desc,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 12, color: _muted),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Text(
                      category.isEmpty ? '—' : category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14, color: visible ? _ink : _muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: _wWeight,
                    child: Text(
                      (weight.isEmpty || weight == 'null') ? '—' : weight,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: _muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: _wPrice,
                    child: Text(
                      _money(p['price']),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: visible ? _ink : _muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: _wStatus,
                    child: Row(
                      children: [
                        _availSwitch(p),
                        const SizedBox(width: 8),
                        Text(
                          visible ? 'В наличии' : 'Скрыт',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: visible ? _green : _red),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.edit_outlined, size: 20, color: _muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumb(String url, double size, {double radius = 14}) {
    final icon = Icon(Icons.inventory_2_outlined,
        color: _muted, size: size < 50 ? 20 : 24);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: _bg,
        child: url.isEmpty
            ? icon
            : Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => icon,
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> p) {
    final title = (p['title'] ?? 'Без названия').toString();
    final category = (p['category'] ?? '').toString().trim();
    final weight = (p['weight'] ?? '').toString().trim();
    final image = (p['image_url'] ?? '').toString();
    final visible = _isVisible(p);

    final meta = [
      if (category.isNotEmpty) category,
      if (weight.isNotEmpty && weight != 'null') weight,
    ].join(' · ');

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
          onTap: () => _openForm(p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
            child: Row(
              children: [
                Opacity(opacity: visible ? 1 : 0.45, child: _thumb(image, 56)),
                const SizedBox(width: 12),
                Expanded(
                  child: Opacity(
                    opacity: visible ? 1 : 0.6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _ink),
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                            const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              _money(p['price']),
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _ink),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: visible ? _green : _red,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              visible ? 'В наличии' : 'Скрыт',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _ink),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                _availSwitch(p),
              ],
            ),
          ),
        ),
      ),
    );
  }
}