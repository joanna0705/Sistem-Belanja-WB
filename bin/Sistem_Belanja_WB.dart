import 'dart:io';
import 'package:sqlite3/sqlite3.dart';

// ============================================================
// 1. ERROR HANDLING - custom exception (inheritance)
// ============================================================
class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}

class EmptyCartException extends AppException {
  EmptyCartException() : super('Keranjang masih kosong.');
}

class MenuNotFoundException extends AppException {
  MenuNotFoundException(int id) : super('Menu dengan ID $id tidak ditemukan.');
}

class InvalidQuantityException extends AppException {
  InvalidQuantityException() : super('Jumlah harus lebih dari 0.');
}

class InsufficientCashException extends AppException {
  InsufficientCashException(int total, int paid)
      : super('Uang kurang. Total ${Fmt.rp(total)}, dibayar ${Fmt.rp(paid)}.');
}

class AppDatabaseException extends AppException {
  AppDatabaseException(String detail) : super('Kesalahan database: $detail');
}

// ============================================================
// Helper format rupiah
// ============================================================
class Fmt {
  static String rp(int v) {
    final s = v.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return 'Rp$buf';
  }
}

// ============================================================
// 2. MODEL - INHERITANCE + ENCAPSULATION + POLYMORPHISM
// ============================================================
abstract class MenuItem {
  final int _id; // private -> encapsulation
  final String _name;
  final int _price;

  MenuItem(this._id, this._name, this._price) {
    if (_price <= 0) throw AppException('Harga menu harus lebih dari 0.');
  }

  int get id => _id;
  String get name => _name;
  int get price => _price;

  String get category; // di-override subclass
  String describe(); // polymorphism
}

class Food extends MenuItem {
  final bool _isSpicy;
  Food(super.id, super.name, super.price, {bool isSpicy = false})
      : _isSpicy = isSpicy;

  @override
  String get category => 'Makanan';

  @override
  String describe() => '$name${_isSpicy ? ' (pedas)' : ''}';
}

class Drink extends MenuItem {
  final bool _isCold;
  Drink(super.id, super.name, super.price, {bool isCold = true})
      : _isCold = isCold;

  @override
  String get category => 'Minuman';

  @override
  String describe() => '$name (${_isCold ? 'dingin' : 'panas'})';
}

class CartItem {
  final MenuItem item;
  int _qty;
  CartItem(this.item, this._qty);

  int get qty => _qty;
  int get subtotal => item.price * _qty;

  void _add(int n) => _qty += n;
}

class Cart {
  final Map<int, CartItem> _items = {};

  List<CartItem> get items => List.unmodifiable(_items.values);
  bool get isEmpty => _items.isEmpty;
  int get subtotal => _items.values.fold(0, (s, e) => s + e.subtotal);

  void add(MenuItem item, int qty) {
    if (qty <= 0) throw InvalidQuantityException();
    final existing = _items[item.id];
    if (existing != null) {
      existing._add(qty);
    } else {
      _items[item.id] = CartItem(item, qty);
    }
  }

  void remove(int menuId) {
    if (_items.remove(menuId) == null) throw MenuNotFoundException(menuId);
  }

  void clear() => _items.clear();
}

// ============================================================
// 3. DINE IN / TAKE AWAY - Strategy (SOLID: Open/Closed)
// ============================================================
abstract class OrderType {
  String get label;
  int extraFee(int subtotal);
}

class DineIn extends OrderType {
  @override
  String get label => 'Dine In';
  @override
  int extraFee(int subtotal) => (subtotal * 0.05).round(); // service 5%
}

class TakeAway extends OrderType {
  @override
  String get label => 'Take Away';
  @override
  int extraFee(int subtotal) => 1000; // biaya kemasan
}

// ============================================================
// 4. PEMBAYARAN - POLYMORPHISM (QRIS & Cash)
// ============================================================
class PaymentResult {
  final String method;
  final int paid;
  final int change;
  final String reference;
  PaymentResult(this.method, this.paid, this.change, this.reference);
}

abstract class PaymentMethod {
  String get name;
  PaymentResult pay(int total);
}

class CashPayment extends PaymentMethod {
  final int cashGiven;
  CashPayment(this.cashGiven);

  @override
  String get name => 'Cash';

  @override
  PaymentResult pay(int total) {
    if (cashGiven < total) throw InsufficientCashException(total, cashGiven);
    return PaymentResult(name, cashGiven, cashGiven - total, '-');
  }
}

class QrisPayment extends PaymentMethod {
  @override
  String get name => 'QRIS';

  @override
  PaymentResult pay(int total) {
    final ref = 'QRIS-${DateTime.now().millisecondsSinceEpoch}';
    // Simulasi: scan QR berhasil, nominal pas.
    return PaymentResult(name, total, 0, ref);
  }
}

