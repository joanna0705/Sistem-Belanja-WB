# Class Diagram

```mermaid
classDiagram
    direction TB

    class MenuItem {
        <<abstract>>
        -int _id
        -String _name
        -int _price
        +id int
        +name String
        +price int
        +category String*
        +describe() String*
    }
    class Food { -bool _isSpicy; +category; +describe() }
    class Drink { -bool _isCold; +category; +describe() }
    MenuItem <|-- Food
    MenuItem <|-- Drink

    class CartItem { +MenuItem item; -int _qty; +subtotal int }
    class Cart {
        -Map _items
        +add(MenuItem, qty)
        +remove(id)
        +clear()
        +subtotal int
    }
    Cart "1" o-- "*" CartItem
    CartItem --> MenuItem

    class OrderType { <<abstract>> +label String*; +extraFee(subtotal) int* }
    class DineIn { +extraFee() service 5% }
    class TakeAway { +extraFee() kemasan 1000 }
    OrderType <|-- DineIn
    OrderType <|-- TakeAway

    class PaymentMethod { <<abstract>> +name String*; +pay(total) PaymentResult* }
    class CashPayment { +cashGiven int; +pay() }
    class QrisPayment { +pay() }
    PaymentMethod <|-- CashPayment
    PaymentMethod <|-- QrisPayment
    PaymentMethod ..> PaymentResult

    class Order { +id; +items; +type; +subtotal; +fee; +payment; +total }
    Order --> OrderType
    Order --> PaymentResult
    Order "1" o-- "*" CartItem

    class MenuRepository { <<interface>> +getAll(); +getById(id) }
    class OrderRepository { <<interface>> +save(Order) int }
    class SqliteMenuRepository
    class SqliteOrderRepository
    class AppDatabase { +db Database; -_createTables(); -_seed() }
    MenuRepository <|.. SqliteMenuRepository
    OrderRepository <|.. SqliteOrderRepository
    SqliteMenuRepository --> AppDatabase
    SqliteOrderRepository --> AppDatabase

    class OrderService {
        -OrderRepository _orders
        +total(cart, type) int
        +checkout(cart, type, method) Order
    }
    OrderService --> OrderRepository
    OrderService ..> PaymentMethod
    OrderService ..> OrderType
    OrderService ..> Cart

    class ConsoleApp { -MenuRepository; -OrderService; -Cart; +run() }
    ConsoleApp --> MenuRepository
    ConsoleApp --> OrderService

    class AppException { +message String }
    AppException <|-- EmptyCartException
    AppException <|-- MenuNotFoundException
    AppException <|-- InvalidQuantityException
    AppException <|-- InsufficientCashException
    AppException <|-- AppDatabaseException
```
