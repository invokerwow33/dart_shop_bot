import 'dart:io';
import 'dart:convert';
import 'dart:async';

import 'package:teledart/teledart.dart';
import 'package:teledart/telegram.dart';
import 'package:teledart/model.dart'; // ВАЖНО

import 'package:dart_magazin/config.dart';
import 'package:dart_magazin/services/store_service.dart';
import 'package:dart_magazin/handlers/message_handler.dart';
import 'package:dart_magazin/handlers/callback_router.dart';

Future<void> main() async {
  print('========================================');
  print('🛠 ЗАПУСК...');

  // 1. Проверка токена
  if (BotConfig.botToken.isEmpty || BotConfig.botToken.contains('ВАШ_ТОКЕН')) {
    print('❌ ОШИБКА: Токен не заполнен!');
    exit(1);
  }

  // 2. База данных
  try {
    final store = StoreService();
    await store.init();
    print('📦 База данных: ОК');
  } catch (e) {
    print('❌ ОШИБКА БАЗЫ: $e');
    exit(1);
  }

  // 3. Создаем объекты
  late TeleDart teledart;
  late Telegram telegram;
  
  try {
    telegram = Telegram(BotConfig.botToken);
    
    // Сбрасываем вебхук
    await telegram.deleteWebhook(dropPendingUpdates: false);
    
    final me = await telegram.getMe();
    teledart = TeleDart(BotConfig.botToken, Event(me.username!));
    
    print('🤖 Бот @${me.username} готов.');
  } catch (e) {
    print('❌ ОШИБКА АВТОРИЗАЦИИ: $e');
    exit(1);
  }

  print('📡 Запускаю надежный пулинг...');
  print('========================================');

  // ==========================================
  // === НАДЕЖНЫЙ ЦИКЛ ЧТЕНИЯ ===
  // ==========================================
  
  final client = HttpClient();
  client.connectionTimeout = Duration(seconds: 40);
  int offset = 0;

  while (true) {
    try {
      final url = Uri.parse('https://api.telegram.org/bot${BotConfig.botToken}/getUpdates?offset=$offset&timeout=30');
      final request = await client.getUrl(url);
      final response = await request.close();

      if (response.statusCode == 200) {
        final responseBody = await response.transform(utf8.decoder).join();
        final json = jsonDecode(responseBody);
        final List<dynamic> updates = json['result'];

        if (updates.isNotEmpty) {
          
          for (var updateRaw in updates) {
            offset = updateRaw['update_id'] + 1;

            if (updateRaw.containsKey('message')) {
              try {
                // СОЗДАЕМ СООБЩЕНИЕ ВРУЧНУЮ (Самый надежный способ)
                final message = Message.fromJson(updateRaw['message']);
                
                print('📨 SMS от ${message.chat.id}: ${message.text ?? "[Медиа]"}');
                
                // Передаем в наш обработчик (он теперь принимает Message)
                MessageHandler(teledart).handle(message);
                
              } catch (e) {
                print('Ошибка обработки сообщения: $e');
              }
            } 
            
            else if (updateRaw.containsKey('callback_query')) {
              try {
                // СОЗДАЕМ КНОПКУ ВРУЧНУЮ
                final callbackObj = CallbackQuery.fromJson(updateRaw['callback_query']);
                
                print('🔘 Кнопка: ${callbackObj.data}');
                CallbackRouter(teledart).route(callbackObj);
                
              } catch (e) {
                print('Ошибка обработки кнопки: $e');
              }
            }
          }
        } 
      } else {
        print('⚠️ Ошибка сервера: ${response.statusCode}');
        await Future.delayed(Duration(seconds: 5));
      }
    } catch (e) {
      print('⚠️ Сбой сети: $e');
      await Future.delayed(Duration(seconds: 3));
    }
    
    await Future.delayed(Duration(milliseconds: 10));
  }
}