// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String activityPostLike(String name) {
    return '$name liked your post';
  }

  @override
  String activityPostComment(String name) {
    return '$name commented on your post';
  }

  @override
  String activityPostReply(String name) {
    return '$name replied to your comment';
  }

  @override
  String postPhotoPosition(int index, int count) {
    return 'Photo $index of $count';
  }

  @override
  String postVideoPosition(int index, int count) {
    return 'Video $index of $count';
  }

  @override
  String get loadingContent => 'Loading';

  @override
  String get profileNamePreview => 'Your name';

  @override
  String get profileHandlePreview => '@username';

  @override
  String get profileNoSharedEmail => 'No email shared';

  @override
  String profileEmailMissing(String provider) {
    return '$provider didn\'t share an email. You can add a public contact later.';
  }

  @override
  String profileEmailConnected(String provider) {
    return 'Connected to your $provider account 🔒';
  }

  @override
  String get profileEmailLocked =>
      'This email signs you in. Changing it needs verification, which isn\'t available yet.';

  @override
  String get profileOptionalEmail =>
      'Optional, and never shown as your public contact.';

  @override
  String get findMyTable => 'Find my table';

  @override
  String get recommendationsForYou => 'Places for your tastes';

  @override
  String get recommendationsDiscover => 'Places to discover';

  @override
  String get recommendationsTaste => 'Matches cuisines or food you chose';

  @override
  String get recommendationsFollowed => 'You follow this restaurant';

  @override
  String get recommendationsSaved => 'You saved this restaurant';

  @override
  String get recommendationsLocal => 'In an area you selected';

  @override
  String get recommendationsSimilar =>
      'Similar cuisine to places you saved or followed';

  @override
  String get recommendationsChecked => 'Location or menu information checked';

  @override
  String get popularCommunityStories => 'Popular community stories';

  @override
  String get collectionsTitle => 'Collections';

  @override
  String get collectionsAllSaved => 'All saved places';

  @override
  String get collectionsCreate => 'New collection';

  @override
  String get collectionsName => 'Collection name';

  @override
  String get collectionsEmpty => 'Create your first collection';

  @override
  String get collectionsEmptyBody =>
      'Keep places together for whatever you’re planning.';

  @override
  String get collectionsNoSaved => 'No saved places yet';

  @override
  String get collectionsNoSavedBody =>
      'Save a restaurant to find it here later.';

  @override
  String get collectionsNoPlaces => 'This collection is empty';

  @override
  String get collectionsNoPlacesBody => 'Add a restaurant to start your list.';

  @override
  String get collectionsAddPlace => 'Add restaurant';

  @override
  String get collectionsRemovePlace => 'Remove from collection';

  @override
  String get collectionsRename => 'Rename collection';

  @override
  String get collectionsDelete => 'Delete collection';

  @override
  String get collectionsDeleteBody =>
      'This removes the collection. The restaurants you bookmarked stay in All saved places.';

  @override
  String get collectionsError => 'Couldn’t update your collections';

  @override
  String get collectionsRetryBody => 'Check your connection and try again.';

  @override
  String get collectionsAccountChanged =>
      'The signed-in account changed. Reopen Collections to continue.';

  @override
  String get collectionsChanged =>
      'This collection changed on another device. Review it and try again.';

  @override
  String get collectionsFull => 'This collection already has 100 restaurants.';

  @override
  String collectionsPlaceCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString places',
      one: '1 place',
      zero: 'No places',
    );
    return '$_temp0';
  }

  @override
  String get reviewOverall => 'Overall rating';

  @override
  String get reviewYes => 'Yes';

  @override
  String get reviewNo => 'No';

  @override
  String get reviewTaste => 'Taste';

  @override
  String get reviewValue => 'Value for money';

  @override
  String get reviewService => 'Service';

  @override
  String get reviewAtmosphere => 'Atmosphere';

  @override
  String get reviewPortion => 'Portion size';

  @override
  String get reviewOptionalDetails => 'Add details (optional)';

  @override
  String get reviewNoScore => 'Leave unrated';

  @override
  String get reviewWouldRecommend => 'Would you recommend this restaurant?';

  @override
  String get reviewRecommends => 'Recommends this restaurant';

  @override
  String get reviewWouldNotRecommend => 'Would not recommend';

  @override
  String get reviewFromBusiness => 'Review by a business account';

  @override
  String get reviewSummaryRetry => 'Retry the rating summary';

  @override
  String get editRestaurantReview => 'Edit your review';

  @override
  String get restaurantUnrated => 'Not yet rated';

  @override
  String restaurantRatingCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString customer ratings',
      one: '1 customer rating',
    );
    return '$_temp0';
  }

  @override
  String restaurantRatingBucket(int stars, int count) {
    final intl.NumberFormat starsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String starsString = starsNumberFormat.format(stars);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ratings',
      one: '1 rating',
    );
    return '$starsString out of 5, $_temp0';
  }

  @override
  String get reviewSummaryUnavailable =>
      'Customer rating summary is unavailable.';

  @override
  String get itemNoCustomerReviews => 'No customer reviews yet.';

  @override
  String get restaurantOwnStories => 'From the restaurant';

  @override
  String reviewAspectScore(String aspect, int score) {
    final intl.NumberFormat scoreNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String scoreString = scoreNumberFormat.format(score);

    return '$aspect $scoreString/5';
  }

  @override
  String restaurantReviewAverage(String score, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString customer reviews',
      one: '1 customer review',
    );
    return 'Customer rating: $score from $_temp0';
  }

  @override
  String get guestBrowse => 'Browse restaurants as a guest';

  @override
  String get guestSearchHint => 'Restaurant, neighborhood, or dish';

  @override
  String get guestSaveSignIn => 'Sign in to save this restaurant.';

  @override
  String get guestReviewSignIn => 'Sign in to write a review.';

  @override
  String get guestSaveResume => 'Save this restaurant?';

  @override
  String guestRating(int rating) {
    final intl.NumberFormat ratingNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String ratingString = ratingNumberFormat.format(rating);

    return '$ratingString out of 5 stars';
  }

  @override
  String get discoveryClearFilters => 'Clear filters';

  @override
  String get discoveryFilters => 'Filters';

  @override
  String get discoveryFilterAny => 'Any';

  @override
  String get discoveryCuisine => 'Cuisine';

  @override
  String get discoveryCity => 'City';

  @override
  String get discoveryNeighborhood => 'Neighborhood';

  @override
  String get discoveryAvailability => 'Restaurant availability';

  @override
  String get discoveryOperating => 'Operating';

  @override
  String get discoveryTemporarilyClosed => 'Temporarily closed';

  @override
  String get discoveryPermanentlyClosed => 'Permanently closed';

  @override
  String get discoveryDining => 'Dining options';

  @override
  String get discoveryDineIn => 'Dine-in';

  @override
  String get discoveryTakeaway => 'Takeaway';

  @override
  String get discoveryDietary => 'Dietary options';

  @override
  String get discoveryVegan => 'Vegan';

  @override
  String get discoveryVegetarian => 'Vegetarian';

  @override
  String get discoveryHalal => 'Halal';

  @override
  String get discoveryGlutenFree => 'Gluten-free';

  @override
  String get discoveryMenuBudget => 'Lowest published menu-item price (EGP)';

  @override
  String discoveryBudgetLimit(String amount) {
    return 'Up to $amount';
  }

  @override
  String get discoveryBudgetExplanation =>
      'Uses the lowest published EGP menu-item price, not an average meal cost.';

  @override
  String get discoveryOpenNow => 'Open now';

  @override
  String get discoveryHoursEvidence =>
      'Only listings with reviewed local opening schedules can match.';

  @override
  String get discoveryApplyFilters => 'Apply filters';

  @override
  String get discoveryFiltersEmpty => 'No restaurants match these filters.';

  @override
  String get listingOpenNow => 'Open now';

  @override
  String get listingClosedNow => 'Closed now';

  @override
  String get dirCompleteMenu => 'Menu marked complete by the restaurant';

  @override
  String get telemetrySettings => 'Analytics & diagnostics';

  @override
  String get telemetryExplanation =>
      'Both options are off by default. Your choices apply to this device and can be changed any time.';

  @override
  String get telemetryUsage => 'Share usage analytics';

  @override
  String get telemetryUsageDetail =>
      'Share which features you use, such as opening menus or saving restaurants. Reports use an app installation identifier.';

  @override
  String get telemetryDiagnostics => 'Share crash diagnostics';

  @override
  String get telemetryDiagnosticsDetail =>
      'Share technical reports to help us reproduce crashes and app errors.';

  @override
  String get telemetryError =>
      'Couldn’t update this preference. Please try again.';

  @override
  String get correctionTitle => 'Suggest a correction';

  @override
  String get correctionAddress => 'Incorrect address';

  @override
  String get correctionPin => 'Wrong map location';

  @override
  String get correctionClosed => 'Restaurant permanently closed';

  @override
  String get correctionHours => 'Incorrect opening hours';

  @override
  String get correctionMenu => 'Outdated menu';

  @override
  String get correctionPrice => 'Incorrect price';

  @override
  String get correctionDuplicate => 'Duplicate listing';

  @override
  String get correctionBranch => 'Wrong branch information';

  @override
  String get correctionContact => 'Incorrect contact details';

  @override
  String get correctionPrivacy =>
      'Tell us what needs updating and include a public source if you have one. The Dishcrave team will review your suggestion.';

  @override
  String get correctionExplanation => 'What should change?';

  @override
  String get correctionSelect => 'What is incorrect?';

  @override
  String get correctionSend => 'Send suggestion';

  @override
  String get correctionReceived =>
      'Thanks. Your suggestion was sent for review.';

  @override
  String get correctionSignIn => 'Sign in to suggest a correction.';

  @override
  String get correctionApprove => 'Approve suggestion';

  @override
  String get correctionApplyVerified => 'Apply verified change';

  @override
  String get correctionVerifiedApplied => 'Verified change applied';

  @override
  String get correctionEditChange => 'Edit verified change';

  @override
  String get correctionCurrentListing => 'Current branch details';

  @override
  String get correctionLatitude => 'Latitude';

  @override
  String get correctionLongitude => 'Longitude';

  @override
  String get correctionUpdatedHours => 'Updated opening hours';

  @override
  String get correctionOperatingStatus => 'Operating status';

  @override
  String get correctionOperating => 'Operating';

  @override
  String get correctionTemporarilyClosed => 'Temporarily closed';

  @override
  String get correctionPermanentlyClosed => 'Permanently closed';

  @override
  String get correctionEvidenceUrl => 'Public evidence link';

  @override
  String get correctionSourceType => 'Source type';

  @override
  String get correctionSourceOfficial => 'Official branch locator';

  @override
  String get correctionSourceOwner => 'Business owner information';

  @override
  String get correctionSourceMap => 'Licensed map source';

  @override
  String get correctionSourceField => 'On-site verification';

  @override
  String get correctionConfidence => 'Evidence confidence';

  @override
  String get correctionConfidenceHigh => 'High';

  @override
  String get correctionConfidenceMedium => 'Medium';

  @override
  String get correctionDateChecked => 'Date checked';

  @override
  String get correctionAttestation =>
      'I checked the source for this exact branch.';

  @override
  String get correctionRequired => 'Complete this field.';

  @override
  String get correctionReasonRequired => 'Enter a reason for the decision.';

  @override
  String get correctionInvalidCoordinates =>
      'Enter valid coordinates for the branch.';

  @override
  String get correctionInvalidUrl => 'Enter a public HTTPS link.';

  @override
  String get correctionEvidenceInvalid =>
      'Check that the evidence and values match this branch.';

  @override
  String get correctionReject => 'Reject suggestion';

  @override
  String get home => 'Home';

  @override
  String get explore => 'Explore';

  @override
  String get create => 'Create';

  @override
  String get activity => 'Activity';

  @override
  String get profile => 'Profile';

  @override
  String get forYou => 'For you';

  @override
  String get following => 'Following';

  @override
  String get follow => 'Follow';

  @override
  String get settings => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get appearance => 'Appearance';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get system => 'System default';

  @override
  String get settingsAdminTools => 'Administration';

  @override
  String get preferences => 'Preferences';

  @override
  String get account => 'Account';

  @override
  String get notifications => 'Notifications';

  @override
  String get permissions => 'Permissions';

  @override
  String get privacy => 'Privacy';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get editPost => 'Edit post';

  @override
  String get deletePost => 'Delete post';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get commentOptions => 'Comment options';

  @override
  String get editComment => 'Edit comment';

  @override
  String get deleteComment => 'Delete comment';

  @override
  String get deleteCommentTitle => 'Delete this comment?';

  @override
  String get deleteCommentWarning => 'This cannot be undone.';

  @override
  String get commentWait =>
      'The ten-minute editing period has ended. You can still delete your comment.';

  @override
  String get commentChangeFailed =>
      'Couldn’t update this comment. Please try again.';

  @override
  String get commentEdited => 'Edited';

  @override
  String get saveChanges => 'Save changes';

  @override
  String get saving => 'Saving…';

  @override
  String get profileReadFailed =>
      'We couldn’t load your profile. Check your connection and try again.';

  @override
  String get retry => 'Retry';

  @override
  String get caption => 'Caption';

  @override
  String get location => 'Location';

  @override
  String get posts => 'Posts';

  @override
  String get saved => 'Saved';

  @override
  String get places => 'Places';

  @override
  String get comments => 'Around the table';

  @override
  String get reply => 'Reply';

  @override
  String get addComment => 'Add a comment…';

  @override
  String get writeReply => 'Write a reply…';

  @override
  String get conversation => 'Join the conversation';

  @override
  String get viewComments => 'View comments & replies';

  @override
  String get startConversation => 'Start the conversation';

  @override
  String get sendComment => 'Send comment';

  @override
  String get likeComment => 'Like comment';

  @override
  String get unlikeComment => 'Unlike comment';

  @override
  String get likePost => 'Like post';

  @override
  String get unlikePost => 'Unlike post';

  @override
  String get sharePost => 'Share post';

  @override
  String get savePost => 'Save post';

  @override
  String get unsavePost => 'Unsave post';

  @override
  String get postOptions => 'Post options';

  @override
  String get yourStory => 'Your food story';

  @override
  String get skip => 'Skip';

  @override
  String get continueButton => 'Continue';

  @override
  String get login => 'Log in';

  @override
  String get logout => 'Sign out';

  @override
  String get createAccount => 'Create account';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get name => 'Name';

  @override
  String get username => 'Username';

  @override
  String get bio => 'Bio';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get google => 'Continue with Google';

  @override
  String get apple => 'Continue with Apple';

  @override
  String get guest => 'Continue as guest';

  @override
  String get forgot => 'Forgot password?';

  @override
  String get chooseMedia => 'Choose media';

  @override
  String get addMore => 'Add more';

  @override
  String get previewPost => 'Preview post';

  @override
  String get publishStory => 'Publish story';

  @override
  String get foodCategory => 'Food category';

  @override
  String get hashtags => 'Hashtags';

  @override
  String get all => 'All';

  @override
  String get pasta => 'Pasta';

  @override
  String get pizza => 'Pizza';

  @override
  String get burgers => 'Burgers';

  @override
  String get sushi => 'Sushi';

  @override
  String get dessert => 'Dessert';

  @override
  String get coffee => 'Coffee';

  @override
  String get other => 'Other';

  @override
  String get deleteTitle => 'Delete this post?';

  @override
  String get deleteWarning =>
      'Your post, comments and media will be removed. This cannot be undone.';

  @override
  String get editWindow => 'Available for 10 minutes after publishing';

  @override
  String get deleted => 'Post deleted.';

  @override
  String get noRecent => 'No recent posts';

  @override
  String get newStories => 'New food stories will appear here.';

  @override
  String get profileUnavailable => 'This profile is unavailable.';

  @override
  String get justNow => 'Just now';

  @override
  String get yesterday => 'Yesterday';

  @override
  String minutesAgo(int count) {
    return '$count minutes ago';
  }

  @override
  String hoursAgo(int count) {
    return '$count hours ago';
  }

  @override
  String daysAgo(int count) {
    return '$count days ago';
  }

  @override
  String get ui0 => 'Add';

  @override
  String get ui1 => 'Add item';

  @override
  String get ui2 => 'Add item manually';

  @override
  String get ui3 => 'Add photos';

  @override
  String get ui4 => 'Amount paid (EGP, optional)';

  @override
  String get ui5 => 'Analyzing your menu…';

  @override
  String get ui6 => 'At the table';

  @override
  String get ui7 => 'Business phone';

  @override
  String get ui8 => 'Business username';

  @override
  String get ui9 => 'Camera, photos, and notifications.';

  @override
  String get ui10 => 'Cancel reply';

  @override
  String get ui11 => 'Category';

  @override
  String get ui12 => 'Catering or events contact';

  @override
  String get ui13 => 'Choose a place and recommend a meal';

  @override
  String get ui14 => 'Choose from gallery';

  @override
  String get ui15 => 'Clear search';

  @override
  String get ui16 => 'Clear the search or choose another category.';

  @override
  String get ui17 => 'Close this sheet and try again.';

  @override
  String get ui18 => 'Comment on post';

  @override
  String get ui19 => 'Comments unavailable';

  @override
  String get ui20 => 'Continue with phone';

  @override
  String get ui21 => 'Could not load comments';

  @override
  String get ui22 => 'Country code';

  @override
  String get ui23 => 'Create an account';

  @override
  String get ui24 => 'Create food post';

  @override
  String get ui25 => 'Discover creators';

  @override
  String get ui26 => 'Discover food';

  @override
  String get ui27 => 'Display name';

  @override
  String get ui28 => 'Done';

  @override
  String get ui29 => 'Edit item';

  @override
  String get ui30 => 'Follow a few creators to see their food stories here.';

  @override
  String get ui31 => 'Followers, likes, and comments. Optional.';

  @override
  String get ui32 => 'Food story';

  @override
  String get ui33 => 'Food, people, places…';

  @override
  String get ui34 => 'Good food.\nBetter together.';

  @override
  String get ui35 => 'Highlights or awards';

  @override
  String get ui36 => 'Instagram or other social link';

  @override
  String get ui37 => 'Keep the good places close';

  @override
  String get ui38 => 'Let\'s Set Things Up! 🚀';

  @override
  String get ui39 => 'Location (optional)';

  @override
  String get ui40 => 'Make this feed your own';

  @override
  String get ui41 => 'Mark all read';

  @override
  String get ui42 => 'Maybe Later';

  @override
  String get ui43 =>
      'Media unavailable. Check your internet connection and try again.';

  @override
  String get ui44 => 'Menu updated!';

  @override
  String get ui45 => 'Neighborhood or city';

  @override
  String get ui46 => 'No creators found';

  @override
  String get ui47 => 'No nearby matches';

  @override
  String get ui48 => 'No places found';

  @override
  String get ui49 => 'Nothing here yet';

  @override
  String get ui50 => 'Official business name';

  @override
  String get ui51 => 'Official website';

  @override
  String get ui52 => 'On this phone';

  @override
  String get playFeedVideo => 'Play video';

  @override
  String get videoReplay => 'Replay video';

  @override
  String get videoMute => 'Mute video';

  @override
  String get videoUnmute => 'Unmute video';

  @override
  String get videoExit => 'Exit full screen';

  @override
  String get videoSeek => 'Seek video';

  @override
  String get videoBuffering => 'Buffering video';

  @override
  String get videoRemaining => 'Time remaining';

  @override
  String get videoDuration => 'Video duration';

  @override
  String get pauseFeedVideo => 'Pause video';

  @override
  String get ui53 => 'Open video';

  @override
  String get ui54 => 'Other preference';

  @override
  String get ui55 => 'Owner\'s note';

  @override
  String get ui56 => 'Phone number';

  @override
  String get ui57 => 'Price (EGP)';

  @override
  String get ui58 => 'Profile settings';

  @override
  String get ui59 => 'Public business email';

  @override
  String get ui60 => 'Public contact email';

  @override
  String get ui61 => 'Resend code';

  @override
  String get ui62 => 'Reservation or ordering link';

  @override
  String get ui63 => 'Save';

  @override
  String get ui64 => 'Save a restaurant while you explore.';

  @override
  String get ui65 => 'Save recommendation';

  @override
  String get ui66 => 'Scan again';

  @override
  String get ui67 => 'Scan menu';

  @override
  String get ui68 => 'Scan your menu';

  @override
  String get ui69 => 'Send verification code';

  @override
  String get ui70 => 'Share up to six photos and videos';

  @override
  String get ui71 => 'Share your experience';

  @override
  String get ui72 => 'Short bio';

  @override
  String get ui73 => 'Sign in to join the conversation.';

  @override
  String get ui74 => 'Sign out of Dishcrave?';

  @override
  String get ui75 => 'Signature dish';

  @override
  String get ui76 => 'Social link';

  @override
  String get ui77 => 'Stay';

  @override
  String get ui78 => 'Street address';

  @override
  String get ui79 => 'Tag a restaurant (optional)';

  @override
  String get ui80 => 'Tagline';

  @override
  String get ui81 => 'Take a photo';

  @override
  String get ui82 => 'Tap Create to share your first food photo or video.';

  @override
  String get ui83 => 'Tap to review this meal';

  @override
  String get ui84 => 'Tell us what made it memorable…';

  @override
  String get ui85 => 'Tell us your other preference';

  @override
  String get ui86 => 'Try a different cuisine or clear your search.';

  @override
  String get ui87 => 'Try another name or username.';

  @override
  String get ui88 =>
      'Try another search, or share a food discovery of your own.';

  @override
  String get ui89 => 'Verify';

  @override
  String get ui90 => 'Website or food blog';

  @override
  String get ui91 => 'What do you love?';

  @override
  String get ui92 => 'What kind of place is it?';

  @override
  String get ui93 => 'What would you recommend?';

  @override
  String get ui94 => 'What’s on your table?';

  @override
  String get ui95 => 'Which meal?';

  @override
  String get ui96 => 'Write restaurant review';

  @override
  String get ui97 =>
      'You can sign back in with the same account. Stories saved only on this phone stay here.';

  @override
  String get ui98 => 'Your recommendation matters';

  @override
  String get ui99 => 'Your story';

  @override
  String get ui100 => 'Your table, your stories';

  @override
  String get ui101 => 'A little quiet, for now';

  @override
  String get ui102 => 'AI Menu Scanner';

  @override
  String get ui103 => 'Map';

  @override
  String get ui104 => 'Trending';

  @override
  String get ui105 => 'Creators';

  @override
  String get onboardDiscoverTitle => 'A world worth\ntasting.';

  @override
  String get onboardShareTitle => 'Every plate\nhas a story.';

  @override
  String get onboardConnectTitle => 'Find your\nkind of people.';

  @override
  String get onboardExploreTitle => 'Follow your\ncravings.';

  @override
  String get onboardDiscoverBody =>
      'Discover extraordinary food, little neighborhood gems, and the stories behind every plate.';

  @override
  String get onboardShareBody =>
      'Capture the first bite. Share your photos, videos, and the places you can’t stop talking about.';

  @override
  String get onboardConnectBody =>
      'Follow curious eaters and passionate creators. There’s always room for one more at this table.';

  @override
  String get onboardExploreBody =>
      'Save the dishes you love. Explore new cuisines. Let a little curiosity lead you somewhere delicious.';

  @override
  String get storyHeading => 'A story worth sharing.';

  @override
  String get storyBody =>
      'The first bite. The perfect light. Your point of view.';

  @override
  String get storyBusinessHeading => 'Create a restaurant story';

  @override
  String get storyBusinessCaption =>
      'Showcase a dish, share an offer, or announce what’s new.';

  @override
  String get storyTagProduct => 'Tag a menu item (optional)';

  @override
  String get storyLocationMissing =>
      'This restaurant hasn’t added a public location yet.';

  @override
  String get storyChooseBusiness => 'Choose a restaurant you manage';

  @override
  String get storyDraftIdentityMismatch =>
      'This saved draft belongs to a different publishing identity and has been kept.';

  @override
  String get storyLegacyTagRemoval =>
      'Saving this edit removes the previous restaurant tag from this story.';

  @override
  String get addStory => 'Add Story';

  @override
  String storyPostingAs(String restaurant) {
    return 'Posting as $restaurant';
  }

  @override
  String get storyBusinessLoading =>
      'Checking restaurant access. Try Create again in a moment.';

  @override
  String get storyBusinessUnavailable =>
      'Select a verified restaurant you manage to publish a business story.';

  @override
  String get storyReviewPersonalOnly =>
      'Switch to your personal profile to write a review.';

  @override
  String get storyRecoverOlderDraft => 'Recover an older draft';

  @override
  String get storyRecoverOlderDraftBody =>
      'This draft was saved without a publishing identity. Recover it into the composer you have open now?';

  @override
  String get storyRecoverDraft => 'Recover draft';

  @override
  String get storyDraftSaveError =>
      'Your draft could not be saved on this device. Try again.';

  @override
  String get storyPublishError =>
      'Could not publish this story. Your draft is still here.';

  @override
  String get storyPublished => 'Your story is published.';

  @override
  String get storySavedLocally => 'Your story is saved on this device.';

  @override
  String get sixMedia => 'Up to 6 photos and videos, in any mix';

  @override
  String get reorder => 'Drag to arrange your story';

  @override
  String get previewHeading => 'One last look';

  @override
  String get preparing => 'Preparing your story…';

  @override
  String get foodStory => 'Food story';

  @override
  String get noRestaurant => 'No restaurant';

  @override
  String get limitReached => 'Limit reached';

  @override
  String get accountInfo =>
      'Your name, role, and tastes are saved with your Dishcrave account when you are signed in.';

  @override
  String get privacyInfo =>
      'Your profile is private. Published posts and comments are shared with signed-in community members.';

  @override
  String get discoverBadge => 'Discover something delicious';

  @override
  String get shareBadge => 'Share a little joy';

  @override
  String get connectBadge => 'Good food brings us together';

  @override
  String get exploreBadge => 'Your next favorite awaits';

  @override
  String get deleteFailure => 'Could not delete this post. Please retry.';

  @override
  String get profileFailure => 'Could not save. Your changes are still here.';

  @override
  String get editExpired =>
      'The ten-minute editing period has ended. Your text has been preserved.';

  @override
  String get editConflict =>
      'This post changed on another device. Copy your changes, then reopen the latest version.';

  @override
  String get uploadInterrupted =>
      'Upload interrupted. Your draft is saved. Check your connection and retry.';

  @override
  String get mediaNetwork =>
      'Cannot reach the media service. Check your internet connection and try again.';

  @override
  String get sendFailure =>
      'Could not send. Your text is still here; try again.';

  @override
  String get likeFailure => 'Could not save this like. Try again.';

  @override
  String get followers => 'Followers';

  @override
  String get replayIntro => 'Replay introduction';

  @override
  String likesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likes',
      one: '1 like',
    );
    return '$_temp0';
  }

  @override
  String get completion0 =>
      'A few little permissions help us serve up the best experience. You\'re always in control!';

  @override
  String get completion1 =>
      'A place to gather, discover, and come back for one more bite.';

  @override
  String get completion2 => 'A post can have up to 6 photos and videos.';

  @override
  String get completion3 => 'Add a caption to tell your food story.';

  @override
  String get completion4 => 'Add a cover photo';

  @override
  String get completion5 => 'Around your table.';

  @override
  String get completion6 => 'Ask about the dish or share a recommendation.';

  @override
  String get completion7 =>
      'Be the first to add a review. Reviews stay on this phone until places are connected.';

  @override
  String get completion8 => 'Bring something to the table';

  @override
  String get completion9 => 'Changes could not be saved on this device.';

  @override
  String get completion10 =>
      'Check your email for password reset instructions.';

  @override
  String get completion11 => 'Choose a photo or video first.';

  @override
  String get completion12 => 'Choose the meal you are reviewing.';

  @override
  String get completion13 => 'Clear the search or choose another category.';

  @override
  String get completion14 =>
      'Connecting to community posts. Pull down to retry if your connection was interrupted.';

  @override
  String get completion15 => 'Conversations, connections, and little moments.';

  @override
  String get completion16 =>
      'Could not access camera or photos. Check permissions in Settings.';

  @override
  String get completion17 =>
      'Could not open your photo library. Check access in Settings.';

  @override
  String get completion18 =>
      'Could not recover your media. Please select it again.';

  @override
  String get completion19 => 'Demo';

  @override
  String get completion20 => 'Demo neighborhood · Illustrative locations';

  @override
  String get completion21 =>
      'Each of these is optional. Dishcrave still opens if you leave them off.';

  @override
  String get completion22 => 'Enter a valid amount paid.';

  @override
  String get completion23 => 'Fictional critic · Demo post';

  @override
  String get completion24 =>
      'Find your people. Share your table.\nThere’s a whole world to taste.';

  @override
  String get completion25 => 'Follow your appetite.';

  @override
  String get completion26 => 'Good taste takes you places.';

  @override
  String get completion27 => 'Let\'s Make Dishcrave Even Better! 🍽️';

  @override
  String get completion28 =>
      'Likes, comments, new followers and mentions will appear here.';

  @override
  String get completion29 => 'Menu items · Prices in EGP';

  @override
  String get completion30 => 'Nearby tables';

  @override
  String get completion31 => 'No nearby matches';

  @override
  String get completion32 => 'Open video';

  @override
  String get completion33 => 'Or continue with';

  @override
  String get completion34 =>
      'Our AI is reading items, categories,\nand prices from your menu.';

  @override
  String get completion35 => 'Sample place';

  @override
  String get completion36 => 'Scan a Menu with AI';

  @override
  String get completion37 => 'Select at least one item to add.';

  @override
  String get completion38 => 'Sharing is unavailable. Please try again.';

  @override
  String get completion39 => 'Sign in with\nyour number.';

  @override
  String get completion40 =>
      'Supports printed menus, handwritten menus,\nand digital menu boards.';

  @override
  String get completion41 =>
      'Swipe up here for a fresh mix of trending and recent stories.';

  @override
  String get completion42 =>
      'Take a photo of your restaurant menu and our AI will extract all items with prices automatically.';

  @override
  String get completion43 => 'Type in an item the scanner missed';

  @override
  String get completion44 => 'Verify your\nnumber.';

  @override
  String get completion45 => 'Where did you eat?';

  @override
  String get completion46 => 'Write a few words about your experience.';

  @override
  String get completion47 =>
      'Go to your dashboard to register your restaurant or request access to an existing listing.';

  @override
  String get completion48 => 'Your choices shape the For you feed.';

  @override
  String get completion49 =>
      'Stay connected to the internet until your post is published.';

  @override
  String get completion50 => 'Hey there, foodie! 👋';

  @override
  String get completion51 =>
      'Before we start discovering delicious things together, let\'s get to know you.';

  @override
  String get completion52 => 'What\'s your flavor? 🍽️';

  @override
  String get completion53 =>
      'Every foodie has a story. How will you use Dishcrave?';

  @override
  String get completion54 => 'Let\'s give your taste some personality 🍽️';

  @override
  String get completion55 =>
      'Your name and photo already came with you. Change anything that doesn\'t feel like you.';

  @override
  String get completion56 => 'What makes your taste buds dance? 🌮';

  @override
  String get completion57 =>
      'Pick as many as you like. You can change these later.';

  @override
  String get completion58 => 'What kind of food critic are you? ⭐';

  @override
  String get completion59 =>
      'This describes your style. It never blocks an honest review.';

  @override
  String get completion60 => 'Where does your food adventure begin? 📍';

  @override
  String get completion61 =>
      'Search for a city or neighborhood. Location access isn\'t required.';

  @override
  String get completion62 => 'Stay connected 🔗';

  @override
  String get completion63 =>
      'Add the links you want people to see. Your sign-in email stays private.';

  @override
  String get completion64 => 'Let\'s put your spot on the map! 📍';

  @override
  String get completion65 =>
      'Your personal account stays separate from the business.';

  @override
  String get completion66 => 'What\'s cooking? 🍕';

  @override
  String get completion67 => 'Tell people what to expect before they visit.';

  @override
  String get completion68 => 'Help foodies find you! 🗺️';

  @override
  String get completion69 =>
      'An address and hours are enough to start. A map pin arrives with the restaurant service.';

  @override
  String get completion70 => 'Every great bite has a story ❤️';

  @override
  String get completion71 =>
      'Tell everyone what makes your place worth craving.';

  @override
  String get completion72 => 'Let\'s get people through your door! 🚀';

  @override
  String get completion73 =>
      'Links open your own site or booking page. Dishcrave doesn\'t take reservations in the app yet.';

  @override
  String get completion74 => 'Favorite cuisines';

  @override
  String get completion75 => 'Dietary preferences';

  @override
  String get completion76 => 'Preferred price range';

  @override
  String get completion77 => 'The food critic';

  @override
  String get completion78 => 'The business owner';

  @override
  String get completion79 => 'I\'m here for the food!';

  @override
  String get completion80 => 'I\'m serving something special!';

  @override
  String get completion81 =>
      'I love discovering hidden gems, sharing honest reviews, and finding my next favorite bite.';

  @override
  String get completion82 =>
      'I own a restaurant, café, bakery, or food business and want people to discover what makes it special.';

  @override
  String get completion83 => 'Let\'s keep going';

  @override
  String get completion84 => 'Go to my business dashboard';

  @override
  String get completion85 => 'Let\'s explore 🍔';

  @override
  String get completion86 => 'Food critic';

  @override
  String get completion87 => 'Edit food personality';

  @override
  String get completion88 => 'Edit business details';

  @override
  String get completion89 =>
      'Your food personality is part of your Dishcrave profile. Update your tastes anytime!';

  @override
  String get option0 => 'Italian';

  @override
  String get option1 => 'Egyptian';

  @override
  String get option2 => 'Asian';

  @override
  String get option3 => 'Japanese';

  @override
  String get option4 => 'Mexican';

  @override
  String get option5 => 'American';

  @override
  String get option6 => 'Seafood';

  @override
  String get option7 => 'Street food';

  @override
  String get option8 => 'Desserts';

  @override
  String get option9 => 'Bakery';

  @override
  String get option10 => 'Grill';

  @override
  String get option11 => 'Everything Goes!';

  @override
  String get option12 => 'Vegetarian';

  @override
  String get option13 => 'Vegan';

  @override
  String get option14 => 'Halal';

  @override
  String get option15 => 'Gluten-free';

  @override
  String get option16 => 'Taste & quality';

  @override
  String get option17 => 'Value for money';

  @override
  String get option18 => 'Presentation';

  @override
  String get option19 => 'Atmosphere';

  @override
  String get option20 => 'Service';

  @override
  String get option21 => 'Hidden gems';

  @override
  String get option22 => 'Portion size';

  @override
  String get option23 => 'Brutally honest 🎯';

  @override
  String get option24 => 'You say what the plate deserves.';

  @override
  String get option25 => 'Positive vibes 🍽️';

  @override
  String get option26 => 'You look for what is worth craving.';

  @override
  String get option27 => 'Detailed storyteller 📖';

  @override
  String get option28 => 'You write the meal as a scene.';

  @override
  String get option29 => 'Quick & simple ⚡';

  @override
  String get option30 => 'A few true lines, then the next bite.';

  @override
  String get option31 => 'Budget bites';

  @override
  String get option32 => 'Casual dining';

  @override
  String get option33 => 'Treat yourself';

  @override
  String get option34 => 'Fine dining';

  @override
  String get option35 => 'Restaurant';

  @override
  String get option36 => 'Café';

  @override
  String get option37 => 'Food truck';

  @override
  String get option38 => 'Street stall';

  @override
  String get option39 => 'Cozy & chill';

  @override
  String get option40 => 'Date night';

  @override
  String get option41 => 'Family-friendly';

  @override
  String get option42 => 'Trendy & social';

  @override
  String get option43 => 'Outdoor dining';

  @override
  String get option44 => 'Quick bites';

  @override
  String get option45 => 'Dine-in';

  @override
  String get option46 => 'Takeout';

  @override
  String get option47 => 'Delivery';

  @override
  String get option48 => 'Reservations';

  @override
  String get option49 => 'Mon';

  @override
  String get option50 => 'Tue';

  @override
  String get option51 => 'Wed';

  @override
  String get option52 => 'Thu';

  @override
  String get option53 => 'Fri';

  @override
  String get option54 => 'Sat';

  @override
  String get option55 => 'Sun';

  @override
  String get option56 => 'Add the name people should call you.';

  @override
  String get option57 =>
      'Choose a username with 3–24 letters, numbers, dots, or underscores.';

  @override
  String get option58 => 'Enter a valid email, or leave it blank.';

  @override
  String get option59 => 'Choose how you will use Dishcrave.';

  @override
  String get option60 => 'Add the name on your sign.';

  @override
  String get option61 =>
      'Choose a business username with 3–24 letters, numbers, dots, or underscores.';

  @override
  String get option62 => 'Enter a valid phone number.';

  @override
  String get option63 => 'Enter your name.';

  @override
  String get option64 => 'Enter a valid email address.';

  @override
  String get option65 => 'Use at least 8 characters.';

  @override
  String get option66 => 'Show password';

  @override
  String get option67 => 'Hide password';

  @override
  String get option68 => 'Enter your name';

  @override
  String get option69 => 'Use 3–24 letters, numbers, dots or underscores.';

  @override
  String get option70 => 'Profile photo';

  @override
  String get option71 => 'Business logo';

  @override
  String get option72 => 'Cover photo';

  @override
  String get option73 => 'Business photos';

  @override
  String get option74 => 'What matters to you';

  @override
  String get option75 => 'Opening hours';

  @override
  String get option76 => 'Services';

  @override
  String get option77 => 'Address';

  @override
  String get option78 => 'City';

  @override
  String get option79 => 'Neighborhood';

  @override
  String get static0 => '12:00–23:00 or Closed';

  @override
  String get static1 =>
      'Chasing the best burgers in town 🍔 | Honest bites, happy nights.';

  @override
  String get static2 => 'Freshly baked happiness, served daily 🥐';

  @override
  String get static3 => 'Professional pizza enthusiast 🍕';

  @override
  String get static4 =>
      'This build is not connected to Firebase yet, so sign-in cannot create an account.';

  @override
  String get static5 =>
      'This is a sample restaurant from the original Dishcrave collection. Browse food stories and save it for inspiration. Verified locations, opening hours, and live community ratings will arrive with the restaurant service.';

  @override
  String get static6 =>
      'We’ll send you a verification code. Real SMS needs a paid Firebase plan, so use the test number 1000000000 and code 123456 for now.';

  @override
  String get remaining0 => 'Business details';

  @override
  String get remaining1 => 'Food personality';

  @override
  String get remaining2 => 'Price range';

  @override
  String get remaining3 => 'What matters';

  @override
  String get remaining4 => 'Review personality';

  @override
  String get remaining5 => 'Business type';

  @override
  String get remaining6 => 'Food category';

  @override
  String get remaining7 => 'Hours';

  @override
  String get remaining8 => 'Business city';

  @override
  String get remaining9 => 'Area';

  @override
  String get remaining10 => 'Contact';

  @override
  String get remaining11 => 'Your style';

  @override
  String get remaining12 => 'Your links';

  @override
  String get remaining13 => 'Photos';

  @override
  String get remaining14 => 'Business stays unverified';

  @override
  String get remaining15 => 'City or neighborhood';

  @override
  String get last0 => 'Business';

  @override
  String get last1 => 'A seat at the table.';

  @override
  String get last2 => 'Find your way back.';

  @override
  String get last3 => 'Welcome back.';

  @override
  String get last4 => 'Start your food story.';

  @override
  String get last5 => 'Enter your account email to request a reset link.';

  @override
  String get last6 => 'Your next discovery is waiting.';

  @override
  String get last7 => 'Send reset link';

  @override
  String get last8 => 'Create an account';

  @override
  String get last9 => 'Phone verification';

  @override
  String get last10 => 'Email address';

  @override
  String get last11 => 'Username unavailable';

  @override
  String get last12 =>
      'Your profile could not be saved. Your details are still here.';

  @override
  String replyingTo(String name) {
    return 'Replying to $name';
  }

  @override
  String hostedBy(String name) {
    return 'Hosted by $name. A business stays unverified until Dishcrave confirms it.';
  }

  @override
  String get closerLook => 'Worth a closer look';

  @override
  String get bizDashboard => 'Dashboard';

  @override
  String get bizSetup => 'Set up your restaurant';

  @override
  String get renamePending =>
      'Name submitted for review. Your current name stays visible until approval.';

  @override
  String get renameRequests => 'Name changes';

  @override
  String proposedName(Object name) {
    return 'Proposed name: $name';
  }

  @override
  String get bizName => 'Restaurant name';

  @override
  String get bizCategory => 'Business category';

  @override
  String get bizDescription => 'Description';

  @override
  String get bizEmail => 'Business email';

  @override
  String get bizPhone => 'Business phone';

  @override
  String get bizApplicant => 'Owner or manager name';

  @override
  String get bizAddress => 'Restaurant address';

  @override
  String get bizLocation => 'Location';

  @override
  String get bizEvidence =>
      'Ownership evidence: registration details or a verifiable business reference';

  @override
  String get bizHours => 'Opening hours';

  @override
  String get bizLogo => 'Choose restaurant logo';

  @override
  String get bizCover => 'Choose cover photo';

  @override
  String get bizMenus => 'Choose menu images (up to 6)';

  @override
  String get bizReview => 'Review application';

  @override
  String get bizSubmit => 'Submit for verification';

  @override
  String get bizDraft => 'Save draft';

  @override
  String get bizAlmost => 'You’re almost there!';

  @override
  String get bizSubmitted =>
      'Your business profile has been created and submitted for verification.';

  @override
  String get bizPending => 'Verification pending';

  @override
  String get bizApproved => 'Verified';

  @override
  String get bizRejected => 'Rejected';

  @override
  String get bizChanges => 'Changes requested';

  @override
  String get bizGo => 'Go to Dashboard';

  @override
  String get bizGreeting => 'Here’s how your restaurant is doing.';

  @override
  String get bizViews => 'Profile views';

  @override
  String get bizSaves => 'Restaurant saves';

  @override
  String get bizTagged => 'Tagged posts';

  @override
  String get bizDirections => 'Directions taps';

  @override
  String get bizMentions => 'Recent mentions';

  @override
  String get bizTop => 'Top posts';

  @override
  String get bizFeedback => 'Customer feedback';

  @override
  String get bizEdit => 'Edit restaurant profile';

  @override
  String get demoStories => 'Stories';

  @override
  String get demoReviews => 'Reviews';

  @override
  String get demoAbout => 'About';

  @override
  String get bizMenu => 'Menu';

  @override
  String get bizPhotos => 'Restaurant photos';

  @override
  String get bizNoData => 'No activity yet';

  @override
  String get bizLoadError => 'Could not load this information. Try again.';

  @override
  String get bizSaveError =>
      'Could not save. Check your details and connection, then retry.';

  @override
  String get bizRequired => 'Please complete this field';

  @override
  String get bizMediaRequired =>
      'Choose a logo and cover image before submitting.';

  @override
  String get bizAdmin => 'Business verification';

  @override
  String get bizApprove => 'Approve';

  @override
  String get bizReject => 'Reject';

  @override
  String get bizRequestChanges => 'Request changes';

  @override
  String get bizNote => 'Decision note';

  @override
  String get bizFollowers => 'Followers';

  @override
  String get bizFollow => 'Follow';

  @override
  String get bizUnfollow => 'Unfollow';

  @override
  String get bizLoadMore => 'Load more';

  @override
  String get bizNewFollower => 'started following you';

  @override
  String get bizRestaurantFollower => 'started following';

  @override
  String get bizNotifications => 'Notification preferences';

  @override
  String get bizPushUnavailable =>
      'Push delivery is not configured. Activity notifications remain available.';

  @override
  String get bizRestaurantFollowers => 'New restaurant followers';

  @override
  String get bizVerificationUpdates => 'Verification updates';

  @override
  String get bizCompletion => 'Profile completion';

  @override
  String get bizSave => 'Save';

  @override
  String get bizCancel => 'Cancel';

  @override
  String get bizProfile => 'Restaurant profile';

  @override
  String get bizDiscover => 'Discover restaurants';

  @override
  String get bizDays => 'days';

  @override
  String get bizComments => 'Comments and replies';

  @override
  String get bizLikes => 'Post likes';

  @override
  String get bizEmptyFollowing =>
      'Follow people and restaurants to build your community.';

  @override
  String get bizVerificationUpdate =>
      'Your restaurant verification was updated';

  @override
  String get bizMentionNotification => 'tagged your restaurant';

  @override
  String get bizReviewNotification => 'reviewed your restaurant';

  @override
  String get googleSignInFailed =>
      'Google sign-in could not be completed. Please try again.';

  @override
  String get bizDraftStatus => 'Private draft';

  @override
  String get bizDraftHint =>
      'Submit your restaurant details for verification. Your draft stays private until review is complete.';

  @override
  String get bizValidEmail => 'Enter a valid business email.';

  @override
  String get bizValidPhone => 'Enter a valid business phone number.';

  @override
  String get bizMoreDetails => 'Please provide more detail.';

  @override
  String get emailDelivery => 'Email delivery';

  @override
  String get emailPublicReason => 'Message for the business owner';

  @override
  String get emailPrivateNotes => 'Private administrator notes (not emailed)';

  @override
  String get emailVerifyTitle => 'Verify your email for application updates';

  @override
  String get emailVerifyBody =>
      'We saved your application. Add and verify your sign-in email to receive review updates. Your business contact email is separate.';

  @override
  String get emailVerifySend => 'Send verification email';

  @override
  String get emailVerifyCheck => 'I verified my email';

  @override
  String get emailVerifyNew => 'Email address';

  @override
  String get emailVerifySent =>
      'Check your inbox, then return here to confirm.';

  @override
  String get emailVerifyError =>
      'Could not verify your email. Try again or sign in again if requested.';

  @override
  String get emailVerifyStill =>
      'Your email is not verified yet. Open the verification link first.';

  @override
  String get emailStatusQueued => 'Queued';

  @override
  String get emailStatusBlocked => 'Setup or verified email required';

  @override
  String get emailStatusSending => 'Sending';

  @override
  String get emailStatusRetry => 'Waiting to retry';

  @override
  String get emailStatusAccepted => 'Accepted by email provider';

  @override
  String get emailStatusSent => 'Sent by provider';

  @override
  String get emailStatusDelivered => 'Delivered (provider confirmed)';

  @override
  String get emailStatusFailed => 'Failed';

  @override
  String get emailStatusReview => 'Needs administrator review';

  @override
  String get emailStatusSuperseded => 'Historical or superseded request';

  @override
  String get emailStatusBounced => 'Bounced';

  @override
  String get emailStatusComplained => 'Reported as spam';

  @override
  String get emailDeliveryInfo =>
      'Provider acceptance is not delivery confirmation. Open a record to see its event and attempts.';

  @override
  String get emailAttempts => 'Attempts';

  @override
  String get emailProviderId => 'Provider message ID';

  @override
  String get emailNoRecords => 'No email delivery records yet.';

  @override
  String get emailTypeAdmin => 'Administrator review request';

  @override
  String get emailTypePending => 'Owner submission confirmation';

  @override
  String get emailTypeApproved => 'Owner approval';

  @override
  String get emailTypeRejected => 'Owner rejection';

  @override
  String get emailTypeChanges => 'Owner corrections requested';

  @override
  String get emailActivityPending =>
      'Your business verification request is pending review.';

  @override
  String get emailActivityAdmin => 'New business verification request';

  @override
  String get emailActivityApproved =>
      'Congratulations! Your restaurant is now verified.';

  @override
  String get emailActivityRejected =>
      'Your business verification request was not approved.';

  @override
  String get emailActivityChanges =>
      'Additional information is needed for your restaurant.';

  @override
  String get emailStatusOpened => 'Opened (provider reported)';

  @override
  String get emailStatusClicked => 'Link opened (provider reported)';

  @override
  String get mediaVideoUnavailable =>
      'Video unavailable. Check your internet connection and try again.';

  @override
  String authCodeSent(String number) {
    return 'Enter the 6-digit code sent to\n$number';
  }

  @override
  String get authSixDigitCode => 'Enter the 6-digit code.';

  @override
  String get authEgypt => 'Egypt';

  @override
  String get authSaudiArabia => 'Saudi Arabia';

  @override
  String get authUae => 'United Arab Emirates';

  @override
  String get authUnitedStates => 'United States';

  @override
  String get authUnitedKingdom => 'United Kingdom';

  @override
  String get authIndia => 'India';

  @override
  String get authInvalidCode =>
      'That code does not match. Check the message and try again.';

  @override
  String get authExpiredCode => 'That code expired. Send a new one.';

  @override
  String get authPhoneUnavailable =>
      'Phone sign-in is not configured for this iPhone build yet.';

  @override
  String get authCredentials =>
      'That email or password does not match an account.';

  @override
  String get authEmailInUse =>
      'An account with this email already exists. Log in instead.';

  @override
  String get authDisabled => 'This account has been disabled.';

  @override
  String get authTooManyAttempts =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get authConnection =>
      'Could not connect. Check your connection and try again.';

  @override
  String get authCodeFailure =>
      'Could not send the verification code. Please try again.';

  @override
  String get permTitle => 'Make the most of Dishcrave';

  @override
  String get permDescription => 'Choose how you share food and stay connected.';

  @override
  String get permNotifications => 'Notifications';

  @override
  String get permNotificationsWhy =>
      'Get updates about followers, comments and your food community. Authorization does not guarantee push delivery.';

  @override
  String get permPhotos => 'Photos and videos';

  @override
  String get permPhotosWhy =>
      'Choose specific items using the system picker. Dishcrave does not need access to your entire library.';

  @override
  String get permCamera => 'Camera';

  @override
  String get permCameraWhy =>
      'Photograph a dish or scan your restaurant menu. You can still upload existing photos without camera access.';

  @override
  String get permGranted => 'Allowed';

  @override
  String get permLimited => 'Selected photos only';

  @override
  String get permQuiet => 'Quiet notifications allowed';

  @override
  String get permPicker => 'System picker ready · no library permission needed';

  @override
  String get permDenied => 'Not allowed · you can try again';

  @override
  String get permSettings => 'Not allowed · change in Settings';

  @override
  String get permRestricted => 'Restricted by device policy';

  @override
  String get permUnavailable => 'Unavailable on this device';

  @override
  String get permUnknown => 'Not requested';

  @override
  String get permChecking => 'Checking device access…';

  @override
  String get permTryPicker => 'Try the photo picker';

  @override
  String get permOpenSettings => 'Manage in Settings';

  @override
  String get permOptionalExplanation =>
      'These features are optional. Continue becomes available when notifications, camera and photo selection are ready. You can also continue with limited features and enable access later in Settings.';

  @override
  String get permContinueOptional => 'Continue with limited features';

  @override
  String get permSaving => 'Saving…';

  @override
  String get permFailure =>
      'Could not confirm or save access. Your progress is safe; try again.';

  @override
  String get onboardingAllSet => 'You\'re All Set!';

  @override
  String get setupRating => 'Rating preference';

  @override
  String get setupStars => '5-star ratings';

  @override
  String get setupStarsHint => 'The scale Dishcrave reviews use today.';

  @override
  String get setupTen => '1–10 ratings';

  @override
  String get setupTenHint => 'Reviews don\'t support a 10-point scale yet.';

  @override
  String get setupMatters => 'What matters most to you?';

  @override
  String get setupPersonality => 'Your review personality';

  @override
  String get setupCity => 'Home city';

  @override
  String get setupNeighborhoods => 'Favorite neighborhoods';

  @override
  String get setupDestination => 'Next food destination';

  @override
  String get setupPublicEmailHint =>
      'For collaborations. Separate from the email you sign in with.';

  @override
  String get setupCuisine => 'Cuisine';

  @override
  String get setupDiet => 'Dietary options';

  @override
  String get setupNeighborhood => 'Neighborhood';

  @override
  String get setupService => 'Service options';

  @override
  String get setupOwnerWelcome =>
      'Let\'s introduce your business to a world of hungry explorers.';

  @override
  String get setupReviewerWelcome =>
      'Your next favorite bite is waiting to be discovered.';

  @override
  String get setupProfilePhoto => 'Profile photo';

  @override
  String get setupBusinessLogo => 'Business logo';

  @override
  String get setupSaveFailure =>
      'Your profile could not be saved. Your details are still here.';

  @override
  String get setupHandleClash =>
      'That username belongs to the other side of your account.';

  @override
  String get setupHandleHint =>
      'Use 3–24 letters, numbers, dots, or underscores.';

  @override
  String setupHandleTaken(String handle) {
    return '@$handle is already at the table.';
  }

  @override
  String setupHandleTakenIdeas(String handle) {
    return '@$handle is already at the table. Try one of the ideas below.';
  }

  @override
  String setupHandleFree(String handle) {
    return '@$handle is open.';
  }

  @override
  String get rpCommunity => 'Community';

  @override
  String get rpDirections => 'Directions';

  @override
  String get rpVerified => 'Business ownership verified';

  @override
  String listingChecked(String date) {
    return 'Listing sources checked $date';
  }

  @override
  String get listingLocationConfirmed => 'Branch location confirmed';

  @override
  String get listingHoursUnconfirmed => 'Opening hours unconfirmed';

  @override
  String listingHoursUnconfirmedValue(String hours) {
    return '$hours (unconfirmed)';
  }

  @override
  String listingMenuChecked(String date) {
    return 'Menu source checked $date';
  }

  @override
  String listingMenuUpdated(String date) {
    return 'Menu updated by the restaurant on $date';
  }

  @override
  String get listingMenuUnconfirmed => 'Menu source or check date unavailable';

  @override
  String get rpUnavailable => 'This restaurant is unavailable.';

  @override
  String get rpFollowError => 'Could not update following. Try again.';

  @override
  String get rpSavedError => 'Saved status unavailable. Retry';

  @override
  String get rpNoLocation => 'This restaurant has not added an address yet.';

  @override
  String get rpDirectionsError => 'Could not open Maps. Please try again.';

  @override
  String get rpWriteReview => 'Write a review';

  @override
  String get rpFeedbackError => 'Could not load customer feedback.';

  @override
  String get rpNoFeedback => 'No reviews yet';

  @override
  String get rpNoFeedbackBody =>
      'Shared experiences from this restaurant will appear here.';

  @override
  String get rpMoreReviews => 'Show more reviews';

  @override
  String get rpMentionsError => 'Could not load tagged posts.';

  @override
  String get rpNoMentions => 'No tagged posts yet';

  @override
  String get rpNoMentionsBody =>
      'Food posts that tag this restaurant will appear here.';

  @override
  String get rpMorePosts => 'Show more posts';

  @override
  String get rpManageMedia => 'Manage photos & menu';

  @override
  String get rpMenuHint => 'Tap a page to read the full menu. Pinch to zoom.';

  @override
  String get rpNoMenu => 'Menu coming soon';

  @override
  String get rpNoMenuBody => 'The restaurant has not shared a menu yet.';

  @override
  String get rpNoPhotos => 'No restaurant photos yet';

  @override
  String get rpNoPhotosBody =>
      'Photos shared by the restaurant will appear here.';

  @override
  String get rpReadMore => 'Read more';

  @override
  String get rpReadLess => 'Read less';

  @override
  String get rpZoom => 'Pinch to zoom. Swipe between pages when zoomed out.';

  @override
  String get rpClose => 'Close';

  @override
  String get rpViewPost => 'View post';

  @override
  String rpFollowers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString followers',
      one: '1 follower',
    );
    return '$_temp0';
  }

  @override
  String rpPage(int page, int total) {
    return '$page of $total';
  }

  @override
  String get bdRestricted =>
      'Only this restaurant’s managers can view its dashboard.';

  @override
  String get bdCompleteProfile => 'Complete your profile';

  @override
  String get bdNoteError => 'Could not load the review update.';

  @override
  String get bdReviewUpdate => 'Verification update';

  @override
  String get bdPerformance => 'Performance';

  @override
  String get bdManage => 'Manage your restaurant';

  @override
  String get bdNoMentions => 'No mentions in this period';

  @override
  String get bdNoMentionsBody =>
      'Posts tagging your restaurant will appear here. Try a longer date range.';

  @override
  String get bdTopHint =>
      'Top posts are ranked by engagement among up to 50 recent mentions.';

  @override
  String get bdTopError => 'Could not rank the top posts.';

  @override
  String get bdMetricError => 'Could not load';

  @override
  String bdPeriod(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return '$daysString days';
  }

  @override
  String bdComparison(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return 'Compared with the previous $daysString days';
  }

  @override
  String get bdNewActivity => 'New activity';

  @override
  String get bdNoChange => 'No change';

  @override
  String bdTrendUp(String percent) {
    return '$percent higher';
  }

  @override
  String bdTrendDown(String percent) {
    return '$percent lower';
  }

  @override
  String bdTrendSummary(String current, String previous) {
    return 'Current period: $current. Previous period: $previous.';
  }

  @override
  String get bdDailyTrend => 'Recorded daily activity, earliest to latest';

  @override
  String bdDailySummary(int days, String lowest, String highest) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return '$daysString days. Lowest: $lowest. Highest: $highest.';
  }

  @override
  String get msCurrency => 'EGP';

  @override
  String get msNameRequired => 'Enter a dish name.';

  @override
  String get msPriceInvalid =>
      'Enter a valid EGP price, with up to two decimal places.';

  @override
  String get msCamera =>
      'Camera is unavailable. Choose a photo or add items manually.';

  @override
  String get msNoItems =>
      'No clear dish and price pairs were found. Try a clearer photo or add items manually.';

  @override
  String get msReadFailed =>
      'Text recognition is unavailable for this image or device. Try another photo or add items manually.';

  @override
  String get msLimit => 'A restaurant menu supports up to 100 items.';

  @override
  String get msSaved => 'Restaurant menu saved.';

  @override
  String get msSaveFailed =>
      'Could not save. Your draft is still here. If another manager changed the menu, reopen it before trying again.';

  @override
  String get msManage => 'Restaurant menu';

  @override
  String get msOwnersOnly =>
      'Only this restaurant’s business managers can edit its menu.';

  @override
  String get msSetup => 'Submit your restaurant profile before adding a menu.';

  @override
  String msFor(String restaurant) {
    return 'Menu for $restaurant';
  }

  @override
  String get msSaving => 'Saving…';

  @override
  String get msSaveMenu => 'Save restaurant menu';

  @override
  String get msScanHint =>
      'Your iPhone reads the menu text on your device. Review every dish and EGP price before saving it to your restaurant.';

  @override
  String get msReview => 'Review menu items';

  @override
  String get msReviewHint =>
      'Check names and EGP prices. Selected items will appear in your restaurant’s menu; unselected items will be removed when you save.';

  @override
  String get msClearConfirm => 'Remove all menu items?';

  @override
  String get msClearBody =>
      'Your menu photos will remain. You can add new items later.';

  @override
  String get placesCloudError => 'Could not load community restaurants.';

  @override
  String placesSave(String restaurant) {
    return 'Save $restaurant';
  }

  @override
  String placesUnsave(String restaurant) {
    return 'Unsave $restaurant';
  }

  @override
  String get placesMore => 'Show more restaurants';

  @override
  String get placesSearchPartial => 'More restaurants are available to search.';

  @override
  String get placesClearFilters => 'Clear search and filters';

  @override
  String get scanPriceNotListed => 'Price not listed';

  @override
  String get scanDescription => 'Description';

  @override
  String get scanCurrency => 'Currency';

  @override
  String get scanBasePrice => 'Base price';

  @override
  String get scanVariants => 'Sizes and variations';

  @override
  String get scanAddOns => 'Add-ons';

  @override
  String get scanAddVariant => 'Add variation';

  @override
  String get scanAddModifier => 'Add add-on';

  @override
  String get scanOptionName => 'Option name';

  @override
  String get scanAppliesTo => 'Applies to (only if listed)';

  @override
  String get scanRemoveOption => 'Remove option';

  @override
  String get scanSourceText => 'Source text';

  @override
  String get scanPriceInvalid =>
      'Enter a valid price with up to two decimal places, or leave blank if not listed.';

  @override
  String get scanApproveItem => 'Approve item';

  @override
  String get scanMissingPriceHint =>
      'Leave a missing price blank. It will display as price not listed.';

  @override
  String get scanEvidenceMissing =>
      'Source evidence is unavailable. Check the original menu.';

  @override
  String get scanReviewWarnings => 'Check against the source menu';

  @override
  String get scanOptionLimit => 'Up to 20 variations and 20 add-ons per item.';

  @override
  String get scanCurrencyRequired => 'Choose the currency printed on the menu.';

  @override
  String get scanChooseCurrency => 'Choose currency';

  @override
  String get scanAddPhotos => 'Add photos';

  @override
  String get scanAnalyze => 'Scan menu pages';

  @override
  String get scanReviewTitle => 'Review scanned menu';

  @override
  String get scanCaptureHint =>
      'Add up to 6 pages. Capture small print clearly and keep the whole price row visible.';

  @override
  String get scanCloudHint =>
      'Menu photos are sent securely to our AI service for extraction. Review every dish, drink and price before publishing.';

  @override
  String get scanPageLimit => 'A scan supports up to 6 pages.';

  @override
  String get scanMoveEarlier => 'Move page earlier';

  @override
  String get scanMoveLater => 'Move page later';

  @override
  String get scanRemovePage => 'Remove page';

  @override
  String get scanPreviewPage => 'Preview source page';

  @override
  String get scanScanning => 'Reading food, coffee and prices…';

  @override
  String get scanUploading => 'Uploading menu pages…';

  @override
  String get scanNoApproved =>
      'Select the items you have checked and approved.';

  @override
  String get scanApprovalHint =>
      'Select an item only after checking its name, prices, options and source. Existing saved items stay selected.';

  @override
  String get scanPotentialDuplicate =>
      'Possible duplicate. Keep both only if the menu lists distinct products.';

  @override
  String get scanSourcePage => 'Source page';

  @override
  String get scanNeedsReview => 'Needs your review';

  @override
  String get scanMissingPrice => 'Missing or unreadable price';

  @override
  String get scanUnknownCurrency => 'Confirm the currency before approving.';

  @override
  String get scanServiceFailed =>
      'Menu analysis could not finish. Check the backend connection and AI configuration, then retry. Your pages and edits are kept.';

  @override
  String get scanInvalidResponse =>
      'The scanner returned invalid results. Nothing was imported. Retry or add items manually.';

  @override
  String get scanSaveConfirm =>
      'Save these approved items to the restaurant menu? Unselected existing items will be removed.';

  @override
  String get scanRestoreDraft => 'Your unfinished menu draft was restored.';

  @override
  String get scanDraftChanged =>
      'The restaurant menu changed while this draft was saved. Your draft is kept; reopen the latest menu before saving.';

  @override
  String get scanDiscardDraft => 'Discard local draft';

  @override
  String get scanRemoveItem => 'Remove item from draft';

  @override
  String get scanLowResolution =>
      'This image is small. Use a clearer photo or scan the menu in sections.';

  @override
  String get scanReady => 'Ready for owner review';

  @override
  String get scanPrivacy =>
      'Photos and extraction evidence are private to restaurant managers. Published menu details are visible on the restaurant profile.';

  @override
  String get scanSaveApproved => 'Save approved items';

  @override
  String get scanImportedHint =>
      'New scan results start unselected. Missing prices stay blank; no values are estimated.';

  @override
  String get scanItemCount => 'Items in review';

  @override
  String get scanGenericWarning =>
      'Some details need a closer check in the source image.';

  @override
  String get scanRescan => 'Back to menu pages';

  @override
  String get scanSaveConflict =>
      'The menu changed on another device. Your draft is kept. Reopen this screen to review the latest menu.';

  @override
  String get scanDiscardBody =>
      'Discard your unsaved local edits and load the current restaurant menu?';

  @override
  String get scanLoadLatest => 'Load latest saved menu';

  @override
  String get scanNotConfigured =>
      'Automatic scanning is not configured on the server. Add items manually, or ask the administrator to configure Gemini.';

  @override
  String get scanQuotaReached =>
      'The daily scan limit has been reached. You can still add and edit items manually.';

  @override
  String get scanRetryNew =>
      'The previous scan could not be confirmed. Start a new analysis only if you want to retry; it may use another scan credit.';

  @override
  String get scanRetryConfirm => 'Start a new analysis?';

  @override
  String get scanRetryBody =>
      'The earlier request may have reached the AI provider. A new analysis may incur another charge. Your pages and edits will be kept.';

  @override
  String get scanDraftFailed =>
      'Local draft recovery is unavailable. Keep this screen open until your menu is saved.';

  @override
  String get dirSearch => 'Search restaurants, cafés or menu items';

  @override
  String get dirUnclaimed => 'Unclaimed listing';

  @override
  String get dirPartialMenu =>
      'Selected menu items · availability and prices may change';

  @override
  String get dirMenuItem => 'Menu item (optional)';

  @override
  String get dirChooseItem => 'Choose a menu item';

  @override
  String get dirNoItems => 'No published menu items yet';

  @override
  String get dirChooseRestaurant => 'Tag a restaurant (optional)';

  @override
  String get dirRemove => 'Remove restaurant tag';

  @override
  String get dirSource => 'Menu source';

  @override
  String get dirReviewed => 'Research checked';

  @override
  String get itemReviews => 'Item reviews';

  @override
  String get itemNoReviews =>
      'No reviews yet. Be the first to share your experience.';

  @override
  String get itemWriteReview => 'Review this item';

  @override
  String get itemEditReview => 'Edit your review';

  @override
  String get deleteItemReview => 'Delete review';

  @override
  String get itemReviewDeleted => 'Your review was deleted.';

  @override
  String get writeRestaurantReview => 'Write a review';

  @override
  String get restaurantReviewPrompt =>
      'Share what you tried and how it tasted.';

  @override
  String get activityLikes => 'Likes';

  @override
  String get activityComments => 'Comments';

  @override
  String get activityMentions => 'Mentions';

  @override
  String get connectionPeople => 'People';

  @override
  String get connectionRestaurants => 'Restaurants';

  @override
  String get connectionNoFollowers => 'No followers yet.';

  @override
  String get connectionNoPeople => 'No followed accounts to show.';

  @override
  String get connectionNoRestaurants =>
      'Restaurants you follow will appear here.';

  @override
  String get menuSearchEmpty => 'No menu items match your search.';

  @override
  String get reviewTextLabel => 'Your review';

  @override
  String get showAllActivity => 'Show all activity';

  @override
  String get activityFilterEmpty => 'No activity matches this filter.';

  @override
  String get itemDeleteReview => 'Delete your review?';

  @override
  String get itemReviewHint => 'How was it? (optional)';

  @override
  String get itemReviewSaved => 'Your review is saved.';

  @override
  String get itemReviewError =>
      'Could not save your review. Your text is kept; please retry.';

  @override
  String get itemRatingRequired => 'Choose a rating from 1 to 5.';

  @override
  String get itemUnavailable => 'This menu item is no longer available.';

  @override
  String get itemRateOwn => 'Owners cannot review their own restaurant.';

  @override
  String get itemDeleteError => 'Could not delete your review. Please retry.';

  @override
  String get itemReviewCount => 'reviews';

  @override
  String get mapZoomIn => 'Zoom in';

  @override
  String get mapZoomOut => 'Zoom out';

  @override
  String get mapReset => 'Show restaurant results on the map';

  @override
  String get mapTilesUnavailable =>
      'Map tiles are unavailable. You can still browse restaurants.';

  @override
  String get mapRestaurantsError => 'Could not load restaurants.';

  @override
  String get mapCachedRestaurants =>
      'Showing saved map results. They may be out of date.';

  @override
  String get mapNoResults => 'No restaurants match these filters.';

  @override
  String get mapNoPins =>
      'Restaurant pins will appear as locations are verified.';

  @override
  String mapMatchesWithoutPins(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches have no verified pin.',
      one: '1 match has no verified pin.',
    );
    return '$_temp0';
  }

  @override
  String get mapLoadingRestaurants => 'Loading restaurants';

  @override
  String get mapBrowseRestaurants => 'Browse restaurants';

  @override
  String get mapClosePreview => 'Close restaurant preview';

  @override
  String get mapViewRestaurant => 'View restaurant';

  @override
  String mapGroupedPins(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count restaurants at this location',
      one: '1 restaurant at this location',
    );
    return '$_temp0';
  }

  @override
  String get dirPlaces => 'Places worth knowing';

  @override
  String get dirAddressOnly => 'Address-based directions';

  @override
  String get dirMenu => 'Browse menu & item reviews';

  @override
  String get dirGeneralPost =>
      'Restaurant tagging is optional. Your story can stand on its own.';

  @override
  String get itemDeleteBody =>
      'Your rating and review will be removed from this item.';

  @override
  String get dirMediaSelected => 'Media selected';

  @override
  String get dirBrandMenuHint =>
      'These items are documented for the brand. Confirm availability with this branch.';

  @override
  String get bizClaimExisting => 'Claim an existing restaurant';

  @override
  String get bizClaimHelp =>
      'If your restaurant is already listed, request management access. We’ll review your evidence before you can manage the listing.';

  @override
  String get bizClaimEmpty => 'No available restaurants match your search.';

  @override
  String get bizClaimSent =>
      'Your request to manage this restaurant is pending review.';

  @override
  String get bizClaimFailure =>
      'We couldn’t submit your request. Check your connection and whether the restaurant is still available to claim.';

  @override
  String get bizClaimEvidence =>
      'Add at least 20 characters of verifiable ownership information.';

  @override
  String get bizClaimApplicant => 'Enter the owner or manager’s name.';

  @override
  String get bizClaimReview => 'Request to manage an existing listing';

  @override
  String get ownerAccountTitle => 'Set up your account';

  @override
  String get ownerAccountHint =>
      'Your sign-in details and manager name stay private.';

  @override
  String get ownerSwitchProfile => 'Switch profile';

  @override
  String get ownerCustomerProfile => 'Personal profile';

  @override
  String get ownerLogoSaved => 'Restaurant logo updated.';

  @override
  String get bizPendingDescription => 'Your application is under review.';

  @override
  String get ownerPublicEmail => 'Public business email';

  @override
  String get ownerPublicPhone => 'Public business phone';

  @override
  String get ownerPublicContactInvalid =>
      'Enter a valid contact detail or leave this field blank.';

  @override
  String get feedOffline => 'You’re offline. Connect to load the latest posts.';

  @override
  String get feedRefreshFailed => 'Couldn’t refresh the feed. Try again.';

  @override
  String get feedNewPosts => 'Show new posts';

  @override
  String get feedLoadFailed => 'Couldn’t load the feed. Try again.';

  @override
  String get feedMoreFailed => 'Couldn’t load more posts.';

  @override
  String get feedEmpty => 'No posts yet';

  @override
  String get feedEmptyDetail => 'New stories will appear here.';

  @override
  String get feedPostUnavailable => 'This post is no longer available.';

  @override
  String get safetyMoreActions => 'More actions';

  @override
  String get safetyReport => 'Report';

  @override
  String get safetyReportPost => 'Report post';

  @override
  String get safetyReportComment => 'Report comment';

  @override
  String get safetyReportProfile => 'Report profile';

  @override
  String get safetyReportRestaurant => 'Report restaurant';

  @override
  String get safetyReportReview => 'Report review';

  @override
  String get safetyReportPrivacy =>
      'Choose a reason for your report. Dishcrave keeps your identity private from the person or business you report.';

  @override
  String get safetyReportExplanation => 'Anything else? (optional)';

  @override
  String get safetySendReport => 'Send report';

  @override
  String get safetyReportSending => 'Sending report…';

  @override
  String get safetyReportReceived => 'Report received for review.';

  @override
  String get safetyReportFailure =>
      'Couldn’t send your report. Check your connection and try again.';

  @override
  String get safetyReportLimit =>
      'You’ve reached the daily report limit. Try again later.';

  @override
  String get safetyReportThrottled =>
      'Wait a moment before sending another report.';

  @override
  String get safetyReportUnavailable =>
      'This content is no longer available to report.';

  @override
  String get safetyReportOwnContent =>
      'You can\'t report your own account or content.';

  @override
  String get safetyReportIdentityUnavailable =>
      'Couldn’t verify your restaurant permissions. Try again when you’re back online.';

  @override
  String get safetyReasonSpam => 'Spam or misleading content';

  @override
  String get safetyReasonHarassment => 'Harassment or bullying';

  @override
  String get safetyReasonHate => 'Hate or abuse';

  @override
  String get safetyReasonSexual => 'Sexual or inappropriate content';

  @override
  String get safetyReasonViolence => 'Violence or threats';

  @override
  String get safetyReasonImpersonation => 'Impersonation';

  @override
  String get safetyReasonBusiness => 'Misleading business information';

  @override
  String get safetyReasonReview => 'Fake or fraudulent review';

  @override
  String get safetyReasonPrivacy => 'Privacy violation';

  @override
  String get safetyReasonOther => 'Other';

  @override
  String get safetyBlock => 'Block account';

  @override
  String get safetyUnblock => 'Unblock';

  @override
  String get safetyBlocked => 'Account blocked.';

  @override
  String get safetyUnblocked => 'Account unblocked.';

  @override
  String get safetyBlockedAccounts => 'Blocked accounts';

  @override
  String get safetyBlockedEmpty => 'You haven’t blocked any accounts.';

  @override
  String get safetyBlockedProfile => 'You blocked this account.';

  @override
  String get safetyUnavailableAccount => 'This account is unavailable.';

  @override
  String get safetyBlockPolicy =>
      'Personal follows between you will be removed and new direct interactions will be blocked. Their personal posts and comments will be hidden in your app. Public community content and restaurant profiles stay accessible.';

  @override
  String get safetyUnblockPolicy =>
      'Their personal content can appear again. You can follow each other again if you choose.';

  @override
  String get safetySavingBlock => 'Saving…';

  @override
  String get safetyBlockLimit =>
      'Your blocked list is full. Unblock an account to add another.';

  @override
  String get safetyBlockAccountChanged =>
      'Your signed-in account changed. Reopen this screen to continue.';

  @override
  String get safetyBlockFailure =>
      'Couldn’t update the block. Check your connection and try again.';

  @override
  String get safetyBlockLoadFailed => 'Couldn’t load blocked accounts.';

  @override
  String safetyBlockTitle(String name) {
    return 'Block $name?';
  }

  @override
  String safetyUnblockTitle(String name) {
    return 'Unblock $name?';
  }

  @override
  String get modQueue => 'Moderation queue';

  @override
  String get modFilters => 'Filter cases';

  @override
  String get modCase => 'Report details';

  @override
  String get modPost => 'Post';

  @override
  String get modComment => 'Comment';

  @override
  String get modRestaurantReview => 'Restaurant review';

  @override
  String get modItemReview => 'Menu item review';

  @override
  String get modPending => 'Pending review';

  @override
  String get modDismissed => 'Dismissed';

  @override
  String get modResolved => 'Resolved';

  @override
  String get modDismiss => 'Dismiss report';

  @override
  String get modResolve => 'Resolve report';

  @override
  String get modHide => 'Hide content';

  @override
  String get modRestore => 'Restore content';

  @override
  String get modAccessRequired => 'Moderator access is required.';

  @override
  String get modCaseChanged =>
      'This case changed. Review the latest details before deciding.';

  @override
  String get modRequestFailed =>
      'Couldn’t load or save this moderation request.';

  @override
  String get modEmpty => 'No reports match these filters.';

  @override
  String get modAll => 'All';

  @override
  String get modStatus => 'Status';

  @override
  String get modContentType => 'Content type';

  @override
  String get modReason => 'Reason';

  @override
  String get modDates => 'Date range (UTC)';

  @override
  String get modApplyFilters => 'Apply filters';

  @override
  String get modReporterExplanation => 'Reporter\'s explanation';

  @override
  String get modOriginalEvidence => 'Evidence at submission';

  @override
  String get modCurrentEvidence => 'Current published content';

  @override
  String get modOpenPost => 'Open published post';

  @override
  String get modHistory => 'Decision history';

  @override
  String get modNoDecisions => 'No decisions yet.';

  @override
  String get modEvidenceUnavailable => 'This media preview is unavailable.';

  @override
  String get modDecisionReason => 'Reason for this decision';

  @override
  String get modConfirm => 'Confirm decision';

  @override
  String get modPublishedContent => 'Published content';

  @override
  String get modHiddenContent => 'Hidden for moderation';

  @override
  String get modUnavailableContent => 'Published content is unavailable';

  @override
  String get closureDeleteAccount => 'Delete account';

  @override
  String get closureImpactTitle => 'What account deletion means';

  @override
  String get closurePersonalImpact =>
      'Your personal account, profile, posts, comments, reviews, and saved activity will be removed. When Dishcrave receives your request, you’ll be signed out and cleanup will continue in the background.';

  @override
  String get closureRetention =>
      'Dishcrave may keep limited records for safety, disputes, and legal obligations. Backup copies can remain until their retention period ends.';

  @override
  String get closureBusinessTitle => 'Your restaurants';

  @override
  String get closureBusinessImpact =>
      'Your management access will end. Restaurant listings and legitimate restaurant content can remain. If you are the last manager, Dishcrave will review management access separately.';

  @override
  String get closureNeedsManager => 'Management access will need review.';

  @override
  String get closureKeepsManagers => 'Other managers can keep their access.';

  @override
  String get closureContinue => 'Continue to account deletion';

  @override
  String get closureConfirmTitle => 'Permanently delete your account?';

  @override
  String get closureConfirmBody =>
      'This request starts permanent deletion of your personal account and content. You can use the receipt on this device to follow the request after signing out.';

  @override
  String get closureDeleteMine => 'Delete my account';

  @override
  String get closureChecking => 'Checking account deletion';

  @override
  String get closureUnavailable =>
      'The account deletion service is temporarily unavailable. Please try again.';

  @override
  String get closureOtherReceipt =>
      'A request already exists for this account. Check its status on the device used to submit it.';

  @override
  String get closureSubmitError =>
      'We couldn’t confirm your request. You can try again with the same receipt.';

  @override
  String get closureVerifyTitle => 'Verify your identity';

  @override
  String get closureVerifyBody =>
      'For your security, confirm the sign-in method connected to this account.';

  @override
  String get closureVerify => 'Verify';

  @override
  String get closureVerifyError =>
      'We couldn’t verify this account. Check your sign-in details and try again.';

  @override
  String get closureVerifyUnavailable =>
      'We couldn’t find a supported sign-in method for this account.';

  @override
  String get closureUsePhone => 'Verify by text message';

  @override
  String get closureSmsCode => 'Verification code';

  @override
  String get closureResend => 'Send a new code';

  @override
  String get closureStatusTitle => 'Account deletion status';

  @override
  String get closureReceiptInfo =>
      'Use the receipt saved on this device to check your request. You can return here from the sign-in screen.';

  @override
  String get closureReceiptMissing =>
      'No active request was found for this receipt. It may have been saved before submission or expired.';

  @override
  String get closureStatusError =>
      'We couldn’t check your request. Please check your connection and try again.';

  @override
  String get closureRequested =>
      'Your deletion request was received. Cleanup is queued.';

  @override
  String get closureProcessing => 'Your account deletion is in progress.';

  @override
  String get closureRetrying =>
      'Cleanup paused after a temporary issue. Dishcrave will retry it.';

  @override
  String get closureCompleted =>
      'Dishcrave has completed your account deletion request.';

  @override
  String get closureFailed =>
      'Your account deletion has an issue that needs review. You can check this receipt again for an update.';

  @override
  String get closureCheckStatus => 'Check status';

  @override
  String get closureAllReceipts => 'All receipts';

  @override
  String get tasteMatch => 'Taste Match';

  @override
  String get tastePeople => 'People with your taste';

  @override
  String get tasteEarly => 'Early match';

  @override
  String get tasteCommon => 'Shared interests';

  @override
  String get tasteNone =>
      'Rate the same dishes or restaurants to compare tastes.';

  @override
  String get tasteDiscover =>
      'Rate dishes and restaurants to discover people with similar tastes.';

  @override
  String get tasteDishes => 'Shared dishes';

  @override
  String get tastePlaces => 'Shared restaurants';

  @override
  String get tasteYou => 'You';

  @override
  String get tastePeer => 'Them';

  @override
  String get tasteAbout =>
      'Compare public ratings and food posts. A percentage appears after five shared ratings.';

  @override
  String get tastePrivacy =>
      'Let others compare your public ratings and food posts. Your saves and diet stay private.';

  @override
  String get tasteFailed => 'Taste Match is unavailable right now.';

  @override
  String tasteShared(int count) {
    return 'Ratings in common · $count';
  }

  @override
  String get tasteEstimate => 'Estimated match';

  @override
  String get tasteDetails => 'See your comparison';

  @override
  String tasteTopics(int count) {
    return 'Food interests in common · $count';
  }

  @override
  String get pickTitle => 'What should I eat?';

  @override
  String get pickHint => 'Find a dish you’ll love';

  @override
  String get pickCraving => 'What are you craving?';

  @override
  String get pickMany => 'Choose one or more, or let us surprise you.';

  @override
  String get pickComfort => 'Comfort food';

  @override
  String get pickLight => 'Something light';

  @override
  String get pickPizza => 'Pizza & pasta';

  @override
  String get pickExplore => 'Something new';

  @override
  String get pickCoffee => 'Coffee & drinks';

  @override
  String get pickSweet => 'Something sweet';

  @override
  String get pickStreet => 'Street food';

  @override
  String get pickSurprise => 'Surprise me';

  @override
  String get pickQuick => 'Just pick for me';

  @override
  String get pickBudget => 'Budget per dish';

  @override
  String get pickUnder => 'Under 100';

  @override
  String get pickAny => 'No preference';

  @override
  String get pickWhere => 'Where are you eating?';

  @override
  String get pickArea => 'Area or branch';

  @override
  String get pickAnywhere => 'Anywhere';

  @override
  String get pickNear => 'Near me · 5 km';

  @override
  String get pickNoGps => 'No verified map pins yet. Choose an area instead.';

  @override
  String get pickGpsFail =>
      'Location unavailable. Choose an area or try again.';

  @override
  String get pickFilters => 'More filters';

  @override
  String get pickMeal => 'Meal';

  @override
  String get pickMorning => 'Breakfast';

  @override
  String get pickLunch => 'Lunch';

  @override
  String get pickDinner => 'Dinner';

  @override
  String get pickDiet =>
      'These options apply to the restaurant. Confirm the ingredients of each dish before ordering.';

  @override
  String get pickNoHours => 'No confirmed hours yet';

  @override
  String get pickFind => 'Find my picks';

  @override
  String get pickNext => 'Continue';

  @override
  String get pickBest => 'Your best match';

  @override
  String get pickTry => 'Worth exploring';

  @override
  String get pickDifferent => 'Unexpected pick';

  @override
  String get pickReason => 'Matches your craving';

  @override
  String get pickMenu => 'From the restaurant’s menu';

  @override
  String get pickPeer => 'Highly rated by someone with similar taste';

  @override
  String get pickBookmark => 'Based on your saved dishes and places';

  @override
  String get pickPicks => 'Your picks';

  @override
  String get pickView => 'View dish';

  @override
  String get pickMore => 'Show me something else';

  @override
  String get pickEdit => 'Change filters';

  @override
  String get pickSave => 'Save dish';

  @override
  String get pickRemove => 'Remove saved dish';

  @override
  String get pickSaved => 'Saved dishes';

  @override
  String get pickEmptySaved => 'Tap the bookmark on a dish to keep it here.';

  @override
  String get pickEmpty => 'No dishes match those filters yet.';

  @override
  String get pickStrict =>
      'Prices, hours and dietary details must be listed to match a filter.';

  @override
  String get pickError => 'Couldn’t load the menus. Please try again.';

  @override
  String get pickSaveError => 'Couldn’t update your saved dishes.';

  @override
  String pickDistance(String km) {
    return '$km km away';
  }

  @override
  String get passportTitle => 'Food passport';

  @override
  String get passportHint => 'Your visits, dishes and monthly recap';

  @override
  String get passportBadge => 'Founding Foodie';

  @override
  String get passportPlaces => 'Restaurants';

  @override
  String get passportDishes => 'Dishes';

  @override
  String get passportAreas => 'Neighborhoods';

  @override
  String get passportLog => 'Log a visit';

  @override
  String get passportStamp => 'Stamp passport';

  @override
  String get passportWhen => 'Visit date';

  @override
  String get passportDish => 'Dish tried (optional)';

  @override
  String get passportPaid => 'Paid in EGP (optional)';

  @override
  String get passportInvalid =>
      'Enter a valid amount with up to two decimal places.';

  @override
  String get passportArea => 'Neighborhood (optional)';

  @override
  String get passportCuisine => 'Cuisine (optional)';

  @override
  String get passportRate => 'Your rating (optional)';

  @override
  String get passportSaved => 'Passport stamped';

  @override
  String get passportSync => 'Sync this visit';

  @override
  String get passportPrivate =>
      'Save privately to your account, including the amount paid.';

  @override
  String get passportLocal => 'This visit stays on this device.';

  @override
  String get passportError => 'Couldn’t update your passport. Please retry.';

  @override
  String get passportOffline =>
      'Some activity couldn’t load. Only local visits are shown.';

  @override
  String get passportEmpty => 'Your first stamp awaits';

  @override
  String get passportIntro =>
      'Visit a restaurant and log it here. Your reviews and tagged posts add stamps automatically.';

  @override
  String get passportExplore => 'Explore nearby spots';

  @override
  String get passportStamps => 'Stamps';

  @override
  String get passportMap => 'Food map';

  @override
  String get passportRecap => 'Recap';

  @override
  String get passportFavorites => 'Favorite cuisines';

  @override
  String get passportDistricts => 'Neighborhoods explored';

  @override
  String get passportNoArea =>
      'Add a neighborhood to your next stamp to unlock an area.';

  @override
  String get passportNoDish => 'Log a dish or rate a menu item to see it here.';

  @override
  String get passportNoPins =>
      'Visited spots appear here once their locations are verified.';

  @override
  String get passportPins => 'Only verified locations are shown.';

  @override
  String get passportMonth => 'Your month in food';

  @override
  String get passportTop => 'Top spot';

  @override
  String get passportBest => 'Top cuisine';

  @override
  String get passportSpent => 'Logged spending';

  @override
  String get passportNew => 'New neighborhoods';

  @override
  String get passportShare => 'Share recap';

  @override
  String get passportFailed => 'Couldn’t share the recap. Try again.';

  @override
  String get passportUnknown => 'Date unavailable';

  @override
  String get passportNoMonth =>
      'Log a dated visit for your first monthly recap.';

  @override
  String get passportNoCuisine =>
      'Add a cuisine to a visit to see your favorites.';

  @override
  String get passportOpen => 'Tap to open';

  @override
  String get passportClose => 'Close passport';

  @override
  String get passportIdentity => 'Identity';

  @override
  String get passportHolder => 'Holder';

  @override
  String get passportNumber => 'Passport no.';

  @override
  String get passportIssued => 'Date of issue';

  @override
  String get passportHome => 'Top neighborhood';

  @override
  String get passportFirst => 'First stamp goes here';

  @override
  String get passportFirstAction => 'Stamp your first table';

  @override
  String get passportInspect => 'Open restaurant';

  @override
  String get passportManifest => 'Tasting manifest';

  @override
  String get passportVisas => 'Exploration visas';

  @override
  String get passportAtlas => 'Food atlas';

  @override
  String get passportPass => 'Boarding pass';

  @override
  String get passportPostcard => 'Share postcard';

  @override
  String get passportVolume => 'Personal edition';

  @override
  String get passportEntry => 'Entry';

  @override
  String get passportTurn => 'Turn the page';
}
