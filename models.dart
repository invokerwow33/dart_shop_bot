// Подключаем библиотеку моделей
import 'package:teledart/model.dart'; 

class User {
  final int id;
  final String firstName;
  final String? username;

  User({required this.id, required this.firstName, this.username});
}

enum UserState {
  idle,
  waitingForAddress,
  waitingForPhone,
  waitingForDate,
  adminAddTitle,
  adminAddDesc,
  adminAddPrice,
  adminAddPriceMini,
  adminAddCategory,
  adminAddImage,
  adminAddingNewAdmin,
  adminEditTitle,
  adminEditDesc,
  adminEditPrice,
  adminEditPriceMini,
  adminEditImage,
  adminEditNote,
  adminImportingXls,
  adminBroadcasting // Состояние рассылки
}

class Product {
  String id;
  String title;
  String description;
  int price;
  int? priceMini;
  String imageFilename;
  String category;
  String? note;
  bool isAvailable;
  
  // НОВОЕ ПОЛЕ: Сюда запишем ID картинки от Телеграма
  String? telegramFileId; 

  Product({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.imageFilename,
    required this.category,
    this.priceMini,
    this.note,
    this.isAvailable = true,
    this.telegramFileId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'price': price,
      'priceMini': priceMini,
      'imageFilename': imageFilename,
      'category': category,
      'note': note,
      'isAvailable': isAvailable,
      'telegramFileId': telegramFileId, // Сохраняем
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      price: map['price'] ?? 0,
      priceMini: map['priceMini'],
      imageFilename: map['imageFilename'] ?? '',
      category: map['category'] ?? 'other',
      note: map['note'],
      isAvailable: map['isAvailable'] ?? true,
      telegramFileId: map['telegramFileId'], // Читаем
    );
  }
}

class CartItem {
  final Product product;
  int quantity;
  String size;
  int appliedPrice;

  CartItem(
      {required this.product,
      required this.quantity,
      required this.size,
      required this.appliedPrice});
}

class UserSession {
  final int chatId;
  UserState state = UserState.idle;
  List<CartItem> cart = [];
  Set<String> favorites = {};

  String tempAddress = '';
  String tempPhone = '';
  String tempTime = '';

  Product? tempProductBuilder; 
  
  // ВАЖНО: Тип должен быть Message (из teledart/model.dart)
  Message? tempBroadcastMessage;

  String? editingProductId;
  String? tempSelectedProductId;
  int tempQuantity = 1;
  String tempSelectedSize = 'std';
  String? tempCatKey;
  int? tempCatIndex;

  UserSession(this.chatId);

  int get cartSubtotal {
    return cart.fold(0, (sum, item) => sum + (item.appliedPrice * item.quantity));
  }

  int get serviceFee {
    return (cartSubtotal * 0.15).toInt();
  }

  void clearOrderData() {
    tempAddress = '';
    tempPhone = '';
    tempTime = '';
  }

  void resetQuantity() {
    tempSelectedProductId = null;
    tempQuantity = 1;
    tempSelectedSize = 'std';
  }
}