import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api.dart';

class UsersScreen extends StatefulWidget {
  final String currentAdminName;

  const UsersScreen({super.key, required this.currentAdminName});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _accent = Color(0xFFF26B1D);
  static const _red = Color(0xFFD64545);

  String searchQuery = '';
  String filterType = 'all';
  final TextEditingController searchController = TextEditingController();

  // фильтры по колонкам: внутри колонки «или», между колонками «и»
  final Map<String, Set<String>> colFilters = {
    'name': <String>{},
    'email': <String>{},
    'phone': <String>{},
  };
  bool get _hasColFilters => colFilters.values.any((v) => v.isNotEmpty);

  // текстовые фильтры под заголовками колонок
  final Map<String, TextEditingController> colCtrl = {
    'name': TextEditingController(),
    'email': TextEditingController(),
    'phone': TextEditingController(),
    'type': TextEditingController(),
  };
  bool get _hasColQuery => colCtrl.values.any((c) => c.text.trim().isNotEmpty);

  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;

  // широкий режим (веб/десктоп) включается по ширине области контента
  bool _wide = false;
  double get _hPad => _wide ? 32 : 20;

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
  Never _fail(http.Response r) {
    String msg = 'Ошибка сервера (${r.statusCode})';
    try {
      final b = jsonDecode(r.body);
      if (b is Map && b['error'] != null) msg = b['error'].toString();
    } catch (_) {}
    throw Exception(msg);
  }

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _load({bool spinner = true}) async {
    if (spinner) setState(() => _loading = true);
    try {
      final r = await http
          .get(Uri.parse('${Api.baseUrl}/api/admin/people'), headers: Api.headers)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) _fail(r);
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final list = (body['people'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _clean(e);
      });
    }
  }

  Future<void> _send(String method, String path, [Map<String, dynamic>? body]) async {
    final uri = Uri.parse('${Api.baseUrl}$path');
    final enc = body == null ? null : jsonEncode(body);
    http.Response r;
    switch (method) {
      case 'POST':
        r = await http.post(uri, headers: Api.headers, body: enc);
        break;
      case 'PATCH':
        r = await http.patch(uri, headers: Api.headers, body: enc);
        break;
      default:
        r = await http.delete(uri, headers: Api.headers);
    }
    if (r.statusCode != 200 && r.statusCode != 201) _fail(r);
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

  // ---------- ХЕЛПЕРЫ ----------
  String _normPhone(String raw) {
    final p = raw.trim();
    if (p.isEmpty) return '';
    return p.startsWith('+') ? p : '+373$p';
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  int _count(String id) {
    if (id == 'all') return _all.length;
    return _all.where((u) => u['type'] == id).length;
  }

  String _colValue(Map<String, dynamic> user, String col) {
    switch (col) {
      case 'name':
        return (user['name'] ?? '-').toString();
      case 'email':
        return (user['email'] ?? '').toString().trim();
      default:
        return (user['phone'] ?? '').toString().trim();
    }
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> allUsers) {
    final q = searchQuery.toLowerCase();
    return allUsers.where((user) {
      final name = (user['name'] ?? '').toString().toLowerCase();
      final phone = (user['phone'] ?? '').toString().toLowerCase();
      final matchesSearch = name.contains(q) || phone.contains(q);
      final matchesFilter = filterType == 'all' || filterType == user['type'];
      if (!(matchesSearch && matchesFilter)) return false;
      for (final e in colCtrl.entries) {
        final raw = e.value.text.trim().toLowerCase();
        if (raw.isEmpty) continue;
        if (e.key == 'type') {
          // тип ищем по слову: «кли» найдёт клиентов, «адм» — админов
          final label = user['type'] == 'admin' ? 'админ' : 'клиент';
          if (!label.contains(raw)) return false;
        } else if (e.key == 'phone') {
          // телефон сравниваем только по цифрам: "77 958" найдёт +373 77 958610
          final qd = raw.replaceAll(RegExp(r'\D'), '');
          if (qd.isEmpty) continue;
          final pd = _colValue(user, e.key).replaceAll(RegExp(r'\D'), '');
          if (!pd.contains(qd)) return false;
        } else {
          if (!_colValue(user, e.key).toLowerCase().contains(raw)) return false;
        }
      }
      return true;
    }).toList();
  }

  // ---------- СТИЛИ ----------
  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );

  Widget _dialogField(
      TextEditingController controller,
      String label, {
        bool isPassword = false,
        String? hint,
        TextInputType? keyboard,
      }) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(label,
                style: const TextStyle(fontSize: 14, color: _muted)),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: isPassword,
              autocorrect: false,
              keyboardType: keyboard,
              cursorColor: _accent,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
              decoration: InputDecoration(
                hintText: hint ?? 'Не указано',
                hintStyle: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w400),
                filled: true,
                fillColor: const Color(0xFFF2F1EF),
                isDense: true,
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                border: b(Colors.transparent),
                enabledBorder: b(Colors.transparent),
                focusedBorder: b(_accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _primaryButton(String text, VoidCallback onPressed) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }

  Widget _cancelButton(BuildContext dctx, [String text = 'Отмена']) {
    return TextButton(
      onPressed: () => Navigator.pop(dctx),
      child: Text(text,
          style: const TextStyle(color: _muted, fontWeight: FontWeight.w600)),
    );
  }

  AlertDialog _dialog({
    required String title,
    required Widget content,
    required List<Widget> actions,
  }) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(title,
          style: const TextStyle(fontWeight: FontWeight.w800, color: _ink)),
      content: SizedBox(width: 440, child: content),
      actions: actions,
    );
  }

  // ---------- ДЕЙСТВИЯ ----------
  void _addUser(BuildContext context, String type) {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    final roleController = TextEditingController();
    final passwordController = TextEditingController();
    final loginController = TextEditingController();

    showDialog(
      context: context,
      builder: (dctx) => _dialog(
        title: type == 'user' ? 'Новый клиент' : 'Новый админ',
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogField(nameController, 'Имя'),
              _dialogField(emailController, 'Email', keyboard: TextInputType.emailAddress),
              if (type == 'user')
                _dialogField(phoneController, 'Телефон',
                    hint: '77712345', keyboard: TextInputType.phone),
              if (type == 'admin') _dialogField(loginController, 'Логин'),
              _dialogField(passwordController, 'Пароль', isPassword: true),
              if (type == 'user')
                _dialogField(roleController, 'Роль', hint: 'client'),
            ],
          ),
        ),
        actions: [
          _cancelButton(dctx),
          _primaryButton('Добавить', () async {
            final body = <String, dynamic>{
              'type': type,
              'name': nameController.text.trim(),
              'email': emailController.text.trim(),
              'password': passwordController.text.trim(),
            };
            if (type == 'user') {
              body['phone'] = _normPhone(phoneController.text);
              final role = roleController.text.trim();
              if (role.isNotEmpty) body['role'] = role;
            } else {
              body['login'] = loginController.text.trim();
            }
            try {
              await _send('POST', '/api/admin/people', body);
              if (dctx.mounted) Navigator.pop(dctx);
              _snack('Добавлено');
              _load(spinner: false);
            } catch (e) {
              _snack(_clean(e), error: true); // диалог остаётся открытым
            }
          }),
        ],
      ),
    );
  }

  void _editUser(BuildContext context, String type, Map<String, dynamic> data) {
    final nameController = TextEditingController(text: (data['name'] ?? '').toString());
    final emailController = TextEditingController(text: (data['email'] ?? '').toString());
    final phoneController = TextEditingController(text: (data['phone'] ?? '').toString());
    final loginController = TextEditingController(text: (data['login'] ?? '').toString());
    final passwordController = TextEditingController();

    showDialog(
      context: context,
      builder: (dctx) => _dialog(
        title: 'Редактирование',
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogField(nameController, 'Имя'),
              _dialogField(emailController, 'Email', keyboard: TextInputType.emailAddress),
              if (type == 'user')
                _dialogField(phoneController, 'Телефон', keyboard: TextInputType.phone),
              if (type == 'admin') _dialogField(loginController, 'Логин'),
              _dialogField(passwordController, 'Пароль',
                  isPassword: true, hint: 'Без изменений'),
            ],
          ),
        ),
        actions: [
          _cancelButton(dctx),
          _primaryButton('Сохранить', () async {
            final body = <String, dynamic>{
              'name': nameController.text.trim(),
              'email': emailController.text.trim(),
            };
            final newPassword = passwordController.text.trim();
            if (newPassword.isNotEmpty) body['password'] = newPassword;
            if (type == 'user') body['phone'] = _normPhone(phoneController.text);
            if (type == 'admin') body['login'] = loginController.text.trim();

            try {
              await _send('PATCH', '/api/admin/people/$type/${data['id']}', body);
              if (dctx.mounted) Navigator.pop(dctx);
              _snack('Сохранено');
              _load(spinner: false);
            } catch (e) {
              _snack(_clean(e), error: true);
            }
          }),
        ],
      ),
    );
  }

  void _deleteUser(String type, Map<String, dynamic> user) async {
    final bool confirm = await showDialog<bool>(
      context: context,
      builder: (dctx) => _dialog(
        title: 'Удалить пользователя?',
        content: Text(
          '${(user['name'] ?? 'Пользователь').toString()} будет удалён без возможности восстановления.',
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

    if (!confirm) return;
    try {
      await _send('DELETE', '/api/admin/people/$type/${user['id']}');
      _snack('Удалено');
      _load(spinner: false);
    } catch (e) {
      _snack(_clean(e), error: true);
    }
  }

  void _showAddUserSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: _line, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Кого добавить?',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 16),
              _addTile(ctx, 'Клиент', 'Покупатель в приложении',
                  Icons.person_add_alt_1_rounded, 'user'),
              const SizedBox(height: 10),
              _addTile(ctx, 'Админ', 'Доступ к этой панели',
                  Icons.admin_panel_settings_outlined, 'admin'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addTile(
      BuildContext ctx, String title, String subtitle, IconData icon, String type) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pop(ctx);
          _addUser(context, type);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _ink, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(fontSize: 13, color: _muted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _muted),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- ЭКРАН ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            _wide = c.maxWidth >= 880;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _wide ? 1600 : 760),
                child: Column(
                  children: [
                    _buildHeader(),
                    Expanded(child: _buildList()),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _squareButton({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
    bool filled = false,
  }) {
    return Material(
      color: filled ? _accent : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: filled ? BorderSide.none : const BorderSide(color: _line),
      ),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: filled ? Colors.white : _ink, size: 21),
        onPressed: onTap,
      ),
    );
  }

  Widget _buildHeader() {
    final subtitle = _loading
        ? 'Клиенты и администраторы'
        : 'Клиентов: ${_count('user')}, админов: ${_count('admin')}';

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
              const SizedBox(width: 8),
              _squareButton(
                icon: Icons.add_rounded,
                tooltip: 'Добавить',
                onTap: _wide ? _showAddUserDialog : _showAddUserSheet,
                filled: true,
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Пользователи',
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
              controller: searchController,
              style: const TextStyle(fontSize: 15, color: _ink),
              onChanged: (v) => setState(() => searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Имя или телефон',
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
    final types = [
      {'id': 'all', 'name': 'Все'},
      {'id': 'user', 'name': 'Клиенты'},
      {'id': 'admin', 'name': 'Админы'},
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: types.map((t) {
          final id = t['id']!;
          final isSel = filterType == id;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => filterType = id),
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
          );
        }).toList(),
      ),
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _ink, strokeWidth: 2.5));
    }
    if (_error != null && _all.isEmpty) {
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
    final users = _applyFilter(_all);
    final list = RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: users.isEmpty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Icon(Icons.people_outline_rounded, size: 40, color: _muted),
          SizedBox(height: 12),
          Center(
            child: Text('Никого не нашли',
                style: TextStyle(color: _muted, fontSize: 15)),
          ),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(_hPad, _wide ? 4 : 8, _hPad, 32),
        itemCount: users.length,
        itemBuilder: (context, index) {
          final type = users[index]['type'].toString();
          return _wide
              ? _buildUserRow(users[index], type)
              : _buildUserCard(users[index], type);
        },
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

  // ---------- ШИРОКАЯ ВЕРСИЯ (веб / десктоп) ----------
  // ширины колонок общие для шапки и строк, чтобы всё выравнивалось
  static const double _wPhone = 190;
  static const double _wRole = 130;
  static const double _wActions = 100;

  Widget _buildColumnHeader() {
    Widget plain(String t) => Text(
      t,
      style: const TextStyle(
          fontSize: 12, fontWeight: FontWeight.w700, color: _muted),
    );

    // indent: сдвиг слева, чтобы поле начиналось ровно там, где текст колонки
    Widget filterCell(String col, String title, {double indent = 0}) => Padding(
      padding: EdgeInsets.only(left: indent),
      child: Column(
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
              controller:
              colCtrl.putIfAbsent(col, () => TextEditingController()),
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
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(_hPad, 4, _hPad, 2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: filterCell('name', 'Пользователь')),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: filterCell('email', 'Email')),
            const SizedBox(width: 12),
            SizedBox(width: _wPhone, child: filterCell('phone', 'Телефон')),
            const SizedBox(width: 12),
            SizedBox(width: _wRole, child: filterCell('type', 'Тип')),
            const SizedBox(width: 12),
            const SizedBox(width: _wActions),
          ],
        ),
      ),
    );
  }

  Widget _buildUserRow(Map<String, dynamic> user, String type) {
    final name = (user['name'] ?? '-').toString();
    final email = (user['email'] ?? '').toString().trim();
    final phone = (user['phone'] ?? '').toString().trim();
    final isAdmin = type == 'admin';

    Widget cell(String t) => Text(
      t.isEmpty ? '—' : t,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, color: t.isEmpty ? _muted : _ink),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _initials(name),
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _ink),
                        ),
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
                const SizedBox(width: 12),
                Expanded(flex: 3, child: cell(email)),
                const SizedBox(width: 12),
                SizedBox(
                    width: _wPhone,
                    child: cell(phone.isEmpty ? '' : formatPhone(phone))),
                const SizedBox(width: 12),
                SizedBox(
                  width: _wRole,
                  child: Text(
                    isAdmin ? 'Админ' : 'Клиент',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isAdmin ? _accent : _muted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: _wActions,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Изменить',
                        icon: const Icon(Icons.edit_outlined,
                            color: _muted, size: 20),
                        onPressed: () => _editUser(context, type, user),
                      ),
                      IconButton(
                        tooltip: 'Удалить',
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: _muted, size: 20),
                        hoverColor: _red.withAlpha(24),
                        onPressed: () => _deleteUser(type, user),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Выпадашка под заголовком: поиск + галочки (несколько значений = «или»)
  Future<void> _openColumnFilter(BuildContext anchorCtx, String col) async {
    final box = anchorCtx.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    const w = 300.0;
    final screenW = MediaQuery.of(context).size.width;
    final left = (origin.dx - 12).clamp(8.0, screenW - w - 8).toDouble();
    final top = origin.dy + box.size.height + 6;

    String label(String v) {
      if (v.isEmpty) return '—';
      return col == 'phone' ? formatPhone(v) : v;
    }

    // какие значения есть и сколько раз встречаются
    final counts = <String, int>{};
    for (final u in _all) {
      final v = _colValue(u, col);
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final values = counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : label(a).toLowerCase().compareTo(label(b).toLowerCase());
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
              .where((v) =>
          q.isEmpty || label(v).toLowerCase().contains(q.toLowerCase()))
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
                                          label(v),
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

  // На вебе «Добавить» — небольшое окно вместо нижней шторки
  void _showAddUserDialog() {
    showDialog(
      context: context,
      builder: (dctx) => _dialog(
        title: 'Кого добавить?',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _addTile(dctx, 'Клиент', 'Покупатель в приложении',
                Icons.person_add_alt_1_rounded, 'user'),
            const SizedBox(height: 10),
            _addTile(dctx, 'Админ', 'Доступ к этой панели',
                Icons.admin_panel_settings_outlined, 'admin'),
          ],
        ),
        actions: [_cancelButton(dctx, 'Закрыть')],
      ),
    );
  }

  // Клиентов не подписываем: их большинство. Админ выделен цветом текста.
  Widget _rolePill(String type) {
    if (type != 'admin') return const SizedBox.shrink();
    return const Text(
      'админ',
      style: TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600, color: _accent),
    );
  }

  Widget _metaLine(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: _muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: _muted),
            ),
          ),
        ],
      ),
    );
  }

  // Шторка действий с пользователем
  void _showUserActions(String type, Map<String, dynamic> user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        Widget action(String text, Color color, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                onTap();
              },
              style: TextButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: color,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text((user['name'] ?? 'Пользователь').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
                const SizedBox(height: 8),
                action('Изменить', _ink,
                        () => _editUser(context, type, user)),
                action('Удалить', _red, () => _deleteUser(type, user)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildUserCard(Map<String, dynamic> user, String type) {
    final name = (user['name'] ?? '-').toString();
    final email = (user['email'] ?? '').toString().trim();
    final phone = (user['phone'] ?? '').toString().trim();
    final login = (user['login'] ?? '').toString().trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _initials(name),
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: _ink),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _rolePill(type),
                  ],
                ),
                const SizedBox(height: 3),
                if (login.isNotEmpty) _metaLine(Icons.badge_outlined, login),
                if (email.isNotEmpty) _metaLine(Icons.mail_outline_rounded, email),
                if (phone.isNotEmpty) _metaLine(Icons.phone_outlined, formatPhone(phone)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Действия',
            icon: const Icon(Icons.more_horiz_rounded, color: _muted),
            onPressed: () => _showUserActions(type, user),
          ),
        ],
      ),
    );
  }
}