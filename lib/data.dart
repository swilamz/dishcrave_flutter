import 'package:flutter/material.dart';

const teal = Color(0xFF055052);
const cream = Color(0xFFFAF7ED);
const rust = Color(0xFFCC5933);
const olive = Color(0xFF5E6B4A);
const ink = Color(0xFF08242B);

class FoodCategory {
  const FoodCategory(this.name, this.icon);
  final String name;
  final IconData icon;
}

const foodCategories = <FoodCategory>[
  FoodCategory('All', Icons.restaurant),
  FoodCategory('Burgers', Icons.lunch_dining),
  FoodCategory('Pizza', Icons.local_pizza),
  FoodCategory('Sushi', Icons.set_meal),
  FoodCategory('Dessert', Icons.cake_outlined),
  FoodCategory('Coffee', Icons.coffee_outlined),
];

class Restaurant {
  const Restaurant(
    this.id,
    this.name,
    this.cuisine,
    this.category,
    this.rating,
    this.time,
    this.color,
  );
  final int id;
  final String name;
  final String cuisine;
  final String category;
  final double rating;
  final String time;
  final Color color;
}

const restaurants = <Restaurant>[
  Restaurant(0, 'Pasta Lab', 'Italian', 'Pizza', 4.8, '15–25 min', rust),
  Restaurant(
    1,
    'The Grill House',
    'Steak & Burgers',
    'Burgers',
    4.6,
    '20–30 min',
    olive,
  ),
  Restaurant(
    2,
    'Sushi Yuki',
    'Japanese',
    'Sushi',
    4.7,
    '15–20 min',
    Color(0xFFF2997A),
  ),
  Restaurant(
    3,
    'Golden Crumb',
    'Bakery & Desserts',
    'Dessert',
    4.8,
    '10–15 min',
    Color(0xFFF1AF56),
  ),
  Restaurant(
    4,
    'Daily Ritual',
    'Coffee & Breakfast',
    'Coffee',
    4.5,
    '5–10 min',
    teal,
  ),
];

class Dish {
  const Dish(
    this.id,
    this.name,
    this.description,
    this.price,
    this.category,
    this.color,
  );
  final int id;
  final String name;
  final String description;
  final double price;
  final String category;
  final Color color;
}

const dishes = <Dish>[
  Dish(
    0,
    'Truffle Alfredo',
    'Creamy parmesan sauce, fresh truffle, herbs',
    12.50,
    'Pasta',
    rust,
  ),
  Dish(
    1,
    'Spicy Arrabbiata',
    'Tomato sauce, chili, garlic, parmesan',
    11,
    'Pasta',
    olive,
  ),
  Dish(
    2,
    'Shrimp Scampi',
    'Garlic butter, lemon, parsley',
    14,
    'Pasta',
    Color(0xFFF2997A),
  ),
  Dish(
    3,
    'Burrata Pizza',
    'Fresh basil, burrata, slow-roasted tomato',
    16,
    'Pizza',
    rust,
  ),
  Dish(
    4,
    'Garden Greens',
    'Seasonal leaves, avocado, lemon dressing',
    9,
    'Salads',
    olive,
  ),
  Dish(
    5,
    'Classic Tiramisu',
    'Espresso-soaked layers, mascarpone, cocoa',
    7,
    'Desserts',
    rust,
  ),
];

class MenuMeal {
  const MenuMeal(this.id, this.restaurantId, this.name, this.price);
  final int id, restaurantId;
  final String name;
  final double price;
}

final restaurantMenu = <MenuMeal>[
  ...dishes.map((d) => MenuMeal(d.id, 0, d.name, d.price)),
  const MenuMeal(10, 1, 'House cheeseburger', 13.50),
  const MenuMeal(11, 1, 'Grilled steak plate', 24),
  const MenuMeal(20, 2, 'Salmon nigiri', 12),
  const MenuMeal(21, 2, 'Signature sushi platter', 22),
  const MenuMeal(30, 3, 'Berry cheesecake', 8),
  const MenuMeal(31, 3, 'Butter croissant', 4.50),
  const MenuMeal(40, 4, 'Flat white', 4),
  const MenuMeal(41, 4, 'Breakfast toast', 9),
];
List<MenuMeal> menuFor(int id) =>
    restaurantMenu.where((m) => m.restaurantId == id).toList();
