import 'data.dart';

class Creator {
  const Creator(this.id, this.name, this.handle, this.bio, this.photo);
  final String id, name, handle, bio, photo;
}

const creators = [
  Creator(
    'maya',
    'Maya Hassan',
    'maya.tastes',
    'Finding the little places with big flavors.',
    'pasta',
  ),
  Creator(
    'omar',
    'Omar Farid',
    'omar.eats',
    'One city. A thousand flavors. Always curious.',
    'burger',
  ),
  Creator(
    'lina',
    'Lina Nour',
    'crumbs.by.lina',
    'Coffee, pastry, and the slow mornings in between.',
    'dessert',
  ),
  Creator(
    'yuki',
    'Yuki Tanaka',
    'yuki.table',
    'Stories from the table. A love letter to Japanese food.',
    'sushi',
  ),
];

const maxPostMedia = 6;

class PostMedia {
  const PostMedia(
    this.path, {
    this.video = false,
    this.width,
    this.height,
    this.durationMs,
  });
  final String path;
  final bool video;
  final int? width, height, durationMs;

  double? get displayRatio {
    final w = width, h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return null;
    return w / h;
  }

  // Keep the legacy frame for unmeasured posts, even after decoding.
  double get frameRatio => displayRatio?.clamp(0.8, 1.91) ?? 1.03;
  Map<String, dynamic> toJson() => {
    'path': path,
    'video': video,
    if (video && (durationMs ?? 0) > 0) 'durationMs': durationMs,
    if (displayRatio != null) ...{'width': width, 'height': height},
  };
  factory PostMedia.fromJson(Map<String, dynamic> json) => PostMedia(
    json['path'] as String,
    video: json['video'] == true,
    durationMs: json['durationMs'] is int ? json['durationMs'] : null,
    width: json['width'] is int ? json['width'] : null,
    height: json['height'] is int ? json['height'] : null,
  );
}

