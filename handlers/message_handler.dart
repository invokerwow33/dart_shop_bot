import 'dart:io' as io;
import 'package:teledart/teledart.dart';
import 'package:teledart/model.dart';

import '../config.dart';
import '../models.dart' hide User; 
import '../services/store_service.dart';
import '../utils/keyboards.dart';

class MessageHandler {
  final TeleDart teledart;
  final StoreService store = StoreService();

  MessageHandler(this.teledart);

  Future<void> handle(Message message) async {
    if (message.from == null) return;

    final chatId = message.chat.id;
    final text = message.text ?? '';
    final session = store.getSession(chatId);

    if (text == '/start') {
      await store.registerUser(chatId);
      session.state = UserState.idle;
      session.clearOrderData();

      final imageFile = io.File('images/menu.jpg');
      final caption = '🍓 <b>Фуршетная Мастерская</b>\n\nДобро пожаловать!';
      final markup = Keyboards.mainMenu(store.isAdmin(chatId));

      if (await imageFile.exists()) {
        await teledart.sendPhoto(chatId, imageFile, caption: caption, parseMode: 'HTML', replyMarkup: markup);
      } else {
        await teledart.sendMessage(chatId, caption, parseMode: 'HTML', replyMarkup: markup);
      }
      return;
    }

    if (session.state != UserState.idle) {
      await _handleAdminInput(chatId, message, session);
      return;
    }
  }

