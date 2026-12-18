import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'api.dart';

class AdminRequestsScreen extends StatefulWidget {
  final String currentAdminName;

  const AdminRequestsScreen({super.key, required this.currentAdminName});

  @override
  State<AdminRequestsScreen> createState() => _AdminRequestsScreenState();
}

class _AdminRequestsScreenState extends State<AdminRequestsScreen> {
  static const _bg = Color(0xFFF5F5F3);
  static const _ink = Color(0xFF16181D);
  static const _muted = Color(0xFF7B808A);
  static const _line = Color(0xFFE2E3E6);
  static const _accent = Color(0xFFF26B1D);
  static const _red = Color(0xFFD64545);
  static const _field = Color(0xFFF2F1EF);

  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _brands = []; // заявки брендов с несколькими точками
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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
      final res = await Future.wait([
        http
            .get(Uri.parse('${Api.baseUrl}/api/admin/requests'), headers: Api.headers)
            .timeout(const Duration(seconds: 15)),
        http
            .get(Uri.parse('${Api.baseUrl}/api/admin/brand-requests'), headers: Api.headers)
            .timeout(const Duration(seconds: 15)),
      ]);
      if (res[0].statusCode != 200) throw Exception(_errText(res[0]));
      List<Map<String, dynamic>> parse(http.Response r) {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        return (body['requests'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }

      if (!mounted) return;
      setState(() {
        _requests = parse(res[0]);
        _brands = res[1].statusCode == 200 ? parse(res[1]) : [];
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

  // Возвращает null при успехе или текст ошибки
  Future<String?> _post(String path, [Map<String, dynamic>? body]) async {
    try {
      final r = await http
          .post(Uri.parse('${Api.baseUrl}$path'),
          headers: Api.headers, body: jsonEncode(body ?? {}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return _errText(r);
      return null;
    } catch (e) {
      return 'Нет связи с сервером: $e';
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

  String _randomPassword() {
    const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    return List.generate(10, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _snack('Скопировано');
  }

  // ---------- ЭКРАН ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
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
    final total = _requests.length + _brands.length;
    final subtitle = _loading
        ? 'Новые партнёры'
        : total == 0
        ? 'Новых заявок нет'
        : 'Ждут решения: $total';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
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
            'Заявки',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: _ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(fontSize: 15, color: _muted)),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _ink, strokeWidth: 2.5));
    }
    final empty = _requests.isEmpty && _brands.isEmpty;
    if (_error != null && empty) return _buildErrorState(_error!);
    return RefreshIndicator(
      color: _ink,
      onRefresh: () => _load(spinner: false),
      child: empty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.15),
          _buildEmptyState(),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        itemCount: _brands.length + _requests.length,
        itemBuilder: (context, index) => index < _brands.length
            ? _buildBrandCard(context, _brands[index])
            : _buildRequestCard(context, _requests[index - _brands.length]),
      ),
    );
  }

  Widget _logoBox(String logo, double size, double radius, {double iconSize = 24}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(radius),
        image: logo.isNotEmpty
            ? DecorationImage(image: NetworkImage(logo), fit: BoxFit.cover)
            : null,
      ),
      child: logo.isEmpty
          ? Icon(Icons.storefront_rounded, color: _muted, size: iconSize)
          : null,
    );
  }

