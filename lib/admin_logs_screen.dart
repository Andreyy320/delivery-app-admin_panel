import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'api.dart';

class AdminLogsScreen extends StatefulWidget {
  const AdminLogsScreen({super.key});

  @override
  State<AdminLogsScreen> createState() => _AdminLogsScreenState();
}

class _AdminLogsScreenState extends State<AdminLogsScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _accent = Color(0xFFF26B1D);
  static const _green = Color(0xFF3FA66B);
  static const _red = Color(0xFFD64545);

  String filterAction = 'Все';
  String searchQuery = '';

  // фильтры по колонкам: внутри колонки «или», между колонками «и»
  final Map<String, Set<String>> colFilters = {
    'action': <String>{},
    'target': <String>{},
    'admin': <String>{},
  };
  bool get _hasColFilters => colFilters.values.any((v) => v.isNotEmpty);

  // текстовые фильтры под заголовками колонок
  final Map<String, TextEditingController> colCtrl = {
    'action': TextEditingController(),
    'target': TextEditingController(),
    'admin': TextEditingController(),
    'time': TextEditingController(),
  };
  bool get _hasColQuery => colCtrl.values.any((c) => c.text.trim().isNotEmpty);
  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  Map<String, dynamic>? _selected; // запись в панели справа
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    for (final c in colCtrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- СЕРВЕР ----------
  Future<void> _load({bool spinner = true}) async {
    if (spinner) setState(() => _loading = true);
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/logs'), headers: Api.headers)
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
      final list = (body['logs'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _logs = list;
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
  // Тип действия: create | delete | edit | info
  String _kind(String action) {
    final act = action.toLowerCase();
    if (act.contains('включ') || act.contains('отключ')) return 'edit';
    if (act.contains('удал') ||
        act.contains('отклон') ||
        act.contains('убрал')) {
      return 'delete';
    }
    if (act.contains('добав') ||
        act.contains('создал') ||
        act.contains('одобрил')) {
      return 'create';
    }
    if (act.contains('измен') ||
        act.contains('обновил') ||
        act.contains('редакт')) {
      return 'edit';
    }
    return 'info';
  }

  Color _kindColor(String kind) {
    switch (kind) {
      case 'delete':
        return _red;
      case 'create':
        return _green;
      case 'edit':
        return _accent;
      default:
        return _muted;
    }
  }

  String _kindLabel(String kind) {
    switch (kind) {
      case 'delete':
        return 'Удаление';
      case 'create':
        return 'Создание';
      case 'edit':
        return 'Изменение';
      default:
        return 'Событие';
    }
  }

  IconData _kindIcon(String kind) {
    switch (kind) {
      case 'delete':
        return Icons.delete_outline_rounded;
      case 'create':
        return Icons.add_rounded;
      case 'edit':
        return Icons.edit_outlined;
      default:
        return Icons.history_rounded;
    }
  }

  // Сервер может отдать время в колонке created_at / timestamp / date
  DateTime? _dateOf(Map<String, dynamic> log) {
    for (final k in ['created_at', 'timestamp', 'date', 'time']) {
      final v = log[k];
      if (v == null) continue;
      final d = DateTime.tryParse(v.toString());
      if (d != null) return d.toLocal();
    }
    return null;
  }

  String _adminOf(Map<String, dynamic> log) =>
      (log['admin_name'] ?? log['adminName'] ?? 'Система').toString();

  String _colValue(Map<String, dynamic> log, String col) {
    switch (col) {
      case 'action':
        return (log['action'] ?? '').toString();
      case 'target':
        return (log['target'] ?? '').toString().trim();
      case 'time':
        final d = _dateOf(log);
        return d == null ? '' : DateFormat('HH:mm').format(d);
      default:
        return _adminOf(log);
    }
  }

  static const _filterToKind = {
    'Создание': 'create',
    'Изменение': 'edit',
    'Удаление': 'delete',
  };

  int _count(String filter) {
    if (filter == 'Все') return _logs.length;
    final want = _filterToKind[filter];
    return _logs.where((l) => _kind((l['action'] ?? '').toString()) == want).length;
  }

  List<Map<String, dynamic>> _applyFilter() {
    final q = searchQuery.trim().toLowerCase();
    return _logs.where((log) {
      final action = (log['action'] ?? '').toString();
      if (filterAction != 'Все') {
        if (_kind(action) != _filterToKind[filterAction]) return false;
      }
      for (final e in colCtrl.entries) {
        final raw = e.value.text.trim().toLowerCase();
        if (raw.isEmpty) continue;
        if (!_colValue(log, e.key).toLowerCase().contains(raw)) return false;
      }
      if (q.isEmpty) return true;
      return action.toLowerCase().contains(q) ||
          (log['target'] ?? '').toString().toLowerCase().contains(q) ||
          _adminOf(log).toLowerCase().contains(q);
    }).toList();
  }

  static const _months = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];

  String _dayLabel(DateTime? d) {
    if (d == null) return 'Без даты';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Вчера';
    final base = '${d.day} ${_months[d.month - 1]}';
    return d.year == now.year ? base : '$base ${d.year}';
  }

  // Плоский список: строки-заголовки дней и записи
  List<Object> _buildItems(List<Map<String, dynamic>> logs) {
    final items = <Object>[];
    String? lastLabel;
    for (final log in logs) {
      final label = _dayLabel(_dateOf(log));
      if (label != lastLabel) {
        items.add(label);
        lastLabel = label;
      }
      items.add(log);
    }
    return items;
  }

  // боковые отступы: шире на большом экране
  double get _hPad => MediaQuery.of(context).size.width >= 900 ? 32 : 20;

  // ---------- ЭКРАН ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1600),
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
    final subtitle = _loading ? 'История действий админов' : 'Событий: ${_logs.length}';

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
            'Журнал',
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
          if (MediaQuery.of(context).size.width < 900)
            TextField(
              controller: searchController,
              style: const TextStyle(fontSize: 15, color: _ink),
              onChanged: (v) => setState(() => searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Действие, объект или админ',
                hintStyle: const TextStyle(color: _muted),
                prefixIcon: const Icon(Icons.search_rounded, color: _muted),
                suffixIcon: searchQuery.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.close_rounded, color: _muted, size: 20),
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
          Row(
            children: [
              Expanded(child: _buildChips()),
              if (_hasColQuery)
                TextButton.icon(
                  onPressed: () => setState(() {
                    for (final c in colCtrl.values) {
                      c.clear();
                    }
                  }),
                  icon: const Icon(Icons.close_rounded, size: 16, color: _muted),
                  label: const Text('Сбросить фильтры',
                      style: TextStyle(
                          color: _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChips() {
    const filters = ['Все', 'Создание', 'Изменение', 'Удаление'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((f) {
          final isSel = filterAction == f;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => filterAction = f),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 20, 4),
              child: IntrinsicWidth(
                child: Column(
                  children: [
                    Text(
                      '$f ${_count(f)}',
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
    if (_error != null && _logs.isEmpty) {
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

    // таблица, если на экране достаточно места
    final wide = MediaQuery.of(context).size.width >= 900;
    final logs = _applyFilter();
    final items = _buildItems(logs);

    final list = RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: logs.isEmpty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Icon(Icons.history_toggle_off_rounded, size: 40, color: _muted),
          SizedBox(height: 12),
          Center(
            child: Text('Событий не найдено',
                style: TextStyle(color: _muted, fontSize: 15)),
          ),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(_hPad, 4, _hPad, 32),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          if (item is String) return _dayHeader(item, first: index == 0);
          final log = item as Map<String, dynamic>;
          return wide ? _buildLogRow(log) : _buildLogCard(log);
        },
      ),
    );

    if (!wide) return list;
    return Column(
      children: [
        _buildColumnHeader(),
        Expanded(
          // панель лежит поверх списка: список не сжимается и не прыгает
          child: Stack(
            children: [
              Positioned.fill(child: list),
              Positioned(
                top: 0,
                right: _hPad,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.06, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: _selected == null
                      ? const SizedBox.shrink(key: ValueKey('none'))
                      : KeyedSubtree(
                    key: ValueKey(_selected.hashCode),
                    child: _buildSidePanel(_selected!),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- ФИЛЬТРЫ ПО КОЛОНКАМ ----------
  Widget _buildColumnHeader() {
    // подпись колонки сверху, под ней поле поиска с линией (как на экране клиентов)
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
            controller: colCtrl.putIfAbsent(col, () => TextEditingController()),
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
              border: UnderlineInputBorder(
                  borderSide: BorderSide(color: _line)),
              enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: _line)),
              focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: _accent, width: 1.5)),
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(_hPad, 4, _hPad, 2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 96, child: filterCell('time', 'Время')),
            Expanded(flex: 3, child: filterCell('action', 'Действие')),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: filterCell('target', 'Объект')),
            const SizedBox(width: 12),
            SizedBox(width: 160, child: filterCell('admin', 'Админ')),
          ],
        ),
      ),
    );
  }

  // Выпадашка под заголовком: поиск + галочки (несколько значений = «или»)
  Future<void> _openColumnFilter(
      BuildContext anchorCtx, String col, String title) async {
    final box = anchorCtx.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    const w = 300.0;
    final screenW = MediaQuery.of(context).size.width;
    final left = (origin.dx - 12).clamp(8.0, screenW - w - 8).toDouble();
    final top = origin.dy + box.size.height + 6;

    // какие значения есть и сколько раз встречаются
    final counts = <String, int>{};
    for (final l in _logs) {
      final v = _colValue(l, col);
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final values = counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : a.toLowerCase().compareTo(b.toLowerCase());
      });

    String q = '';
    await showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      useSafeArea: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setLocal) {
          final sel = colFilters[col]!;
          final shown = values
              .where((v) => q.isEmpty || v.toLowerCase().contains(q.toLowerCase()))
              .toList();

          void toggle(String v) {
            setState(() => sel.contains(v) ? sel.remove(v) : sel.add(v));
            setLocal(() {});
          }

          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: w,
                child: Material(
                  color: Colors.white,
                  elevation: 10,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (values.length > 6)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                            child: TextField(
                              autofocus: true,
                              onChanged: (v) => setLocal(() => q = v),
                              style: const TextStyle(fontSize: 14, color: _ink),
                              decoration: InputDecoration(
                                hintText: 'Найти',
                                hintStyle: const TextStyle(color: _muted),
                                prefixIcon: const Icon(Icons.search_rounded,
                                    color: _muted, size: 20),
                                isDense: true,
                                filled: true,
                                fillColor: _bg,
                                contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        Flexible(
                          child: shown.isEmpty
                              ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('Ничего не найдено',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _muted, fontSize: 14)),
                          )
                              : ListView.builder(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: shown.length,
                            itemBuilder: (_, i) {
                              final v = shown[i];
                              return InkWell(
                                onTap: () => toggle(v),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 4),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Checkbox(
                                          value: sel.contains(v),
                                          onChanged: (_) => toggle(v),
                                          activeColor: _ink,
                                          materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                              BorderRadius.circular(5)),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          v.isEmpty ? '—' : v,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 14, color: _ink),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('${counts[v]}',
                                          style: const TextStyle(
                                              fontSize: 13, color: _muted)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const Divider(height: 1, color: _line),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          child: Row(
                            children: [
                              TextButton(
                                onPressed: sel.isEmpty
                                    ? null
                                    : () {
                                  setState(sel.clear);
                                  setLocal(() {});
                                },
                                child: const Text('Сбросить'),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                                child: const Text('Готово',
                                    style: TextStyle(
                                        color: _ink,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // Строка таблицы для широкого экрана: фиксированные колонки, ничего не слипается
  Widget _buildLogRow(Map<String, dynamic> log) {
    final date = _dateOf(log);
    final action = (log['action'] ?? 'Действие').toString();
    final selected = identical(log, _selected);

    Widget cell(String text, {bool bold = false}) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: 14,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: _ink),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? const Color(0xFFFFEDE0) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _selected = selected ? null : log),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                        date != null ? DateFormat('HH:mm').format(date) : '',
                        style: const TextStyle(fontSize: 13, color: _muted)),
                  ),
                  Expanded(flex: 3, child: cell(action, bold: true)),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: cell((log['target'] ?? '').toString())),
                  const SizedBox(width: 12),
                  SizedBox(width: 160, child: cell(_adminOf(log))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidePanel(Map<String, dynamic> log) {
    final date = _dateOf(log);
    final action = (log['action'] ?? 'Действие').toString();
    final kind = _kind(action);
    final target = (log['target'] ?? '').toString().trim();
    final hasDetails = log['oldValue'] != null || log['newValue'] != null;
    final id = log['id']?.toString();

    return Container(
      width: 400,
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(28),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(_kindIcon(kind), color: _ink, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Text(action,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _ink)),
                      const SizedBox(height: 2),
                      Text(_kindLabel(kind),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  icon: const Icon(Icons.close_rounded, color: _muted, size: 20),
                  onPressed: () => setState(() => _selected = null),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: _line),
            const SizedBox(height: 10),
            _detailRow('Админ', _adminOf(log)),
            _detailRow('Объект', target.isEmpty ? '—' : target),
            if (date != null)
              _detailRow('Дата', DateFormat('dd.MM.yyyy, HH:mm').format(date)),
            if (id != null && id.isNotEmpty) _detailRow('ID', id),
            if (hasDetails) ...[
              const SizedBox(height: 16),
              const Text(
                'Что изменилось',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: _muted),
              ),
              const SizedBox(height: 8),
              _buildComparison(
                log['oldValue']?.toString() ?? 'нет данных',
                log['newValue']?.toString() ?? 'нет данных',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dayHeader(String label, {required bool first}) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 4 : 18, bottom: 10),
      child: Text(
        label,
        style: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600, color: _muted),
      ),
    );
  }

  Widget _kindPill(String kind) {
    return Text(
      _kindLabel(kind),
      style: TextStyle(
          fontSize: 13, fontWeight: FontWeight.w700, color: _kindColor(kind)),
    );
  }

  Widget _buildLogCard(Map<String, dynamic> log) {
    final action = (log['action'] ?? 'Действие').toString();
    final kind = _kind(action);
    final date = _dateOf(log);
    final hasDetails = log['oldValue'] != null || log['newValue'] != null;
    final target = (log['target'] ?? '').toString().trim();
    final time = date != null ? DateFormat('HH:mm').format(date) : '';
    final meta = [_adminOf(log), if (time.isNotEmpty) time].join(', ');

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
          tilePadding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
          childrenPadding: EdgeInsets.zero,
          iconColor: _muted,
          collapsedIconColor: _muted,
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_kindIcon(kind), color: _ink, size: 22),
          ),
          title: Text(
            action,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w700, color: _ink),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (target.isNotEmpty)
                  Text(
                    target,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: _ink),
                  ),
                const SizedBox(height: 2),
                Text(meta, style: const TextStyle(fontSize: 13, color: _muted)),
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: _kindPill(kind)),
              ],
            ),
          ),
          children: [
            const Divider(height: 1, color: _line),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _detailRow('Админ', _adminOf(log)),
                  _detailRow('Объект', target.isEmpty ? '—' : target),
                  if (date != null)
                    _detailRow('Дата', DateFormat('dd.MM.yyyy, HH:mm').format(date)),
                  if (hasDetails) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Что изменилось',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: _muted),
                    ),
                    const SizedBox(height: 8),
                    _buildComparison(
                      log['oldValue']?.toString() ?? 'нет данных',
                      log['newValue']?.toString() ?? 'нет данных',
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComparison(String oldV, String newV) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Было',
                  style: TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(height: 3),
              Text(
                oldV,
                style: const TextStyle(
                  fontSize: 14,
                  color: _muted,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _ink, width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Стало',
                  style: TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(height: 3),
              Text(
                newV,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: _ink),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(label, style: const TextStyle(fontSize: 13, color: _muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: _ink),
            ),
          ),
        ],
      ),
    );
  }
}