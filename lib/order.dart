import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'api.dart';

class OrdersAdminScreen extends StatefulWidget {
  const OrdersAdminScreen({super.key});

  @override
  State<OrdersAdminScreen> createState() => _OrdersAdminScreenState();
}

class _OrdersAdminScreenState extends State<OrdersAdminScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _accent = Color(0xFFF26B1D);
  static const _green = Color(0xFF3FA66B);
  static const _red = Color(0xFFD64545);

  // веб: ширины колонок
  static const double _wId = 120;
  static const double _wTotal = 110;
  static const double _wStatus = 170;

  String searchQuery = '';
  String filterStatus = 'all';
  final TextEditingController searchController = TextEditingController();

  // веб: поля поиска под заголовками колонок и раскрытые заказы
  final Map<String, TextEditingController> _colCtrl = {
    'id': TextEditingController(),
    'shop': TextEditingController(),
    'client': TextEditingController(),
    'total': TextEditingController(),
    'status': TextEditingController(),
  };
  bool get _hasColQuery => _colCtrl.values.any((c) => c.text.trim().isNotEmpty);
  final Set<String> _expandedIds = {};

  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _shops = []; // чтобы узнать район точки
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    for (final c in _colCtrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- СЕРВЕР ----------
  // Список точек. Если не загрузится, заказы всё равно покажутся.
  Future<void> _loadShops() async {
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/shops'), headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return;
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final list = (body['shops'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) setState(() => _shops = list);
    } catch (_) {}
  }

  // Точка, из которой сделан заказ
  Map<String, dynamic>? _shopOf(Map<String, dynamic> o) {
    final id = o['shop_id'] ?? o['restaurant_id'];
    if (id != null) {
      for (final s in _shops) {
        if ('${s['id']}' == '$id') return s;
      }
      return null;
    }
    // без id берём по названию, только если такая точка одна
    final same =
    _shops.where((s) => s['name'] == o['restaurant_name']).toList();
    return same.length == 1 ? same.first : null;
  }

  String _branchOf(Map<String, dynamic> o) =>
      (o['branch_name'] ?? _shopOf(o)?['branch_name'] ?? '').toString().trim();

  Future<void> _load({bool spinner = true}) async {
    _loadShops();
    if (spinner) setState(() => _loading = true);
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/orders'), headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) {
        String msg = 'Ошибка сервера (${r.statusCode})';
        try {
          final b = jsonDecode(r.body);
          if (b is Map && b['error'] != null) msg = b['error'].toString();
        } catch (_) {}
        throw Exception(msg);
      }
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final list = (body['orders'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _orders = list;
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

  // ---------- ХЕЛПЕРЫ ----------
  num _n(dynamic v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

  List<Map<String, dynamic>> _itemsOf(dynamic raw) {
    dynamic v = raw;
    if (v is String) {
      try {
        v = jsonDecode(v);
      } catch (_) {}
    }
    if (v is List) {
      return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  String _itemTags(Map<String, dynamic> item) {
    final tags = <String>[];
    final size = (item['size'] ?? '').toString().trim();
    if (size.isNotEmpty && size != 'null') tags.add(size);
    final mods = item['modifiers'];
    if (mods is List) {
      for (final m in mods) {
        final n = (m is Map ? m['name'] : m)?.toString().trim() ?? '';
        if (n.isNotEmpty) tags.add(n);
      }
    }
    return tags.join(', ');
  }

  num _qtyOf(Map<String, dynamic> i) =>
      _n(i['quantity']) == 0 ? 1 : _n(i['quantity']);

  num _productsOf(Map<String, dynamic> o) => o['items_price'] != null
      ? _n(o['items_price'])
      : _itemsOf(o['items'])
      .fold<num>(0, (s, i) => s + _n(i['price']) * _qtyOf(i));

  // итоговая сумма заказа
  num _totalOf(Map<String, dynamic> o) => o['total_price'] != null
      ? _n(o['total_price'])
      : _productsOf(o) + _n(o['delivery_price']);

  String _translateStatus(String status) {
    final s = status.toLowerCase().replaceAll('_', '').trim();
    switch (s) {
      case 'new':
        return 'Новый';
      case 'pending':
        return 'В ожидании';
      case 'accepted':
        return 'Принято';
      case 'preparing':
        return 'Готовится';
      case 'actionrequired':
        return 'Ждёт ответа клиента';
      case 'zamena':
        return 'Замена принята';
      case 'inprogress':
      case 'delivery':
        return 'В пути';
      case 'ready':
        return 'Готов';
      case 'delivered':
        return 'Доставлено';
      case 'cancelled':
      case 'canceled':
        return 'Отменено';
      default:
        return status;
    }
  }

  String _group(String status) {
    final s = status.toLowerCase().replaceAll('_', '').trim();
    if (s == 'cancelled' || s == 'canceled') return 'cancelled';
    if (s == 'delivered' || s == 'completed' || s == 'ready') return 'completed';
    return 'pending';
  }

  Color _statusColor(String status) {
    switch (_group(status)) {
      case 'completed':
        return _green;
      case 'cancelled':
        return _red;
      default:
        return _accent;
    }
  }

  String _translatePayment(String m) {
    switch (m.toLowerCase()) {
      case 'cash':
        return 'Наличные';
      case 'online':
        return 'Онлайн';
      case 'card':
        return 'Картой';
      case 'qr':
        return 'QR';
      default:
        return m;
    }
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> all) {
    // на вебе общего поиска нет, на телефоне нет поиска по колонкам:
    // скрытые поля не должны фильтровать список
    final q = _wide ? '' : searchQuery.trim().toLowerCase();
    return all.where((o) {
      final name = (o['client_name'] ?? '').toString().toLowerCase();
      final phone = (o['client_phone'] ?? '').toString().toLowerCase();
      final shop = (o['restaurant_name'] ?? '').toString().toLowerCase();
      final matchesSearch = name.contains(q) ||
          phone.contains(q) ||
          shop.contains(q) ||
          _branchOf(o).toLowerCase().contains(q);
      final matchesStatus = filterStatus == 'all' ||
          _group((o['status'] ?? '').toString()) == filterStatus;
      if (!(matchesSearch && matchesStatus)) return false;
      if (!_wide) return true;
      for (final e in _colCtrl.entries) {
        final raw = e.value.text.trim().toLowerCase();
        if (raw.isEmpty) continue;
        if (!_colText(o, e.key).toLowerCase().contains(raw)) return false;
      }
      return true;
    }).toList();
  }

  int _count(String id) {
    if (id == 'all') return _orders.length;
    return _orders
        .where((o) => _group((o['status'] ?? '').toString()) == id)
        .length;
  }

  // ---------- ВЕБ: ХЕЛПЕРЫ ----------
  bool get _wide => MediaQuery.of(context).size.width >= 900;

  double get _hPad => _wide ? 32 : 20;

  // откуда заказ: район и адрес точки
  String _fromOf(Map<String, dynamic> o) => [
    _branchOf(o),
    (_shopOf(o)?['address'] ?? '').toString().trim(),
  ].where((t) => t.isNotEmpty).join(', ');

  String _dateOf(Map<String, dynamic> o) {
    final d = DateTime.tryParse('${o['created_at']}')?.toLocal();
    return d != null ? DateFormat('dd.MM HH:mm').format(d) : '';
  }

  // текст колонки для поиска
  String _colText(Map<String, dynamic> o, String col) {
    switch (col) {
      case 'id':
        return '№${o['id']} ${_dateOf(o)}';
      case 'shop':
        return '${o['restaurant_name'] ?? ''} ${_fromOf(o)}';
      case 'client':
        final ph = (o['client_phone'] ?? '').toString();
        return '${o['client_name'] ?? ''} $ph ${formatPhone(ph)}';
      case 'total':
        return '${_totalOf(o).toInt()}';
      default:
        return _translateStatus((o['status'] ?? '').toString());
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

  Widget _buildHeader() {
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
            'Заказы',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: _ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 16),
          if (!_wide)
            TextField(
              controller: searchController,
              style: const TextStyle(fontSize: 15, color: _ink),
              onChanged: (v) => setState(() => searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Клиент, заведение или район',
                hintStyle: const TextStyle(color: _muted),
                prefixIcon: const Icon(Icons.search_rounded, color: _muted),
                suffixIcon: searchQuery.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: _muted, size: 20),
                  onPressed: () {
                    searchController.clear();
                    setState(() => searchQuery = '');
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
          _wide
              ? Row(
            children: [
              Expanded(child: _buildStatusChips()),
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
              : _buildStatusChips(),
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );

  Widget _buildStatusChips() {
    final types = [
      {'id': 'all', 'name': 'Все'},
      {'id': 'pending', 'name': 'Активные'},
      {'id': 'completed', 'name': 'Выполнены'},
      {'id': 'cancelled', 'name': 'Отмена'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: types.map((t) {
          final id = t['id']!;
          final isSel = filterStatus == id;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => filterStatus = id),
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
    if (_error != null && _orders.isEmpty) {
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
                    style:
                    TextStyle(color: _ink, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );
    }
    final data = _applyFilter(_orders);
    final list = RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: data.isEmpty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Icon(Icons.receipt_long_outlined, size: 40, color: _muted),
          SizedBox(height: 12),
          Center(
            child: Text('Заказов не найдено',
                style: TextStyle(color: _muted, fontSize: 15)),
          ),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(_hPad, _wide ? 4 : 8, _hPad, 32),
        itemCount: data.length,
        itemBuilder: (context, index) => _wide
            ? _buildOrderRow(data[index])
            : _buildOrderCard(data[index]),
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

  Widget _statusPill(String status) {
    return Text(
      _translateStatus(status),
      style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: _statusColor(status)),
    );
  }

  // ---------- МОБИЛЬНАЯ КАРТОЧКА ----------
  Widget _buildOrderCard(Map<String, dynamic> order) {
    final status = (order['status'] ?? 'new').toString();
    final shop = (order['restaurant_name'] ?? '').toString();
    final from = _fromOf(order);
    final date = _dateOf(order);
    final meta = [
      (order['client_name'] ?? 'Клиент').toString(),
      '№${order['id']}',
      if (date.isNotEmpty) date,
    ].join(', ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: _bg,
          highlightColor: Colors.transparent,
        ),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          childrenPadding: EdgeInsets.zero,
          iconColor: _muted,
          collapsedIconColor: _muted,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  shop.isEmpty ? 'Заведение не указано' : shop,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_totalOf(order).toInt()} Руб',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: _ink),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (from.isNotEmpty) ...[
                  Text(
                    from,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _ink),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
                const SizedBox(height: 8),
                _statusPill(status),
              ],
            ),
          ),
          children: [
            const Divider(height: 1, color: _line),
            Container(
              color: _bg,
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _infoBlock(order),
                  const SizedBox(height: 10),
                  _receipt(order),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- ПОДРОБНОСТИ ЗАКАЗА ----------
  // белый блок внутри раскрытого заказа
  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: child,
    );
  }

  Widget _panelTitle(IconData icon, String title, [String right = '']) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: _muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: _ink),
            ),
          ),
          if (right.isNotEmpty)
            Text(right, style: const TextStyle(fontSize: 12, color: _muted)),
        ],
      ),
    );
  }

  // Данные доставки
  Widget _infoBlock(Map<String, dynamic> order) {
    final comment = (order['comment'] ?? '').toString().trim();
    final address = (order['client_address'] ?? '').toString().trim();
    final payment = (order['payment_method'] ?? '').toString();
    final from = _fromOf(order);
    final client = (order['client_name'] ?? 'Клиент').toString();

    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panelTitle(Icons.delivery_dining_outlined, 'Доставка'),
          if (from.isNotEmpty)
            _infoRow(Icons.storefront_outlined, 'Откуда', from),
          if (address.isNotEmpty)
            _infoRow(Icons.location_on_outlined, 'Куда', address),
          _infoRow(Icons.person_outline_rounded, 'Клиент', client),
          _infoRow(Icons.phone_outlined, 'Телефон',
              formatPhone((order['client_phone'] ?? '-').toString())),
          if (payment.isNotEmpty)
            _infoRow(
                Icons.payments_outlined, 'Оплата', _translatePayment(payment)),
          if (comment.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Комментарий',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _muted)),
                  const SizedBox(height: 4),
                  Text(comment,
                      style: const TextStyle(fontSize: 14, color: _ink)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Чек: состав заказа и суммы в одном блоке
  Widget _receipt(Map<String, dynamic> order) {
    final count = _itemsOf(order['items'])
        .fold<num>(0, (s, i) => s + _qtyOf(i));
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panelTitle(
              Icons.receipt_long_outlined, 'Состав заказа', '$count шт.'),
          _itemsList(order),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _line),
          const SizedBox(height: 12),
          _totals(order),
        ],
      ),
    );
  }

  Widget _itemsList(Map<String, dynamic> order) {
    final items = _itemsOf(order['items']);
    return Column(
      children: [
        ...items.map((item) {
          final qty = _qtyOf(item);
          final tags = _itemTags(item);
          final price = _n(item['price']);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 34),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$qty×',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _ink),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${item['name']}',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _ink)),
                      if (tags.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(tags,
                              style: const TextStyle(
                                  fontSize: 12, color: _muted)),
                        ),
                      // цену за штуку показываем, только если их несколько
                      if (qty > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text('${price.toInt()} Руб за шт.',
                              style: const TextStyle(
                                  fontSize: 12, color: _muted)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text('${(price * qty).toInt()} Руб',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _totals(Map<String, dynamic> order) {
    return Column(
      children: [
        _sumRow('Товары', '${_productsOf(order).toInt()} Руб'),
        const SizedBox(height: 6),
        _sumRow('Доставка', '${_n(order['delivery_price']).toInt()} Руб'),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Итого',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
            Text('${_totalOf(order).toInt()} Руб',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: _ink)),
          ],
        ),
      ],
    );
  }

  // ---------- ВЕБ: ШАПКА ТАБЛИЦЫ С ПОЛЯМИ ПОИСКА ----------
  Widget _buildColumnHeader() {
    // подпись колонки сверху, под ней поле поиска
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
            controller: _colCtrl[col],
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            cursorColor: _accent,
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: const InputDecoration(
              hintText: 'Поиск',
              hintStyle: TextStyle(color: _muted, fontSize: 14),
              suffixIcon:
              Icon(Icons.search_rounded, size: 18, color: _muted),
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
            SizedBox(width: _wId, child: filterCell('id', 'Заказ')),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: filterCell('shop', 'Заведение')),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: filterCell('client', 'Клиент')),
            const SizedBox(width: 12),
            SizedBox(width: _wTotal, child: filterCell('total', 'Сумма')),
            const SizedBox(width: 12),
            SizedBox(width: _wStatus, child: filterCell('status', 'Статус')),
            const SizedBox(width: 12),
            const SizedBox(width: 24), // место под стрелку раскрытия
          ],
        ),
      ),
    );
  }

  // ---------- ВЕБ: СТРОКА ТАБЛИЦЫ ----------
  Widget _buildOrderRow(Map<String, dynamic> order) {
    final id = '${order['id']}';
    final open = _expandedIds.contains(id);
    final status = (order['status'] ?? 'new').toString();
    final shop = (order['restaurant_name'] ?? '').toString();
    final client = (order['client_name'] ?? 'Клиент').toString();
    final phone = (order['client_phone'] ?? '').toString();

    Widget two(String top, String bottom, {bool bold = false}) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          top,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 14,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: _ink),
        ),
        if (bottom.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              bottom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ),
      ],
    );

    return Padding(
      key: ValueKey(id),
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => setState(() {
                  open ? _expandedIds.remove(id) : _expandedIds.add(id);
                }),
                child: SizedBox(
                  height: 60,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: _wId,
                          child: two('№$id', _dateOf(order), bold: true),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: two(
                              shop.isEmpty ? 'Заведение не указано' : shop,
                              _fromOf(order),
                              bold: true),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: two(client,
                              phone.isEmpty ? '' : formatPhone(phone)),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: _wTotal,
                          child: Text(
                            '${_totalOf(order).toInt()} Руб',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _ink),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(width: _wStatus, child: _statusPill(status)),
                        const SizedBox(width: 12),
                        Icon(
                          open
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: _muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (open) ...[
                const Divider(height: 1, color: _line),
                _webDetails(order),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Раскрытый заказ на вебе: строка доставки, таблица блюд, итог
  Widget _webDetails(Map<String, dynamic> order) {
    final items = _itemsOf(order['items']);
    final address = (order['client_address'] ?? '').toString().trim();
    final payment = (order['payment_method'] ?? '').toString();
    final comment = (order['comment'] ?? '').toString().trim();

    // откуда, клиент и телефон уже видны в самой строке заказа
    Widget field(String label, String value) => Text.rich(
      TextSpan(children: [
        TextSpan(
            text: '$label: ', style: const TextStyle(color: _muted)),
        TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
      style: const TextStyle(fontSize: 13, color: _ink),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 32,
            runSpacing: 4,
            children: [
              if (address.isNotEmpty) field('Куда', address),
              if (payment.isNotEmpty)
                field('Оплата', _translatePayment(payment)),
              if (comment.isNotEmpty) field('Комментарий', comment),
            ],
          ),
          const SizedBox(height: 10),
          _tableRow(
              '№', 'Блюдо', 'Размер и добавки', 'Кол-во', 'Цена', 'Сумма',
              header: true),
          for (var i = 0; i < items.length; i++)
            _tableRow(
              '${i + 1}',
              '${items[i]['name']}',
              _itemTags(items[i]),
              '${_qtyOf(items[i])}',
              '${_n(items[i]['price']).toInt()} Руб',
              '${(_n(items[i]['price']) * _qtyOf(items[i])).toInt()} Руб',
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 24,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                field('Товары', '${_productsOf(order).toInt()} Руб'),
                field('Доставка',
                    '${_n(order['delivery_price']).toInt()} Руб'),
                Text('Итого: ${_totalOf(order).toInt()} Руб',
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // строка таблицы блюд
  Widget _tableRow(String pos, String name, String tags, String qty,
      String price, String sum,
      {bool header = false}) {
    final style = TextStyle(
        fontSize: header ? 12 : 13,
        fontWeight: header ? FontWeight.w700 : FontWeight.w500,
        color: header ? _muted : _ink);
    Widget right(double width, String text) => SizedBox(
        width: width,
        child: Text(text, textAlign: TextAlign.right, style: style));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: header ? _bg : null,
        border: const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 36, child: Text(pos, style: style)),
          Expanded(flex: 2, child: Text(name, style: style)),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(tags,
                style: header ? style : style.copyWith(color: _muted)),
          ),
          right(70, qty),
          right(90, price),
          right(110, sum),
        ],
      ),
    );
  }

  Widget _sumRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, color: _muted)),
        Text(value,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
      ],
    );
  }

  // подпись сверху, значение под ней
  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 12, color: _muted)),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}