// ============================================================
// 5. ORDER
// ============================================================
class Order {
  final int? id;
  final List<CartItem> items;
  final OrderType type;
  final int subtotal;
  final int fee;
  final PaymentResult payment;
  final DateTime createdAt;

  Order({
    this.id,
    required this.items,
    required this.type,
    required this.subtotal,
    required this.fee,
    required this.payment,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  int get total => subtotal + fee;
}

// ============================================================
// 6. DATABASE (SQLite) + REPOSITORY (SOLID: Dependency Inversion)
// ============================================================
abstract class MenuRepository {
  List<MenuItem> getAll();
  MenuItem getById(int id);
}

abstract class OrderRepository {
  int save(Order order);
}

class AppDatabase {
  final Database db;
  AppDatabase(String path) : db = sqlite3.open(path) {
    _createTables();
    _seed();
  }

  void _createTables() {
    db.execute('''
      CREATE TABLE IF NOT EXISTS menu (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        price INTEGER NOT NULL,
        kind TEXT NOT NULL,       -- food / drink
        flag INTEGER NOT NULL DEFAULT 0  -- pedas (food) / dingin (drink)
      );
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_type TEXT NOT NULL,
        subtotal INTEGER NOT NULL,
        fee INTEGER NOT NULL,
        total INTEGER NOT NULL,
        payment_method TEXT NOT NULL,
        paid INTEGER NOT NULL,
        change_amount INTEGER NOT NULL,
        reference TEXT,
        created_at TEXT NOT NULL
      );
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id),
        menu_id INTEGER NOT NULL REFERENCES menu(id),
        qty INTEGER NOT NULL,
        price INTEGER NOT NULL
      );
    ''');
  }

  void _seed() {
    final count = db.select('SELECT COUNT(*) AS c FROM menu').first['c'] as int;
    if (count > 0) return;
    final stmt = db.prepare(
        'INSERT INTO menu (name, price, kind, flag) VALUES (?, ?, ?, ?)');
    stmt.execute(['Nasi Goreng', 25000, 'food', 1]);
    stmt.execute(['Mie Ayam', 20000, 'food', 0]);
    stmt.execute(['Ayam Geprek', 22000, 'food', 1]);
    stmt.execute(['Es Teh Manis', 6000, 'drink', 1]);
    stmt.execute(['Kopi Hitam', 10000, 'drink', 0]);
    stmt.execute(['Jus Jeruk', 12000, 'drink', 1]);
    stmt.dispose();
  }

  void close() => db.dispose();
}

class SqliteMenuRepository implements MenuRepository {
  final Database _db;
  SqliteMenuRepository(AppDatabase database) : _db = database.db;

  MenuItem _map(Row r) {
    final flag = (r['flag'] as int) == 1;
    return r['kind'] == 'food'
        ? Food(r['id'] as int, r['name'] as String, r['price'] as int,
            isSpicy: flag)
        : Drink(r['id'] as int, r['name'] as String, r['price'] as int,
            isCold: flag);
  }

  @override
  List<MenuItem> getAll() {
    try {
      return _db.select('SELECT * FROM menu ORDER BY id').map(_map).toList();
    } on SqliteException catch (e) {
      throw AppDatabaseException(e.message);
    }
  }

  @override
  MenuItem getById(int id) {
    try {
      final rows = _db.select('SELECT * FROM menu WHERE id = ?', [id]);
      if (rows.isEmpty) throw MenuNotFoundException(id);
      return _map(rows.first);
    } on SqliteException catch (e) {
      throw AppDatabaseException(e.message);
    }
  }
}

class SqliteOrderRepository implements OrderRepository {
  final Database _db;
  SqliteOrderRepository(AppDatabase database) : _db = database.db;

  @override
  int save(Order o) {
    try {
      _db.execute('BEGIN');
      _db.execute('''
        INSERT INTO orders (order_type, subtotal, fee, total, payment_method,
                            paid, change_amount, reference, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''', [
        o.type.label, o.subtotal, o.fee, o.total, o.payment.method,
        o.payment.paid, o.payment.change, o.payment.reference,
        o.createdAt.toIso8601String(),
      ]);
      final orderId = _db.lastInsertRowId;
      for (final ci in o.items) {
        _db.execute(
          'INSERT INTO order_items (order_id, menu_id, qty, price) VALUES (?, ?, ?, ?)',
          [orderId, ci.item.id, ci.qty, ci.item.price],
        );
      }
      _db.execute('COMMIT');
      return orderId;
    } on SqliteException catch (e) {
      _db.execute('ROLLBACK');
      throw AppDatabaseException(e.message);
    }
  }
}

// ============================================================
// 7. SERVICE (SOLID: Single Responsibility + Dependency Inversion)
// ============================================================
class OrderService {
  final OrderRepository _orders;
  OrderService(this._orders);

  int total(Cart cart, OrderType type) =>
      cart.subtotal + type.extraFee(cart.subtotal);

  Order checkout(Cart cart, OrderType type, PaymentMethod method) {
    if (cart.isEmpty) throw EmptyCartException();
    final subtotal = cart.subtotal;
    final fee = type.extraFee(subtotal);
    final payment = method.pay(subtotal + fee); // bisa throw
    final order = Order(
      items: cart.items,
      type: type,
      subtotal: subtotal,
      fee: fee,
      payment: payment,
    );
    final id = _orders.save(order);
    cart.clear();
    return Order(
      id: id,
      items: order.items,
      type: type,
      subtotal: subtotal,
      fee: fee,
      payment: payment,
      createdAt: order.createdAt,
    );
  }
}

// ============================================================
// 8. UI CONSOLE
// ============================================================
class ConsoleApp {
  final MenuRepository _menuRepo;
  final OrderService _service;
  final Cart _cart = Cart();

  ConsoleApp(this._menuRepo, this._service);

  String _ask(String label) {
    stdout.write(label);
    return (stdin.readLineSync() ?? '').trim();
  }

  int _askInt(String label) {
    final v = int.tryParse(_ask(label));
    if (v == null) throw AppException('Input harus berupa angka.');
    return v;
  }

  void run() {
    while (true) {
      print('\n=== WARUNG KITA ===');
      print('1. Lihat menu\n2. Tambah ke keranjang\n3. Lihat keranjang');
      print('4. Hapus dari keranjang\n5. Bayar\n0. Keluar');
      try {
        switch (_ask('Pilih: ')) {
          case '1':
            _showMenu();
          case '2':
            _addToCart();
          case '3':
            _showCart();
          case '4':
            _cart.remove(_askInt('ID menu yang dihapus: '));
            print('Dihapus dari keranjang.');
          case '5':
            _checkout();
          case '0':
            print('Terima kasih!');
            return;
          default:
            print('Pilihan tidak valid.');
        }
      } on AppException catch (e) {
        print('⚠ $e');
      } catch (e) {
        print('⚠ Terjadi kesalahan tak terduga: $e');
      }
    }
  }

  void _showMenu() {
    print('\n--- MENU ---');
    for (final m in _menuRepo.getAll()) {
      print('${m.id}. [${m.category}] ${m.describe()} - ${Fmt.rp(m.price)}');
    }
  }

  void _addToCart() {
    _showMenu();
    final item = _menuRepo.getById(_askInt('ID menu: '));
    _cart.add(item, _askInt('Jumlah: '));
    print('${item.name} ditambahkan.');
  }

  void _showCart() {
    if (_cart.isEmpty) throw EmptyCartException();
    print('\n--- KERANJANG ---');
    for (final c in _cart.items) {
      print('${c.item.id}. ${c.item.name} x${c.qty} = ${Fmt.rp(c.subtotal)}');
    }
    print('Subtotal: ${Fmt.rp(_cart.subtotal)}');
  }

  void _checkout() {
    _showCart();
    final type = _ask('Tipe pesanan (1=Dine In, 2=Take Away): ') == '1'
        ? DineIn() as OrderType
        : TakeAway();
    final total = _service.total(_cart, type);
    print('Total (termasuk biaya ${type.label}): ${Fmt.rp(total)}');

    final m = _ask('Metode bayar (1=QRIS, 2=Cash): ');
    final PaymentMethod method;
    if (m == '1') {
      method = QrisPayment();
    } else if (m == '2') {
      method = CashPayment(_askInt('Uang diterima: '));
    } else {
      throw AppException('Metode pembayaran tidak valid.');
    }

    final order = _service.checkout(_cart, type, method);
    _printReceipt(order);
  }

  void _printReceipt(Order o) {
    print('\n========== STRUK #${o.id} ==========');
    for (final c in o.items) {
      print('${c.item.name} x${c.qty}  ${Fmt.rp(c.subtotal)}');
    }
    print('Subtotal      : ${Fmt.rp(o.subtotal)}');
    print('Biaya ${o.type.label}: ${Fmt.rp(o.fee)}');
    print('TOTAL         : ${Fmt.rp(o.total)}');
    print('Bayar (${o.payment.method}): ${Fmt.rp(o.payment.paid)}');
    print('Kembalian     : ${Fmt.rp(o.payment.change)}');
    if (o.payment.reference != '-') print('Ref           : ${o.payment.reference}');
    print('====================================');
  }
}

// ============================================================
// MAIN - komposisi dependency
// ============================================================
void main() {
  late final AppDatabase database;
  try {
    database = AppDatabase('warung.db');
  } catch (e) {
    print('Gagal membuka database: $e');
    exit(1);
  }
  final app = ConsoleApp(
    SqliteMenuRepository(database),
    OrderService(SqliteOrderRepository(database)),
  );
  app.run();
  database.close();
}