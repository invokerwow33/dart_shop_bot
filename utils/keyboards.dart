import 'package:teledart/model.dart';
import '../config.dart';

class Keyboards {
  static InlineKeyboardMarkup mainMenu(bool isAdmin) {
    return InlineKeyboardMarkup(inlineKeyboard: [
      [InlineKeyboardButton(text: '📋 Меню', callbackData: 'catalog_main')],
      [
        InlineKeyboardButton(text: '🛒 Корзина', callbackData: 'cart'),
        InlineKeyboardButton(text: '⭐ Избранное', callbackData: 'favorites')
      ],
      if (isAdmin)
        [
          InlineKeyboardButton(
              text: '👑 Админ-панель', callbackData: 'admin_panel')
        ]
    ]);
  }

  static InlineKeyboardMarkup adminPanel() {
    return InlineKeyboardMarkup(inlineKeyboard: [
      [
        InlineKeyboardButton(
            text: '➕ Добавить товар', callbackData: 'admin_add_product'),
        InlineKeyboardButton(
            text: '📊 Топ продаж', callbackData: 'admin_product_stats')
      ],
      [
        InlineKeyboardButton(text: '💰 Выручка', callbackData: 'admin_revenue'),
        InlineKeyboardButton(text: '👥 Юзеры', callbackData: 'admin_stats')
      ],
      // НОВАЯ КНОПКА
      [
        InlineKeyboardButton(
            text: '📢 Рассылка', callbackData: 'admin_broadcast')
      ],

      [
        InlineKeyboardButton(
            text: '📥 Импорт (Excel)', callbackData: 'admin_import_ask'),
        InlineKeyboardButton(
            text: '📤 Скачать базу', callbackData: 'admin_export_db'),
      ],
      [InlineKeyboardButton(text: '🧨 Сброс', callbackData: 'admin_reset_ask')],
      [
        InlineKeyboardButton(
            text: '👮 Нов. админ', callbackData: 'admin_add_new_admin'),
        InlineKeyboardButton(text: '📋 Список адм.', callbackData: 'admin_list')
      ],
      [InlineKeyboardButton(text: '🔙 В меню', callbackData: 'menu')]
    ]);
  }

  // Остальные клавиатуры (categories, editMenu, productNav и др.) оставляем как есть...
  // Для экономии места я их не дублирую, но в файле они ДОЛЖНЫ БЫТЬ.
  // Если вы удалили старый код - скопируйте его из прошлого сообщения,
  // изменив ТОЛЬКО функцию adminPanel выше.

  // === КАТЕГОРИИ ===
  static InlineKeyboardMarkup categories({bool selectionMode = false}) {
    List<List<InlineKeyboardButton>> rows = [];
    List<InlineKeyboardButton> currentRow = [];
    CATEGORIES.forEach((key, name) {
      final callbackCode = selectionMode ? 'admin_sel_cat_$key' : 'cat_$key';
      currentRow
          .add(InlineKeyboardButton(text: name, callbackData: callbackCode));
      if (currentRow.length == 2) {
        rows.add(List.from(currentRow));
        currentRow.clear();
      }
    });
    if (currentRow.isNotEmpty) rows.add(currentRow);
    if (selectionMode)
      rows.add([
        InlineKeyboardButton(text: '❌ Отмена', callbackData: 'admin_cancel')
      ]);
    else
      rows.add([InlineKeyboardButton(text: '🔙 В меню', callbackData: 'menu')]);
    return InlineKeyboardMarkup(inlineKeyboard: rows);
  }

  static InlineKeyboardMarkup editMenu(bool isAvailable) {
    final visibilityText =
        isAvailable ? '🛑 В стоп-лист' : '✅ Вернуть в продажу';
    return InlineKeyboardMarkup(inlineKeyboard: [
      [InlineKeyboardButton(text: '✏️ Название', callbackData: 'edit_title')],
      [InlineKeyboardButton(text: '📝 Описание', callbackData: 'edit_desc')],
      [InlineKeyboardButton(text: '💵 Цена', callbackData: 'edit_price')],
      [InlineKeyboardButton(text: '🖼 Фото', callbackData: 'edit_image')],
      [
        InlineKeyboardButton(
            text: visibilityText, callbackData: 'admin_toggle_avail')
      ],
      [
        InlineKeyboardButton(
            text: '🗑 Удалить товар', callbackData: 'admin_delete_ask')
      ],
      [InlineKeyboardButton(text: '✅ Готово', callbackData: 'edit_finish')],
    ]);
  }

