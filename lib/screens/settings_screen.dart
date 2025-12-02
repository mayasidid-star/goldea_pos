import 'package:flutter/material.dart';
import '../core/db_helper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _autoPrint = false;
  bool _loading = true;
  String _startupMode = 'menu';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final db = await DbHelper.instance.database;

      final autoRes = await db.query(
        'settings',
        where: 'key = ?',
        whereArgs: ['auto_print'],
        limit: 1,
      );

      bool autoPrint = false;
      if (autoRes.isNotEmpty) {
        final v = autoRes.first['value'] as String?;
        autoPrint = (v == 'on');
      }

      final startupRes = await db.query(
        'settings',
        where: 'key = ?',
        whereArgs: ['startup_mode'],
        limit: 1,
      );

      String mode = 'menu';
      if (startupRes.isNotEmpty) {
        final v = startupRes.first['value'] as String?;
        if (v == 'pos') {
          mode = 'pos';
        }
      }

      if (!mounted) return;
      setState(() {
        _autoPrint = autoPrint;
        _startupMode = mode;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _autoPrint = false;
        _startupMode = 'menu';
        _loading = false;
      });
    }
  }

  Future<void> _toggleAutoPrint(bool value) async {
    setState(() {
      _autoPrint = value;
    });

    final db = await DbHelper.instance.database;

    final count = await db.update(
      'settings',
      {
        'value': value ? 'on' : 'off',
      },
      where: 'key = ?',
      whereArgs: ['auto_print'],
    );

    if (count == 0) {
      await db.insert('settings', {
        'key': 'auto_print',
        'value': value ? 'on' : 'off',
      });
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ إعداد الطباعة التلقائية')),
    );
  }

  Future<void> _saveStartupMode() async {
    final db = await DbHelper.instance.database;

    final count = await db.update(
      'settings',
      {
        'value': _startupMode,
      },
      where: 'key = ?',
      whereArgs: ['startup_mode'],
    );

    if (count == 0) {
      await db.insert('settings', {
        'key': 'startup_mode',
        'value': _startupMode,
      });
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ إعداد بدء التشغيل')),
    );
  }

 @override
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(
      title: const Text('إعدادات الطباعة'),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إعدادات الطباعة',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Switch(
                        value: _autoPrint,
                        onChanged: _toggleAutoPrint,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'الطباعة التلقائية بعد حفظ الفاتورة',
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'إعدادات بدء التشغيل',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Radio<String>(
                        value: 'menu',
                        groupValue: _startupMode,
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _startupMode = v);
                        },
                      ),
                      const Text('البدء من لوحة التحكم'),
                      const SizedBox(width: 24),
                      Radio<String>(
                        value: 'pos',
                        groupValue: _startupMode,
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _startupMode = v);
                        },
                      ),
                      const Text('البدء من شاشة POS'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _saveStartupMode,
                    icon: const Icon(Icons.save),
                    label: const Text('حفظ'),
                  ),
                ],
              ),
            ),
          ),
  );
}

}
