import 'package:test/test.dart';
import '../bin/main.dart' hide main;

void main() {
  test('format rupiah', () {
    expect(Fmt.rp(500), 'Rp500');
    expect(Fmt.rp(25000), 'Rp25.000');
    expect(Fmt.rp(1500000), 'Rp1.500.000');
  });

  test('keranjang menggabungkan item yang sama', () {
    final cart = Cart();
    final nasi = Food(1, 'Nasi Goreng', 25000);
    cart.add(nasi, 1);
    cart.add(nasi, 2);
    expect(cart.items.length, 1);
    expect(cart.subtotal, 75000);
  });

  test('jumlah 0 ditolak', () {
    final nasi = Food(1, 'Nasi Goreng', 25000);
    expect(() => Cart().add(nasi, 0), throwsA(isA<InvalidQuantityException>()));
  });

  test('biaya Dine In 5% dan Take Away Rp1.000', () {
    expect(DineIn().extraFee(25000), 1250);
    expect(TakeAway().extraFee(25000), 1000);
  });

  test('uang cash kurang -> error', () {
    expect(() => CashPayment(10000).pay(20000),
        throwsA(isA<InsufficientCashException>()));
  });

  test('uang cash lebih -> ada kembalian', () {
    expect(CashPayment(50000).pay(32000).change, 18000);
  });

  test('checkout menyimpan pesanan ke database', () {
    final db = AppDatabase(':memory:');
    final menu = SqliteMenuRepository(db);
    final service = OrderService(SqliteOrderRepository(db));

    final cart = Cart();
    cart.add(menu.getById(1), 2); // 2 x 25.000
    final order = service.checkout(cart, DineIn(), CashPayment(100000));

    expect(order.total, 52500);
    expect(order.payment.change, 47500);
    expect(cart.isEmpty, isTrue);
    db.close();
  });

  test('checkout keranjang kosong -> error', () {
    final db = AppDatabase(':memory:');
    final service = OrderService(SqliteOrderRepository(db));
    expect(() => service.checkout(Cart(), TakeAway(), QrisPayment()),
        throwsA(isA<EmptyCartException>()));
    db.close();
  });
}