class FoodPost {
  FoodPost({
    required this.id,
    required this.author,
    String? media,
    bool video = false,
    List<PostMedia>? attachments,
    required this.caption,
    required this.category,
    this.restaurantId,
    this.authorRestaurantId,
    this.businessRestaurantId,
    this.businessMenuItemId,
    this.location = '',
    this.createdAt,
    this.revision = 0,
    this.demo = false,
    this.authorName = '',
    this.authorHandle = '',
    this.likes = 0,
    this.local = false,
  }) : attachments = List.unmodifiable(
         attachments ?? [if (media != null) PostMedia(media, video: video)],
       ) {
    if (this.attachments.isEmpty ||
        this.attachments.length > maxPostMedia ||
        this.attachments.any((item) => item.path.isEmpty)) {
      throw ArgumentError('A post must contain 1–6 photos or videos.');
    }
  }
  final String id,
      author,
      caption,
      category,
      location,
      authorName,
      authorHandle;
  final DateTime? createdAt;
  final int revision;
  final bool demo;
  final List<PostMedia> attachments;
  // Cover getters preserve compatibility with existing grids and legacy posts.
  String get media => attachments.first.path;
  bool get video => attachments.first.video;
  final int? restaurantId;
  final String? authorRestaurantId, businessRestaurantId, businessMenuItemId;
  final bool local;
  final int likes;
  Map<String, dynamic> toJson() => {
    'id': id,
    'revision': revision,
    'createdAt': createdAt?.toUtc().toIso8601String(),
    'demo': demo,
    'author': author,
    'authorName': authorName,
    'authorHandle': authorHandle,
    'media': media,
    'video': video,
    'attachments': attachments.map((item) => item.toJson()).toList(),
    'caption': caption,
    'category': category,
    'restaurantId': restaurantId,
    if (authorRestaurantId != null) 'authorRestaurantId': authorRestaurantId,
    'businessRestaurantId': businessRestaurantId,
    'businessMenuItemId': businessMenuItemId,
    'location': location,
    'likes': likes,
    'local': local,
  };
  factory FoodPost.fromJson(Map<String, dynamic> j) => FoodPost(
    id: j['id'],
    revision: j['revision'] ?? 0,
    createdAt: DateTime.tryParse(j['createdAt'] ?? ''),
    demo: j['demo'] == true,
    author: j['author'],
    authorName: j['authorName'] ?? '',
    authorHandle: j['authorHandle'] ?? '',
    media: j['media'],
    video: j['video'] ?? false,
    attachments: (j['attachments'] as List?)
        ?.map((item) => PostMedia.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    caption: j['caption'],
    category: j['category'],
    restaurantId: j['restaurantId'],
    authorRestaurantId: j['authorRestaurantId'] as String?,
    businessRestaurantId: j['businessRestaurantId'],
    businessMenuItemId: j['businessMenuItemId'],
    location: j['location'] ?? '',
    likes: j['likes'] ?? 0,
    local: j['local'] ?? true,
  );
}

final seedPosts = [
  FoodPost(
    id: 'pasta',
    author: 'maya',
    media: 'assets/food/pasta.jpg',
    caption: 'Some meals deserve a moment. Fresh pasta, a little parmesan, and absolutely nowhere to rush. #Pastalovers #SlowLunch',
    category: 'Pasta',
    restaurantId: 0,
    location: 'Downtown',
    likes: 248,
  ),
  FoodPost(
    id: 'sushi',
    author: 'yuki',
    media: 'assets/food/sushi.jpg',
    caption: 'The kind of detail you can taste. Saving this little corner for the next catch-up. #Sushi #HiddenGems',
    category: 'Sushi',
    restaurantId: 2,
    likes: 183,
  ),
  FoodPost(
    id: 'dessert',
    author: 'lina',
    media: 'assets/food/dessert.jpg',
    caption: 'A very good reason to leave room for dessert. #SweetTooth #WeekendFinds',
    category: 'Dessert',
    restaurantId: 3,
    likes: 326,
  ),
  FoodPost(
    id: 'burger',
    author: 'omar',
    media: 'assets/food/burger.jpg',
    caption: 'Crisp edges. Soft bun. The search for the perfect burger continues. #Burgers #ComfortFood',
    category: 'Burgers',
    restaurantId: 1,
    likes: 219,
  ),
  FoodPost(
    id: 'coffee',
    author: 'lina',
    media: 'assets/food/coffee.jpg',
    caption: 'My favorite ritual is the one with no plans after it. #Coffee #SlowMornings',
    category: 'Coffee',
    restaurantId: 4,
    likes: 167,
  ),
  FoodPost(
    id: 'pizza',
    author: 'maya',
    media: 'assets/food/pizza.jpg',
    caption: 'For the table. And maybe one more slice for me. #Pizza #FoodWithFriends',
    category: 'Pizza',
    restaurantId: 0,
    likes: 294,
  ),
];
String restaurantPhoto(int id) {
  const list = [
    'restaurant_pasta_lab',
    'restaurant_grill_house',
    'restaurant_sushi_yuki',
    'restaurant_golden_crumb',
    'restaurant_daily_ritual',
  ];
  return 'assets/food/${list[id.clamp(0, list.length - 1)]}.jpg';
}

// Retain old IDs for backup compatibility, without displaying fictional tags.
Restaurant? placeFor(FoodPost post) => null;

final criticDemo = FoodPost(
  id: 'demo-critic-nadia',
  author: 'demo-nadia',
  authorName: 'Nadia Mansour',
  authorHandle: 'nadia.at.the.table',
  demo: true,
  createdAt: DateTime.now().subtract(const Duration(hours: 3)),
  attachments: const [
    PostMedia('assets/food/pasta.jpg'),
    PostMedia('assets/food/pizza.jpg'),
    PostMedia('assets/food/dessert.jpg'),
  ],
  caption: 'The pasta had just enough bite, the pizza came with beautifully blistered edges, and we still found room for dessert. I would come back for the pasta alone. What would you order first?',
  category: 'Pasta',
  restaurantId: 0,
);
