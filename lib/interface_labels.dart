import 'package:flutter/widgets.dart';

import 'l10n/app_localizations.dart';

/// Translates fixed interface categories; never pass captions or profile data.
String categoryLabel(BuildContext context, String value) {
  final l = AppLocalizations.of(context);
  return switch (value) {
    'All' => l.all,
    'Pasta' => l.pasta,
    'Pizza' => l.pizza,
    'Burgers' => l.burgers,
    'Sushi' => l.sushi,
    'Dessert' => l.dessert,
    'Coffee' => l.coffee,
    'Other' => l.other,
    _ => value,
  };
}

String discoveryLabel(BuildContext context, String value) {
  final l = AppLocalizations.of(context);
  return switch (value) {
    'For you' => l.forYou,
    'Following' => l.following,
    'Followers' => l.followers,
    'Likes' => l.activityLikes,
    'Comments' => l.activityComments,
    'Mentions' => l.activityMentions,
    'Trending' => l.ui104,
    'Places' => l.places,
    'Map' => l.ui103,
    'Creators' => l.ui105,
    'Posts' => l.posts,
    'Saved' => l.saved,
    _ => categoryLabel(context, value),
  };
}