  Future<void> _handleAdminInput(int chatId, Message message, UserSession session) async {
    final text = message.text;

    // === РАССЫЛКА: ЛОВИМ СООБЩЕНИЕ ===
    if (session.state == UserState.adminBroadcasting) {
      // Сохраняем объект сообщения в сессию
      session.tempBroadcastMessage = message;
      
      await teledart.sendMessage(chatId, '📢 <b>Предпросмотр:</b>\nВот так будет выглядеть ваше сообщение.', parseMode: 'HTML');
      
      // Копируем его обратно админу
      try {
        await teledart.copyMessage(chatId, chatId, message.messageId);
      } catch (e) {
        await teledart.sendMessage(chatId, 'Ошибка предпросмотра (но отправить можно).');
      }

      await teledart.sendMessage(chatId, 'Отправить всем пользователям?', 
        replyMarkup: InlineKeyboardMarkup(inlineKeyboard: [
          [InlineKeyboardButton(text: '✅ ОТПРАВИТЬ', callbackData: 'broadcast_confirm')],
          [InlineKeyboardButton(text: '❌ Отмена', callbackData: 'admin_panel')]
        ])
      );
      return;
    }

    // ... (Остальной код импорта Excel и товаров оставляем как есть, он работает)
    
    if (session.state == UserState.adminImportingXls) {
      if (message.document == null) { await teledart.sendMessage(chatId, '❌ Пришлите Excel файл.'); return; }
      final doc = message.document!;
      final fName = doc.fileName ?? 'unknown';
      if (!fName.endsWith('.xlsx')) { await teledart.sendMessage(chatId, '❌ Нужен .xlsx'); return; }
      
      await teledart.sendMessage(chatId, '⏳ Обработка...');
      final fileObj = await teledart.getFile(doc.fileId);
      final downloadUrl = 'https://api.telegram.org/file/bot${BotConfig.botToken}/${fileObj.filePath}';
      final request = await io.HttpClient().getUrl(Uri.parse(downloadUrl));
      final response = await request.close();
      final tempFilename = 'temp_import_${DateTime.now().millisecondsSinceEpoch}.xlsx';
      final file = io.File(tempFilename);
      await response.pipe(file.openWrite());
      try {
        final result = await store.importFromExcel(file);
        await teledart.sendMessage(chatId, result, replyMarkup: Keyboards.adminPanel());
      } catch (e) {
        await teledart.sendMessage(chatId, '❌ Ошибка: $e');
      }
      session.state = UserState.idle;
      try { if (await file.exists()) await file.delete(); } catch (_) {}
      return;
    }

    // Заказ и создание товаров (без изменений)
    if (session.state == UserState.waitingForAddress) {
      session.tempAddress = text ?? '';
      session.state = UserState.waitingForPhone;
      await teledart.sendMessage(chatId, '📞 Введите <b>номер телефона</b>:', parseMode: 'HTML');
      return;
    }
    if (session.state == UserState.waitingForPhone) {
      session.tempPhone = text ?? '';
      session.state = UserState.idle;
      await teledart.sendMessage(chatId, '📅 Выберите дату доставки:', parseMode: 'HTML', replyMarkup: Keyboards.dateSelection());
      return;
    }
    if (session.state == UserState.waitingForDate) {
      session.tempTime = text ?? '';
      session.state = UserState.idle;
      await teledart.sendMessage(chatId, '🕒 Дата: <b>${session.tempTime}</b>\nВыберите время:', parseMode: 'HTML', replyMarkup: Keyboards.timeSelection());
      return;
    }
    
    // Создание товара
    if (session.state == UserState.adminAddTitle) { session.tempProductBuilder!.title = text ?? ''; session.state = UserState.adminAddDesc; await teledart.sendMessage(chatId, '2. Введите <b>Описание</b>:'); return; }
    if (session.state == UserState.adminAddDesc) { session.tempProductBuilder!.description = text ?? ''; session.state = UserState.adminAddPrice; await teledart.sendMessage(chatId, '3. Введите <b>Цену (число)</b>:'); return; }
    if (session.state == UserState.adminAddPrice) { 
        final p = double.tryParse((text ?? '').replaceAll(',', '.')); 
        if (p == null) { await teledart.sendMessage(chatId, '❌ Число!'); return; }
        session.tempProductBuilder!.price = (p * 100).toInt(); session.state = UserState.adminAddPriceMini; await teledart.sendMessage(chatId, '4. Введите <b>Цену МИНИ</b> (или 0):'); return; 
    }
    if (session.state == UserState.adminAddPriceMini) {
        final p = double.tryParse((text ?? '').replaceAll(',', '.')); 
        if (p == null) { await teledart.sendMessage(chatId, '❌ Число!'); return; }
        session.tempProductBuilder!.priceMini = (p * 100).toInt(); session.state = UserState.adminAddCategory; await teledart.sendMessage(chatId, '5. Выберите <b>Категорию</b>:', replyMarkup: Keyboards.categories(selectionMode: true)); return;
    }
    if (session.state == UserState.adminAddImage) {
      if (message.photo == null || message.photo!.isEmpty) { await teledart.sendMessage(chatId, '❌ Пришлите фото.'); return; }
      final photo = message.photo!.last;
      final fileObj = await teledart.getFile(photo.fileId);
      final downloadUrl = 'https://api.telegram.org/file/bot${BotConfig.botToken}/${fileObj.filePath}';
      final filename = '${session.tempProductBuilder!.id}.jpg';
      final request = await io.HttpClient().getUrl(Uri.parse(downloadUrl));
      final response = await request.close();
      final file = io.File('images/$filename');
      await response.pipe(file.openWrite());
      session.tempProductBuilder!.imageFilename = filename;
      await store.addProduct(session.tempProductBuilder!);
      session.tempProductBuilder = null;
      session.state = UserState.idle;
      await teledart.sendMessage(chatId, '✅ Товар добавлен!', replyMarkup: Keyboards.adminPanel());
      return;
    }
    if (session.state == UserState.adminAddingNewAdmin) {
       final id = int.tryParse(text ?? '');
       if (id != null) { await store.addAdmin(id); await teledart.sendMessage(chatId, '✅ Админ добавлен', replyMarkup: Keyboards.adminPanel()); session.state = UserState.idle; }
       return;
    }

    // Редактирование
    if (session.editingProductId != null) {
      final product = store.getProduct(session.editingProductId!);
      if (product != null) {
        if (session.state == UserState.adminEditTitle) { product.title = text ?? ''; await store.updateProduct(product); }
        if (session.state == UserState.adminEditDesc) { product.description = text ?? ''; await store.updateProduct(product); }
        if (session.state == UserState.adminEditPrice) {
           final p = double.tryParse((text ?? '').replaceAll(',', '.'));
           if (p != null) { product.price = (p * 100).toInt(); await store.updateProduct(product); }
        }
        if (session.state == UserState.adminEditImage && message.photo != null) {
           final photo = message.photo!.last;
           final fileObj = await teledart.getFile(photo.fileId);
           final downloadUrl = 'https://api.telegram.org/file/bot${BotConfig.botToken}/${fileObj.filePath}';
           final filename = '${product.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
           final request = await io.HttpClient().getUrl(Uri.parse(downloadUrl));
           final response = await request.close();
           final file = io.File('images/$filename');
           await response.pipe(file.openWrite());
           if (product.imageFilename.isNotEmpty) try { await io.File('images/${product.imageFilename}').delete(); } catch(_){}
           product.imageFilename = filename;
           await store.updateProduct(product);
        }
        session.state = UserState.idle;
        await teledart.sendMessage(chatId, '✅ Изменено. Продолжить?', parseMode: 'HTML', replyMarkup: Keyboards.editMenu(product.isAvailable));
      }
    }
  }
}