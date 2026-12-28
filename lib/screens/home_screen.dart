import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shamsi_date/shamsi_date.dart';
import '../core/api.dart';
import 'location_picker.dart';

const _ink = Color(0xFF172A3A);
const _teal = Color(0xFF126B64);
const _mint = Color(0xFFE7F4F1);
const _muted = Color(0xFF718096);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic> config = {};
  bool loading = true;
  bool sending = false;
  String? error;
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final desc = TextEditingController();
  final manualBrand = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<_Day> days = [];
  String? dateRaw;
  String? service;
  String? device;
  String? brand;
  String? subItem;
  String? hour;
  double? locationLat;
  double? locationLng;
  List<String> booked = [];
  int nextNumber = 1;
  List<String> hours = [];
  Color accent = _teal;
  Timer? _queueTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // صف مشترک سایت و اپ را تا وقتی برنامه باز است مرتب به‌روز نگه می‌داریم.
    _queueTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && !loading && !sending) _refreshQueue();
    });
  }
  @override
  void dispose() {
    _queueTimer?.cancel();
    name.dispose(); phone.dispose(); address.dispose(); desc.dispose(); manualBrand.dispose(); _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final c = await Api.instance.getPublicConfig();
      final limit = int.tryParse('${c['days_limit'] ?? 6}') ?? 6;
      final today = Jalali.now();
      final d = List.generate(limit.clamp(1, 30).toInt(), (i) {
        final j = today.add(days: i);
        final rawAscii = '${j.year.toString().padLeft(4, '0')}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}';
        // سایت تاریخ را با Intl fa-IR و ارقام فارسی به API می‌فرستد.
        final raw = _toPersianDigits(rawAscii);
        return _Day(raw, j.day.toString(), _monthName(j.month), i == 0 ? 'امروز' : i == 1 ? 'فردا' : _weekday(j));
      });
      final start = _minutes('${c['work_start'] ?? '09:00'}');
      final end = _minutes('${c['work_end'] ?? '21:00'}');
      final step = (int.tryParse('${c['time_step'] ?? c['slot_interval'] ?? 1}') ?? 1).clamp(1, 12).toInt() * 60;
      final hs = <String>[];
      for (var m = start; m < end; m += step) {
        final h = m ~/ 60;
        hs.add(h.toString());
      }
      if (!mounted) return;
      setState(() {
        config = c; days = d; dateRaw = d.first.raw; hours = hs;
        service = null; device = null; brand = null; subItem = null; hour = null;
        accent = _parseColor(c['site_theme_color']); loading = false;
      });
      await _refreshQueue();
    } catch (e) { if (mounted) setState(() { error = e.toString(); loading = false; }); }
  }

  static String _toPersianDigits(String value) => value.replaceAllMapped(RegExp(r'[0-9]'), (m) => String.fromCharCode(0x06F0 + int.parse(m[0]!)));
  static String _monthName(int m) => const ['', 'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'][m];
  static String _weekday(Jalali d) { try { return d.formatter.wN; } catch (_) { return 'روز مراجعه'; } }
  Color _parseColor(dynamic value) {
    final s = (value ?? '').toString().replaceAll('#', '').trim();
    if (s.length == 6) { final n = int.tryParse('FF$s', radix: 16); if (n != null && n != 0xFF000000 && n != 0xFFFFFFFF) return Color(n); }
    return _teal;
  }
  int _minutes(String s) { final p = s.split(':'); if (p.length != 2) return 9 * 60; return (int.tryParse(p[0]) ?? 9) * 60 + (int.tryParse(p[1]) ?? 0); }
  List<Map<String, dynamic>> get services => (config['services_hierarchy'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  Map<String, dynamic>? get selectedService { for (final s in services) { if (s['title'] == service) return s; } return null; }
  List<Map<String, dynamic>> get devices => (selectedService?['devices'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  Map<String, dynamic>? get selectedDevice { for (final d in devices) { if (d['name'] == device) return d; } return null; }
  List<dynamic> get brands => selectedDevice?['brands'] as List? ?? [];
  List<dynamic> get subItems => selectedDevice?['sub_items'] as List? ?? [];
  Map<String, dynamic>? get selectedBrand {
    for (final b in brands) { if (b is Map && b['name'] == brand) return Map<String, dynamic>.from(b); }
    return null;
  }

  Future<void> _refreshQueue() async {
    if (dateRaw == null) return;
    try {
      final q = await Api.instance.getQueue(dateRaw!);
      if (!mounted) return;
      setState(() { booked = (q['booked_times'] as List? ?? []).map((e) => e.toString()).toList(); nextNumber = int.tryParse('${q['next_number'] ?? 1}') ?? 1; });
    } catch (_) { }
  }

  bool _isPastHour(String value) {
    if (dateRaw == null || days.isEmpty || dateRaw != days.first.raw) return false;
    return (int.tryParse(value) ?? -1) <= DateTime.now().hour;
  }

  bool _isBooked(String value) {
    final start = int.tryParse(value) ?? -1;
    final step = (int.tryParse('${config['time_step'] ?? config['slot_interval'] ?? 1}') ?? 1).clamp(1, 12);
    for (var h = start; h < start + step; h++) { if (booked.contains(h.toString())) return true; }
    return false;
  }

  Future<void> _pickLocation() async {
    final picked = await Navigator.push<PickedLocation>(context, MaterialPageRoute(builder: (_) => LocationPickerScreen(initialLat: locationLat, initialLng: locationLng)));
    if (picked == null || !mounted) return;
    setState(() {
      locationLat = picked.lat; locationLng = picked.lng;
      if (picked.address.isNotEmpty) address.text = picked.address;
    });
  }

  Future<void> _submit() async {
    if (name.text.trim().isEmpty || !RegExp(r'^09\d{9}$').hasMatch(phone.text.trim())) { _toast('نام و شماره موبایل معتبر را وارد کنید.'); return; }
    if (service == null || device == null || dateRaw == null || hour == null) { _toast('خدمت، دستگاه، تاریخ و ساعت را انتخاب کنید.'); return; }
    if (_isPastHour(hour!) || _isBooked(hour!)) { _toast('این بازه زمانی قابل رزرو نیست.'); return; }
    final chosenBrand = brands.isNotEmpty ? (brand ?? '') : manualBrand.text.trim();
    if (brands.isNotEmpty && chosenBrand.isEmpty) { _toast('برند دستگاه را انتخاب کنید.'); return; }
    if (brands.isEmpty && config['allow_manual_brand'] == true && chosenBrand.isEmpty) { _toast('نام برند را وارد کنید.'); return; }
    if (subItems.isNotEmpty && subItem == null) { _toast('مدل یا نوع دستگاه را انتخاب کنید.'); return; }
    if (selectedService?['show_problem_desc'] == true && desc.text.trim().isEmpty) { _toast('شرح خرابی را وارد کنید.'); return; }
    final day = days.firstWhere((d) => d.raw == dateRaw);
    final deviceValue = [device, if (subItem != null) subItem].whereType<String>().join(' - ');
    final payload = <String, dynamic>{
      'name': name.text.trim(), 'phone': phone.text.trim(), 'address': address.text.trim(),
      'location_lat': locationLat, 'location_lng': locationLng,
      'request': service, 'device': deviceValue, 'brand': chosenBrand,
      'desc': (selectedService?['show_problem_desc'] == true) ? desc.text.trim() : 'ندارد',
      'date': '${day.weekday} ${day.day} ${day.month}', 'date_raw': dateRaw, 'time': _hourLabel(hour!), 'hour_val': hour,
    };
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text('تأیید اطلاعات نوبت', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: _mint, borderRadius: BorderRadius.circular(12)), child: Text('نوبت شماره $nextNumber', textAlign: TextAlign.center, style: TextStyle(color: accent, fontWeight: FontWeight.w900))),
        const SizedBox(height: 10),
        _previewLine('مشتری', name.text.trim()), _previewLine('موبایل', phone.text.trim()),
        _previewLine('سرویس', service ?? ''), _previewLine('دستگاه', deviceValue),
        _previewLine('برند', chosenBrand.isEmpty ? 'ثبت نشده' : chosenBrand), _previewLine('نشانی', address.text.trim()),
        _previewLine('تاریخ', payload['date'].toString()), _previewLine('ساعت', payload['time'].toString()),
        if (locationLat != null) _previewLine('موقعیت نقشه', 'انتخاب شده ✓'),
        if (desc.text.trim().isNotEmpty) _previewLine('شرح خرابی', desc.text.trim()),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ویرایش')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأیید نهایی'))],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => sending = true);
    try {
      final result = await Api.instance.createBooking(payload);
      if (!mounted) return;
      setState(() => sending = false);
      if (result['status'] == 'ok') {
        await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          icon: Icon(Icons.check_circle_rounded, color: accent, size: 54),
          title: const Text('نوبت با موفقیت ثبت شد', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900)),
          content: Text('درخواست شما ثبت شد.\nشماره نوبت: $nextNumber\nتاریخ: ${day.weekday} ${day.day} ${day.month}\nساعت: $hour', textAlign: TextAlign.center),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('متوجه شدم'))],
        ));
        name.clear(); phone.clear(); address.clear(); desc.clear(); manualBrand.clear();
        setState(() { service = null; device = null; brand = null; subItem = null; hour = null; locationLat = null; locationLng = null; });
        await _refreshQueue();
      }
    } catch (e) { if (mounted) { setState(() => sending = false); _toast(e is ApiException ? e.message : 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.'); } }
  }

  Future<void> _resetForm() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('پاک کردن فرم'), content: const Text('اطلاعات واردشده پاک شود؟'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ادامه تکمیل فرم')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بله، پاک شود'))],
    ));
    if (ok == true && mounted) {
      name.clear(); phone.clear(); address.clear(); desc.clear(); manualBrand.clear();
      setState(() { service = null; device = null; brand = null; subItem = null; hour = null; locationLat = null; locationLng = null; });
    }
  }

  void _toast(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating, backgroundColor: _ink));

  Future<void> _openLink(String url) async {
    final uri = Uri.parse(url);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _toast('امکان باز کردن این پیوند وجود ندارد.');
    } catch (_) {
      if (mounted) _toast('امکان باز کردن این پیوند وجود ندارد.');
    }
  }

  Future<void> _callNumber(String number) async {
    final uri = Uri(scheme: 'tel', path: number);
    try {
      final ok = await launchUrl(uri);
      if (!ok && mounted) _toast('شماره‌گیر گوشی در دسترس نیست.');
    } catch (_) {
      if (mounted) _toast('شماره‌گیر گوشی در دسترس نیست.');
    }
  }

  Future<bool> _confirmExit() async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text('خروج از برنامه'),
      content: const Text('آیا می‌خواهید از برنامه خارج شوید؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ادامه کار')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بستن برنامه')),
      ],
    ));
    if (yes != true || !mounted) return false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xCC10232D),
      builder: (ctx) => const _ExitAnimation(),
    );
    if (mounted) await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final title = (config['site_title'] ?? 'نوبت‌دهی خدمات فنی حاجی‌پور').toString();
    return WillPopScope(
      onWillPop: _confirmExit,
      child: Scaffold(
        key: _scaffoldKey,
        drawer: _appDrawer(),
        appBar: AppBar(
          backgroundColor: Colors.white, surfaceTintColor: Colors.white, elevation: 0,
          leading: Builder(builder: (ctx) => IconButton(tooltip: 'منو', onPressed: () => Scaffold.of(ctx).openDrawer(), icon: const Icon(Icons.menu_rounded, size: 27, color: _ink))),
          title: Text('نوبت‌دهی حاجی‌پور', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _ink)),
          actions: [
            IconButton(tooltip: 'بارگذاری مجدد', onPressed: loading ? null : _load, icon: const Icon(Icons.refresh_rounded, color: _teal)),
            PopupMenuButton<String>(
              tooltip: 'گزینه‌های بیشتر',
              icon: const Icon(Icons.more_vert_rounded, color: _ink),
              onSelected: (value) { if (value == 'website') _openLink('https://hajipourtechnicalservices.ir'); },
              itemBuilder: (context) => const [PopupMenuItem<String>(value: 'website', child: Row(children: [Icon(Icons.language_rounded, color: _teal), SizedBox(width: 10), Text('سایت ما')]))],
            ),
            IconButton(tooltip: 'بستن برنامه', onPressed: _confirmExit, icon: const Icon(Icons.close_rounded, color: _ink)),
          ],
        ),
        backgroundColor: const Color(0xFFF3F6F8),
        body: loading ? _startupLoading() : error != null ? _errorView() : RefreshIndicator(
          onRefresh: _load,
          child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            if ((config['header_url'] ?? '').toString().startsWith('http')) _remoteBanner(config['header_url'].toString()),
            _hero(title),
            if ((config['announcements'] as List? ?? []).isNotEmpty) ...[_announcements(), const SizedBox(height: 14)],
            const SizedBox(height: 18),
            Row(children: [Container(width: 4, height: 30, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(5))), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('ثبت درخواست نوبت', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _ink)), Text('اطلاعات زیر را با دقت تکمیل کنید', style: TextStyle(fontSize: 11, color: _muted))]))]),
            const SizedBox(height: 13),
            _sectionCard('اطلاعات مشتری', Icons.person_pin_circle_outlined, [
              _label('نام و نام خانوادگی'), TextField(controller: name, textInputAction: TextInputAction.next, decoration: _decoration('نام کامل خود را وارد کنید', Icons.person_outline_rounded)),
              const SizedBox(height: 13), _label('شماره موبایل'), TextField(controller: phone, keyboardType: TextInputType.phone, maxLength: 11, textDirection: TextDirection.ltr, textAlign: TextAlign.right, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: _decoration('09xxxxxxxxx', Icons.phone_android_rounded).copyWith(counterText: '')),
              const SizedBox(height: 13), _label('نشانی دقیق محل'), TextField(controller: address, maxLines: 2, decoration: _decoration('نام محله، خیابان، پلاک...', Icons.location_on_outlined)),
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: _pickLocation, icon: Icon(Icons.map_outlined, color: accent), label: Text(locationLat == null ? 'ارسال موقعیت روی نقشه' : 'ویرایش موقعیت انتخاب‌شده', style: TextStyle(color: accent, fontWeight: FontWeight.w800)), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), side: BorderSide(color: accent.withValues(alpha: .35)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
              const SizedBox(height: 6), Text(locationLat == null ? 'در صورت تمایل، موقعیت دقیق را هم روی نقشه انتخاب کنید.' : 'موقعیت مکانی به درخواست شما پیوست شده است.', style: TextStyle(fontSize: 11, color: locationLat == null ? _muted : accent)),
            ]),
            const SizedBox(height: 13),
            _sectionCard('جزئیات خدمات', Icons.home_repair_service_outlined, [
              _label('🛠 سرویس'), DropdownButtonFormField<String>(value: service, isExpanded: true, hint: const Text('انتخاب کنید'), decoration: _decoration('', null), items: services.map((s) => DropdownMenuItem(value: s['title']?.toString(), child: Text(s['title']?.toString() ?? '', overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => setState(() { service = v; device = null; brand = null; subItem = null; })),
              if (service != null) ...[const SizedBox(height: 13), _label('📺 دستگاه'), DropdownButtonFormField<String>(value: device, isExpanded: true, hint: const Text('انتخاب دستگاه'), decoration: _decoration('', null), items: devices.map((d) => DropdownMenuItem(value: d['name']?.toString(), child: Text(d['name']?.toString() ?? ''))).toList(), onChanged: (v) => setState(() { device = v; brand = null; subItem = null; manualBrand.clear(); }))],
              if (device != null && subItems.isNotEmpty) ...[const SizedBox(height: 13), _label('📦 مدل یا نوع دستگاه'), DropdownButtonFormField<String>(value: subItem, isExpanded: true, hint: const Text('انتخاب مدل/نوع'), decoration: _decoration('', null), items: subItems.map((e) => DropdownMenuItem(value: e.toString(), child: Text(e.toString()))).toList(), onChanged: (v) => setState(() => subItem = v))],
              if (device != null && brands.isNotEmpty) ...[const SizedBox(height: 13), _label('🏷 برند دستگاه'), DropdownButtonFormField<String>(value: brand, isExpanded: true, hint: const Text('انتخاب برند'), decoration: _decoration('', null), items: brands.map((b) { final n = b is Map ? b['name'] : b; return DropdownMenuItem(value: n.toString(), child: Text(n.toString())); }).toList(), onChanged: (v) => setState(() => brand = v)), if ((selectedBrand?['notice'] ?? '').toString().trim().isNotEmpty) _notice(selectedBrand!['notice'].toString())],
              if (device != null && brands.isEmpty && config['allow_manual_brand'] == true) ...[const SizedBox(height: 13), _label('🏷 برند دستگاه'), TextField(controller: manualBrand, decoration: _decoration('نام برند را بنویسید...', Icons.sell_outlined))],
              if ((selectedDevice?['min_fee'] ?? '').toString().trim().isNotEmpty) _notice('حداقل دستمزد: ${selectedDevice!['min_fee']} تومان'),
              if (selectedService?['show_problem_desc'] == true) ...[const SizedBox(height: 13), _label('📝 توضیحات خرابی'), TextField(controller: desc, maxLines: 3, decoration: _decoration('مشکل دستگاه را کوتاه بنویسید...', Icons.description_outlined))],
            ]),
            const SizedBox(height: 13),
            _sectionCard('زمان مراجعه', Icons.calendar_month_rounded, [
              _label('📅 انتخاب روز مراجعه'),
              DropdownButtonFormField<String>(
                value: dateRaw,
                isExpanded: true,
                decoration: _decoration('روز موردنظر را انتخاب کنید', Icons.calendar_month_rounded),
                items: days.map((d) => DropdownMenuItem<String>(
                  value: d.raw,
                  child: Text('${d.weekday} ${d.day} ${d.month}', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() { dateRaw = value; hour = null; booked = []; });
                  _refreshQueue();
                },
              ),
              const SizedBox(height: 16), _label('⏰ انتخاب ساعت مراجعه'),
              DropdownButtonFormField<String>(
                value: hour,
                isExpanded: true,
                decoration: _decoration('ساعت آزاد را انتخاب کنید', Icons.access_time_rounded),
                items: hours.where((h) => !_isBooked(h) && !_isPastHour(h)).map((h) => DropdownMenuItem<String>(
                  value: h, child: Text(_hourLabel(h)),
                )).toList(),
                onChanged: (value) => setState(() => hour = value),
              ),
              if (hours.where((h) => !_isBooked(h) && !_isPastHour(h)).isEmpty)
                Padding(padding: const EdgeInsets.only(top: 9), child: Text('برای این تاریخ ساعت آزادی باقی نمانده است.', style: TextStyle(color: Colors.red.shade700, fontSize: 11))),
              const SizedBox(height: 10), Row(children: [Icon(Icons.info_outline_rounded, size: 15, color: _muted), const SizedBox(width: 5), Expanded(child: Text('ساعت‌های رزروشده قابل انتخاب نیستند  •  نوبت بعدی: $nextNumber', style: const TextStyle(fontSize: 11, color: _muted))) ]),
            ]),
            const SizedBox(height: 18),
            SizedBox(height: 56, child: FilledButton.icon(onPressed: sending ? null : _submit, icon: sending ? const SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.event_available_rounded), label: Text(sending ? 'در حال ثبت درخواست...' : 'ثبت درخواست نوبت', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)), style: FilledButton.styleFrom(backgroundColor: accent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)), elevation: 2))),
            const SizedBox(height: 8),
            SizedBox(height: 48, child: OutlinedButton.icon(onPressed: sending ? null : _resetForm, icon: const Icon(Icons.refresh_rounded), label: const Text('انصراف و پاک کردن فرم'), style: OutlinedButton.styleFrom(foregroundColor: _muted, side: const BorderSide(color: Color(0xFFDCE4E9)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))))),
            const SizedBox(height: 10),
            if ((config['footer_url'] ?? '').toString().startsWith('http')) _remoteBanner(config['footer_url'].toString()),
            Center(child: Text('خدمات فنی حاجی‌پور • رزرو آسان و سریع', style: TextStyle(fontSize: 10, color: _muted))),
          ]),
        ),
      ),
    );
  }

  Widget _previewLine(String title, String value) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 82, child: Text(title, style: const TextStyle(color: _muted, fontSize: 11))), Expanded(child: Text(value, textAlign: TextAlign.start, style: const TextStyle(color: _ink, fontSize: 11, fontWeight: FontWeight.w700)))]));

  Widget _appDrawer() => Drawer(
    backgroundColor: Colors.white,
    child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(padding: const EdgeInsets.fromLTRB(20, 24, 20, 22), decoration: BoxDecoration(gradient: LinearGradient(colors: [accent, accent.withValues(alpha: .78)], begin: Alignment.topRight, end: Alignment.bottomLeft)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 58, height: 58, padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17)), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/logo.webp', fit: BoxFit.contain)),),
          const Spacer(), IconButton(onPressed: () => _scaffoldKey.currentState?.closeDrawer(), icon: const Icon(Icons.close_rounded, color: Colors.white)),
        ]),
        const SizedBox(height: 12), const Text('خدمات فنی حاجی‌پور', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 4), const Text('سامانه رزرو و پیگیری نوبت', style: TextStyle(color: Colors.white70, fontSize: 12)),
      ])),
      const SizedBox(height: 8),
      _drawerGroupTitle('تماس با ما'),
      _drawerLink(Icons.phone_in_talk_rounded, '۰۹۳۵۲۶۰۷۳۲۹', () => _callNumber('09352607329')),
      _drawerLink(Icons.phone_in_talk_rounded, '۰۹۳۵۲۶۰۷۳۳۰', () => _callNumber('09352607330')),
      const Divider(height: 20, indent: 18, endIndent: 18),
      _drawerGroupTitle('وب‌سایت مجموعه'),
      _drawerLink(Icons.language_rounded, 'سایت ما', () => _openLink('https://hajipourtechnicalservices.ir')),
      const Divider(height: 20, indent: 18, endIndent: 18),
      _drawerGroupTitle('شبکه‌های اجتماعی'),
      _drawerLink(Icons.camera_alt_rounded, 'پیج اینستاگرام', () => _openLink('https://www.instagram.com/ts_of_ah')),
      const Divider(height: 20, indent: 18, endIndent: 18),
      _drawerGroupTitle('ارتباط در پیام‌رسان‌ها'),
      _drawerLink(Icons.chat_rounded, 'واتساپ', () => _openLink('https://wa.me/989352607330')),
      _drawerLink(Icons.send_rounded, 'بله', () => _openLink('https://ble.ir/hajipourtechnicalservices')),
      _drawerLink(Icons.send_rounded, 'سروش پلاس', () => _openLink('https://splus.ir/hajipourtechnicalservices')),
      _drawerLink(Icons.send_rounded, 'ایتا', () => _openLink('https://eitaa.com/hajipourtechnicalservices')),
      const Spacer(), const Divider(height: 1),
      ListTile(leading: const Icon(Icons.power_settings_new_rounded, color: Color(0xFFCB4545)), title: const Text('بستن برنامه', style: TextStyle(color: Color(0xFFCB4545), fontWeight: FontWeight.w800, fontSize: 13)), trailing: const Icon(Icons.chevron_left_rounded, color: Color(0xFFB4BEC7)), onTap: () async { _scaffoldKey.currentState?.closeDrawer(); await _confirmExit(); }),
      const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 18), child: Text('خدمات فنی حاجی‌پور', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 10))),
    ])),
  );

  Widget _drawerGroupTitle(String title) => Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 2), child: Text(title, style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w900)));

  Widget _drawerLink(IconData icon, String title, Future<void> Function() action) => ListTile(
    dense: true, leading: Icon(icon, color: _ink, size: 20), title: Text(title, style: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 13)),
    trailing: const Icon(Icons.chevron_left_rounded, color: Color(0xFFB4BEC7)),
    onTap: () async { _scaffoldKey.currentState?.closeDrawer(); await action(); },
  );

  Widget _startupLoading() => Container(
    width: double.infinity, color: const Color(0xFFF4F7F8),
    child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      _StartupLogo(accent: accent),
      const SizedBox(height: 24), const Text('خدمات فنی حاجی‌پور', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _ink)),
      const SizedBox(height: 7), const Text('در حال آماده‌سازی سامانه نوبت‌دهی', style: TextStyle(fontSize: 12, color: _muted)),
      const SizedBox(height: 22), SizedBox(width: 150, child: LinearProgressIndicator(minHeight: 4, borderRadius: BorderRadius.circular(8), color: _teal, backgroundColor: _mint)),
    ])),
  );

  Widget _remoteBanner(String url) => Padding(padding: const EdgeInsets.only(bottom: 12), child: ClipRRect(borderRadius: BorderRadius.circular(17), child: Image.network(url, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())));

  Widget _hero(String title) => Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(gradient: LinearGradient(colors: [accent, Color.lerp(accent, const Color(0xFF152C42), .35)!], begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: accent.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 8))]), child: Row(children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)), const SizedBox(height: 8), Text((config['welcome_msg'] ?? 'برای دریافت خدمات، زمان مناسب خود را انتخاب کنید').toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.6)), const SizedBox(height: 13), const Row(children: [Icon(Icons.verified_rounded, color: Color(0xFFB9E8D9), size: 16), SizedBox(width: 5), Text('رزرو آنلاین و سریع', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))])])),
    const SizedBox(width: 12), _logo(),
  ]));

  Widget _logo() {
    final url = (config['logo_url'] ?? '').toString();
    if (url.startsWith('http')) return Container(width: 70, height: 70, padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.home_repair_service_rounded, size: 38, color: _teal))));
    return Container(width: 70, height: 70, padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset('assets/logo.webp', fit: BoxFit.contain)));
  }

  Widget _announcements() {
    final items = (config['announcements'] as List? ?? []).whereType<Map>().toList()..sort((a, b) => (int.tryParse('${a['priority'] ?? 99}') ?? 99).compareTo(int.tryParse('${b['priority'] ?? 99}') ?? 99));
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(children: items.map((item) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFF7E5), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF4E4BD))), child: Row(children: [const Icon(Icons.campaign_rounded, color: Color(0xFFB7791F)), const SizedBox(width: 8), Expanded(child: Text('${item['text'] ?? ''}', style: const TextStyle(color: Color(0xFF77551E), fontSize: 12, fontWeight: FontWeight.w600)))]))).toList());
  }

  Widget _sectionCard(String title, IconData icon, List<Widget> children) => Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(21), border: Border.all(color: const Color(0xFFE8EDF1)), boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 12, offset: Offset(0, 4))]), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [Icon(icon, color: accent, size: 19), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _ink))]), const SizedBox(height: 15), ...children]));
  Widget _label(String text) => Padding(padding: const EdgeInsets.only(bottom: 7), child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _ink)));
  InputDecoration _decoration(String hint, IconData? icon) => InputDecoration(hintText: hint, prefixIcon: icon == null ? null : Icon(icon, color: _muted, size: 19), filled: true, fillColor: const Color(0xFFF8FAFB), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE5EBEF))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE5EBEF))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.5)));
  Widget _notice(String text) => Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: const Color(0xFFFFF7E5), borderRadius: BorderRadius.circular(12)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.info_outline_rounded, size: 17, color: Color(0xFFB7791F)), const SizedBox(width: 7), Expanded(child: Text(text, style: const TextStyle(color: Color(0xFF77551E), fontSize: 11, height: 1.5)))]));
  String _hourLabel(String h) { final hour = int.tryParse(h) ?? 0; final interval = (int.tryParse('${config['time_step'] ?? config['slot_interval'] ?? 1}') ?? 1).clamp(1, 12); final end = (hour + interval).clamp(0, 24); final period = hour >= 6 && hour < 12 ? 'صبح' : hour >= 12 && hour < 14 ? 'ظهر' : hour >= 14 && hour < 17 ? 'بعد از ظهر' : hour >= 17 && hour < 20 ? 'عصر' : 'شب'; final a = hour % 12 == 0 ? 12 : hour % 12; final b = end % 12 == 0 ? 12 : end % 12; return '$a تا $b ($period)'; }
  Widget _errorView() => Center(child: Padding(padding: const EdgeInsets.all(28), child: Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0xFFE6ECEF)), boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 24, offset: Offset(0, 8))]), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 82, height: 82, decoration: const BoxDecoration(color: Color(0xFFFFF1E9), shape: BoxShape.circle), child: const Icon(Icons.wifi_off_rounded, size: 42, color: Color(0xFFD66B42))),
    const SizedBox(height: 18), const Text('اینترنت شما قطع است!', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _ink)),
    const SizedBox(height: 9), const Text('لطفاً اتصال اینترنت گوشی خود را بررسی کنید و دوباره تلاش کنید.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.8, color: _muted)),
    const SizedBox(height: 20), SizedBox(width: double.infinity, height: 49, child: FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('تلاش مجدد'), style: FilledButton.styleFrom(backgroundColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))))),
  ]))));
}


