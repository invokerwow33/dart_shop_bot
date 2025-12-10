import 'dart:io' as io;
import 'package:teledart/teledart.dart';
import 'package:teledart/model.dart';

import '../models.dart' hide User; 
import '../config.dart';
import '../services/store_service.dart';
import '../utils/keyboards.dart';

class CallbackRouter {
  final TeleDart teledart;
  final StoreService store = StoreService();

  CallbackRouter(this.teledart);

  Future<void> route(CallbackQuery callback) async {
    if (callback.message == null || callback.data == null) return;

    final chatId = callback.message!.chat.id;
    final messageId = callback.message!.messageId;
    final session = store.getSession(chatId);
    final data = callback.data!;

    try {
      // === ГЛАВНОЕ МЕНЮ ===
      if (data == 'menu') {
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        final imageFile = io.File('images/menu.jpg');
        final caption = '🍓 <b>Фуршетная Мастерская</b>\n\nДобро пожаловать!';
        final markup = Keyboards.mainMenu(store.isAdmin(chatId));
        if (await imageFile.exists()) {
          await teledart.sendPhoto(chatId, imageFile, caption: caption, parseMode: 'HTML', replyMarkup: markup);
        } else {
          await teledart.sendMessage(chatId, caption, parseMode: 'HTML', replyMarkup: markup);
        }
        await _safeAnswer(callback);
        return;
      }

      // === АДМИН ПАНЕЛЬ ===
      if (data == 'admin_panel') {
        if (!store.isAdmin(chatId)) {
          await _safeAnswer(callback, text: 'Доступ запрещен', alert: true);
          return;
        }
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '👑 <b>Панель Администратора</b>', parseMode: 'HTML', replyMarkup: Keyboards.adminPanel());
        await _safeAnswer(callback);
        return;
      }

      if (data == 'admin_import_ask') {
        if (!store.isAdmin(chatId)) return;
        session.state = UserState.adminImportingXls;
        await teledart.sendMessage(chatId, '📥 <b>Загрузка товаров из Excel</b>\n\nПришлите файл <b>.xlsx</b>\n👇 <i>Жду файл...</i>', parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: 'Отмена', callbackData: 'admin_panel')]]));
        await _safeAnswer(callback);
        return;
      }

      if (data == 'admin_revenue') {
        if (!store.isAdmin(chatId)) return;
        final report = await store.getRevenueReport();
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, report, parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '🔙 В панель', callbackData: 'admin_panel')]]));
        await _safeAnswer(callback);
        return;
      }

      // === РАССЫЛКА ===
      if (data == 'admin_broadcast') {
        if (!store.isAdmin(chatId)) return;
        session.state = UserState.adminBroadcasting;
        await teledart.sendMessage(chatId, '📢 <b>Режим рассылки</b>\n\nПришлите сообщение (текст/фото) для отправки всем.', parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: 'Отмена', callbackData: 'admin_panel')]]));
        await _safeAnswer(callback);
        return;
      }

      if (data == 'broadcast_confirm') {
        if (!store.isAdmin(chatId)) return;
        final msg = session.tempBroadcastMessage;
        if (msg == null) { await teledart.sendMessage(chatId, '❌ Ошибка. Повторите.'); return; }
        await teledart.editMessageText('⏳ <b>Рассылка...</b>', chatId: chatId, messageId: messageId, parseMode: 'HTML');
        final users = await store.getAllChatIds();
        int success = 0; int blocked = 0;
        for (var uid in users) {
          if (uid == chatId) continue;
          try { await teledart.copyMessage(uid, chatId, msg.messageId); success++; } catch (e) { blocked++; }
          await Future.delayed(Duration(milliseconds: 50));
        }
        session.state = UserState.idle; session.tempBroadcastMessage = null;
        await teledart.sendMessage(chatId, '✅ <b>Рассылка завершена!</b>\n📨 $success\n🚫 $blocked', parseMode: 'HTML', replyMarkup: Keyboards.adminPanel());
        await _safeAnswer(callback);
        return;
      }

      // === СБРОС ===
      if (data == 'admin_reset_ask') {
        if (!store.isAdmin(chatId)) return;
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '🧨 <b>Сброс данных?</b>', parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '✅ ДА, СБРОСИТЬ', callbackData: 'admin_reset_confirm')], [InlineKeyboardButton(text: '❌ Отмена', callbackData: 'admin_panel')]]));
      }
      if (data == 'admin_reset_confirm') {
        if (!store.isAdmin(chatId)) return;
        await store.resetAllStats();
        await _safeAnswer(callback, text: '🗑 Очищено!', alert: true);
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '👑 <b>Панель Администратора</b>', parseMode: 'HTML', replyMarkup: Keyboards.adminPanel());
      }

      // === УПРАВЛЕНИЕ ТОВАРАМИ ===
      if (data == 'admin_add_product') {
        if (!store.isAdmin(chatId)) return;
        session.state = UserState.adminAddTitle;
        session.tempProductBuilder = Product(id: DateTime.now().millisecondsSinceEpoch.toString(), title: '', description: '', price: 0, imageFilename: '', category: 'other');
        await teledart.sendMessage(chatId, '1. Введите <b>Название товара</b>:', parseMode: 'HTML');
        await _safeAnswer(callback);
      }
      if (data.startsWith('admin_sel_cat_')) {
        if (session.state != UserState.adminAddCategory) return;
        var catKey = data.replaceFirst('admin_sel_cat_', '');
        if (session.tempProductBuilder != null) {
          session.tempProductBuilder!.category = catKey;
          session.state = UserState.adminAddImage;
          await teledart.editMessageText('Категория выбрана.\n📷 Отправьте <b>ФОТО</b>:', chatId: chatId, messageId: messageId, parseMode: 'HTML');
        }
      }
      if (data == 'admin_add_new_admin') {
        if (!store.isAdmin(chatId)) return;
        session.state = UserState.adminAddingNewAdmin;
        await teledart.sendMessage(chatId, 'Введите <b>Telegram ID</b> нового админа.', parseMode: 'HTML');
        await _safeAnswer(callback);
      }
      if (data == 'admin_stats') {
        if (!store.isAdmin(chatId)) return;
        final stats = await store.getUserStats();
        await _safeAnswer(callback, text: '📊 Всего: ${stats['total']}\n✅ Заказывали: ${stats['ordered']}', alert: true);
      }
      if (data == 'admin_product_stats') {
        if (!store.isAdmin(chatId)) return;
        final report = await store.getProductStatsReport();
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, report, parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '🔙 В панель', callbackData: 'admin_panel')]]));
      }
      if (data == 'admin_export_db') {
        if (!store.isAdmin(chatId)) return;
        await _safeAnswer(callback, text: '⏳ Формирую файл...');
        try {
          final file = await store.exportDatabaseToCsv();
          await teledart.sendDocument(chatId, io.File(file.path), caption: '📊 <b>Выгрузка базы данных</b>', parseMode: 'HTML');
        } catch (e) {
          await teledart.sendMessage(chatId, '❌ Ошибка: $e');
        }
        return;
      }
      if (data == 'admin_list') {
        if (!store.isAdmin(chatId)) return;
        await teledart.sendMessage(chatId, '👮 <b>Администраторы:</b>\n\n${store.getAdminsList()}', parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '🔙 В панель', callbackData: 'admin_panel')]]));
        await _safeAnswer(callback);
      }

      // === РЕДАКТИРОВАНИЕ ===
      if (data.startsWith('admin_edit_')) {
        final parts = data.split('_');
        if (parts.length >= 3) {
          final pid = parts[2];
          session.editingProductId = pid;
          final product = store.getProduct(pid);
          final isAvail = product?.isAvailable ?? true;
          await teledart.sendMessage(chatId, '🛠 <b>Редактирование</b>', parseMode: 'HTML', replyMarkup: Keyboards.editMenu(isAvail));
        }
        await _safeAnswer(callback);
        return;
      }
      
      if (data == 'admin_toggle_avail') {
        final pid = session.editingProductId;
        if (pid != null) {
          final product = store.getProduct(pid);
          if (product != null) {
            product.isAvailable = !product.isAvailable;
            await store.updateProduct(product);
            await teledart.editMessageReplyMarkup(chatId: chatId, messageId: messageId, replyMarkup: Keyboards.editMenu(product.isAvailable));
          }
        }
        return;
      }

      if (data == 'edit_title') { session.state = UserState.adminEditTitle; await teledart.sendMessage(chatId, '✏️ Название:', parseMode: 'HTML'); await _safeAnswer(callback); return; }
      if (data == 'edit_desc') { session.state = UserState.adminEditDesc; await teledart.sendMessage(chatId, '📝 Описание:', parseMode: 'HTML'); await _safeAnswer(callback); return; }
      if (data == 'edit_price') { session.state = UserState.adminEditPrice; await teledart.sendMessage(chatId, '💵 Цена:', parseMode: 'HTML'); await _safeAnswer(callback); return; }
      if (data == 'edit_image') { session.state = UserState.adminEditImage; await teledart.sendMessage(chatId, '🖼 Фото:', parseMode: 'HTML'); await _safeAnswer(callback); return; }
      
      if (data == 'admin_delete_ask') { await teledart.editMessageText('🗑 <b>Удалить?</b>', chatId: chatId, messageId: messageId, parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '✅ Да', callbackData: 'admin_delete_confirm')], [InlineKeyboardButton(text: '❌ Нет', callbackData: 'admin_delete_cancel')]])); await _safeAnswer(callback); return; }
      if (data == 'admin_delete_cancel') { 
        final pid = session.editingProductId;
        final product = pid != null ? store.getProduct(pid) : null;
        await teledart.editMessageText('🛠 <b>Редактирование</b>', chatId: chatId, messageId: messageId, parseMode: 'HTML', replyMarkup: Keyboards.editMenu(product?.isAvailable ?? true)); await _safeAnswer(callback); return; 
      }
      if (data == 'admin_delete_confirm') {
        final pid = session.editingProductId;
        if (pid != null) {
          final product = store.getProduct(pid);
          await store.deleteProduct(pid);
          if (product != null && product.imageFilename.isNotEmpty) { final f = io.File('images/${product.imageFilename}'); if (await f.exists()) try { await f.delete(); } catch (_) {} }
          session.editingProductId = null;
          session.state = UserState.idle;
          await _safeAnswer(callback, text: 'Удалено', alert: true);
          try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
          final imageFile = io.File('images/menu.jpg');
          final markup = Keyboards.mainMenu(store.isAdmin(chatId));
          if (await imageFile.exists()) await teledart.sendPhoto(chatId, imageFile, caption: '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
          else await teledart.sendMessage(chatId, '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
        }
        return;
      }
      if (data == 'edit_finish') {
        session.state = UserState.idle;
        session.editingProductId = null;
        await teledart.sendMessage(chatId, '✅ Готово');
        final imageFile = io.File('images/menu.jpg');
        final markup = Keyboards.mainMenu(store.isAdmin(chatId));
        if (await imageFile.exists()) await teledart.sendPhoto(chatId, imageFile, caption: '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
        else await teledart.sendMessage(chatId, '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
        await _safeAnswer(callback);
        return;
      }

      // === КАТАЛОГ ===
      if (data == 'catalog_main') {
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '📂 Разделы:', replyMarkup: Keyboards.categories());
        await _safeAnswer(callback); return;
      }
      // Обработка всех кнопок каталога (категория, навигация, просмотр)
      if (data.startsWith('cat_') || data.startsWith('nav_') || data.startsWith('view_cat_')) {
        String catKey = ''; int index = 0;
        if (data.startsWith('cat_')) catKey = data.replaceFirst('cat_', '');
        else if (data.startsWith('nav_')) { final parts = data.split('_'); catKey = parts[1]; index = int.tryParse(parts[2]) ?? 0; }
        else if (data.startsWith('view_cat_')) { final parts = data.split('_'); catKey = parts[2]; index = int.tryParse(parts[3]) ?? 0; }
        await _handleViewCategory(chatId, messageId, catKey, index, session, store.isAdmin(chatId));
        await _safeAnswer(callback);
        return;
      }

      // === ИЗБРАННОЕ ===
      if (data.startsWith('fav_toggle_')) {
        final pid = data.replaceFirst('fav_toggle_', '');
        if (session.favorites.contains(pid)) { session.favorites.remove(pid); await _safeAnswer(callback, text: '💔 Удалено'); } 
        else { session.favorites.add(pid); await _safeAnswer(callback, text: '❤️ Сохранено'); }
        return;
      }
      if (data == 'favorites') {
        if (session.favorites.isEmpty) { await _safeAnswer(callback, text: 'Пусто', alert: true); return; }
        await _handleViewFavorites(chatId, messageId, 0, session);
        await _safeAnswer(callback);
      }
      if (data.startsWith('favorites_')) {
        final index = int.tryParse(data.split('_')[1]) ?? 0;
        await _handleViewFavorites(chatId, messageId, index, session);
        await _safeAnswer(callback);
      }
      if (data.startsWith('rm_fav_')) {
        final parts = data.split('_');
        final pid = parts[2];
        final idx = int.tryParse(parts[3]) ?? 0;
        session.favorites.remove(pid);
        await _safeAnswer(callback, text: 'Удалено');
        if (session.favorites.isEmpty) {
           try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
           final imageFile = io.File('images/menu.jpg');
           final markup = Keyboards.mainMenu(store.isAdmin(chatId));
           if (await imageFile.exists()) await teledart.sendPhoto(chatId, imageFile, caption: '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
           else await teledart.sendMessage(chatId, '🍓 <b>Меню</b>', parseMode: 'HTML', replyMarkup: markup);
        } else {
           await _handleViewFavorites(chatId, messageId, idx, session);
        }
      }

      // === КОРЗИНА И ВЫБОР КОЛИЧЕСТВА (БЕСШОВНО) ===
      if (data.startsWith('add_cart_')) {
        final pid = data.replaceFirst('add_cart_', '');
        final product = store.getProduct(pid);
        if (product != null) {
           session.tempSelectedProductId = pid;
           session.tempQuantity = 1;
           session.tempCatKey = product.category;
           session.tempCatIndex = 0; 
           session.tempSelectedSize = 'std';
           if (product.priceMini != null && product.priceMini! > 0) {
              final currentCaption = '<b>${product.title}</b>\n${product.description}\n\n👇 <b>Выберите размер порции:</b>';
              final markup = Keyboards.sizeSelection(product.price, product.priceMini!);
              await _updateMessageSafe(chatId, messageId, currentCaption, markup);
           } else {
              await _updateQtyMessage(chatId, messageId, product, session);
           }
        }
        await _safeAnswer(callback);
        return;
      }
      if (data.startsWith('sel_size_')) {
        final size = data.replaceFirst('sel_size_', '');
        session.tempSelectedSize = size;
        if (session.tempSelectedProductId != null) {
          final product = store.getProduct(session.tempSelectedProductId!);
          if (product != null) await _updateQtyMessage(chatId, messageId, product, session);
        }
        await _safeAnswer(callback); return;
      }
      if (data == 'qty_inc' || data == 'qty_dec') {
        if (session.tempSelectedProductId == null) return;
        if (data == 'qty_inc') session.tempQuantity++;
        else if (session.tempQuantity > 1) session.tempQuantity--;
        final product = store.getProduct(session.tempSelectedProductId!);
        if (product != null) await _updateQtyMessage(chatId, messageId, product, session);
        await _safeAnswer(callback); return;
      }
      if (data == 'qty_add') {
        if (session.tempSelectedProductId != null) {
          final product = store.getProduct(session.tempSelectedProductId!);
          if (product != null) {
            final price = (session.tempSelectedSize == 'mini' && product.priceMini != null) ? product.priceMini! : product.price;
            final item = CartItem(product: product, quantity: session.tempQuantity, size: session.tempSelectedSize, appliedPrice: price);
            session.cart.add(item);
            await _safeAnswer(callback, text: '✅ Товар в корзине!');
            if (session.tempCatKey == 'fav') await _handleViewFavorites(chatId, messageId, session.tempCatIndex ?? 0, session);
            else {
              final cat = session.tempCatKey ?? product.category;
              await _handleViewCategory(chatId, messageId, cat, session.tempCatIndex ?? 0, session, store.isAdmin(chatId), isEdit: true);
            }
          }
        }
        session.resetQuantity(); return;
      }
      if (data == 'qty_cancel') {
        if (session.tempCatKey != null) {
          if (session.tempCatKey == 'fav') await _handleViewFavorites(chatId, messageId, session.tempCatIndex ?? 0, session);
          else await _handleViewCategory(chatId, messageId, session.tempCatKey!, session.tempCatIndex ?? 0, session, store.isAdmin(chatId), isEdit: true);
        }
        session.resetQuantity(); await _safeAnswer(callback); return;
      }

      // === КОРЗИНА ПРОСМОТР ===
      if (data == 'cart') {
        if (session.cart.isEmpty) { await _safeAnswer(callback, text: 'Корзина пуста'); return; }
        await _showCart(chatId, messageId, session);
      }
      if (data == 'clear_cart') {
        session.cart.clear();
        await _safeAnswer(callback, text: 'Очищено');
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        final imageFile = io.File('images/menu.jpg');
        final markup = Keyboards.mainMenu(store.isAdmin(chatId));
        if (await imageFile.exists()) await teledart.sendPhoto(chatId, imageFile, caption: '🍓 <b>Фуршетная Мастерская</b>\n\nКорзина очищена.', parseMode: 'HTML', replyMarkup: markup);
        else await teledart.sendMessage(chatId, 'Корзина очищена.', parseMode: 'HTML', replyMarkup: markup);
      }
      if (data == 'checkout') {
        session.state = UserState.waitingForAddress;
        await teledart.sendMessage(chatId, '📍 Введите <b>адрес доставки</b>:', parseMode: 'HTML');
      }

      // === ДАТА И ВРЕМЯ ===
      if (data == 'date_custom') {
        session.state = UserState.waitingForDate;
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '✏️ Напишите дату (например: 25 декабря):', parseMode: 'HTML');
        await _safeAnswer(callback); return;
      }
      if (data.startsWith('sel_date_')) {
        final date = data.replaceFirst('sel_date_', '');
        session.tempTime = date;
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await teledart.sendMessage(chatId, '🕒 Дата: <b>$date</b>\nТеперь выберите время:', parseMode: 'HTML', replyMarkup: Keyboards.timeSelection());
        await _safeAnswer(callback); return;
      }
      if (data.startsWith('sel_time_')) {
        final time = data.replaceFirst('sel_time_', '');
        session.tempTime = '${session.tempTime} в $time';
        try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
        await _showPaymentMethod(chatId);
        await _safeAnswer(callback); return;
      }
      if (data == 'pay_cash') { await _processOrder(chatId, session, 'Наличные', callback.from); }
      if (data == 'pay_card') {
        if (BotConfig.providerToken.isEmpty) await _processOrder(chatId, session, 'Оплата недоступна (тест)', callback.from);
        else await teledart.sendInvoice(chatId, 'Заказ', 'Еда', 'payload', BotConfig.providerToken, 'RUB', [LabeledPrice(label: 'Итого', amount: session.cartSubtotal)]);
      }

    } catch (e) {
      print('Router Error: $e');
    }
  }

  // === ВСПОМОГАТЕЛЬНЫЕ МЕТОДЫ ===

  Future<void> _safeAnswer(CallbackQuery q, {String? text, bool alert = false}) async {
    try { await teledart.answerCallbackQuery(q.id, text: text, showAlert: alert); } catch (_) {}
  }

  Future<void> _updateMessageSafe(int chatId, int messageId, String text, InlineKeyboardMarkup markup) async {
    try { await teledart.editMessageCaption(chatId: chatId, messageId: messageId, caption: text, parseMode: 'HTML', replyMarkup: markup); } 
    catch (e) { try { await teledart.editMessageText(text, chatId: chatId, messageId: messageId, parseMode: 'HTML', replyMarkup: markup); } catch (_) {} }
  }

  Future<void> _updateQtyMessage(int chatId, int messageId, Product product, UserSession session) async {
    final price = (session.tempSelectedSize == 'mini' && product.priceMini != null) ? product.priceMini! : product.price;
    final total = (price * session.tempQuantity) / 100;
    final sizeLabel = session.tempSelectedSize == 'mini' ? '(Мини)' : '(Стандарт)';
    final caption = '<b>${product.title}</b> $sizeLabel\n${product.description}\n\n👇 Выберите количество:\n<b>${session.tempQuantity} шт.</b> = ${total.toStringAsFixed(0)}₽';
    await _updateMessageSafe(chatId, messageId, caption, Keyboards.quantitySelection(session.tempQuantity));
  }

  Future<void> _handleViewCategory(int chatId, int messageId, String catKey, int index, UserSession session, bool isAdmin, {bool isEdit = false}) async {
    final allProducts = store.getByCategory(catKey);
    final products = isAdmin ? allProducts : allProducts.where((p) => p.isAvailable).toList();
    String displayTitle = catKey;
    if (CATEGORIES.containsKey(catKey)) displayTitle = CATEGORIES[catKey]!;

    if (products.isEmpty) {
      final msg = 'В категории "<b>$displayTitle</b>" пока пусто.';
      await _updateMessageSafe(chatId, messageId, msg, Keyboards.categories());
      return;
    }

    if (index < 0) index = products.length - 1;
    if (index >= products.length) index = 0;
    final p = products[index];
    
    String statusTitle = !p.isAvailable ? '🔴 [СТОП] ' : '';
    String priceText = (p.priceMini != null && p.priceMini! > 0)
        ? '💰 Стандарт: ${(p.price / 100).toStringAsFixed(0)}₽\n🤏 Мини: ${(p.priceMini! / 100).toStringAsFixed(0)}₽'
        : '💰 Цена: ${(p.price / 100).toStringAsFixed(0)}₽';
    if (p.note != null && p.note!.isNotEmpty) priceText += '\n\nℹ️ <i>${p.note}</i>';
    final caption = '$statusTitle<b>${p.title}</b>\n${p.description}\n\n$priceText';
    final markup = Keyboards.productNav(pId: p.id, catKey: catKey, index: index, total: products.length, isFav: session.favorites.contains(p.id), isAdmin: isAdmin);

    if (isEdit) {
      await _updateMessageSafe(chatId, messageId, caption, markup);
    } else {
      try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
      
      bool sent = false;
      // Отправка по кэшу
      if (p.telegramFileId != null) {
        try {
          await teledart.sendPhoto(chatId, p.telegramFileId!, caption: caption, parseMode: 'HTML', replyMarkup: markup);
          sent = true;
        } catch (e) { p.telegramFileId = null; } // Если ID устарел
      }
      
      // Если кэша нет - шлем файл
      if (!sent) {
        final file = io.File('images/${p.imageFilename}');
        if (await file.exists()) {
          try {
             final msg = await teledart.sendPhoto(chatId, file, caption: caption, parseMode: 'HTML', replyMarkup: markup);
             if (msg.photo != null && msg.photo!.isNotEmpty) {
               p.telegramFileId = msg.photo!.last.fileId;
               await store.updateProduct(p);
             }
          } catch(e) { await teledart.sendMessage(chatId, '[Ошибка фото]\n$caption', parseMode: 'HTML', replyMarkup: markup); }
        } else {
          await teledart.sendMessage(chatId, '[Нет фото]\n$caption', parseMode: 'HTML', replyMarkup: markup);
        }
      }
    }
  }

  Future<void> _handleViewFavorites(int chatId, int messageId, int index, UserSession session) async {
    final favList = session.favorites.toList();
    if (favList.isEmpty) { /*...*/ return; }
    if (index < 0) index = favList.length - 1; if (index >= favList.length) index = 0;
    final pid = favList[index];
    final product = store.getProduct(pid);
    if (product == null) { session.favorites.remove(pid); await _handleViewFavorites(chatId, messageId, 0, session); return; }
    final file = io.File('images/${product.imageFilename}');
    List<InlineKeyboardButton> navBtns = [];
    if (favList.length > 1) { navBtns = [InlineKeyboardButton(text: '⬅️', callbackData: 'favorites_${index - 1}'), InlineKeyboardButton(text: '➡️', callbackData: 'favorites_${index + 1}')]; }
    final keyboard = InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '🛒 В корзину', callbackData: 'add_cart_${product.id}'), InlineKeyboardButton(text: '❌ Удалить', callbackData: 'rm_fav_${product.id}_$index')], if (navBtns.isNotEmpty) navBtns, [InlineKeyboardButton(text: '🔙 В меню', callbackData: 'menu')]]);
    
    String priceText = (product.priceMini != null && product.priceMini! > 0) ? '💰 ${product.price ~/ 100}₽ / 🤏 ${product.priceMini! ~/ 100}₽' : '💰 ${product.price ~/ 100}₽';
    final caption = '⭐ <b>ИЗБРАННОЕ</b>\n\n<b>${product.title}</b>\n${product.description}\n\n$priceText';
    try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
    if (await file.exists()) await teledart.sendPhoto(chatId, file, caption: caption, parseMode: 'HTML', replyMarkup: keyboard);
    else await teledart.sendMessage(chatId, '[Нет фото]\n$caption', parseMode: 'HTML', replyMarkup: keyboard);
  }

  Future<void> _showCart(int chatId, int messageId, UserSession session) async {
    String report = '🛒 <b>ВАШ ЗАКАЗ:</b>\n\n';
    session.cart.forEach((i) => report += '${i.product.title} (${i.size == 'mini' ? 'Мини' : 'Стд'}) x${i.quantity} = ${i.appliedPrice * i.quantity ~/ 100}₽\n');
    report += '\n➖➖➖➖➖➖\n<b>💰 ИТОГО: ${(session.cartSubtotal / 100).toStringAsFixed(0)}₽</b>';
    try { await teledart.deleteMessage(chatId, messageId); } catch (_) {}
    if (session.cart.isNotEmpty) { final f = io.File('images/${session.cart.first.product.imageFilename}'); if (await f.exists()) await teledart.sendPhoto(chatId, f); }
    await teledart.sendMessage(chatId, report, parseMode: 'HTML', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '✅ Оформить', callbackData: 'checkout')], [InlineKeyboardButton(text: '🗑 Очистить', callbackData: 'clear_cart')], [InlineKeyboardButton(text: '🔙 Меню', callbackData: 'menu')]]));
  }

  Future<void> _processOrder(int chatId, UserSession session, String method, User? user) async {
    String usernameObj = 'Нет юзернейма'; String firstName = 'Клиент';
    if (user != null) { usernameObj = user.username != null ? '@${user.username}' : 'Нет юзернейма'; firstName = user.firstName; }
    
    // ВОТ ЭТА ФУНКЦИЯ БЫЛА ПОТЕРЯНА, ТЕПЕРЬ ОНА ЕСТЬ
    await _sendAdminReport(session, method, firstName, usernameObj);
    
    await store.recordOrder(chatId, usernameObj, session.tempPhone, session.tempAddress);
    await store.incrementProductStats(session.cart);
    await store.addRevenue(session.cartSubtotal, method == 'Наличные' ? 'cash' : 'card');
    await store.addRevenue(session.serviceFee, 'service_fee_total');
    session.cart.clear(); session.clearOrderData();
    
    final caption = '✅ Заказ принят! Менеджер свяжется с вами.\n\n🍓 <b>Фуршетная Мастерская</b>';
    final file = io.File('images/menu.jpg');
    final markup = Keyboards.mainMenu(store.isAdmin(chatId));
    if (await file.exists()) await teledart.sendPhoto(chatId, file, caption: caption, parseMode: 'HTML', replyMarkup: markup);
    else await teledart.sendMessage(chatId, caption, parseMode: 'HTML', replyMarkup: markup);
  }

  // === ВОТ ФУНКЦИЯ ОТПРАВКИ В КАНАЛ С ДИАГНОСТИКОЙ ===
  Future<void> _sendAdminReport(UserSession session, String method, String firstName, String username) async {
    if (BotConfig.channelId == 0) {
      print('⚠️ Не могу отправить в канал: ID = 0');
      return;
    }
    String items = '';
    final Map<String, int> counts = {};
    for (var i in session.cart) { final key = '${i.product.title} (${i.size == 'mini' ? 'Мини' : 'Стд'})'; counts[key] = (counts[key] ?? 0) + i.quantity; }
    counts.forEach((name, qty) { items += '- $name x$qty\n'; });
    
    final report = '🔔 <b>НОВЫЙ ЗАКАЗ</b>\n👤 $firstName ($username)\n📞 ${session.tempPhone}\n📍 ${session.tempAddress}\n⏰ ${session.tempTime}\n💳 $method\n\n🛒 <b>Заказ:</b>\n$items\n➖➖➖➖➖➖➖\n📦 Товары: ${(session.cartSubtotal / 100).toStringAsFixed(0)}₽\n📊 <i>Внутренний сбор (15%): ${(session.serviceFee / 100).toStringAsFixed(0)}₽</i>\n<b>💰 ОПЛАЧЕНО КЛИЕНТОМ: ${(session.cartSubtotal / 100).toStringAsFixed(0)}₽</b>';
    
    try {
      await teledart.sendMessage(BotConfig.channelId, report, parseMode: 'HTML');
      print('✅ Заказ отправлен в канал!');
    } catch (e) {
      print('🔴 ОШИБКА ОТПРАВКИ В КАНАЛ: $e');
      print('👉 Проверьте: 1. Бот админ в канале? 2. ID канала правильный?');
    }
  }

  Future<void> _showPaymentMethod(int chatId) async {
    final session = store.getSession(chatId);
    await teledart.sendMessage(chatId, '✅ Выбрано: ${session.tempTime}\n💳 Выберите способ оплаты:', replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [[InlineKeyboardButton(text: '💳 Картой (ЮKassa)', callbackData: 'pay_card')], [InlineKeyboardButton(text: '💵 Наличными / Перевод', callbackData: 'pay_cash')]]));
  }
}