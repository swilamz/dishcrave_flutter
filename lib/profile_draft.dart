import 'social_models.dart';

/// Profile draft for onboarding.
///
/// A signed-in account stores this draft in PostgreSQL through the Node API.
/// The same fields map to:
/// - `GET /v1/handles/{handle}` → `{ "available": bool, "suggestions": [String] }`
/// - `PUT /v1/me/profile` with the basic profile, provider, and auth email
/// - `PUT /v1/me/onboarding` with `kind` plus reviewer or business fields
/// - `POST /v1/me/onboarding/complete` once the welcome step is confirmed
///
/// Auth email changes need `POST /v1/me/email` with verification. That route
/// does not exist, so an email from password, Google, or Apple stays read-only.
class ProfileDraft {
  ProfileDraft();

  String displayName = '';
  String handle = '';
  String email = '';
  String bio = '';
  String avatar = '';
  String provider = 'email';
  String kind = '';
  int step = 0;
  List<String> cuisines = [];
  List<String> diets = [];
  String dietNote = '';
  int priceBand = 0;
  String ratingStyle = 'stars';
  List<String> matters = [];
  String personality = '';
  String city = '';
  String neighborhoods = '';
  String nextSpot = '';
  String website = '';
  String socialLink = '';
  String publicEmail = '';
  String businessName = '';
  String businessHandle = '';
  String businessBio = '';
  String businessType = '';
  String businessTypeDetail = '';
  String cuisineType = '';
  String signatureDish = '';
  List<String> dietaryOptions = [];
  List<String> vibes = [];
  String street = '';
  String area = '';
  String businessCity = '';
  Map<String, String> hours = {};
  List<String> services = [];
  String highlights = '';
  String ownerNote = '';
  String coverPhoto = '';
  List<String> photos = [];
  String logo = '';
  String reservationLink = '';
  String businessWebsite = '';
  String phone = '';
  String businessEmail = '';
  String eventsContact = '';
  String businessSocial = '';

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'handle': handle,
    'email': email,
    'bio': bio,
    'avatar': avatar,
    'provider': provider,
    'kind': kind,
    'step': step,
    'cuisines': cuisines,
    'diets': diets,
    'dietNote': dietNote,
    'priceBand': priceBand,
    'ratingStyle': ratingStyle,
    'matters': matters,
    'personality': personality,
    'city': city,
    'neighborhoods': neighborhoods,
    'nextSpot': nextSpot,
    'website': website,
    'socialLink': socialLink,
    'publicEmail': publicEmail,
    'businessName': businessName,
    'businessHandle': businessHandle,
    'businessBio': businessBio,
    'businessType': businessType,
    'businessTypeDetail': businessTypeDetail,
    'cuisineType': cuisineType,
    'signatureDish': signatureDish,
    'dietaryOptions': dietaryOptions,
    'vibes': vibes,
    'street': street,
    'area': area,
    'businessCity': businessCity,
    'hours': hours,
    'services': services,
    'highlights': highlights,
    'ownerNote': ownerNote,
    'coverPhoto': coverPhoto,
    'photos': photos,
    'logo': logo,
    'reservationLink': reservationLink,
    'businessWebsite': businessWebsite,
    'phone': phone,
    'businessEmail': businessEmail,
    'eventsContact': eventsContact,
    'businessSocial': businessSocial,
  };

  factory ProfileDraft.fromJson(Map<String, dynamic> json) {
    final draft = ProfileDraft();
    String text(String key) => json[key]?.toString() ?? '';
    draft
      ..displayName = text('displayName')
      ..handle = text('handle')
      ..email = text('email')
      ..bio = text('bio')
      ..avatar = text('avatar')
      ..provider = text('provider').isEmpty ? 'email' : text('provider')
      ..kind = text('kind')
      ..step = (json['step'] as num?)?.toInt().clamp(0, 7) ?? 0
      ..cuisines = _strings(json['cuisines'])
      ..diets = _strings(json['diets'])
      ..dietNote = text('dietNote')
      ..priceBand = (json['priceBand'] as num?)?.toInt().clamp(0, 4) ?? 0
      ..ratingStyle = text('ratingStyle').isEmpty
          ? 'stars'
          : text('ratingStyle')
      ..matters = _strings(json['matters'])
      ..personality = text('personality')
      ..city = text('city')
      ..neighborhoods = text('neighborhoods')
      ..nextSpot = text('nextSpot')
      ..website = text('website')
      ..socialLink = text('socialLink')
      ..publicEmail = text('publicEmail')
      ..businessName = text('businessName')
      ..businessHandle = text('businessHandle')
      ..businessBio = text('businessBio')
      ..businessType = text('businessType')
      ..businessTypeDetail = text('businessTypeDetail')
      ..cuisineType = text('cuisineType')
      ..signatureDish = text('signatureDish')
      ..dietaryOptions = _strings(json['dietaryOptions'])
      ..vibes = _strings(json['vibes'])
      ..street = text('street')
      ..area = text('area')
      ..businessCity = text('businessCity')
      ..hours = {
        for (final entry in ((json['hours'] as Map?) ?? {}).entries)
          entry.key.toString(): entry.value.toString(),
      }
      ..services = _strings(json['services'])
      ..highlights = text('highlights')
      ..ownerNote = text('ownerNote')
      ..coverPhoto = text('coverPhoto')
      ..photos = _strings(json['photos'])
      ..logo = text('logo')
      ..reservationLink = text('reservationLink')
      ..businessWebsite = text('businessWebsite')
      ..phone = text('phone')
      ..businessEmail = text('businessEmail')
      ..eventsContact = text('eventsContact')
      ..businessSocial = text('businessSocial');
    return draft;
  }
}