class _StartupLogo extends StatefulWidget {
  final Color accent;
  const _StartupLogo({required this.accent});
  @override
  State<_StartupLogo> createState() => _StartupLogoState();
}

class _StartupLogoState extends State<_StartupLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() { _pulse.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _pulse, builder: (context, child) => Transform.scale(scale: .96 + (_pulse.value * .04), child: child), child: Container(width: 132, height: 132, padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(34), boxShadow: [BoxShadow(color: widget.accent.withValues(alpha: .14), blurRadius: 28, offset: const Offset(0, 10))]), child: ClipRRect(borderRadius: BorderRadius.circular(27), child: Image.asset('assets/logo.webp', fit: BoxFit.contain))));
}

class _Day { final String raw; final String day; final String month; final String weekday; _Day(this.raw, this.day, this.month, this.weekday); }

class _ExitAnimation extends StatefulWidget {
  const _ExitAnimation();
  @override
  State<_ExitAnimation> createState() => _ExitAnimationState();
}

class _ExitAnimationState extends State<_ExitAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 850))..forward();
  @override
  void initState() { super.initState(); Future<void>.delayed(const Duration(milliseconds: 1050), () { if (mounted) Navigator.of(context).pop(); }); }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Center(child: FadeTransition(opacity: CurvedAnimation(parent: _controller, curve: Curves.easeInOut), child: ScaleTransition(scale: Tween<double>(begin: .82, end: 1).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack)), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 116, height: 116, padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)), child: ClipRRect(borderRadius: BorderRadius.circular(23), child: Image.asset('assets/logo.webp', fit: BoxFit.contain))),
    const SizedBox(height: 22), const Text('با تشکر از همراهی شما', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
    const SizedBox(height: 8), const Text('خدمات فنی حاجی‌پور', style: TextStyle(color: Colors.white70, fontSize: 12)),
    const SizedBox(height: 22), const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
  ]))));
}
