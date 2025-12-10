import 'dart:async';
import 'dart:io';
import 'package:sembast/sembast.dart';
import 'package:sembast/sembast_io.dart';
import 'package:excel/excel.dart';
import '../config.dart';
import '../models.dart';

class StoreService {
  static final StoreService _instance = StoreService._internal();

  factory StoreService() => _instance;

  StoreService._internal();

  Database? _db;
  final _store = StoreRef<String, dynamic>.main();
  final _productStore = intMapStoreFactory.store('products');
  final _userStore = intMapStoreFactory.store('users');
  final _adminStore = intMapStoreFactory.store('admins');

  final Map<int, UserSession> _sessions = {};
  List<Product> _localProductsCache = [];
  final Set<int> _cachedAdmins = {BotConfig.mainAdminId};

  Future<void> init() async {
    final dbPath = 'database.db';
    final factory = databaseFactoryIo;
    _db = await factory.openDatabase(dbPath);
    await refreshProductsCache();
  }

  UserSession getSession(int chatId) {
    return _sessions.putIfAbsent(chatId, () => UserSession(chatId));
  }

  Future<void> registerUser(int chatId) async {
    if (_db == null) await init();
    final exists = await _userStore.record(chatId).exists(_db!);
    if (!exists) {
      await _userStore.record(chatId).put(_db!, {
        'joinedAt': DateTime.now().toIso8601String(),
        'ordered': false,
        'orderCount': 0,
        'username': '',
        'phone': '',
        'lastAddress': ''
      });
    }
  }

  Future<void> recordOrder(
      int chatId, String username, String phone, String address) async {
    if (_db == null) await init();
    final record = _userStore.record(chatId);
    final snapshot = await record.getSnapshot(_db!);
    int currentCount = 0;
    if (snapshot != null) {
      currentCount = (snapshot.value['orderCount'] as int?) ?? 0;
    }
    await record.update(_db!, {
      'ordered': true,
      'orderCount': currentCount + 1,
      'username': username,
      'phone': phone,
      'lastAddress': address,
      'lastOrderDate': DateTime.now().toIso8601String()
    });
  }

  bool isAdmin(int chatId) {
    if (chatId == BotConfig.mainAdminId) return true;
    return _cachedAdmins.contains(chatId);
  }

  Future<void> addAdmin(int newAdminId) async {
    if (_db == null) await init();
    await _adminStore
        .record(newAdminId)
        .put(_db!, {'addedAt': DateTime.now().toIso8601String()});
    _cachedAdmins.add(newAdminId);
  }

  String getAdminsList() {
    return _cachedAdmins.join('\n');
  }

  Future<void> _loadAdmins() async {
    final records = await _adminStore.find(_db!);
    for (var record in records) {
      _cachedAdmins.add(record.key);
    }
    _cachedAdmins.add(BotConfig.mainAdminId);
  }

  Future<void> refreshProductsCache() async {
    if (_db == null) await init();
    await _loadAdmins();
    final records = await _productStore.find(_db!);
    _localProductsCache = records.map((r) => Product.fromMap(r.value)).toList();
  }

  Future<void> addProduct(Product product) async {
    if (_db == null) await init();
    await _productStore.add(_db!, product.toMap());
    await refreshProductsCache();
  }

  Future<void> updateProduct(Product updatedProduct) async {
    if (_db == null) await init();
    final finder = Finder(filter: Filter.equals('id', updatedProduct.id));
    await _productStore.update(_db!, updatedProduct.toMap(), finder: finder);
    await refreshProductsCache();
  }

  Future<void> deleteProduct(String productId) async {
    if (_db == null) await init();
    final finder = Finder(filter: Filter.equals('id', productId));
    await _productStore.delete(_db!, finder: finder);
    await refreshProductsCache();
  }

  List<Product> getByCategory(String category) {
    return _localProductsCache.where((p) => p.category == category).toList();
  }

