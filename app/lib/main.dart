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
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff126b8a),
          ),
          useMaterial3: true,
          fontFamily: 'Arial',
        ),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: PumpHome(),
        ),
      );
}

class PumpHome extends StatefulWidget {
  const PumpHome({super.key});

  @override
  State<PumpHome> createState() => _PumpHomeState();
}

class _PumpHomeState extends State<PumpHome> {
  // ESP32 SoftAP default address. If connected through a router, enter
  // the ESP32's actual LAN address in the field below.
  final _host = TextEditingController(text: 'http://192.168.4.1');
  final _cloud = TextEditingController();
  final _token = TextEditingController();

  String _mode = 'local';
  String _status = 'در انتظار اتصال';
  bool? _running;
  double? _amps;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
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

  Uri _uri(String path, {bool cloud = false}) {
    final base = (cloud ? _cloud.text : _host.text)
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }

  Map<String, String> get _headers => {
        if (_mode == 'cloud' && _token.text.trim().isNotEmpty)
          'Authorization': 'Bearer ${_token.text.trim()}',
        if (_mode == 'cloud') 'Content-Type': 'application/json',
      };

  void _applyStatus(Map data, {bool local = false}) {
    final runningValue = local ? data['pumpState'] : data['pumpOn'];
    final currentValue = local ? data['current'] : data['currentA'];

    setState(() {
      if (runningValue is bool) _running = runningValue;
      if (currentValue is num) _amps = currentValue.toDouble();
      if (local) {
        _status = 'ارتباط با ESP32 برقرار است';
      } else {
        _status = data['message']?.toString() ??
            (data['online'] == false
                ? 'دستگاه آفلاین است یا هنوز داده‌ای نفرستاده'
                : 'ارتباط برقرار است');
      }
    });
  }

  Future<void> _statusCheck() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'در حال دریافت وضعیت...';
    });
    await _save();

    try {
      if (_mode == 'local') {
        final response = await http
            .get(_uri('/getTime'))
            .timeout(const Duration(seconds: 8));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) {
          throw const FormatException('پاسخ /getTime معتبر نیست');
        }
        _applyStatus(decoded, local: true);
      } else {
        final response = await http
            .get(_uri('/api/status', cloud: true), headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map) {
          throw const FormatException('پاسخ سرور معتبر نیست');
        }
        _applyStatus(decoded);
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'خطا در اتصال: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _command(String action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'در حال ارسال فرمان...';
    });
    await _save();

    try {
      if (_mode == 'local') {
        // The currently installed ESP32 firmware serves /on and /off
        // as GET endpoints and returns an HTML page, not JSON.
        final path = action == 'on' ? '/on' : '/off';
        final response = await http
            .get(_uri(path))
            .timeout(const Duration(seconds: 8));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }

        final statusResponse = await http
            .get(_uri('/getTime'))
            .timeout(const Duration(seconds: 8));
        if (statusResponse.statusCode < 200 ||
            statusResponse.statusCode >= 300) {
          throw Exception(
              'فرمان ارسال شد، اما دریافت وضعیت ناموفق بود: HTTP ${statusResponse.statusCode}');
        }
        final decoded = jsonDecode(statusResponse.body);
        if (decoded is! Map) {
          throw const FormatException('پاسخ وضعیت ESP32 معتبر نیست');
        }
        _applyStatus(decoded, local: true);
        setState(() => _status = action == 'on'
            ? 'فرمان روشن‌کردن ارسال شد'
            : 'فرمان خاموش‌کردن ارسال شد');
      } else {
        final response = await http
            .post(
              _uri('/api/command', cloud: true),
              headers: _headers,
              body: jsonEncode({'action': action}),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
        final decoded = jsonDecode(response.body);
        setState(() {
          _status = decoded is Map
              ? (decoded['message']?.toString() ??
                  'فرمان به سرور ارسال شد؛ اجرای آن پس از دریافت دستگاه انجام می‌شود')
              : 'فرمان به سرور ارسال شد';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'خطا در ارسال فرمان: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _host.dispose();
    _cloud.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOn = _running == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('کنترل هوشمند پمپ'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Icon(
                    isOn ? Icons.water : Icons.water_drop_outlined,
                    size: 54,
                    color: isOn ? Colors.green : Colors.blueGrey,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _running == null
                        ? 'وضعیت نامشخص'
                        : (isOn ? 'پمپ روشن' : 'پمپ خاموش'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'جریان: ${_amps == null ? '--' : _amps!.toStringAsFixed(2)} آمپر',
                  ),
                  const SizedBox(height: 8),
                  Text(_status, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : _statusCheck,
                    icon: const Icon(Icons.refresh),
                    label: const Text('به‌روزرسانی وضعیت'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'نوع اتصال',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'local',
                        label: Text('محلی / مودم'),
                        icon: Icon(Icons.wifi),
                      ),
                      ButtonSegment(
                        value: 'cloud',
                        label: Text('از راه دور'),
                        icon: Icon(Icons.cloud),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (v) async {
                      setState(() => _mode = v.first);
                      await _save();
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_mode == 'local')
                    TextField(
                      controller: _host,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'آدرس ESP32',
                        hintText: 'http://192.168.4.1',
                        helperText:
                            'اگر گوشی مستقیم به وای‌فای ESP32 وصل است، همین آدرس را نگه دارید.',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  if (_mode == 'cloud') ...[
                    TextField(
                      controller: _cloud,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'آدرس Worker',
                        hintText: 'https://your-worker.workers.dev',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _token,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'توکن دسترسی اپ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _save,
                    child: const Text('ذخیره تنظیمات اتصال'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'فرمان دستی',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green,
                    ),
                    onPressed: _busy ? null : () => _command('on'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('روشن کردن'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red,
                    ),
                    onPressed: _busy ? null : () => _command('off'),
                    icon: const Icon(Icons.stop),
                    label: const Text('خاموش کردن'),
                  ),
                  if (_mode == 'cloud') ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _command('auto'),
                      child: const Text('درخواست بازگشت به حالت اتوماتیک'),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    const Text(
                      'برای تغییر حالت دستی/اتوماتیک، از پنل وب ESP32 استفاده کنید؛ مسیر فعلی Firmware فقط حالت را toggle می‌کند و اپ نمی‌تواند وضعیت آن را با اطمینان تشخیص دهد.',
                      style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'هشدار: فرمان روشن/خاموش فقط پس از تکمیل و آزمایش مدار حفاظت استفاده شود. حفاظت موتور باید مستقل از اپ و اینترنت روی تابلو برق برقرار باشد.',
              style: TextStyle(color: Colors.deepOrange),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