  static InlineKeyboardMarkup productNav(
      {required String pId,
      required String catKey,
      required int index,
      required int total,
      required bool isFav,
      required bool isAdmin}) {
    List<InlineKeyboardButton> navRow = [];
    if (total > 1) {
      navRow.add(InlineKeyboardButton(
          text: '⬅️', callbackData: 'nav_${catKey}_${index - 1}'));
      navRow.add(InlineKeyboardButton(
          text: '${index + 1}/$total', callbackData: 'noop'));
      navRow.add(InlineKeyboardButton(
          text: '➡️', callbackData: 'nav_${catKey}_${index + 1}'));
    }
    return InlineKeyboardMarkup(inlineKeyboard: [
      navRow,
      [
        InlineKeyboardButton(
            text: isFav ? '❤️ В избранном' : '🤍 В избранное',
            callbackData: 'fav_toggle_$pId')
      ],
      [
        InlineKeyboardButton(
            text: '🛒 В корзину', callbackData: 'add_cart_$pId')
      ],
      if (isAdmin)
        [
          InlineKeyboardButton(
              text: '🛠 Редактировать', callbackData: 'admin_edit_$pId')
        ],
      [
        InlineKeyboardButton(
            text: '🔙 К разделам', callbackData: 'catalog_main')
      ]
    ]);
  }

  static InlineKeyboardMarkup sizeSelection(int price, int priceMini) {
    return InlineKeyboardMarkup(inlineKeyboard: [
      [
        InlineKeyboardButton(
            text: 'Стандарт (${(price / 100).toStringAsFixed(0)}₽)',
            callbackData: 'sel_size_std')
      ],
      [
        InlineKeyboardButton(
            text: 'Мини (${(priceMini / 100).toStringAsFixed(0)}₽)',
            callbackData: 'sel_size_mini')
      ],
      [InlineKeyboardButton(text: '🔙 Отмена', callbackData: 'qty_cancel')]
    ]);
  }

  static InlineKeyboardMarkup quantitySelection(int qty) {
    return InlineKeyboardMarkup(inlineKeyboard: [
      [
        InlineKeyboardButton(text: '-', callbackData: 'qty_dec'),
        InlineKeyboardButton(text: '$qty шт.', callbackData: 'noop'),
        InlineKeyboardButton(text: '+', callbackData: 'qty_inc')
      ],
      [InlineKeyboardButton(text: '✅ Добавить', callbackData: 'qty_add')],
      [InlineKeyboardButton(text: '🔙 Отмена', callbackData: 'qty_cancel')]
    ]);
  }

  static InlineKeyboardMarkup dateSelection() {
    List<List<InlineKeyboardButton>> rows = [];
    List<InlineKeyboardButton> currentRow = [];
    final now = DateTime.now();
    final startDate = now.add(Duration(days: 7));
    const weekDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    for (int i = 0; i < 12; i++) {
      final date = startDate.add(Duration(days: i));
      final dayStr = date.day.toString().padLeft(2, '0');
      final monthStr = date.month.toString().padLeft(2, '0');
      final weekDayStr = weekDays[date.weekday - 1];
      final buttonText = '$dayStr.$monthStr ($weekDayStr)';
      final callbackData = 'sel_date_$dayStr.$monthStr.${date.year}';
      currentRow.add(
          InlineKeyboardButton(text: buttonText, callbackData: callbackData));
      if (currentRow.length == 3) {
        rows.add(List.from(currentRow));
        currentRow.clear();
      }
    }
    if (currentRow.isNotEmpty) rows.add(currentRow);
    rows.add([
      InlineKeyboardButton(
          text: '✍️ Указать другую дату', callbackData: 'date_custom')
    ]);
    return InlineKeyboardMarkup(inlineKeyboard: rows);
  }

  static InlineKeyboardMarkup timeSelection() {
    List<List<InlineKeyboardButton>> rows = [];
    List<InlineKeyboardButton> currentRow = [];
    for (int hour = 9; hour <= 23; hour++) {
      final timeStr = '${hour.toString().padLeft(2, '0')}:00';
      currentRow.add(InlineKeyboardButton(
          text: timeStr, callbackData: 'sel_time_$timeStr'));
      if (currentRow.length == 4) {
        rows.add(List.from(currentRow));
        currentRow.clear();
      }
    }
    if (currentRow.isNotEmpty) rows.add(currentRow);
    rows.add([
      InlineKeyboardButton(
          text: '🔙 Выбрать другую дату', callbackData: 'back_to_dates')
    ]);
    return InlineKeyboardMarkup(inlineKeyboard: rows);
  }
}