  Product? getProduct(String id) {
    try {
      return _localProductsCache.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> incrementProductStats(List<CartItem> cart) async {
    if (_db == null) await init();
    for (var item in cart) {
      final key = 'stats_prod_${item.product.id}';
      final current = await _store.record(key).get(_db!) as int? ?? 0;
      await _store.record(key).put(_db!, current + item.quantity);
    }
  }

  Future<String> getProductStatsReport() async {
    if (_db == null) await init();
    final Map<String, int> stats = {};
    for (var p in _localProductsCache) {
      final key = 'stats_prod_${p.id}';
      final count = await _store.record(key).get(_db!) as int? ?? 0;
      if (count > 0) stats[p.title] = count;
    }
    if (stats.isEmpty) return 'Нет данных о продажах.';
    final sortedKeys = stats.keys.toList(growable: false)
      ..sort((k1, k2) => stats[k2]!.compareTo(stats[k1]!));
    String report = '🏆 <b>ТОП ТОВАРОВ:</b>\n\n';
    for (var key in sortedKeys) {
      report += '$key: ${stats[key]} шт.\n';
    }
    return report;
  }

  Future<void> addRevenue(int amount, String type) async {
    if (_db == null) await init();
    final key = 'revenue_$type';
    final current = await _store.record(key).get(_db!) as int? ?? 0;
    await _store.record(key).put(_db!, current + amount);
  }

  Future<String> getRevenueReport() async {
    if (_db == null) await init();
    final cash = (await _store.record('revenue_cash').get(_db!)) as int? ?? 0;
    final card = (await _store.record('revenue_card').get(_db!)) as int? ?? 0;
    final serviceFee =
        (await _store.record('revenue_service_fee_total').get(_db!)) as int? ??
            0;
    final totalGross = cash + card;
    final netTurnover = totalGross - serviceFee;

    return '''
💰 <b>ФИНАНСОВЫЙ ОТЧЕТ</b>
💵 Наличные: ${(cash / 100).toStringAsFixed(0)}₽
💳 Карта: ${(card / 100).toStringAsFixed(0)}₽
──────────────────
📉 Сбор (15%): -${(serviceFee / 100).toStringAsFixed(0)}₽
<b>Σ ЧИСТЫЙ ОБОРОТ: ${(netTurnover / 100).toStringAsFixed(0)}₽</b>
''';
  }

  Future<Map<String, int>> getUserStats() async {
    if (_db == null) await init();
    final total = await _userStore.count(_db!);
    final orderedFilter = Filter.equals('ordered', true);
    final orderedCount = await _userStore.count(_db!, filter: orderedFilter);
    return {'total': total, 'ordered': orderedCount};
  }

  Future<void> resetAllStats() async {
    if (_db == null) await init();
    await _store.record('revenue_cash').delete(_db!);
    await _store.record('revenue_card').delete(_db!);
    await _store.record('revenue_service_fee_total').delete(_db!);
    for (var p in _localProductsCache) {
      await _store.record('stats_prod_${p.id}').delete(_db!);
    }
  }

  Future<File> exportDatabaseToCsv() async {
    if (_db == null) await init();
    final users = await _userStore.find(_db!);
    final cash = (await _store.record('revenue_cash').get(_db!)) as int? ?? 0;
    final card = (await _store.record('revenue_card').get(_db!)) as int? ?? 0;
    final serviceFee =
        (await _store.record('revenue_service_fee_total').get(_db!)) as int? ??
            0;
    final totalGross = cash + card;
    final netTurnover = totalGross - serviceFee;

    final buffer = StringBuffer();
    buffer.writeln('ОТЧЕТ ПО ФИНАНСАМ');
    buffer.writeln('Наличные;Карта;Сбор 15% (вычет);ЧИСТЫЙ ОБОРОТ');
    buffer.writeln(
        '${(cash / 100).toStringAsFixed(0)};${(card / 100).toStringAsFixed(0)};-${(serviceFee / 100).toStringAsFixed(0)};${(netTurnover / 100).toStringAsFixed(0)}');
    buffer.writeln('');
    buffer.writeln('БАЗА КЛИЕНТОВ');
    buffer.writeln(
        'ID;Username;Телефон;Адрес (последний);Кол-во заказов;Дата регистрации');

    for (var u in users) {
      final data = u.value;
      final id = u.key;
      final username = data['username'] ?? '-';
      final phone = data['phone'] ?? '-';
      final address =
          (data['lastAddress'] as String?)?.replaceAll(';', ',') ?? '-';
      final count = data['orderCount'] ?? 0;
      final joined = data['joinedAt'] ?? '-';
      buffer.writeln('$id;$username;$phone;$address;$count;$joined');
    }

    final filename = 'export_${DateTime.now().millisecondsSinceEpoch}.csv';
    final file = File(filename);
    await file.writeAsString(buffer.toString());
    return file;
  }

  // === ИМПОРТ ИЗ EXCEL (СУПЕР-НАДЕЖНАЯ ВЕРСИЯ) ===
  Future<String> importFromExcel(File file) async {
    if (_db == null) await init();

    var bytes = file.readAsBytesSync();
    var excel = Excel.decodeBytes(bytes);

    int addedCount = 0;
    int errorCount = 0;

    print('📂 Начинаю чтение Excel...');

    for (var table in excel.tables.keys) {
      print('📄 Лист: $table');
      // Пропускаем шапку
      for (var row in excel.tables[table]!.rows.skip(1)) {
        try {
          // Если строка пустая - пропускаем
          if (row.isEmpty) continue;

          // 1. ПОЛУЧАЕМ ЗНАЧЕНИЯ КАК СТРОКИ (Самый надежный способ)
          String getVal(int index) {
            if (index >= row.length) return '';
            final cell = row[index];
            if (cell == null || cell.value == null) return '';

            // Проверяем все возможные типы, которые дает библиотека
            final val = cell.value;
            if (val is TextCellValue) return val.value.toString();
            if (val is IntCellValue) return val.value.toString();
            if (val is DoubleCellValue) return val.value.toString();
            if (val is DateCellValue)
              return val.year.toString(); // на всякий случай

            return val.toString();
          }

          // Если нет названия, значит строка, скорее всего, пустая
          if (getVal(1).trim().isEmpty) continue;

          // 2. РАЗБИРАЕМ ДАННЫЕ
          final catKeyRaw = getVal(0).trim();
          final catKey = catKeyRaw.isEmpty ? 'other' : catKeyRaw;

          final title = getVal(1).trim();
          final desc = getVal(2).trim();

          // Цена: убираем пробелы (15 000 -> 15000), меняем , на .
          String cleanPrice(String input) {
            return input
                .replaceAll(' ', '')
                .replaceAll(',', '.')
                .replaceAll(RegExp(r'[^0-9.]'), '');
          }

          final priceStr = cleanPrice(getVal(3));
          final priceVal = double.tryParse(priceStr) ?? 0.0;
          final price = (priceVal * 100).toInt(); // В копейки

          // Мини цена
          int? priceMini;
          final priceMiniStr = cleanPrice(getVal(4));
          if (priceMiniStr.isNotEmpty) {
            final pmVal = double.tryParse(priceMiniStr) ?? 0.0;
            if (pmVal > 0) priceMini = (pmVal * 100).toInt();
          }

          final imageFile = getVal(5).trim();
          final note = getVal(6).trim().isEmpty ? null : getVal(6).trim();

          // 3. СОЗДАЕМ ТОВАР
          final newProduct = Product(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              title: title,
              description: desc,
              price: price,
              priceMini: priceMini,
              imageFilename: imageFile,
              category: catKey,
              note: note);

          await _productStore.add(_db!, newProduct.toMap());
          addedCount++;
          print('✅ Добавлен: $title ($price коп.)');
        } catch (e) {
          print('❌ Ошибка в строке: $e');
          errorCount++;
        }
      }
    }

    await refreshProductsCache();
    print('🏁 Импорт завершен. Добавлено: $addedCount');
    return '✅ Успешно загружено: $addedCount\n❌ Ошибок: $errorCount\n(Проверьте консоль, если были ошибки)';
  }

// === РАССЫЛКА ===
  // Получить список ID всех пользователей, кто нажимал /start
  Future<List<int>> getAllChatIds() async {
    if (_db == null) await init();
    final records = await _userStore.find(_db!);
    // Возвращаем список ключей (это и есть chatId)
    return records.map((snapshot) => snapshot.key).toList();
  }
}
