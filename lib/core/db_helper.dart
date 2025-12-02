import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._internal();
  factory DbHelper() => instance;
  DbHelper._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final dbPath = _getDbPath();
    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await _createTables(db);
          await _seedAdminUser(db);
        },
      ),
    );

    // =============================
    // إنشاء جدول settings لو غير موجود
    // =============================
    await db.execute('''
      CREATE TABLE IF NOT EXISTS settings(
        key TEXT PRIMARY KEY,
        value TEXT
      );
    ''');

    // إعداد default للطباعة
    final res = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['auto_print'],
      limit: 1,
    );

    if (res.isEmpty) {
      await db.insert('settings', {
        'key': 'auto_print',
        'value': 'off'
      });
    }

    return db;
  }

  // =============================
  //  مسار قاعدة البيانات
  // =============================
  String _getDbPath() {
    final dir = Directory.current.path;
    return p.join(dir, 'goldea_pos.db');
  }

  // =============================
  //  إنشاء الجداول الأساسية
  // =============================
  Future<void> _createTables(Database db) async {

    await db.execute('''
      CREATE TABLE users(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE,
        password TEXT,
        role TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        barcode TEXT,
        category TEXT,
        price REAL,
        cost_price REAL,
        quantity REAL,
        note TEXT
      )
    ''');
    

    await db.execute('''
      CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        total REAL,
        discount REAL,
        net_total REAL,
        payment_type TEXT,
        customer_name TEXT,
        user_id INTEGER
      )
    ''');
    await db.execute('''
  CREATE TABLE warehouses(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT
  )
''');

await db.execute('''
  CREATE TABLE warehouse_stock(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id INTEGER,
    warehouse_id INTEGER,
    qty REAL
  )
''');

await db.execute('''
  CREATE TABLE inventory_movements(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id INTEGER,
    warehouse_id INTEGER,
    qty REAL,
    type TEXT,
    date TEXT
  )
''');


    await db.execute('''
      CREATE TABLE sales_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER,
        product_id INTEGER,
        quantity REAL,
        unit_price REAL,
        line_total REAL
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        description TEXT,
        amount REAL,
        category TEXT
      )
    ''');

    await db.execute('''
  CREATE TABLE customer_payments(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_name TEXT,
    amount REAL,
    date TEXT,
    note TEXT
  )
''');

await db.execute('''
  CREATE TABLE IF NOT EXISTS customers(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT,
    phone TEXT,
    address TEXT
  )
''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS customer_payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_name TEXT,
        date TEXT,
        amount REAL,
        note TEXT
      )
    ''');
   await db.execute('''
  CREATE TABLE IF NOT EXISTS settings(
    key TEXT PRIMARY KEY,
    value TEXT
  )
''');

await db.insert('settings', {
  'key': 'auto_print',
  'value': 'off',
});

await db.execute('''
  CREATE TABLE IF NOT EXISTS returns(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sale_id INTEGER,
    product_id INTEGER,
    quantity REAL,
    refund REAL,
    date TEXT,
    customer_name TEXT
  )
''');
await db.execute('''
  CREATE TABLE IF NOT EXISTS returns(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sale_id INTEGER,
    product_id INTEGER,
    quantity REAL,
    refund REAL,
    date TEXT,
    customer_name TEXT
  )
''');
await db.execute('''
  CREATE TABLE IF NOT EXISTS purchases(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    supplier_name TEXT,
    invoice_no TEXT,
    date TEXT,
    total REAL,
    payment_type TEXT
  )
''');

await db.execute('''
  CREATE TABLE IF NOT EXISTS purchase_items(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    purchase_id INTEGER,
    product_id INTEGER,
    quantity REAL,
    unit_price REAL,
    line_total REAL
  )
''');
await db.execute('''
  CREATE TABLE IF NOT EXISTS suppliers(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT,
    phone TEXT,
    address TEXT
  )
''');

  }

  // =============================
  //  إضافة أول مستخدم
  // =============================
  Future<void> _seedAdminUser(Database db) async {
    final existing = await db.query('users', limit: 1);
    if (existing.isEmpty) {
      await db.insert('users', {
        'username': 'admin',
        'password': 'admin',
        'role': 'admin',
      });
    }
  }
}
Future<void> updateProductQuantity(int id, double newQty) async {
  final db = await DbHelper.instance.database;
  await db.update(
    'products',
    {'quantity': newQty},
    where: 'id = ?',
    whereArgs: [id],
  );
}
