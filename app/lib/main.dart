import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const PumpApp());

class PumpApp extends StatelessWidget {
  const PumpApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'کنترل هوشمند پمپ',
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff126b8a)), useMaterial3: true, fontFamily: 'Arial'),
    home: const Directionality(textDirection: TextDirection.rtl, child: PumpHome()),
  );
}

class PumpHome extends StatefulWidget {
  const PumpHome({super.key});
  @override
  State<PumpHome> createState() => _PumpHomeState();
}

class _PumpHomeState extends State<PumpHome> {
  final _host = TextEditingController(text: 'http://192.168.1.50');
  final _cloud = TextEditingController();
  final _token = TextEditingController();
  String _mode = 'local';
  String _status = 'در انتظار اتصال';
  bool? _running;
  double? _amps;
  bool _busy = false;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      _host.text = p.getString('host') ?? _host.text;
      _cloud.text = p.getString('cloud') ?? '';
      _token.text = p.getString('token') ?? '';
      _mode = p.getString('mode') ?? 'local';
    });
  }
  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('host', _host.text.trim());
    await p.setString('cloud', _cloud.text.trim());
    await p.setString('token', _token.text.trim());
    await p.setString('mode', _mode);
  }
  Uri _uri(String path) {
    final base = (_mode == 'local' ? _host.text : _cloud.text).trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }
  Map<String,String> get _headers => {'Content-Type':'application/json', if (_mode == 'cloud' && _token.text.trim().isNotEmpty) 'Authorization':'Bearer ${_token.text.trim()}'};

  Future<void> _request(String path, {Map<String,dynamic>? body}) async {
    if (_busy) return;
    setState(() { _busy = true; _status = 'در حال ارتباط...'; });
    await _save();
    try {
      final uri = _uri(path);
      final response = body == null
          ? await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8))
          : await http.post(uri, headers: _headers, body: jsonEncode(body)).timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) throw Exception('HTTP ${response.statusCode}: ${response.body}');
      final data = jsonDecode(response.body);
      if (data is Map) {
        setState(() {
          _running = data['pumpOn'] is bool ? data['pumpOn'] as bool : _running;
          _amps = (data['currentA'] is num) ? (data['currentA'] as num).toDouble() : _amps;
          _status = data['message']?.toString() ?? 'ارتباط برقرار است';
        });
      } else { setState(() => _status = 'پاسخ دریافت شد'); }
    } catch (e) { setState(() => _status = 'خطا: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _statusCheck() => _request(_mode == 'local' ? '/api/status' : '/api/status');
  Future<void> _command(String action) => _request('/api/command', body: {'action': action});

  @override
  void dispose() { _host.dispose(); _cloud.dispose(); _token.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isOn = _running == true;
    return Scaffold(
      appBar: AppBar(title: const Text('کنترل هوشمند پمپ'), centerTitle: true),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
          Icon(isOn ? Icons.water : Icons.water_drop_outlined, size: 54, color: isOn ? Colors.green : Colors.blueGrey),
          const SizedBox(height: 8), Text(_running == null ? 'وضعیت نامشخص' : (isOn ? 'پمپ روشن' : 'پمپ خاموش'), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8), Text('جریان: ${_amps == null ? '--' : _amps!.toStringAsFixed(1)} آمپر'),
          const SizedBox(height: 8), Text(_status, textAlign: TextAlign.center),
          const SizedBox(height: 12), FilledButton.icon(onPressed: _busy ? null : _statusCheck, icon: const Icon(Icons.refresh), label: const Text('به‌روزرسانی وضعیت')),
        ]))),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('نوع اتصال', style: TextStyle(fontWeight: FontWeight.bold)),
          SegmentedButton<String>(segments: const [ButtonSegment(value:'local', label:Text('محلی / مودم'), icon:Icon(Icons.wifi)), ButtonSegment(value:'cloud', label:Text('از راه دور'), icon:Icon(Icons.cloud))], selected: {_mode}, onSelectionChanged: (v) async { setState(() => _mode = v.first); await _save(); }),
          const SizedBox(height: 12),
          if (_mode == 'local') TextField(controller: _host, decoration: const InputDecoration(labelText:'IP یا آدرس ESP32', hintText:'http://192.168.1.50', border: OutlineInputBorder())),
          if (_mode == 'cloud') ...[
            TextField(controller: _cloud, decoration: const InputDecoration(labelText:'آدرس Worker', hintText:'https://your-worker.workers.dev', border: OutlineInputBorder())),
            const SizedBox(height: 8), TextField(controller: _token, obscureText: true, decoration: const InputDecoration(labelText:'توکن دسترسی اپ', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 8), OutlinedButton(onPressed: _save, child: const Text('ذخیره تنظیمات اتصال')),
        ]))),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('فرمان دستی', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 10),
          FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Colors.green), onPressed: _busy ? null : () => _command('on'), icon: const Icon(Icons.play_arrow), label: const Text('روشن کردن')),
          const SizedBox(height: 8), FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: _busy ? null : () => _command('off'), icon: const Icon(Icons.stop), label: const Text('خاموش کردن')),
          const SizedBox(height: 8), OutlinedButton(onPressed: _busy ? null : () => _command('auto'), child: const Text('بازگشت به حالت اتوماتیک')),
        ]))),
        const Padding(padding: EdgeInsets.all(8), child: Text('هشدار: فرمان روشن/خاموش فقط پس از تکمیل و آزمایش Firmware و مدار حفاظت استفاده شود. در قطع اینترنت، کنترل ابری در دسترس نیست؛ کنترل و حفاظت محلی باید مستقل بماند.', style: TextStyle(color: Colors.deepOrange), textAlign: TextAlign.center)),
      ]),
    );
  }
}
