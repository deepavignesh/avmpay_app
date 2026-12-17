import 'package:flutter/material.dart';

import 'demo_catalog_names.dart';

class DemoGiftCard {
  const DemoGiftCard(this.id, this.brand, this.icon, this.amounts);

  final String id;
  final String brand;
  final IconData icon;
  final List<int> amounts;
}

const amazonDemo = DemoGiftCard(
  'amazon-in',
  'Amazon',
  Icons.shopping_bag_outlined,
  [500, 1000, 2000, 5000],
);

const _featuredDemoCards = [
  amazonDemo,
  DemoGiftCard('dominos', 'Domino’s', Icons.local_pizza_outlined, [
    100,
    250,
    500,
    1000,
  ]),
  DemoGiftCard('flipkart', 'Flipkart', Icons.shopping_cart_outlined, [
    250,
    500,
    1000,
    2000,
  ]),
  DemoGiftCard('swiggy', 'Swiggy', Icons.delivery_dining, [
    250,
    500,
    1000,
    2000,
  ]),
  DemoGiftCard('myntra', 'Myntra', Icons.checkroom_outlined, [
    250,
    500,
    1000,
    2000,
  ]),
  DemoGiftCard('phonepe', 'PhonePe', Icons.account_balance_wallet_outlined, [
    100,
    500,
    1000,
    2000,
  ]),
  DemoGiftCard('bookmyshow', 'BookMyShow', Icons.local_activity_outlined, [
    100,
    250,
    500,
    1000,
  ]),
  DemoGiftCard('pizzahut', 'Pizza Hut', Icons.local_pizza_outlined, [
    250,
    500,
    1000,
  ]),
  DemoGiftCard('kfc', 'KFC', Icons.fastfood_outlined, [250, 500, 1000]),
  DemoGiftCard('zomato', 'Zomato E-Gift Card', Icons.restaurant_outlined, [
    500,
    1000,
    2000,
  ]),
  DemoGiftCard('nykaa', 'Nykaa', Icons.brush_outlined, [250, 500, 1000, 2000]),
  DemoGiftCard('croma', 'Croma', Icons.devices_outlined, [
    500,
    1000,
    2000,
    5000,
  ]),
  DemoGiftCard('blinkit', 'Blinkit', Icons.shopping_basket_outlined, [
    250,
    500,
    1000,
    2000,
  ]),
];

String giftCardKey(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

List<int> _sampleAmounts(String name) {
  final price = RegExp(r'\bRs\s*(\d+)', caseSensitive: false).firstMatch(name);
  if (price != null) return [int.parse(price[1]!)];
  if (name.startsWith('Naturals Salon')) {
    final thousands = RegExp(r'(\d+)k$', caseSensitive: false).firstMatch(name);
    if (thousands != null) return [int.parse(thousands[1]!) * 1000];
  }
  return const [500, 1000, 2000, 5000];
}

List<DemoGiftCard> _buildDemoCatalogue() {
  final catalogue = [..._featuredDemoCards];
  final names = catalogue.map((card) => giftCardKey(card.brand)).toSet();
  for (final line in suppliedDemoNames.split('\n')) {
    final name = line.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = giftCardKey(name);
    if (key.isEmpty || !names.add(key)) continue;
    catalogue.add(
      DemoGiftCard(
        'catalog-$key',
        name,
        Icons.card_giftcard,
        _sampleAmounts(name),
      ),
    );
  }
  return List.unmodifiable(catalogue);
}

final demoGiftCards = _buildDemoCatalogue();
