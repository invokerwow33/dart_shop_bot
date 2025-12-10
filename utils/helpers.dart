import 'package:teledart/teledart.dart';
import '../models.dart';
import '../config.dart';

Future<void> safeAnswer(TeleDart teledart, String id,
    {String? text, bool alert = false}) async {
  try {
    await teledart.answerCallbackQuery(id, text: text, showAlert: alert);
  } catch (_) {}
}

Future<void> sendAdminOrder(TeleDart teledart,
    {required user,
    required UserSession session,
    required String method}) async {
  if (BotConfig.channelId == 0) return;

  // Генерация текста заказа
  String report = '🔔 <b>НОВЫЙ ЗАКАЗ!</b>\n...';
  try {
    await teledart.sendMessage(BotConfig.channelId, report, parseMode: 'HTML');
  } catch (e) {
    print('Ошибка канала: $e');
  }
}