  Widget _buildRequestCard(BuildContext context, Map<String, dynamic> data) {
    final logo = (data['logo_url'] ?? '').toString();
    final rawPhone = (data['phone'] ?? '').toString();
    final phone = rawPhone.isEmpty ? 'Телефон не указан' : formatPhone(rawPhone);
    final category = _categoryName(data['category']);
    final sub = [phone, if (category.isNotEmpty) category].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showDetails(context, data),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _logoBox(logo, 52, 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (data['name'] ?? 'Без названия').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: _muted),
                      ),
                    ],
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

  String _coords(Map<String, dynamic> data) {
    final lat = num.tryParse('${data['lat']}');
    final lng = num.tryParse('${data['lng']}');
    if (lat == null || lng == null) return '';
    return '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
  }

  void _showDetails(BuildContext context, Map<String, dynamic> data) {
    final logo = (data['logo_url'] ?? '').toString();
    final cat = _categoryName(data['category']);
    final login = (data['login'] ?? '').toString().trim();
    final rawPhone = (data['phone'] ?? '').toString();
    final phone = rawPhone.isEmpty ? '' : formatPhone(rawPhone);
    final branch = (data['branch_name'] ?? '').toString().trim();
    final address = (data['address'] ?? '').toString().trim();

    Widget gap() => const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Divider(height: 1, thickness: 1.5, color: _field),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: _line, borderRadius: BorderRadius.circular(10)),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  // Заведение
                  _block(
                    child: Row(
                      children: [
                        _logoBox(logo, 60, 30, iconSize: 26),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Заведение',
                                  style: TextStyle(fontSize: 13, color: _muted)),
                              const SizedBox(height: 2),
                              Text(
                                (data['name'] ?? 'Заявка').toString(),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: _ink,
                                  letterSpacing: -0.8,
                                  height: 1.1,
                                ),
                              ),
                              if (cat.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(cat,
                                    style: const TextStyle(
                                        fontSize: 14, color: _muted)),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Заявитель
                  _block(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _blockTitle('Заявитель'),
                        const SizedBox(height: 16),
                        _labeled('Контакт', login.isEmpty ? 'Не указан' : login,
                            warn: login.isEmpty, copy: login.isNotEmpty),
                        gap(),
                        _labeled('Телефон', phone.isEmpty ? 'Не указан' : phone,
                            warn: phone.isEmpty, copy: phone.isNotEmpty),
                      ],
                    ),
                  ),

                  // Точка
                  _block(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _blockTitle('Точка'),
                        const SizedBox(height: 16),
                        _labeled('Район', branch.isEmpty ? 'Не указан' : branch,
                            warn: branch.isEmpty),
                        gap(),
                        _labeled('Адрес', address.isEmpty ? 'Не указан' : address,
                            warn: address.isEmpty),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, MediaQuery.of(sheetCtx).padding.bottom + 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _reject(data);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _field,
                          foregroundColor: _red,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                        child: const Text('Отклонить',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _showCredentialsDialog(data);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                        child: const Text('Одобрить и выдать доступ',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: _muted, size: 20),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: Text(label,
                style: const TextStyle(fontSize: 14, color: _muted)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600, color: _ink),
            ),
          ),
        ],
      ),
    );
  }
  // ---------- ДИАЛОГИ ----------
  InputDecoration _fieldDecoration(String label, {String? helper, Widget? suffix}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      labelText: label,
      helperText: helper,
      labelStyle: const TextStyle(color: _muted),
      floatingLabelStyle: const TextStyle(color: _ink),
      suffixIcon: suffix,
      filled: true,
      fillColor: _bg,
      border: border(_line),
      enabledBorder: border(_line),
      focusedBorder: border(_ink, 1.5),
    );
  }

  Future<void> _reject(Map<String, dynamic> data) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Отклонить заявку?',
            style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
        content: const Text(
          'Заявка будет удалена. Заведение сможет подать новую.',
          style: TextStyle(color: _muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: const Text('Нет',
                style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: const Text('Отклонить',
                style: TextStyle(color: _red, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ) ??
        false;
    if (!ok) return;
    final err = await _post('/api/admin/requests/${data['id']}/reject');
    if (err != null) {
      _snack(err, error: true);
    } else {
      _snack('Заявка отклонена');
      _load(spinner: false);
    }
  }

  void _showCredentialsDialog(Map<String, dynamic> data) {
    final loginController = TextEditingController();
    final passwordController = TextEditingController();
    bool obscure = true;
    bool saving = false;
    String? formError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setDialog) {
          Future<void> submit() async {
            final login = loginController.text.trim();
            final pass = passwordController.text.trim();

            if (login.isEmpty || pass.isEmpty) {
              setDialog(() => formError = 'Заполните логин и пароль');
              return;
            }
            if (pass.length < 8) {
              setDialog(() => formError = 'Пароль слишком короткий (минимум 8 символов)');
              return;
            }

            setDialog(() {
              saving = true;
              formError = null;
            });

            final err = await _post('/api/admin/requests/${data['id']}/approve',
                {'login': login, 'password': pass});

            if (err != null) {
              if (dctx.mounted) {
                setDialog(() {
                  saving = false;
                  formError = err; // ошибка показывается в самом окне
                });
              }
              return;
            }

            if (dctx.mounted) Navigator.pop(dctx);
            _showAccessIssued(login, pass);
            _load(spinner: false);
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text('Выдача доступа',
                style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: loginController,
                    enabled: !saving,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (formError != null) setDialog(() => formError = null);
                    },
                    decoration: _fieldDecoration('Логин'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passwordController,
                    enabled: !saving,
                    obscureText: obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (formError != null) setDialog(() => formError = null);
                    },
                    onSubmitted: (_) => saving ? null : submit(),
                    decoration: _fieldDecoration(
                      'Пароль',
                      suffix: IconButton(
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: _muted,
                          size: 20,
                        ),
                        onPressed: () => setDialog(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    child: formError == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                      padding: const EdgeInsets.only(top: 12, left: 2),
                      child: Text(
                        formError!,
                        style: const TextStyle(
                            fontSize: 13, color: _red, height: 1.3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.only(left: 2),
                    child: Text(
                      'После сохранения пароль не показывается, передайте его заведению заранее.',
                      style: TextStyle(fontSize: 12, color: _muted, height: 1.3),
                    ),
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
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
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



  void _showAccessIssued(String login, String pass) {
    if (!mounted) return;

    final all = 'Логин: $login\nПароль: $pass';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => Dialog(
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  children: [
                    _block(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Доступ выдан',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: _ink,
                                letterSpacing: -0.8,
                                height: 1.1,
                              )),
                          const SizedBox(height: 6),
                          const Text(
                            'Передайте данные заведению. Пароль больше не покажется.',
                            style: TextStyle(
                                fontSize: 14, color: _muted, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    _block(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _blockTitle('Вход'),
                          const SizedBox(height: 16),
                          _labeled('Логин', login, copy: true),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(
                                height: 1, thickness: 1.5, color: _field),
                          ),
                          _labeled('Пароль', pass, copy: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: () => _copy(all),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _field,
                            foregroundColor: _ink,
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18)),
                          ),
                          child: const Text('Скопировать всё',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(dctx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18)),
                          ),
                          child: const Text('Готово',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
            onPressed: () => _copy(value),
          ),
        ],
      ),
    );
  }

  // ---------- ЗАЯВКИ БРЕНДОВ (НЕСКОЛЬКО ТОЧЕК) ----------
  List<Map<String, dynamic>> _branchesOf(Map<String, dynamic> data) =>
      (data['branches'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  String _branchTitle(Map<String, dynamic> b) {
    final n = (b['branch_name'] ?? '').toString().trim();
    return n.isEmpty ? 'Точка №${b['id']}' : n;
  }

  // Название категории для людей
  static const Map<String, String> _categoryNames = {
    'restaurant': 'Ресторан',
    'product': 'Продуктовый магазин',
    'apteka': 'Аптека',
    'svetok': 'Цветочный магазин',
    'electronika': 'Электроника',
    'odejda': 'Одежда',
    'stroimaterial': 'Стройматериалы',
  };

  String _categoryName(dynamic raw) {
    final k = (raw ?? '').toString().toLowerCase().trim();
    return _categoryNames[k] ?? k;
  }

  String _pointsWord(int n) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return '$n точка';
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return '$n точки';
    return '$n точек';
  }

  // Логин из названия: кириллица в латиницу, всё лишнее в «_»
  String _slug(String input) {
    const map = {
      'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'e',
      'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm',
      'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
      'ф': 'f', 'х': 'h', 'ц': 'c', 'ч': 'ch', 'ш': 'sh', 'щ': 'sch',
      'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
    };
    final sb = StringBuffer();
    for (final ch in input.toLowerCase().split('')) {
      if (map.containsKey(ch)) {
        sb.write(map[ch]);
      } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
        sb.write(ch);
      } else {
        sb.write('_');
      }
    }
    return sb
        .toString()
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  Widget _chip(String text, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _field,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: _muted),
            const SizedBox(width: 5),
          ],
          Text(text,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
        ],
      ),
    );
  }
  // Строка «значок + текст», по желанию с кнопкой копирования
  Widget _infoRow(IconData icon, String text,
      {bool copy = false, bool warn = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: warn ? _red : _muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: warn ? _red : _ink,
              ),
            ),
          ),
          if (copy)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _copy(text),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.copy_rounded, size: 18, color: _muted),
              ),
            ),
        ],
      ),
    );
  }
  /// Белый скруглённый блок на сером фоне.
  Widget _block({required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
      ),
      child: child,
    );
  }

  Widget _blockTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w900,
        color: _ink,
        letterSpacing: -0.5,
        height: 1.1,
      ),
    );
  }
  /// Телефон с кнопкой копирования, без рамок и плашек.
  Widget _phoneLine(String phone) {
    final empty = phone.isEmpty;
    return Row(
      children: [
        Expanded(
          child: Text(
            empty ? 'Телефон не указан' : phone,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: empty ? _red : _ink,
            ),
          ),
        ),
        if (!empty)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _copy(phone),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.copy_rounded, size: 19, color: _muted),
            ),
          ),
      ],
    );
  }

  /// Подпись мелким серым, под ней значение. По желанию кнопка копирования.
  /// Строка: подпись слева, значение справа. По желанию кнопка копирования.
  Widget _labeled(String label, String value,
      {bool warn = false, bool copy = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 90,
          child: Text(label,
              style: const TextStyle(fontSize: 14, color: _muted)),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: warn ? _red : _ink,
              height: 1.25,
            ),
          ),
        ),
        if (copy)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _copy(value),
            child: const Padding(
              padding: EdgeInsets.fromLTRB(10, 6, 0, 6),
              child: Icon(Icons.copy_rounded, size: 19, color: _muted),
            ),
          ),
      ],
    );
  }

  /// Одна точка: номер, район, адрес, телефон.
  Widget _pointItem(int number, Map<String, dynamic> b) {
    final branch = (b['branch_name'] ?? '').toString().trim();
    final address = (b['address'] ?? '').toString().trim();
    final phone = formatPhone((b['phone'] ?? '').toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Точка $number',
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: _muted),
        ),
        const SizedBox(height: 12),
        _labeled('Район', branch.isEmpty ? 'Не указан' : branch,
            warn: branch.isEmpty),
        const SizedBox(height: 12),
        _labeled('Адрес', address.isEmpty ? 'Не указан' : address,
            warn: address.isEmpty),
        const SizedBox(height: 12),
        _labeled('Телефон', phone.isEmpty ? 'Не указан' : phone,
            warn: phone.isEmpty, copy: phone.isNotEmpty),
      ],
    );
  }


  /// Серая группа строк с белыми разделителями.
  Widget _group(List<Widget> rows) {
    final children = <Widget>[];
    for (int i = 0; i < rows.length; i++) {
      children.add(rows[i]);
      if (i != rows.length - 1) {
        children.add(
            const Divider(height: 1, thickness: 1.5, color: Colors.white));
      }
    }
    return Container(
      decoration: BoxDecoration(
        color: _field,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  /// Строка группы: иконка в белом кружке, подпись, значение, по желанию копирование.
  Widget _row(IconData icon, String label, String value,
      {bool copy = false, bool warn = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: warn ? _red : _ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 12, color: _muted)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: warn ? _red : _ink,
                  ),
                ),
              ],
            ),
          ),
          if (copy)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _copy(value),
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.copy_rounded, size: 17, color: _muted),
              ),
            ),
        ],
      ),
    );
  }
  Widget _buildBrandCard(BuildContext context, Map<String, dynamic> data) {
    final logo = (data['logo_url'] ?? '').toString();
    final branches = _branchesOf(data);
    final cat = _categoryName(data['category']);
    final sub = [if (cat.isNotEmpty) cat, _pointsWord(branches.length)].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showBrandDetails(context, data),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _logoBox(logo, 52, 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (data['name'] ?? 'Без названия').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                      ),
                      const SizedBox(height: 3),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: _muted)),
                      const SizedBox(height: 3),
                      Text(
                        branches.map(_branchTitle).join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink),
                      ),
                    ],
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


  void _showBrandDetails(BuildContext context, Map<String, dynamic> data) {
    final logo = (data['logo_url'] ?? '').toString();
    final branches = _branchesOf(data);
    final cat = _categoryName(data['category']);
    final ownerName = (data['owner_name'] ?? '').toString();
    final ownerPhone = (data['owner_phone'] ?? '').toString();
    final sub = [if (cat.isNotEmpty) cat, _pointsWord(branches.length)].join(' · ');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        decoration: const BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: _line, borderRadius: BorderRadius.circular(10)),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  // Заведение
                  _block(
                    child: Row(
                      children: [
                        _logoBox(logo, 60, 30, iconSize: 26),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Заведение',
                                  style: TextStyle(
                                      fontSize: 13, color: _muted)),
                              const SizedBox(height: 2),
                              Text(
                                (data['name'] ?? 'Заявка').toString(),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: _ink,
                                  letterSpacing: -0.8,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(sub,
                                  style: const TextStyle(
                                      fontSize: 14, color: _muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),


                  // Точки: район, адрес, телефон
                  _block(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _blockTitle('Точки'),
                        const SizedBox(height: 16),
                        for (int i = 0; i < branches.length; i++) ...[
                          if (i > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: Divider(
                                  height: 1, thickness: 1.5, color: _field),
                            ),
                          _pointItem(i + 1, branches[i]),
                        ],
                      ],
                    ),
                  ),

                  // Заявитель
                  if (ownerName.isNotEmpty || ownerPhone.isNotEmpty)
                    _block(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _blockTitle('Заявитель'),
                          const SizedBox(height: 14),
                          if (ownerName.isNotEmpty)
                            _labeled('Имя', ownerName),
                          if (ownerName.isNotEmpty && ownerPhone.isNotEmpty)
                            const SizedBox(height: 12),
                          if (ownerPhone.isNotEmpty)
                            _labeled('Телефон', formatPhone(ownerPhone),
                                copy: true),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, MediaQuery.of(sheetCtx).padding.bottom + 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _rejectBrand(data);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _field,
                          foregroundColor: _red,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                        child: const Text('Отклонить',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _showBrandCredentialsDialog(data);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                        child: const Text('Одобрить и выдать доступ',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _rejectBrand(Map<String, dynamic> data) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Отклонить заявку?',
            style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
        content: const Text(
          'Заявка и все её точки будут удалены. Владелец сможет подать новую.',
          style: TextStyle(color: _muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: const Text('Нет',
                style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: const Text('Отклонить',
                style: TextStyle(color: _red, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ) ??
        false;
    if (!ok) return;
    final err = await _post('/api/admin/brand-requests/${data['id']}/reject');
    if (err != null) {
      _snack(err, error: true);
    } else {
      _snack('Заявка отклонена');
      _load(spinner: false);
    }
  }

  // Доступы: владелец + каждая точка. Пароли предзаполнены случайными.
  void _showBrandCredentialsDialog(Map<String, dynamic> data) {
    final branches = _branchesOf(data);
    final baseSlug = _slug((data['name'] ?? '').toString());
    final ownerLogin =
    TextEditingController(text: baseSlug.length >= 3 ? baseSlug : '');
    final ownerPass = TextEditingController(text: _randomPassword());
    final bLogin = {
      for (final b in branches)
        b['id']: TextEditingController(
            text: '${baseSlug.isEmpty ? 'brand' : baseSlug}_'
                '${_slug((b['branch_name'] ?? '').toString()).isEmpty ? 'tochka${b['id']}' : _slug((b['branch_name'] ?? '').toString())}')
    };
    final bPass = {
      for (final b in branches) b['id']: TextEditingController(text: _randomPassword())
    };
    bool saving = false;
    String? formError;

    bool okLogin(String s) => s.length >= 3 && !s.contains(RegExp(r'\s'));

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setDialog) {
          Future<void> submit() async {
            final oLogin = ownerLogin.text.trim();
            final oPass = ownerPass.text.trim();
            if (!okLogin(oLogin)) {
              setDialog(() => formError = 'Логин владельца: от 3 символов, без пробелов');
              return;
            }
            if (oPass.length < 8) {
              setDialog(() => formError = 'Пароль владельца: минимум 8 символов');
              return;
            }
            final accounts = <Map<String, dynamic>>[];
            for (final b in branches) {
              final l = bLogin[b['id']]!.text.trim();
              final p = bPass[b['id']]!.text.trim();
              if (!okLogin(l)) {
                setDialog(() => formError =
                'Логин точки «${_branchTitle(b)}»: от 3 символов, без пробелов');
                return;
              }
              if (p.length < 8) {
                setDialog(() => formError =
                'Пароль точки «${_branchTitle(b)}»: минимум 8 символов');
                return;
              }
              accounts.add({'id': b['id'], 'login': l, 'password': p});
            }

            setDialog(() {
              saving = true;
              formError = null;
            });

            final err = await _post('/api/admin/brand-requests/${data['id']}/approve', {
              'owner_login': oLogin,
              'owner_password': oPass,
              'branches': accounts,
            });

            if (err != null) {
              if (dctx.mounted) {
                setDialog(() {
                  saving = false;
                  formError = err;
                });
              }
              return;
            }

            if (dctx.mounted) Navigator.pop(dctx);
            _showBrandAccessIssued(data, oLogin, oPass, accounts);
            _load(spinner: false);
          }

          // Поле внутри серой группы: без рамок, подпись внутри
          Widget input(TextEditingController c, String label,
              {bool autofocus = false}) =>
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: c,
                  enabled: !saving,
                  autofocus: autofocus,
                  autocorrect: false,
                  enableSuggestions: false,
                  cursorColor: _ink,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w500, color: _ink),
                  onChanged: (_) {
                    if (formError != null) setDialog(() => formError = null);
                  },
                  decoration: InputDecoration(
                    labelText: label,
                    labelStyle: const TextStyle(fontSize: 14, color: _muted),
                    floatingLabelStyle:
                    const TextStyle(fontSize: 14, color: _muted),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              );

          // Блок: заголовок, пояснение и две строки (логин, пароль)
          Widget access(String title, String? sub, TextEditingController login,
              TextEditingController pass,
              {bool autofocus = false}) {
            return _block(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _blockTitle(title),
                  if (sub != null) ...[
                    const SizedBox(height: 4),
                    Text(sub,
                        style: const TextStyle(fontSize: 13, color: _muted)),
                  ],
                  const SizedBox(height: 14),
                  _group([
                    input(login, 'Логин', autofocus: autofocus),
                    input(pass, 'Пароль'),
                  ]),
                ],
              ),
            );
          }

          return Dialog(
            backgroundColor: _bg,
            surfaceTintColor: Colors.transparent,
            insetPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      children: [
                        _block(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Выдача доступа',
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: _ink,
                                    letterSpacing: -0.8,
                                    height: 1.1,
                                  )),
                              const SizedBox(height: 4),
                              Text((data['name'] ?? '').toString(),
                                  style: const TextStyle(
                                      fontSize: 14, color: _muted)),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 36)),
                                onPressed: saving
                                    ? null
                                    : () => setDialog(() {
                                  ownerPass.text = _randomPassword();
                                  for (final b in branches) {
                                    bPass[b['id']]!.text =
                                        _randomPassword();
                                  }
                                }),
                                icon: const Icon(Icons.autorenew_rounded,
                                    size: 18, color: _ink),
                                label: const Text('Сгенерировать все пароли',
                                    style: TextStyle(
                                        color: _ink,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                        ),
                        access('Владелец', 'Видит все точки', ownerLogin,
                            ownerPass,
                            autofocus: true),
                        for (final b in branches)
                          access('Точка: ${_branchTitle(b)}', null,
                              bLogin[b['id']]!, bPass[b['id']]!),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                      BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          child: formError == null
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              formError!,
                              style: const TextStyle(
                                  fontSize: 13, color: _red, height: 1.3),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 56,
                                child: ElevatedButton(
                                  onPressed:
                                  saving ? null : () => Navigator.pop(dctx),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _field,
                                    foregroundColor: _ink,
                                    disabledBackgroundColor: _field,
                                    elevation: 0,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                        BorderRadius.circular(18)),
                                  ),
                                  child: const Text('Отмена',
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: 56,
                                child: ElevatedButton(
                                  onPressed: saving ? null : submit,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _accent,
                                    disabledBackgroundColor:
                                    _accent.withAlpha(130),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                        BorderRadius.circular(18)),
                                  ),
                                  child: saving
                                      ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5),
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
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showBrandAccessIssued(Map<String, dynamic> data, String ownerLogin,
      String ownerPass, List<Map<String, dynamic>> accounts) {
    if (!mounted) return;
    final titles = {for (final b in _branchesOf(data)) b['id']: _branchTitle(b)};

    final all = StringBuffer();
    all.writeln('${data['name']}: владелец');
    all.writeln('Логин: $ownerLogin');
    all.writeln('Пароль: $ownerPass');
    for (final a in accounts) {
      all.writeln();
      all.writeln('Точка ${titles[a['id']] ?? ''}');
      all.writeln('Логин: ${a['login']}');
      all.writeln('Пароль: ${a['password']}');
    }

    // Блок с логином и паролем
    Widget access(String title, String login, String pass) {
      return _block(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _blockTitle(title),
            const SizedBox(height: 16),
            _labeled('Логин', login, copy: true),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, thickness: 1.5, color: _field),
            ),
            _labeled('Пароль', pass, copy: true),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => Dialog(
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  children: [
                    _block(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Доступ выдан',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: _ink,
                                letterSpacing: -0.8,
                                height: 1.1,
                              )),
                          const SizedBox(height: 6),
                          const Text(
                            'Передайте данные заведению. Пароли больше не покажутся.',
                            style: TextStyle(
                                fontSize: 14, color: _muted, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    access('Владелец', ownerLogin, ownerPass),
                    for (final a in accounts)
                      access('Точка: ${titles[a['id']] ?? ''}',
                          a['login'].toString(), a['password'].toString()),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: () => _copy(all.toString()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _field,
                            foregroundColor: _ink,
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18)),
                          ),
                          child: const Text('Скопировать всё',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(dctx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18)),
                          ),
                          child: const Text('Готово',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- ПУСТО / ОШИБКА ----------
  Widget _buildEmptyState() {
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.inbox_outlined, size: 48, color: _muted),
        SizedBox(height: 14),
        Text('Очередь пуста',
            style: TextStyle(
                color: _ink, fontWeight: FontWeight.w700, fontSize: 18)),
        SizedBox(height: 6),
        Text('Потяните вниз, чтобы обновить',
            style: TextStyle(color: _muted, fontSize: 14)),
      ],
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: _muted),
            const SizedBox(height: 14),
            const Text('Нет связи с сервером',
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 17, color: _ink)),
            const SizedBox(height: 6),
            Text(error,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _muted)),
            const SizedBox(height: 8),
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
}