List<String> _strings(Object? value) =>
    (value as List?)?.map((item) => item.toString()).toList() ?? [];

final handlePattern = RegExp(r'^[a-zA-Z0-9_.]{3,24}$');

const reservedHandles = {'dishcrave', 'admin', 'support'};

bool isHandleTaken(String handle, {String? ignore}) {
  final value = handle.trim().toLowerCase();
  if (value.isEmpty) return false;
  if (ignore != null && ignore.trim().toLowerCase() == value) return false;
  if (reservedHandles.contains(value)) return true;
  return creators.any((creator) => creator.handle.toLowerCase() == value);
}

String? slugHandle(String name) {
  var slug = name.toLowerCase().trim();
  slug = slug.replaceAll(RegExp(r'[^a-z0-9]+'), '.');
  slug = slug.replaceAll(RegExp(r'\.+'), '.');
  slug = slug.replaceAll(RegExp(r'^\.|\.$'), '');
  if (slug.length > 24) {
    slug = slug.substring(0, 24).replaceAll(RegExp(r'\.$'), '');
  }
  if (!handlePattern.hasMatch(slug)) return null;
  return slug;
}

List<String> suggestHandles(
  String name, {
  bool Function(String handle)? taken,
}) {
  final base = slugHandle(name);
  if (base == null) return [];
  final first = base.split('.').first;
  final seeds = [base, base.replaceAll('.', ''), '$first.eats', '${first}1'];
  final suggestions = <String>[];
  for (final seed in seeds) {
    final handle = seed.length > 24 ? seed.substring(0, 24) : seed;
    if (!handlePattern.hasMatch(handle)) continue;
    if (taken?.call(handle) ?? isHandleTaken(handle)) continue;
    if (suggestions.contains(handle)) continue;
    suggestions.add(handle);
  }
  return suggestions;
}

void toggleChoice(List<String> values, String value, {String? exclusive}) {
  if (exclusive != null && value == exclusive) {
    values
      ..clear()
      ..add(value);
    return;
  }
  if (exclusive != null) values.remove(exclusive);
  values.contains(value) ? values.remove(value) : values.add(value);
}

const cuisineChoices = [
  'Italian',
  'Egyptian',
  'Asian',
  'Japanese',
  'Mexican',
  'American',
  'Seafood',
  'Street food',
  'Desserts',
  'Coffee',
  'Bakery',
  'Grill',
];

const dietChoices = [
  'Everything Goes!',
  'Vegetarian',
  'Vegan',
  'Halal',
  'Gluten-free',
  'Other',
];

const matterChoices = [
  'Taste & quality',
  'Value for money',
  'Presentation',
  'Atmosphere',
  'Service',
  'Hidden gems',
  'Portion size',
];

const personalityChoices = [
  ('Brutally honest 🎯', 'You say what the plate deserves.'),
  ('Positive vibes ✨', 'You look for what is worth craving.'),
  ('Detailed storyteller 📖', 'You write the meal as a scene.'),
  ('Quick & simple ⚡', 'A few true lines, then the next bite.'),
];

const priceBands = [
  (1, 'E£', 'Budget bites'),
  (2, 'E£E£', 'Casual dining'),
  (3, 'E£E£E£', 'Treat yourself'),
  (4, 'E£E£E£E£', 'Fine dining'),
];

const businessTypes = [
  'Restaurant',
  'Café',
  'Bakery',
  'Food truck',
  'Street stall',
  'Other',
];

const vibeChoices = [
  'Cozy & chill',
  'Date night',
  'Family-friendly',
  'Trendy & social',
  'Outdoor dining',
  'Quick bites',
];

const serviceChoices = ['Dine-in', 'Takeout', 'Delivery', 'Reservations'];

const weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const placeSuggestions = [
  'Cairo',
  'Zamalek',
  'Maadi',
  'New Cairo',
  'Heliopolis',
  'Downtown Cairo',
  'Giza',
  'Alexandria',
  'Sheikh Zayed',
  '6th of October',
];
