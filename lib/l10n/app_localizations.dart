import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @activityPostLike.
  ///
  /// In en, this message translates to:
  /// **'{name} liked your post'**
  String activityPostLike(String name);

  /// No description provided for @activityPostComment.
  ///
  /// In en, this message translates to:
  /// **'{name} commented on your post'**
  String activityPostComment(String name);

  /// No description provided for @activityPostReply.
  ///
  /// In en, this message translates to:
  /// **'{name} replied to your comment'**
  String activityPostReply(String name);

  /// No description provided for @postPhotoPosition.
  ///
  /// In en, this message translates to:
  /// **'Photo {index} of {count}'**
  String postPhotoPosition(int index, int count);

  /// No description provided for @postVideoPosition.
  ///
  /// In en, this message translates to:
  /// **'Video {index} of {count}'**
  String postVideoPosition(int index, int count);

  /// No description provided for @loadingContent.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loadingContent;

  /// No description provided for @profileNamePreview.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get profileNamePreview;

  /// No description provided for @profileHandlePreview.
  ///
  /// In en, this message translates to:
  /// **'@username'**
  String get profileHandlePreview;

  /// No description provided for @profileNoSharedEmail.
  ///
  /// In en, this message translates to:
  /// **'No email shared'**
  String get profileNoSharedEmail;

  /// No description provided for @profileEmailMissing.
  ///
  /// In en, this message translates to:
  /// **'{provider} didn\'t share an email. You can add a public contact later.'**
  String profileEmailMissing(String provider);

  /// No description provided for @profileEmailConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected to your {provider} account 🔒'**
  String profileEmailConnected(String provider);

  /// No description provided for @profileEmailLocked.
  ///
  /// In en, this message translates to:
  /// **'This email signs you in. Changing it needs verification, which isn\'t available yet.'**
  String get profileEmailLocked;

  /// No description provided for @profileOptionalEmail.
  ///
  /// In en, this message translates to:
  /// **'Optional, and never shown as your public contact.'**
  String get profileOptionalEmail;

  /// No description provided for @findMyTable.
  ///
  /// In en, this message translates to:
  /// **'Find my table'**
  String get findMyTable;

  /// No description provided for @recommendationsForYou.
  ///
  /// In en, this message translates to:
  /// **'Places for your tastes'**
  String get recommendationsForYou;

  /// No description provided for @recommendationsDiscover.
  ///
  /// In en, this message translates to:
  /// **'Places to discover'**
  String get recommendationsDiscover;

  /// No description provided for @recommendationsTaste.
  ///
  /// In en, this message translates to:
  /// **'Matches cuisines or food you chose'**
  String get recommendationsTaste;

  /// No description provided for @recommendationsFollowed.
  ///
  /// In en, this message translates to:
  /// **'You follow this restaurant'**
  String get recommendationsFollowed;

  /// No description provided for @recommendationsSaved.
  ///
  /// In en, this message translates to:
  /// **'You saved this restaurant'**
  String get recommendationsSaved;

  /// No description provided for @recommendationsLocal.
  ///
  /// In en, this message translates to:
  /// **'In an area you selected'**
  String get recommendationsLocal;

  /// No description provided for @recommendationsSimilar.
  ///
  /// In en, this message translates to:
  /// **'Similar cuisine to places you saved or followed'**
  String get recommendationsSimilar;

  /// No description provided for @recommendationsChecked.
  ///
  /// In en, this message translates to:
  /// **'Location or menu information checked'**
  String get recommendationsChecked;

  /// No description provided for @popularCommunityStories.
  ///
  /// In en, this message translates to:
  /// **'Popular community stories'**
  String get popularCommunityStories;

  /// No description provided for @collectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Collections'**
  String get collectionsTitle;

  /// No description provided for @collectionsAllSaved.
  ///
  /// In en, this message translates to:
  /// **'All saved places'**
  String get collectionsAllSaved;

  /// No description provided for @collectionsCreate.
  ///
  /// In en, this message translates to:
  /// **'New collection'**
  String get collectionsCreate;

  /// No description provided for @collectionsName.
  ///
  /// In en, this message translates to:
  /// **'Collection name'**
  String get collectionsName;

  /// No description provided for @collectionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Create your first collection'**
  String get collectionsEmpty;

  /// No description provided for @collectionsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Keep places together for whatever you’re planning.'**
  String get collectionsEmptyBody;

  /// No description provided for @collectionsNoSaved.
  ///
  /// In en, this message translates to:
  /// **'No saved places yet'**
  String get collectionsNoSaved;

  /// No description provided for @collectionsNoSavedBody.
  ///
  /// In en, this message translates to:
  /// **'Save a restaurant to find it here later.'**
  String get collectionsNoSavedBody;

  /// No description provided for @collectionsNoPlaces.
  ///
  /// In en, this message translates to:
  /// **'This collection is empty'**
  String get collectionsNoPlaces;

  /// No description provided for @collectionsNoPlacesBody.
  ///
  /// In en, this message translates to:
  /// **'Add a restaurant to start your list.'**
  String get collectionsNoPlacesBody;

  /// No description provided for @collectionsAddPlace.
  ///
  /// In en, this message translates to:
  /// **'Add restaurant'**
  String get collectionsAddPlace;

  /// No description provided for @collectionsRemovePlace.
  ///
  /// In en, this message translates to:
  /// **'Remove from collection'**
  String get collectionsRemovePlace;

  /// No description provided for @collectionsRename.
  ///
  /// In en, this message translates to:
  /// **'Rename collection'**
  String get collectionsRename;

  /// No description provided for @collectionsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete collection'**
  String get collectionsDelete;

  /// No description provided for @collectionsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the collection. The restaurants you bookmarked stay in All saved places.'**
  String get collectionsDeleteBody;

  /// No description provided for @collectionsError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update your collections'**
  String get collectionsError;

  /// No description provided for @collectionsRetryBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get collectionsRetryBody;

  /// No description provided for @collectionsAccountChanged.
  ///
  /// In en, this message translates to:
  /// **'The signed-in account changed. Reopen Collections to continue.'**
  String get collectionsAccountChanged;

  /// No description provided for @collectionsChanged.
  ///
  /// In en, this message translates to:
  /// **'This collection changed on another device. Review it and try again.'**
  String get collectionsChanged;

  /// No description provided for @collectionsFull.
  ///
  /// In en, this message translates to:
  /// **'This collection already has 100 restaurants.'**
  String get collectionsFull;

  /// No description provided for @collectionsPlaceCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0 {No places} =1 {1 place} other {{count} places}}'**
  String collectionsPlaceCount(int count);

  /// No description provided for @reviewOverall.
  ///
  /// In en, this message translates to:
  /// **'Overall rating'**
  String get reviewOverall;

  /// No description provided for @reviewYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get reviewYes;

  /// No description provided for @reviewNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get reviewNo;

  /// No description provided for @reviewTaste.
  ///
  /// In en, this message translates to:
  /// **'Taste'**
  String get reviewTaste;

  /// No description provided for @reviewValue.
  ///
  /// In en, this message translates to:
  /// **'Value for money'**
  String get reviewValue;

  /// No description provided for @reviewService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get reviewService;

  /// No description provided for @reviewAtmosphere.
  ///
  /// In en, this message translates to:
  /// **'Atmosphere'**
  String get reviewAtmosphere;

  /// No description provided for @reviewPortion.
  ///
  /// In en, this message translates to:
  /// **'Portion size'**
  String get reviewPortion;

  /// No description provided for @reviewOptionalDetails.
  ///
  /// In en, this message translates to:
  /// **'Add details (optional)'**
  String get reviewOptionalDetails;

  /// No description provided for @reviewNoScore.
  ///
  /// In en, this message translates to:
  /// **'Leave unrated'**
  String get reviewNoScore;

  /// No description provided for @reviewWouldRecommend.
  ///
  /// In en, this message translates to:
  /// **'Would you recommend this restaurant?'**
  String get reviewWouldRecommend;

  /// No description provided for @reviewRecommends.
  ///
  /// In en, this message translates to:
  /// **'Recommends this restaurant'**
  String get reviewRecommends;

  /// No description provided for @reviewWouldNotRecommend.
  ///
  /// In en, this message translates to:
  /// **'Would not recommend'**
  String get reviewWouldNotRecommend;

  /// No description provided for @reviewFromBusiness.
  ///
  /// In en, this message translates to:
  /// **'Review by a business account'**
  String get reviewFromBusiness;

  /// No description provided for @reviewSummaryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry the rating summary'**
  String get reviewSummaryRetry;

  /// No description provided for @editRestaurantReview.
  ///
  /// In en, this message translates to:
  /// **'Edit your review'**
  String get editRestaurantReview;

  /// No description provided for @restaurantUnrated.
  ///
  /// In en, this message translates to:
  /// **'Not yet rated'**
  String get restaurantUnrated;

  /// No description provided for @restaurantRatingCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1 {1 customer rating} other {{count} customer ratings}}'**
  String restaurantRatingCount(int count);

  /// No description provided for @restaurantRatingBucket.
  ///
  /// In en, this message translates to:
  /// **'{stars} out of 5, {count, plural, =1 {1 rating} other {{count} ratings}}'**
  String restaurantRatingBucket(int stars, int count);

  /// No description provided for @reviewSummaryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Customer rating summary is unavailable.'**
  String get reviewSummaryUnavailable;

  /// No description provided for @itemNoCustomerReviews.
  ///
  /// In en, this message translates to:
  /// **'No customer reviews yet.'**
  String get itemNoCustomerReviews;

  /// No description provided for @restaurantOwnStories.
  ///
  /// In en, this message translates to:
  /// **'From the restaurant'**
  String get restaurantOwnStories;

  /// No description provided for @reviewAspectScore.
  ///
  /// In en, this message translates to:
  /// **'{aspect} {score}/5'**
  String reviewAspectScore(String aspect, int score);

  /// No description provided for @restaurantReviewAverage.
  ///
  /// In en, this message translates to:
  /// **'Customer rating: {score} from {count, plural, =1 {1 customer review} other {{count} customer reviews}}'**
  String restaurantReviewAverage(String score, int count);

  /// No description provided for @guestBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse restaurants as a guest'**
  String get guestBrowse;

  /// No description provided for @guestSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Restaurant, neighborhood, or dish'**
  String get guestSearchHint;

  /// No description provided for @guestSaveSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to save this restaurant.'**
  String get guestSaveSignIn;

  /// No description provided for @guestReviewSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to write a review.'**
  String get guestReviewSignIn;

  /// No description provided for @guestSaveResume.
  ///
  /// In en, this message translates to:
  /// **'Save this restaurant?'**
  String get guestSaveResume;

  /// No description provided for @guestRating.
  ///
  /// In en, this message translates to:
  /// **'{rating} out of 5 stars'**
  String guestRating(int rating);

  /// No description provided for @discoveryClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get discoveryClearFilters;

  /// No description provided for @discoveryFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get discoveryFilters;

  /// No description provided for @discoveryFilterAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get discoveryFilterAny;

  /// No description provided for @discoveryCuisine.
  ///
  /// In en, this message translates to:
  /// **'Cuisine'**
  String get discoveryCuisine;

  /// No description provided for @discoveryCity.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get discoveryCity;

  /// No description provided for @discoveryNeighborhood.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood'**
  String get discoveryNeighborhood;

  /// No description provided for @discoveryAvailability.
  ///
  /// In en, this message translates to:
  /// **'Restaurant availability'**
  String get discoveryAvailability;

  /// No description provided for @discoveryOperating.
  ///
  /// In en, this message translates to:
  /// **'Operating'**
  String get discoveryOperating;

  /// No description provided for @discoveryTemporarilyClosed.
  ///
  /// In en, this message translates to:
  /// **'Temporarily closed'**
  String get discoveryTemporarilyClosed;

  /// No description provided for @discoveryPermanentlyClosed.
  ///
  /// In en, this message translates to:
  /// **'Permanently closed'**
  String get discoveryPermanentlyClosed;

  /// No description provided for @discoveryDining.
  ///
  /// In en, this message translates to:
  /// **'Dining options'**
  String get discoveryDining;

  /// No description provided for @discoveryDineIn.
  ///
  /// In en, this message translates to:
  /// **'Dine-in'**
  String get discoveryDineIn;

  /// No description provided for @discoveryTakeaway.
  ///
  /// In en, this message translates to:
  /// **'Takeaway'**
  String get discoveryTakeaway;

  /// No description provided for @discoveryDietary.
  ///
  /// In en, this message translates to:
  /// **'Dietary options'**
  String get discoveryDietary;

  /// No description provided for @discoveryVegan.
  ///
  /// In en, this message translates to:
  /// **'Vegan'**
  String get discoveryVegan;

  /// No description provided for @discoveryVegetarian.
  ///
  /// In en, this message translates to:
  /// **'Vegetarian'**
  String get discoveryVegetarian;

  /// No description provided for @discoveryHalal.
  ///
  /// In en, this message translates to:
  /// **'Halal'**
  String get discoveryHalal;

  /// No description provided for @discoveryGlutenFree.
  ///
  /// In en, this message translates to:
  /// **'Gluten-free'**
  String get discoveryGlutenFree;

  /// No description provided for @discoveryMenuBudget.
  ///
  /// In en, this message translates to:
  /// **'Lowest published menu-item price (EGP)'**
  String get discoveryMenuBudget;

  /// No description provided for @discoveryBudgetLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to {amount}'**
  String discoveryBudgetLimit(String amount);

  /// No description provided for @discoveryBudgetExplanation.
  ///
  /// In en, this message translates to:
  /// **'Uses the lowest published EGP menu-item price, not an average meal cost.'**
  String get discoveryBudgetExplanation;

  /// No description provided for @discoveryOpenNow.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get discoveryOpenNow;

  /// No description provided for @discoveryHoursEvidence.
  ///
  /// In en, this message translates to:
  /// **'Only listings with reviewed local opening schedules can match.'**
  String get discoveryHoursEvidence;

  /// No description provided for @discoveryApplyFilters.
  ///
  /// In en, this message translates to:
  /// **'Apply filters'**
  String get discoveryApplyFilters;

  /// No description provided for @discoveryFiltersEmpty.
  ///
  /// In en, this message translates to:
  /// **'No restaurants match these filters.'**
  String get discoveryFiltersEmpty;

  /// No description provided for @listingOpenNow.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get listingOpenNow;

  /// No description provided for @listingClosedNow.
  ///
  /// In en, this message translates to:
  /// **'Closed now'**
  String get listingClosedNow;

  /// No description provided for @dirCompleteMenu.
  ///
  /// In en, this message translates to:
  /// **'Menu marked complete by the restaurant'**
  String get dirCompleteMenu;

  /// No description provided for @telemetrySettings.
  ///
  /// In en, this message translates to:
  /// **'Analytics & diagnostics'**
  String get telemetrySettings;

  /// No description provided for @telemetryExplanation.
  ///
  /// In en, this message translates to:
  /// **'Both options are off by default. Your choices apply to this device and can be changed any time.'**
  String get telemetryExplanation;

  /// No description provided for @telemetryUsage.
  ///
  /// In en, this message translates to:
  /// **'Share usage analytics'**
  String get telemetryUsage;

  /// No description provided for @telemetryUsageDetail.
  ///
  /// In en, this message translates to:
  /// **'Share which features you use, such as opening menus or saving restaurants. Reports use an app installation identifier.'**
  String get telemetryUsageDetail;

  /// No description provided for @telemetryDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Share crash diagnostics'**
  String get telemetryDiagnostics;

  /// No description provided for @telemetryDiagnosticsDetail.
  ///
  /// In en, this message translates to:
  /// **'Share technical reports to help us reproduce crashes and app errors.'**
  String get telemetryDiagnosticsDetail;

  /// No description provided for @telemetryError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update this preference. Please try again.'**
  String get telemetryError;

  /// No description provided for @correctionTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggest a correction'**
  String get correctionTitle;

  /// No description provided for @correctionAddress.
  ///
  /// In en, this message translates to:
  /// **'Incorrect address'**
  String get correctionAddress;

  /// No description provided for @correctionPin.
  ///
  /// In en, this message translates to:
  /// **'Wrong map location'**
  String get correctionPin;

  /// No description provided for @correctionClosed.
  ///
  /// In en, this message translates to:
  /// **'Restaurant permanently closed'**
  String get correctionClosed;

  /// No description provided for @correctionHours.
  ///
  /// In en, this message translates to:
  /// **'Incorrect opening hours'**
  String get correctionHours;

  /// No description provided for @correctionMenu.
  ///
  /// In en, this message translates to:
  /// **'Outdated menu'**
  String get correctionMenu;

  /// No description provided for @correctionPrice.
  ///
  /// In en, this message translates to:
  /// **'Incorrect price'**
  String get correctionPrice;

  /// No description provided for @correctionDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate listing'**
  String get correctionDuplicate;

  /// No description provided for @correctionBranch.
  ///
  /// In en, this message translates to:
  /// **'Wrong branch information'**
  String get correctionBranch;

  /// No description provided for @correctionContact.
  ///
  /// In en, this message translates to:
  /// **'Incorrect contact details'**
  String get correctionContact;

  /// No description provided for @correctionPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Tell us what needs updating and include a public source if you have one. The Dishcrave team will review your suggestion.'**
  String get correctionPrivacy;

  /// No description provided for @correctionExplanation.
  ///
  /// In en, this message translates to:
  /// **'What should change?'**
  String get correctionExplanation;

  /// No description provided for @correctionSelect.
  ///
  /// In en, this message translates to:
  /// **'What is incorrect?'**
  String get correctionSelect;

  /// No description provided for @correctionSend.
  ///
  /// In en, this message translates to:
  /// **'Send suggestion'**
  String get correctionSend;

  /// No description provided for @correctionReceived.
  ///
  /// In en, this message translates to:
  /// **'Thanks. Your suggestion was sent for review.'**
  String get correctionReceived;

  /// No description provided for @correctionSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to suggest a correction.'**
  String get correctionSignIn;

  /// No description provided for @correctionApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve suggestion'**
  String get correctionApprove;

  /// No description provided for @correctionApplyVerified.
  ///
  /// In en, this message translates to:
  /// **'Apply verified change'**
  String get correctionApplyVerified;

  /// No description provided for @correctionVerifiedApplied.
  ///
  /// In en, this message translates to:
  /// **'Verified change applied'**
  String get correctionVerifiedApplied;

  /// No description provided for @correctionEditChange.
  ///
  /// In en, this message translates to:
  /// **'Edit verified change'**
  String get correctionEditChange;

  /// No description provided for @correctionCurrentListing.
  ///
  /// In en, this message translates to:
  /// **'Current branch details'**
  String get correctionCurrentListing;

  /// No description provided for @correctionLatitude.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get correctionLatitude;

  /// No description provided for @correctionLongitude.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get correctionLongitude;

  /// No description provided for @correctionUpdatedHours.
  ///
  /// In en, this message translates to:
  /// **'Updated opening hours'**
  String get correctionUpdatedHours;

  /// No description provided for @correctionOperatingStatus.
  ///
  /// In en, this message translates to:
  /// **'Operating status'**
  String get correctionOperatingStatus;

  /// No description provided for @correctionOperating.
  ///
  /// In en, this message translates to:
  /// **'Operating'**
  String get correctionOperating;

  /// No description provided for @correctionTemporarilyClosed.
  ///
  /// In en, this message translates to:
  /// **'Temporarily closed'**
  String get correctionTemporarilyClosed;

  /// No description provided for @correctionPermanentlyClosed.
  ///
  /// In en, this message translates to:
  /// **'Permanently closed'**
  String get correctionPermanentlyClosed;

  /// No description provided for @correctionEvidenceUrl.
  ///
  /// In en, this message translates to:
  /// **'Public evidence link'**
  String get correctionEvidenceUrl;

  /// No description provided for @correctionSourceType.
  ///
  /// In en, this message translates to:
  /// **'Source type'**
  String get correctionSourceType;

  /// No description provided for @correctionSourceOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official branch locator'**
  String get correctionSourceOfficial;

  /// No description provided for @correctionSourceOwner.
  ///
  /// In en, this message translates to:
  /// **'Business owner information'**
  String get correctionSourceOwner;

  /// No description provided for @correctionSourceMap.
  ///
  /// In en, this message translates to:
  /// **'Licensed map source'**
  String get correctionSourceMap;

  /// No description provided for @correctionSourceField.
  ///
  /// In en, this message translates to:
  /// **'On-site verification'**
  String get correctionSourceField;

  /// No description provided for @correctionConfidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence confidence'**
  String get correctionConfidence;

  /// No description provided for @correctionConfidenceHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get correctionConfidenceHigh;

  /// No description provided for @correctionConfidenceMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get correctionConfidenceMedium;

  /// No description provided for @correctionDateChecked.
  ///
  /// In en, this message translates to:
  /// **'Date checked'**
  String get correctionDateChecked;

  /// No description provided for @correctionAttestation.
  ///
  /// In en, this message translates to:
  /// **'I checked the source for this exact branch.'**
  String get correctionAttestation;

  /// No description provided for @correctionRequired.
  ///
  /// In en, this message translates to:
  /// **'Complete this field.'**
  String get correctionRequired;

  /// No description provided for @correctionReasonRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a reason for the decision.'**
  String get correctionReasonRequired;

  /// No description provided for @correctionInvalidCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Enter valid coordinates for the branch.'**
  String get correctionInvalidCoordinates;

  /// No description provided for @correctionInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a public HTTPS link.'**
  String get correctionInvalidUrl;

  /// No description provided for @correctionEvidenceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check that the evidence and values match this branch.'**
  String get correctionEvidenceInvalid;

  /// No description provided for @correctionReject.
  ///
  /// In en, this message translates to:
  /// **'Reject suggestion'**
  String get correctionReject;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @explore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get explore;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @activity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @forYou.
  ///
  /// In en, this message translates to:
  /// **'For you'**
  String get forYou;

  /// No description provided for @following.
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get following;

  /// No description provided for @follow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get follow;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get system;

  /// No description provided for @settingsAdminTools.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get settingsAdminTools;

  /// No description provided for @preferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @permissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissions;

  /// No description provided for @privacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// No description provided for @editPost.
  ///
  /// In en, this message translates to:
  /// **'Edit post'**
  String get editPost;

  /// No description provided for @deletePost.
  ///
  /// In en, this message translates to:
  /// **'Delete post'**
  String get deletePost;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @commentOptions.
  ///
  /// In en, this message translates to:
  /// **'Comment options'**
  String get commentOptions;

  /// No description provided for @editComment.
  ///
  /// In en, this message translates to:
  /// **'Edit comment'**
  String get editComment;

  /// No description provided for @deleteComment.
  ///
  /// In en, this message translates to:
  /// **'Delete comment'**
  String get deleteComment;

  /// No description provided for @deleteCommentTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this comment?'**
  String get deleteCommentTitle;

  /// No description provided for @deleteCommentWarning.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get deleteCommentWarning;

  /// No description provided for @commentWait.
  ///
  /// In en, this message translates to:
  /// **'The ten-minute editing period has ended. You can still delete your comment.'**
  String get commentWait;

  /// No description provided for @commentChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update this comment. Please try again.'**
  String get commentChangeFailed;

  /// No description provided for @commentEdited.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get commentEdited;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @profileReadFailed.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t load your profile. Check your connection and try again.'**
  String get profileReadFailed;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @caption.
  ///
  /// In en, this message translates to:
  /// **'Caption'**
  String get caption;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @posts.
  ///
  /// In en, this message translates to:
  /// **'Posts'**
  String get posts;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @places.
  ///
  /// In en, this message translates to:
  /// **'Places'**
  String get places;

  /// No description provided for @comments.
  ///
  /// In en, this message translates to:
  /// **'Around the table'**
  String get comments;

  /// No description provided for @reply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get reply;

  /// No description provided for @addComment.
  ///
  /// In en, this message translates to:
  /// **'Add a comment…'**
  String get addComment;

  /// No description provided for @writeReply.
  ///
  /// In en, this message translates to:
  /// **'Write a reply…'**
  String get writeReply;

  /// No description provided for @conversation.
  ///
  /// In en, this message translates to:
  /// **'Join the conversation'**
  String get conversation;

  /// No description provided for @viewComments.
  ///
  /// In en, this message translates to:
  /// **'View comments & replies'**
  String get viewComments;

  /// No description provided for @startConversation.
  ///
  /// In en, this message translates to:
  /// **'Start the conversation'**
  String get startConversation;

  /// No description provided for @sendComment.
  ///
  /// In en, this message translates to:
  /// **'Send comment'**
  String get sendComment;

  /// No description provided for @likeComment.
  ///
  /// In en, this message translates to:
  /// **'Like comment'**
  String get likeComment;

  /// No description provided for @unlikeComment.
  ///
  /// In en, this message translates to:
  /// **'Unlike comment'**
  String get unlikeComment;

  /// No description provided for @likePost.
  ///
  /// In en, this message translates to:
  /// **'Like post'**
  String get likePost;

  /// No description provided for @unlikePost.
  ///
  /// In en, this message translates to:
  /// **'Unlike post'**
  String get unlikePost;

  /// No description provided for @sharePost.
  ///
  /// In en, this message translates to:
  /// **'Share post'**
  String get sharePost;

  /// No description provided for @savePost.
  ///
  /// In en, this message translates to:
  /// **'Save post'**
  String get savePost;

  /// No description provided for @unsavePost.
  ///
  /// In en, this message translates to:
  /// **'Unsave post'**
  String get unsavePost;

  /// No description provided for @postOptions.
  ///
  /// In en, this message translates to:
  /// **'Post options'**
  String get postOptions;

  /// No description provided for @yourStory.
  ///
  /// In en, this message translates to:
  /// **'Your food story'**
  String get yourStory;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get login;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get logout;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @bio.
  ///
  /// In en, this message translates to:
  /// **'Bio'**
  String get bio;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @google.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get google;

  /// No description provided for @apple.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get apple;

  /// No description provided for @guest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get guest;

  /// No description provided for @forgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgot;

  /// No description provided for @chooseMedia.
  ///
  /// In en, this message translates to:
  /// **'Choose media'**
  String get chooseMedia;

  /// No description provided for @addMore.
  ///
  /// In en, this message translates to:
  /// **'Add more'**
  String get addMore;

  /// No description provided for @previewPost.
  ///
  /// In en, this message translates to:
  /// **'Preview post'**
  String get previewPost;

  /// No description provided for @publishStory.
  ///
  /// In en, this message translates to:
  /// **'Publish story'**
  String get publishStory;

  /// No description provided for @foodCategory.
  ///
  /// In en, this message translates to:
  /// **'Food category'**
  String get foodCategory;

  /// No description provided for @hashtags.
  ///
  /// In en, this message translates to:
  /// **'Hashtags'**
  String get hashtags;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @pasta.
  ///
  /// In en, this message translates to:
  /// **'Pasta'**
  String get pasta;

  /// No description provided for @pizza.
  ///
  /// In en, this message translates to:
  /// **'Pizza'**
  String get pizza;

  /// No description provided for @burgers.
  ///
  /// In en, this message translates to:
  /// **'Burgers'**
  String get burgers;

  /// No description provided for @sushi.
  ///
  /// In en, this message translates to:
  /// **'Sushi'**
  String get sushi;

  /// No description provided for @dessert.
  ///
  /// In en, this message translates to:
  /// **'Dessert'**
  String get dessert;

  /// No description provided for @coffee.
  ///
  /// In en, this message translates to:
  /// **'Coffee'**
  String get coffee;

  /// No description provided for @other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get other;

  /// No description provided for @deleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this post?'**
  String get deleteTitle;

  /// No description provided for @deleteWarning.
  ///
  /// In en, this message translates to:
  /// **'Your post, comments and media will be removed. This cannot be undone.'**
  String get deleteWarning;

  /// No description provided for @editWindow.
  ///
  /// In en, this message translates to:
  /// **'Available for 10 minutes after publishing'**
  String get editWindow;

  /// No description provided for @deleted.
  ///
  /// In en, this message translates to:
  /// **'Post deleted.'**
  String get deleted;

  /// No description provided for @noRecent.
  ///
  /// In en, this message translates to:
  /// **'No recent posts'**
  String get noRecent;

  /// No description provided for @newStories.
  ///
  /// In en, this message translates to:
  /// **'New food stories will appear here.'**
  String get newStories;

  /// No description provided for @profileUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This profile is unavailable.'**
  String get profileUnavailable;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} minutes ago'**
  String minutesAgo(int count);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} hours ago'**
  String hoursAgo(int count);

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} days ago'**
  String daysAgo(int count);

  /// No description provided for @ui0.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get ui0;

  /// No description provided for @ui1.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get ui1;

  /// No description provided for @ui2.
  ///
  /// In en, this message translates to:
  /// **'Add item manually'**
  String get ui2;

  /// No description provided for @ui3.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get ui3;

  /// No description provided for @ui4.
  ///
  /// In en, this message translates to:
  /// **'Amount paid (EGP, optional)'**
  String get ui4;

  /// No description provided for @ui5.
  ///
  /// In en, this message translates to:
  /// **'Analyzing your menu…'**
  String get ui5;

  /// No description provided for @ui6.
  ///
  /// In en, this message translates to:
  /// **'At the table'**
  String get ui6;

  /// No description provided for @ui7.
  ///
  /// In en, this message translates to:
  /// **'Business phone'**
  String get ui7;

  /// No description provided for @ui8.
  ///
  /// In en, this message translates to:
  /// **'Business username'**
  String get ui8;

  /// No description provided for @ui9.
  ///
  /// In en, this message translates to:
  /// **'Camera, photos, and notifications.'**
  String get ui9;

  /// No description provided for @ui10.
  ///
  /// In en, this message translates to:
  /// **'Cancel reply'**
  String get ui10;

  /// No description provided for @ui11.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ui11;

  /// No description provided for @ui12.
  ///
  /// In en, this message translates to:
  /// **'Catering or events contact'**
  String get ui12;

  /// No description provided for @ui13.
  ///
  /// In en, this message translates to:
  /// **'Choose a place and recommend a meal'**
  String get ui13;

  /// No description provided for @ui14.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get ui14;

  /// No description provided for @ui15.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get ui15;

  /// No description provided for @ui16.
  ///
  /// In en, this message translates to:
  /// **'Clear the search or choose another category.'**
  String get ui16;

  /// No description provided for @ui17.
  ///
  /// In en, this message translates to:
  /// **'Close this sheet and try again.'**
  String get ui17;

  /// No description provided for @ui18.
  ///
  /// In en, this message translates to:
  /// **'Comment on post'**
  String get ui18;

  /// No description provided for @ui19.
  ///
  /// In en, this message translates to:
  /// **'Comments unavailable'**
  String get ui19;

  /// No description provided for @ui20.
  ///
  /// In en, this message translates to:
  /// **'Continue with phone'**
  String get ui20;

  /// No description provided for @ui21.
  ///
  /// In en, this message translates to:
  /// **'Could not load comments'**
  String get ui21;

  /// No description provided for @ui22.
  ///
  /// In en, this message translates to:
  /// **'Country code'**
  String get ui22;

  /// No description provided for @ui23.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get ui23;

  /// No description provided for @ui24.
  ///
  /// In en, this message translates to:
  /// **'Create food post'**
  String get ui24;

  /// No description provided for @ui25.
  ///
  /// In en, this message translates to:
  /// **'Discover creators'**
  String get ui25;

  /// No description provided for @ui26.
  ///
  /// In en, this message translates to:
  /// **'Discover food'**
  String get ui26;

  /// No description provided for @ui27.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get ui27;

  /// No description provided for @ui28.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get ui28;

  /// No description provided for @ui29.
  ///
  /// In en, this message translates to:
  /// **'Edit item'**
  String get ui29;

  /// No description provided for @ui30.
  ///
  /// In en, this message translates to:
  /// **'Follow a few creators to see their food stories here.'**
  String get ui30;

  /// No description provided for @ui31.
  ///
  /// In en, this message translates to:
  /// **'Followers, likes, and comments. Optional.'**
  String get ui31;

  /// No description provided for @ui32.
  ///
  /// In en, this message translates to:
  /// **'Food story'**
  String get ui32;

  /// No description provided for @ui33.
  ///
  /// In en, this message translates to:
  /// **'Food, people, places…'**
  String get ui33;

  /// No description provided for @ui34.
  ///
  /// In en, this message translates to:
  /// **'Good food.\nBetter together.'**
  String get ui34;

  /// No description provided for @ui35.
  ///
  /// In en, this message translates to:
  /// **'Highlights or awards'**
  String get ui35;

  /// No description provided for @ui36.
  ///
  /// In en, this message translates to:
  /// **'Instagram or other social link'**
  String get ui36;

  /// No description provided for @ui37.
  ///
  /// In en, this message translates to:
  /// **'Keep the good places close'**
  String get ui37;

  /// No description provided for @ui38.
  ///
  /// In en, this message translates to:
  /// **'Let\'s Set Things Up! 🚀'**
  String get ui38;

  /// No description provided for @ui39.
  ///
  /// In en, this message translates to:
  /// **'Location (optional)'**
  String get ui39;

  /// No description provided for @ui40.
  ///
  /// In en, this message translates to:
  /// **'Make this feed your own'**
  String get ui40;

  /// No description provided for @ui41.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get ui41;

  /// No description provided for @ui42.
  ///
  /// In en, this message translates to:
  /// **'Maybe Later'**
  String get ui42;

  /// No description provided for @ui43.
  ///
  /// In en, this message translates to:
  /// **'Media unavailable. Check your internet connection and try again.'**
  String get ui43;

  /// No description provided for @ui44.
  ///
  /// In en, this message translates to:
  /// **'Menu updated!'**
  String get ui44;

  /// No description provided for @ui45.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood or city'**
  String get ui45;

  /// No description provided for @ui46.
  ///
  /// In en, this message translates to:
  /// **'No creators found'**
  String get ui46;

  /// No description provided for @ui47.
  ///
  /// In en, this message translates to:
  /// **'No nearby matches'**
  String get ui47;

  /// No description provided for @ui48.
  ///
  /// In en, this message translates to:
  /// **'No places found'**
  String get ui48;

  /// No description provided for @ui49.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get ui49;

  /// No description provided for @ui50.
  ///
  /// In en, this message translates to:
  /// **'Official business name'**
  String get ui50;

  /// No description provided for @ui51.
  ///
  /// In en, this message translates to:
  /// **'Official website'**
  String get ui51;

  /// No description provided for @ui52.
  ///
  /// In en, this message translates to:
  /// **'On this phone'**
  String get ui52;

  /// No description provided for @playFeedVideo.
  ///
  /// In en, this message translates to:
  /// **'Play video'**
  String get playFeedVideo;

  /// No description provided for @videoReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay video'**
  String get videoReplay;

  /// No description provided for @videoMute.
  ///
  /// In en, this message translates to:
  /// **'Mute video'**
  String get videoMute;

  /// No description provided for @videoUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute video'**
  String get videoUnmute;

  /// No description provided for @videoExit.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get videoExit;

  /// No description provided for @videoSeek.
  ///
  /// In en, this message translates to:
  /// **'Seek video'**
  String get videoSeek;

  /// No description provided for @videoBuffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering video'**
  String get videoBuffering;

  /// No description provided for @videoRemaining.
  ///
  /// In en, this message translates to:
  /// **'Time remaining'**
  String get videoRemaining;

  /// No description provided for @videoDuration.
  ///
  /// In en, this message translates to:
  /// **'Video duration'**
  String get videoDuration;

  /// No description provided for @pauseFeedVideo.
  ///
  /// In en, this message translates to:
  /// **'Pause video'**
  String get pauseFeedVideo;

  /// No description provided for @ui53.
  ///
  /// In en, this message translates to:
  /// **'Open video'**
  String get ui53;

  /// No description provided for @ui54.
  ///
  /// In en, this message translates to:
  /// **'Other preference'**
  String get ui54;

  /// No description provided for @ui55.
  ///
  /// In en, this message translates to:
  /// **'Owner\'s note'**
  String get ui55;

  /// No description provided for @ui56.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get ui56;

  /// No description provided for @ui57.
  ///
  /// In en, this message translates to:
  /// **'Price (EGP)'**
  String get ui57;

  /// No description provided for @ui58.
  ///
  /// In en, this message translates to:
  /// **'Profile settings'**
  String get ui58;

  /// No description provided for @ui59.
  ///
  /// In en, this message translates to:
  /// **'Public business email'**
  String get ui59;

  /// No description provided for @ui60.
  ///
  /// In en, this message translates to:
  /// **'Public contact email'**
  String get ui60;

  /// No description provided for @ui61.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get ui61;

  /// No description provided for @ui62.
  ///
  /// In en, this message translates to:
  /// **'Reservation or ordering link'**
  String get ui62;

  /// No description provided for @ui63.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get ui63;

  /// No description provided for @ui64.
  ///
  /// In en, this message translates to:
  /// **'Save a restaurant while you explore.'**
  String get ui64;

  /// No description provided for @ui65.
  ///
  /// In en, this message translates to:
  /// **'Save recommendation'**
  String get ui65;

  /// No description provided for @ui66.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get ui66;

  /// No description provided for @ui67.
  ///
  /// In en, this message translates to:
  /// **'Scan menu'**
  String get ui67;

  /// No description provided for @ui68.
  ///
  /// In en, this message translates to:
  /// **'Scan your menu'**
  String get ui68;

  /// No description provided for @ui69.
  ///
  /// In en, this message translates to:
  /// **'Send verification code'**
  String get ui69;

  /// No description provided for @ui70.
  ///
  /// In en, this message translates to:
  /// **'Share up to six photos and videos'**
  String get ui70;

  /// No description provided for @ui71.
  ///
  /// In en, this message translates to:
  /// **'Share your experience'**
  String get ui71;

  /// No description provided for @ui72.
  ///
  /// In en, this message translates to:
  /// **'Short bio'**
  String get ui72;

  /// No description provided for @ui73.
  ///
  /// In en, this message translates to:
  /// **'Sign in to join the conversation.'**
  String get ui73;

  /// No description provided for @ui74.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Dishcrave?'**
  String get ui74;

  /// No description provided for @ui75.
  ///
  /// In en, this message translates to:
  /// **'Signature dish'**
  String get ui75;

  /// No description provided for @ui76.
  ///
  /// In en, this message translates to:
  /// **'Social link'**
  String get ui76;

  /// No description provided for @ui77.
  ///
  /// In en, this message translates to:
  /// **'Stay'**
  String get ui77;

  /// No description provided for @ui78.
  ///
  /// In en, this message translates to:
  /// **'Street address'**
  String get ui78;

  /// No description provided for @ui79.
  ///
  /// In en, this message translates to:
  /// **'Tag a restaurant (optional)'**
  String get ui79;

  /// No description provided for @ui80.
  ///
  /// In en, this message translates to:
  /// **'Tagline'**
  String get ui80;

  /// No description provided for @ui81.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get ui81;

  /// No description provided for @ui82.
  ///
  /// In en, this message translates to:
  /// **'Tap Create to share your first food photo or video.'**
  String get ui82;

  /// No description provided for @ui83.
  ///
  /// In en, this message translates to:
  /// **'Tap to review this meal'**
  String get ui83;

  /// No description provided for @ui84.
  ///
  /// In en, this message translates to:
  /// **'Tell us what made it memorable…'**
  String get ui84;

  /// No description provided for @ui85.
  ///
  /// In en, this message translates to:
  /// **'Tell us your other preference'**
  String get ui85;

  /// No description provided for @ui86.
  ///
  /// In en, this message translates to:
  /// **'Try a different cuisine or clear your search.'**
  String get ui86;

  /// No description provided for @ui87.
  ///
  /// In en, this message translates to:
  /// **'Try another name or username.'**
  String get ui87;

  /// No description provided for @ui88.
  ///
  /// In en, this message translates to:
  /// **'Try another search, or share a food discovery of your own.'**
  String get ui88;

  /// No description provided for @ui89.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get ui89;

  /// No description provided for @ui90.
  ///
  /// In en, this message translates to:
  /// **'Website or food blog'**
  String get ui90;

  /// No description provided for @ui91.
  ///
  /// In en, this message translates to:
  /// **'What do you love?'**
  String get ui91;

  /// No description provided for @ui92.
  ///
  /// In en, this message translates to:
  /// **'What kind of place is it?'**
  String get ui92;

  /// No description provided for @ui93.
  ///
  /// In en, this message translates to:
  /// **'What would you recommend?'**
  String get ui93;

  /// No description provided for @ui94.
  ///
  /// In en, this message translates to:
  /// **'What’s on your table?'**
  String get ui94;

  /// No description provided for @ui95.
  ///
  /// In en, this message translates to:
  /// **'Which meal?'**
  String get ui95;

  /// No description provided for @ui96.
  ///
  /// In en, this message translates to:
  /// **'Write restaurant review'**
  String get ui96;

  /// No description provided for @ui97.
  ///
  /// In en, this message translates to:
  /// **'You can sign back in with the same account. Stories saved only on this phone stay here.'**
  String get ui97;

  /// No description provided for @ui98.
  ///
  /// In en, this message translates to:
  /// **'Your recommendation matters'**
  String get ui98;

  /// No description provided for @ui99.
  ///
  /// In en, this message translates to:
  /// **'Your story'**
  String get ui99;

  /// No description provided for @ui100.
  ///
  /// In en, this message translates to:
  /// **'Your table, your stories'**
  String get ui100;

  /// No description provided for @ui101.
  ///
  /// In en, this message translates to:
  /// **'A little quiet, for now'**
  String get ui101;

  /// No description provided for @ui102.
  ///
  /// In en, this message translates to:
  /// **'AI Menu Scanner'**
  String get ui102;

  /// No description provided for @ui103.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get ui103;

  /// No description provided for @ui104.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get ui104;

  /// No description provided for @ui105.
  ///
  /// In en, this message translates to:
  /// **'Creators'**
  String get ui105;

  /// No description provided for @onboardDiscoverTitle.
  ///
  /// In en, this message translates to:
  /// **'A world worth\ntasting.'**
  String get onboardDiscoverTitle;

  /// No description provided for @onboardShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Every plate\nhas a story.'**
  String get onboardShareTitle;

  /// No description provided for @onboardConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Find your\nkind of people.'**
  String get onboardConnectTitle;

  /// No description provided for @onboardExploreTitle.
  ///
  /// In en, this message translates to:
  /// **'Follow your\ncravings.'**
  String get onboardExploreTitle;

  /// No description provided for @onboardDiscoverBody.
  ///
  /// In en, this message translates to:
  /// **'Discover extraordinary food, little neighborhood gems, and the stories behind every plate.'**
  String get onboardDiscoverBody;

  /// No description provided for @onboardShareBody.
  ///
  /// In en, this message translates to:
  /// **'Capture the first bite. Share your photos, videos, and the places you can’t stop talking about.'**
  String get onboardShareBody;

  /// No description provided for @onboardConnectBody.
  ///
  /// In en, this message translates to:
  /// **'Follow curious eaters and passionate creators. There’s always room for one more at this table.'**
  String get onboardConnectBody;

  /// No description provided for @onboardExploreBody.
  ///
  /// In en, this message translates to:
  /// **'Save the dishes you love. Explore new cuisines. Let a little curiosity lead you somewhere delicious.'**
  String get onboardExploreBody;

  /// No description provided for @storyHeading.
  ///
  /// In en, this message translates to:
  /// **'A story worth sharing.'**
  String get storyHeading;

  /// No description provided for @storyBody.
  ///
  /// In en, this message translates to:
  /// **'The first bite. The perfect light. Your point of view.'**
  String get storyBody;

  /// No description provided for @storyBusinessHeading.
  ///
  /// In en, this message translates to:
  /// **'Create a restaurant story'**
  String get storyBusinessHeading;

  /// No description provided for @storyBusinessCaption.
  ///
  /// In en, this message translates to:
  /// **'Showcase a dish, share an offer, or announce what’s new.'**
  String get storyBusinessCaption;

  /// No description provided for @storyTagProduct.
  ///
  /// In en, this message translates to:
  /// **'Tag a menu item (optional)'**
  String get storyTagProduct;

  /// No description provided for @storyLocationMissing.
  ///
  /// In en, this message translates to:
  /// **'This restaurant hasn’t added a public location yet.'**
  String get storyLocationMissing;

  /// No description provided for @storyChooseBusiness.
  ///
  /// In en, this message translates to:
  /// **'Choose a restaurant you manage'**
  String get storyChooseBusiness;

  /// No description provided for @storyDraftIdentityMismatch.
  ///
  /// In en, this message translates to:
  /// **'This saved draft belongs to a different publishing identity and has been kept.'**
  String get storyDraftIdentityMismatch;

  /// No description provided for @storyLegacyTagRemoval.
  ///
  /// In en, this message translates to:
  /// **'Saving this edit removes the previous restaurant tag from this story.'**
  String get storyLegacyTagRemoval;

  /// No description provided for @addStory.
  ///
  /// In en, this message translates to:
  /// **'Add Story'**
  String get addStory;

  /// No description provided for @storyPostingAs.
  ///
  /// In en, this message translates to:
  /// **'Posting as {restaurant}'**
  String storyPostingAs(String restaurant);

  /// No description provided for @storyBusinessLoading.
  ///
  /// In en, this message translates to:
  /// **'Checking restaurant access. Try Create again in a moment.'**
  String get storyBusinessLoading;

  /// No description provided for @storyBusinessUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Select a verified restaurant you manage to publish a business story.'**
  String get storyBusinessUnavailable;

  /// No description provided for @storyReviewPersonalOnly.
  ///
  /// In en, this message translates to:
  /// **'Switch to your personal profile to write a review.'**
  String get storyReviewPersonalOnly;

  /// No description provided for @storyRecoverOlderDraft.
  ///
  /// In en, this message translates to:
  /// **'Recover an older draft'**
  String get storyRecoverOlderDraft;

  /// No description provided for @storyRecoverOlderDraftBody.
  ///
  /// In en, this message translates to:
  /// **'This draft was saved without a publishing identity. Recover it into the composer you have open now?'**
  String get storyRecoverOlderDraftBody;

  /// No description provided for @storyRecoverDraft.
  ///
  /// In en, this message translates to:
  /// **'Recover draft'**
  String get storyRecoverDraft;

  /// No description provided for @storyDraftSaveError.
  ///
  /// In en, this message translates to:
  /// **'Your draft could not be saved on this device. Try again.'**
  String get storyDraftSaveError;

  /// No description provided for @storyPublishError.
  ///
  /// In en, this message translates to:
  /// **'Could not publish this story. Your draft is still here.'**
  String get storyPublishError;

  /// No description provided for @storyPublished.
  ///
  /// In en, this message translates to:
  /// **'Your story is published.'**
  String get storyPublished;

  /// No description provided for @storySavedLocally.
  ///
  /// In en, this message translates to:
  /// **'Your story is saved on this device.'**
  String get storySavedLocally;

  /// No description provided for @sixMedia.
  ///
  /// In en, this message translates to:
  /// **'Up to 6 photos and videos, in any mix'**
  String get sixMedia;

  /// No description provided for @reorder.
  ///
  /// In en, this message translates to:
  /// **'Drag to arrange your story'**
  String get reorder;

  /// No description provided for @previewHeading.
  ///
  /// In en, this message translates to:
  /// **'One last look'**
  String get previewHeading;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing your story…'**
  String get preparing;

  /// No description provided for @foodStory.
  ///
  /// In en, this message translates to:
  /// **'Food story'**
  String get foodStory;

  /// No description provided for @noRestaurant.
  ///
  /// In en, this message translates to:
  /// **'No restaurant'**
  String get noRestaurant;

  /// No description provided for @limitReached.
  ///
  /// In en, this message translates to:
  /// **'Limit reached'**
  String get limitReached;

  /// No description provided for @accountInfo.
  ///
  /// In en, this message translates to:
  /// **'Your name, role, and tastes are saved with your Dishcrave account when you are signed in.'**
  String get accountInfo;

  /// No description provided for @privacyInfo.
  ///
  /// In en, this message translates to:
  /// **'Your profile is private. Published posts and comments are shared with signed-in community members.'**
  String get privacyInfo;

  /// No description provided for @discoverBadge.
  ///
  /// In en, this message translates to:
  /// **'Discover something delicious'**
  String get discoverBadge;

  /// No description provided for @shareBadge.
  ///
  /// In en, this message translates to:
  /// **'Share a little joy'**
  String get shareBadge;

  /// No description provided for @connectBadge.
  ///
  /// In en, this message translates to:
  /// **'Good food brings us together'**
  String get connectBadge;

  /// No description provided for @exploreBadge.
  ///
  /// In en, this message translates to:
  /// **'Your next favorite awaits'**
  String get exploreBadge;

  /// No description provided for @deleteFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not delete this post. Please retry.'**
  String get deleteFailure;

  /// No description provided for @profileFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Your changes are still here.'**
  String get profileFailure;

  /// No description provided for @editExpired.
  ///
  /// In en, this message translates to:
  /// **'The ten-minute editing period has ended. Your text has been preserved.'**
  String get editExpired;

  /// No description provided for @editConflict.
  ///
  /// In en, this message translates to:
  /// **'This post changed on another device. Copy your changes, then reopen the latest version.'**
  String get editConflict;

  /// No description provided for @uploadInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Upload interrupted. Your draft is saved. Check your connection and retry.'**
  String get uploadInterrupted;

  /// No description provided for @mediaNetwork.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the media service. Check your internet connection and try again.'**
  String get mediaNetwork;

  /// No description provided for @sendFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not send. Your text is still here; try again.'**
  String get sendFailure;

  /// No description provided for @likeFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not save this like. Try again.'**
  String get likeFailure;

  /// No description provided for @followers.
  ///
  /// In en, this message translates to:
  /// **'Followers'**
  String get followers;

  /// No description provided for @replayIntro.
  ///
  /// In en, this message translates to:
  /// **'Replay introduction'**
  String get replayIntro;

  /// No description provided for @likesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1 {1 like} other {{count} likes}}'**
  String likesCount(int count);

  /// No description provided for @completion0.
  ///
  /// In en, this message translates to:
  /// **'A few little permissions help us serve up the best experience. You\'re always in control!'**
  String get completion0;

  /// No description provided for @completion1.
  ///
  /// In en, this message translates to:
  /// **'A place to gather, discover, and come back for one more bite.'**
  String get completion1;

  /// No description provided for @completion2.
  ///
  /// In en, this message translates to:
  /// **'A post can have up to 6 photos and videos.'**
  String get completion2;

  /// No description provided for @completion3.
  ///
  /// In en, this message translates to:
  /// **'Add a caption to tell your food story.'**
  String get completion3;

  /// No description provided for @completion4.
  ///
  /// In en, this message translates to:
  /// **'Add a cover photo'**
  String get completion4;

  /// No description provided for @completion5.
  ///
  /// In en, this message translates to:
  /// **'Around your table.'**
  String get completion5;

  /// No description provided for @completion6.
  ///
  /// In en, this message translates to:
  /// **'Ask about the dish or share a recommendation.'**
  String get completion6;

  /// No description provided for @completion7.
  ///
  /// In en, this message translates to:
  /// **'Be the first to add a review. Reviews stay on this phone until places are connected.'**
  String get completion7;

  /// No description provided for @completion8.
  ///
  /// In en, this message translates to:
  /// **'Bring something to the table'**
  String get completion8;

  /// No description provided for @completion9.
  ///
  /// In en, this message translates to:
  /// **'Changes could not be saved on this device.'**
  String get completion9;

  /// No description provided for @completion10.
  ///
  /// In en, this message translates to:
  /// **'Check your email for password reset instructions.'**
  String get completion10;

  /// No description provided for @completion11.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo or video first.'**
  String get completion11;

  /// No description provided for @completion12.
  ///
  /// In en, this message translates to:
  /// **'Choose the meal you are reviewing.'**
  String get completion12;

  /// No description provided for @completion13.
  ///
  /// In en, this message translates to:
  /// **'Clear the search or choose another category.'**
  String get completion13;

  /// No description provided for @completion14.
  ///
  /// In en, this message translates to:
  /// **'Connecting to community posts. Pull down to retry if your connection was interrupted.'**
  String get completion14;

  /// No description provided for @completion15.
  ///
  /// In en, this message translates to:
  /// **'Conversations, connections, and little moments.'**
  String get completion15;

  /// No description provided for @completion16.
  ///
  /// In en, this message translates to:
  /// **'Could not access camera or photos. Check permissions in Settings.'**
  String get completion16;

  /// No description provided for @completion17.
  ///
  /// In en, this message translates to:
  /// **'Could not open your photo library. Check access in Settings.'**
  String get completion17;

  /// No description provided for @completion18.
  ///
  /// In en, this message translates to:
  /// **'Could not recover your media. Please select it again.'**
  String get completion18;

  /// No description provided for @completion19.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get completion19;

  /// No description provided for @completion20.
  ///
  /// In en, this message translates to:
  /// **'Demo neighborhood · Illustrative locations'**
  String get completion20;

  /// No description provided for @completion21.
  ///
  /// In en, this message translates to:
  /// **'Each of these is optional. Dishcrave still opens if you leave them off.'**
  String get completion21;

  /// No description provided for @completion22.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount paid.'**
  String get completion22;

  /// No description provided for @completion23.
  ///
  /// In en, this message translates to:
  /// **'Fictional critic · Demo post'**
  String get completion23;

  /// No description provided for @completion24.
  ///
  /// In en, this message translates to:
  /// **'Find your people. Share your table.\nThere’s a whole world to taste.'**
  String get completion24;

  /// No description provided for @completion25.
  ///
  /// In en, this message translates to:
  /// **'Follow your appetite.'**
  String get completion25;

  /// No description provided for @completion26.
  ///
  /// In en, this message translates to:
  /// **'Good taste takes you places.'**
  String get completion26;

  /// No description provided for @completion27.
  ///
  /// In en, this message translates to:
  /// **'Let\'s Make Dishcrave Even Better! 🍽️'**
  String get completion27;

  /// No description provided for @completion28.
  ///
  /// In en, this message translates to:
  /// **'Likes, comments, new followers and mentions will appear here.'**
  String get completion28;

  /// No description provided for @completion29.
  ///
  /// In en, this message translates to:
  /// **'Menu items · Prices in EGP'**
  String get completion29;

  /// No description provided for @completion30.
  ///
  /// In en, this message translates to:
  /// **'Nearby tables'**
  String get completion30;

  /// No description provided for @completion31.
  ///
  /// In en, this message translates to:
  /// **'No nearby matches'**
  String get completion31;

  /// No description provided for @completion32.
  ///
  /// In en, this message translates to:
  /// **'Open video'**
  String get completion32;

  /// No description provided for @completion33.
  ///
  /// In en, this message translates to:
  /// **'Or continue with'**
  String get completion33;

  /// No description provided for @completion34.
  ///
  /// In en, this message translates to:
  /// **'Our AI is reading items, categories,\nand prices from your menu.'**
  String get completion34;

  /// No description provided for @completion35.
  ///
  /// In en, this message translates to:
  /// **'Sample place'**
  String get completion35;

  /// No description provided for @completion36.
  ///
  /// In en, this message translates to:
  /// **'Scan a Menu with AI'**
  String get completion36;

  /// No description provided for @completion37.
  ///
  /// In en, this message translates to:
  /// **'Select at least one item to add.'**
  String get completion37;

  /// No description provided for @completion38.
  ///
  /// In en, this message translates to:
  /// **'Sharing is unavailable. Please try again.'**
  String get completion38;

  /// No description provided for @completion39.
  ///
  /// In en, this message translates to:
  /// **'Sign in with\nyour number.'**
  String get completion39;

  /// No description provided for @completion40.
  ///
  /// In en, this message translates to:
  /// **'Supports printed menus, handwritten menus,\nand digital menu boards.'**
  String get completion40;

  /// No description provided for @completion41.
  ///
  /// In en, this message translates to:
  /// **'Swipe up here for a fresh mix of trending and recent stories.'**
  String get completion41;

  /// No description provided for @completion42.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of your restaurant menu and our AI will extract all items with prices automatically.'**
  String get completion42;

  /// No description provided for @completion43.
  ///
  /// In en, this message translates to:
  /// **'Type in an item the scanner missed'**
  String get completion43;

  /// No description provided for @completion44.
  ///
  /// In en, this message translates to:
  /// **'Verify your\nnumber.'**
  String get completion44;

  /// No description provided for @completion45.
  ///
  /// In en, this message translates to:
  /// **'Where did you eat?'**
  String get completion45;

  /// No description provided for @completion46.
  ///
  /// In en, this message translates to:
  /// **'Write a few words about your experience.'**
  String get completion46;

  /// No description provided for @completion47.
  ///
  /// In en, this message translates to:
  /// **'Go to your dashboard to register your restaurant or request access to an existing listing.'**
  String get completion47;

  /// No description provided for @completion48.
  ///
  /// In en, this message translates to:
  /// **'Your choices shape the For you feed.'**
  String get completion48;

  /// No description provided for @completion49.
  ///
  /// In en, this message translates to:
  /// **'Stay connected to the internet until your post is published.'**
  String get completion49;

  /// No description provided for @completion50.
  ///
  /// In en, this message translates to:
  /// **'Hey there, foodie! 👋'**
  String get completion50;

  /// No description provided for @completion51.
  ///
  /// In en, this message translates to:
  /// **'Before we start discovering delicious things together, let\'s get to know you.'**
  String get completion51;

  /// No description provided for @completion52.
  ///
  /// In en, this message translates to:
  /// **'What\'s your flavor? 🍽️'**
  String get completion52;

  /// No description provided for @completion53.
  ///
  /// In en, this message translates to:
  /// **'Every foodie has a story. How will you use Dishcrave?'**
  String get completion53;

  /// No description provided for @completion54.
  ///
  /// In en, this message translates to:
  /// **'Let\'s give your taste some personality 🍽️'**
  String get completion54;

  /// No description provided for @completion55.
  ///
  /// In en, this message translates to:
  /// **'Your name and photo already came with you. Change anything that doesn\'t feel like you.'**
  String get completion55;

  /// No description provided for @completion56.
  ///
  /// In en, this message translates to:
  /// **'What makes your taste buds dance? 🌮'**
  String get completion56;

  /// No description provided for @completion57.
  ///
  /// In en, this message translates to:
  /// **'Pick as many as you like. You can change these later.'**
  String get completion57;

  /// No description provided for @completion58.
  ///
  /// In en, this message translates to:
  /// **'What kind of food critic are you? ⭐'**
  String get completion58;

  /// No description provided for @completion59.
  ///
  /// In en, this message translates to:
  /// **'This describes your style. It never blocks an honest review.'**
  String get completion59;

  /// No description provided for @completion60.
  ///
  /// In en, this message translates to:
  /// **'Where does your food adventure begin? 📍'**
  String get completion60;

  /// No description provided for @completion61.
  ///
  /// In en, this message translates to:
  /// **'Search for a city or neighborhood. Location access isn\'t required.'**
  String get completion61;

  /// No description provided for @completion62.
  ///
  /// In en, this message translates to:
  /// **'Stay connected 🔗'**
  String get completion62;

  /// No description provided for @completion63.
  ///
  /// In en, this message translates to:
  /// **'Add the links you want people to see. Your sign-in email stays private.'**
  String get completion63;

  /// No description provided for @completion64.
  ///
  /// In en, this message translates to:
  /// **'Let\'s put your spot on the map! 📍'**
  String get completion64;

  /// No description provided for @completion65.
  ///
  /// In en, this message translates to:
  /// **'Your personal account stays separate from the business.'**
  String get completion65;

  /// No description provided for @completion66.
  ///
  /// In en, this message translates to:
  /// **'What\'s cooking? 🍕'**
  String get completion66;

  /// No description provided for @completion67.
  ///
  /// In en, this message translates to:
  /// **'Tell people what to expect before they visit.'**
  String get completion67;

  /// No description provided for @completion68.
  ///
  /// In en, this message translates to:
  /// **'Help foodies find you! 🗺️'**
  String get completion68;

  /// No description provided for @completion69.
  ///
  /// In en, this message translates to:
  /// **'An address and hours are enough to start. A map pin arrives with the restaurant service.'**
  String get completion69;

  /// No description provided for @completion70.
  ///
  /// In en, this message translates to:
  /// **'Every great bite has a story ❤️'**
  String get completion70;

  /// No description provided for @completion71.
  ///
  /// In en, this message translates to:
  /// **'Tell everyone what makes your place worth craving.'**
  String get completion71;

  /// No description provided for @completion72.
  ///
  /// In en, this message translates to:
  /// **'Let\'s get people through your door! 🚀'**
  String get completion72;

  /// No description provided for @completion73.
  ///
  /// In en, this message translates to:
  /// **'Links open your own site or booking page. Dishcrave doesn\'t take reservations in the app yet.'**
  String get completion73;

  /// No description provided for @completion74.
  ///
  /// In en, this message translates to:
  /// **'Favorite cuisines'**
  String get completion74;

  /// No description provided for @completion75.
  ///
  /// In en, this message translates to:
  /// **'Dietary preferences'**
  String get completion75;

  /// No description provided for @completion76.
  ///
  /// In en, this message translates to:
  /// **'Preferred price range'**
  String get completion76;

  /// No description provided for @completion77.
  ///
  /// In en, this message translates to:
  /// **'The food critic'**
  String get completion77;

  /// No description provided for @completion78.
  ///
  /// In en, this message translates to:
  /// **'The business owner'**
  String get completion78;

  /// No description provided for @completion79.
  ///
  /// In en, this message translates to:
  /// **'I\'m here for the food!'**
  String get completion79;

  /// No description provided for @completion80.
  ///
  /// In en, this message translates to:
  /// **'I\'m serving something special!'**
  String get completion80;

  /// No description provided for @completion81.
  ///
  /// In en, this message translates to:
  /// **'I love discovering hidden gems, sharing honest reviews, and finding my next favorite bite.'**
  String get completion81;

  /// No description provided for @completion82.
  ///
  /// In en, this message translates to:
  /// **'I own a restaurant, café, bakery, or food business and want people to discover what makes it special.'**
  String get completion82;

  /// No description provided for @completion83.
  ///
  /// In en, this message translates to:
  /// **'Let\'s keep going'**
  String get completion83;

  /// No description provided for @completion84.
  ///
  /// In en, this message translates to:
  /// **'Go to my business dashboard'**
  String get completion84;

  /// No description provided for @completion85.
  ///
  /// In en, this message translates to:
  /// **'Let\'s explore 🍔'**
  String get completion85;

  /// No description provided for @completion86.
  ///
  /// In en, this message translates to:
  /// **'Food critic'**
  String get completion86;

  /// No description provided for @completion87.
  ///
  /// In en, this message translates to:
  /// **'Edit food personality'**
  String get completion87;

  /// No description provided for @completion88.
  ///
  /// In en, this message translates to:
  /// **'Edit business details'**
  String get completion88;

  /// No description provided for @completion89.
  ///
  /// In en, this message translates to:
  /// **'Your food personality is part of your Dishcrave profile. Update your tastes anytime!'**
  String get completion89;

  /// No description provided for @option0.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get option0;

  /// No description provided for @option1.
  ///
  /// In en, this message translates to:
  /// **'Egyptian'**
  String get option1;

  /// No description provided for @option2.
  ///
  /// In en, this message translates to:
  /// **'Asian'**
  String get option2;

  /// No description provided for @option3.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get option3;

  /// No description provided for @option4.
  ///
  /// In en, this message translates to:
  /// **'Mexican'**
  String get option4;

  /// No description provided for @option5.
  ///
  /// In en, this message translates to:
  /// **'American'**
  String get option5;

  /// No description provided for @option6.
  ///
  /// In en, this message translates to:
  /// **'Seafood'**
  String get option6;

  /// No description provided for @option7.
  ///
  /// In en, this message translates to:
  /// **'Street food'**
  String get option7;

  /// No description provided for @option8.
  ///
  /// In en, this message translates to:
  /// **'Desserts'**
  String get option8;

  /// No description provided for @option9.
  ///
  /// In en, this message translates to:
  /// **'Bakery'**
  String get option9;

  /// No description provided for @option10.
  ///
  /// In en, this message translates to:
  /// **'Grill'**
  String get option10;

  /// No description provided for @option11.
  ///
  /// In en, this message translates to:
  /// **'Everything Goes!'**
  String get option11;

  /// No description provided for @option12.
  ///
  /// In en, this message translates to:
  /// **'Vegetarian'**
  String get option12;

  /// No description provided for @option13.
  ///
  /// In en, this message translates to:
  /// **'Vegan'**
  String get option13;

  /// No description provided for @option14.
  ///
  /// In en, this message translates to:
  /// **'Halal'**
  String get option14;

  /// No description provided for @option15.
  ///
  /// In en, this message translates to:
  /// **'Gluten-free'**
  String get option15;

  /// No description provided for @option16.
  ///
  /// In en, this message translates to:
  /// **'Taste & quality'**
  String get option16;

  /// No description provided for @option17.
  ///
  /// In en, this message translates to:
  /// **'Value for money'**
  String get option17;

  /// No description provided for @option18.
  ///
  /// In en, this message translates to:
  /// **'Presentation'**
  String get option18;

  /// No description provided for @option19.
  ///
  /// In en, this message translates to:
  /// **'Atmosphere'**
  String get option19;

  /// No description provided for @option20.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get option20;

  /// No description provided for @option21.
  ///
  /// In en, this message translates to:
  /// **'Hidden gems'**
  String get option21;

  /// No description provided for @option22.
  ///
  /// In en, this message translates to:
  /// **'Portion size'**
  String get option22;

  /// No description provided for @option23.
  ///
  /// In en, this message translates to:
  /// **'Brutally honest 🎯'**
  String get option23;

  /// No description provided for @option24.
  ///
  /// In en, this message translates to:
  /// **'You say what the plate deserves.'**
  String get option24;

  /// No description provided for @option25.
  ///
  /// In en, this message translates to:
  /// **'Positive vibes 🍽️'**
  String get option25;

  /// No description provided for @option26.
  ///
  /// In en, this message translates to:
  /// **'You look for what is worth craving.'**
  String get option26;

  /// No description provided for @option27.
  ///
  /// In en, this message translates to:
  /// **'Detailed storyteller 📖'**
  String get option27;

  /// No description provided for @option28.
  ///
  /// In en, this message translates to:
  /// **'You write the meal as a scene.'**
  String get option28;

  /// No description provided for @option29.
  ///
  /// In en, this message translates to:
  /// **'Quick & simple ⚡'**
  String get option29;

  /// No description provided for @option30.
  ///
  /// In en, this message translates to:
  /// **'A few true lines, then the next bite.'**
  String get option30;

  /// No description provided for @option31.
  ///
  /// In en, this message translates to:
  /// **'Budget bites'**
  String get option31;

  /// No description provided for @option32.
  ///
  /// In en, this message translates to:
  /// **'Casual dining'**
  String get option32;

  /// No description provided for @option33.
  ///
  /// In en, this message translates to:
  /// **'Treat yourself'**
  String get option33;

  /// No description provided for @option34.
  ///
  /// In en, this message translates to:
  /// **'Fine dining'**
  String get option34;

  /// No description provided for @option35.
  ///
  /// In en, this message translates to:
  /// **'Restaurant'**
  String get option35;

  /// No description provided for @option36.
  ///
  /// In en, this message translates to:
  /// **'Café'**
  String get option36;

  /// No description provided for @option37.
  ///
  /// In en, this message translates to:
  /// **'Food truck'**
  String get option37;

  /// No description provided for @option38.
  ///
  /// In en, this message translates to:
  /// **'Street stall'**
  String get option38;

  /// No description provided for @option39.
  ///
  /// In en, this message translates to:
  /// **'Cozy & chill'**
  String get option39;

  /// No description provided for @option40.
  ///
  /// In en, this message translates to:
  /// **'Date night'**
  String get option40;

  /// No description provided for @option41.
  ///
  /// In en, this message translates to:
  /// **'Family-friendly'**
  String get option41;

  /// No description provided for @option42.
  ///
  /// In en, this message translates to:
  /// **'Trendy & social'**
  String get option42;

  /// No description provided for @option43.
  ///
  /// In en, this message translates to:
  /// **'Outdoor dining'**
  String get option43;

  /// No description provided for @option44.
  ///
  /// In en, this message translates to:
  /// **'Quick bites'**
  String get option44;

  /// No description provided for @option45.
  ///
  /// In en, this message translates to:
  /// **'Dine-in'**
  String get option45;

  /// No description provided for @option46.
  ///
  /// In en, this message translates to:
  /// **'Takeout'**
  String get option46;

  /// No description provided for @option47.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get option47;

  /// No description provided for @option48.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get option48;

  /// No description provided for @option49.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get option49;

  /// No description provided for @option50.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get option50;

  /// No description provided for @option51.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get option51;

  /// No description provided for @option52.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get option52;

  /// No description provided for @option53.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get option53;

  /// No description provided for @option54.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get option54;

  /// No description provided for @option55.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get option55;

  /// No description provided for @option56.
  ///
  /// In en, this message translates to:
  /// **'Add the name people should call you.'**
  String get option56;

  /// No description provided for @option57.
  ///
  /// In en, this message translates to:
  /// **'Choose a username with 3–24 letters, numbers, dots, or underscores.'**
  String get option57;

  /// No description provided for @option58.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email, or leave it blank.'**
  String get option58;

  /// No description provided for @option59.
  ///
  /// In en, this message translates to:
  /// **'Choose how you will use Dishcrave.'**
  String get option59;

  /// No description provided for @option60.
  ///
  /// In en, this message translates to:
  /// **'Add the name on your sign.'**
  String get option60;

  /// No description provided for @option61.
  ///
  /// In en, this message translates to:
  /// **'Choose a business username with 3–24 letters, numbers, dots, or underscores.'**
  String get option61;

  /// No description provided for @option62.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number.'**
  String get option62;

  /// No description provided for @option63.
  ///
  /// In en, this message translates to:
  /// **'Enter your name.'**
  String get option63;

  /// No description provided for @option64.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get option64;

  /// No description provided for @option65.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get option65;

  /// No description provided for @option66.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get option66;

  /// No description provided for @option67.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get option67;

  /// No description provided for @option68.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get option68;

  /// No description provided for @option69.
  ///
  /// In en, this message translates to:
  /// **'Use 3–24 letters, numbers, dots or underscores.'**
  String get option69;

  /// No description provided for @option70.
  ///
  /// In en, this message translates to:
  /// **'Profile photo'**
  String get option70;

  /// No description provided for @option71.
  ///
  /// In en, this message translates to:
  /// **'Business logo'**
  String get option71;

  /// No description provided for @option72.
  ///
  /// In en, this message translates to:
  /// **'Cover photo'**
  String get option72;

  /// No description provided for @option73.
  ///
  /// In en, this message translates to:
  /// **'Business photos'**
  String get option73;

  /// No description provided for @option74.
  ///
  /// In en, this message translates to:
  /// **'What matters to you'**
  String get option74;

  /// No description provided for @option75.
  ///
  /// In en, this message translates to:
  /// **'Opening hours'**
  String get option75;

  /// No description provided for @option76.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get option76;

  /// No description provided for @option77.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get option77;

  /// No description provided for @option78.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get option78;

  /// No description provided for @option79.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood'**
  String get option79;

  /// No description provided for @static0.
  ///
  /// In en, this message translates to:
  /// **'12:00–23:00 or Closed'**
  String get static0;

  /// No description provided for @static1.
  ///
  /// In en, this message translates to:
  /// **'Chasing the best burgers in town 🍔 | Honest bites, happy nights.'**
  String get static1;

  /// No description provided for @static2.
  ///
  /// In en, this message translates to:
  /// **'Freshly baked happiness, served daily 🥐'**
  String get static2;

  /// No description provided for @static3.
  ///
  /// In en, this message translates to:
  /// **'Professional pizza enthusiast 🍕'**
  String get static3;

  /// No description provided for @static4.
  ///
  /// In en, this message translates to:
  /// **'This build is not connected to Firebase yet, so sign-in cannot create an account.'**
  String get static4;

  /// No description provided for @static5.
  ///
  /// In en, this message translates to:
  /// **'This is a sample restaurant from the original Dishcrave collection. Browse food stories and save it for inspiration. Verified locations, opening hours, and live community ratings will arrive with the restaurant service.'**
  String get static5;

  /// No description provided for @static6.
  ///
  /// In en, this message translates to:
  /// **'We’ll send you a verification code. Real SMS needs a paid Firebase plan, so use the test number 1000000000 and code 123456 for now.'**
  String get static6;

  /// No description provided for @remaining0.
  ///
  /// In en, this message translates to:
  /// **'Business details'**
  String get remaining0;

  /// No description provided for @remaining1.
  ///
  /// In en, this message translates to:
  /// **'Food personality'**
  String get remaining1;

  /// No description provided for @remaining2.
  ///
  /// In en, this message translates to:
  /// **'Price range'**
  String get remaining2;

  /// No description provided for @remaining3.
  ///
  /// In en, this message translates to:
  /// **'What matters'**
  String get remaining3;

  /// No description provided for @remaining4.
  ///
  /// In en, this message translates to:
  /// **'Review personality'**
  String get remaining4;

  /// No description provided for @remaining5.
  ///
  /// In en, this message translates to:
  /// **'Business type'**
  String get remaining5;

  /// No description provided for @remaining6.
  ///
  /// In en, this message translates to:
  /// **'Food category'**
  String get remaining6;

  /// No description provided for @remaining7.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get remaining7;

  /// No description provided for @remaining8.
  ///
  /// In en, this message translates to:
  /// **'Business city'**
  String get remaining8;

  /// No description provided for @remaining9.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get remaining9;

  /// No description provided for @remaining10.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get remaining10;

  /// No description provided for @remaining11.
  ///
  /// In en, this message translates to:
  /// **'Your style'**
  String get remaining11;

  /// No description provided for @remaining12.
  ///
  /// In en, this message translates to:
  /// **'Your links'**
  String get remaining12;

  /// No description provided for @remaining13.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get remaining13;

  /// No description provided for @remaining14.
  ///
  /// In en, this message translates to:
  /// **'Business stays unverified'**
  String get remaining14;

  /// No description provided for @remaining15.
  ///
  /// In en, this message translates to:
  /// **'City or neighborhood'**
  String get remaining15;

  /// No description provided for @last0.
  ///
  /// In en, this message translates to:
  /// **'Business'**
  String get last0;

  /// No description provided for @last1.
  ///
  /// In en, this message translates to:
  /// **'A seat at the table.'**
  String get last1;

  /// No description provided for @last2.
  ///
  /// In en, this message translates to:
  /// **'Find your way back.'**
  String get last2;

  /// No description provided for @last3.
  ///
  /// In en, this message translates to:
  /// **'Welcome back.'**
  String get last3;

  /// No description provided for @last4.
  ///
  /// In en, this message translates to:
  /// **'Start your food story.'**
  String get last4;

  /// No description provided for @last5.
  ///
  /// In en, this message translates to:
  /// **'Enter your account email to request a reset link.'**
  String get last5;

  /// No description provided for @last6.
  ///
  /// In en, this message translates to:
  /// **'Your next discovery is waiting.'**
  String get last6;

  /// No description provided for @last7.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get last7;

  /// No description provided for @last8.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get last8;

  /// No description provided for @last9.
  ///
  /// In en, this message translates to:
  /// **'Phone verification'**
  String get last9;

  /// No description provided for @last10.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get last10;

  /// No description provided for @last11.
  ///
  /// In en, this message translates to:
  /// **'Username unavailable'**
  String get last11;

  /// No description provided for @last12.
  ///
  /// In en, this message translates to:
  /// **'Your profile could not be saved. Your details are still here.'**
  String get last12;

  /// No description provided for @replyingTo.
  ///
  /// In en, this message translates to:
  /// **'Replying to {name}'**
  String replyingTo(String name);

  /// No description provided for @hostedBy.
  ///
  /// In en, this message translates to:
  /// **'Hosted by {name}. A business stays unverified until Dishcrave confirms it.'**
  String hostedBy(String name);

  /// No description provided for @closerLook.
  ///
  /// In en, this message translates to:
  /// **'Worth a closer look'**
  String get closerLook;

  /// No description provided for @bizDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get bizDashboard;

  /// No description provided for @bizSetup.
  ///
  /// In en, this message translates to:
  /// **'Set up your restaurant'**
  String get bizSetup;

  /// No description provided for @renamePending.
  ///
  /// In en, this message translates to:
  /// **'Name submitted for review. Your current name stays visible until approval.'**
  String get renamePending;

  /// No description provided for @renameRequests.
  ///
  /// In en, this message translates to:
  /// **'Name changes'**
  String get renameRequests;

  /// No description provided for @proposedName.
  ///
  /// In en, this message translates to:
  /// **'Proposed name: {name}'**
  String proposedName(Object name);

  /// No description provided for @bizName.
  ///
  /// In en, this message translates to:
  /// **'Restaurant name'**
  String get bizName;

  /// No description provided for @bizCategory.
  ///
  /// In en, this message translates to:
  /// **'Business category'**
  String get bizCategory;

  /// No description provided for @bizDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get bizDescription;

  /// No description provided for @bizEmail.
  ///
  /// In en, this message translates to:
  /// **'Business email'**
  String get bizEmail;

  /// No description provided for @bizPhone.
  ///
  /// In en, this message translates to:
  /// **'Business phone'**
  String get bizPhone;

  /// No description provided for @bizApplicant.
  ///
  /// In en, this message translates to:
  /// **'Owner or manager name'**
  String get bizApplicant;

  /// No description provided for @bizAddress.
  ///
  /// In en, this message translates to:
  /// **'Restaurant address'**
  String get bizAddress;

  /// No description provided for @bizLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get bizLocation;

  /// No description provided for @bizEvidence.
  ///
  /// In en, this message translates to:
  /// **'Ownership evidence: registration details or a verifiable business reference'**
  String get bizEvidence;

  /// No description provided for @bizHours.
  ///
  /// In en, this message translates to:
  /// **'Opening hours'**
  String get bizHours;

  /// No description provided for @bizLogo.
  ///
  /// In en, this message translates to:
  /// **'Choose restaurant logo'**
  String get bizLogo;

  /// No description provided for @bizCover.
  ///
  /// In en, this message translates to:
  /// **'Choose cover photo'**
  String get bizCover;

  /// No description provided for @bizMenus.
  ///
  /// In en, this message translates to:
  /// **'Choose menu images (up to 6)'**
  String get bizMenus;

  /// No description provided for @bizReview.
  ///
  /// In en, this message translates to:
  /// **'Review application'**
  String get bizReview;

  /// No description provided for @bizSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit for verification'**
  String get bizSubmit;

  /// No description provided for @bizDraft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get bizDraft;

  /// No description provided for @bizAlmost.
  ///
  /// In en, this message translates to:
  /// **'You’re almost there!'**
  String get bizAlmost;

  /// No description provided for @bizSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Your business profile has been created and submitted for verification.'**
  String get bizSubmitted;

  /// No description provided for @bizPending.
  ///
  /// In en, this message translates to:
  /// **'Verification pending'**
  String get bizPending;

  /// No description provided for @bizApproved.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get bizApproved;

  /// No description provided for @bizRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get bizRejected;

  /// No description provided for @bizChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes requested'**
  String get bizChanges;

  /// No description provided for @bizGo.
  ///
  /// In en, this message translates to:
  /// **'Go to Dashboard'**
  String get bizGo;

  /// No description provided for @bizGreeting.
  ///
  /// In en, this message translates to:
  /// **'Here’s how your restaurant is doing.'**
  String get bizGreeting;

  /// No description provided for @bizViews.
  ///
  /// In en, this message translates to:
  /// **'Profile views'**
  String get bizViews;

  /// No description provided for @bizSaves.
  ///
  /// In en, this message translates to:
  /// **'Restaurant saves'**
  String get bizSaves;

  /// No description provided for @bizTagged.
  ///
  /// In en, this message translates to:
  /// **'Tagged posts'**
  String get bizTagged;

  /// No description provided for @bizDirections.
  ///
  /// In en, this message translates to:
  /// **'Directions taps'**
  String get bizDirections;

  /// No description provided for @bizMentions.
  ///
  /// In en, this message translates to:
  /// **'Recent mentions'**
  String get bizMentions;

  /// No description provided for @bizTop.
  ///
  /// In en, this message translates to:
  /// **'Top posts'**
  String get bizTop;

  /// No description provided for @bizFeedback.
  ///
  /// In en, this message translates to:
  /// **'Customer feedback'**
  String get bizFeedback;

  /// No description provided for @bizEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit restaurant profile'**
  String get bizEdit;

  /// No description provided for @demoStories.
  ///
  /// In en, this message translates to:
  /// **'Stories'**
  String get demoStories;

  /// No description provided for @demoReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get demoReviews;

  /// No description provided for @demoAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get demoAbout;

  /// No description provided for @bizMenu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get bizMenu;

  /// No description provided for @bizPhotos.
  ///
  /// In en, this message translates to:
  /// **'Restaurant photos'**
  String get bizPhotos;

  /// No description provided for @bizNoData.
  ///
  /// In en, this message translates to:
  /// **'No activity yet'**
  String get bizNoData;

  /// No description provided for @bizLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load this information. Try again.'**
  String get bizLoadError;

  /// No description provided for @bizSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Check your details and connection, then retry.'**
  String get bizSaveError;

  /// No description provided for @bizRequired.
  ///
  /// In en, this message translates to:
  /// **'Please complete this field'**
  String get bizRequired;

  /// No description provided for @bizMediaRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a logo and cover image before submitting.'**
  String get bizMediaRequired;

  /// No description provided for @bizAdmin.
  ///
  /// In en, this message translates to:
  /// **'Business verification'**
  String get bizAdmin;

  /// No description provided for @bizApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get bizApprove;

  /// No description provided for @bizReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get bizReject;

  /// No description provided for @bizRequestChanges.
  ///
  /// In en, this message translates to:
  /// **'Request changes'**
  String get bizRequestChanges;

  /// No description provided for @bizNote.
  ///
  /// In en, this message translates to:
  /// **'Decision note'**
  String get bizNote;

  /// No description provided for @bizFollowers.
  ///
  /// In en, this message translates to:
  /// **'Followers'**
  String get bizFollowers;

  /// No description provided for @bizFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get bizFollow;

  /// No description provided for @bizUnfollow.
  ///
  /// In en, this message translates to:
  /// **'Unfollow'**
  String get bizUnfollow;

  /// No description provided for @bizLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get bizLoadMore;

  /// No description provided for @bizNewFollower.
  ///
  /// In en, this message translates to:
  /// **'started following you'**
  String get bizNewFollower;

  /// No description provided for @bizRestaurantFollower.
  ///
  /// In en, this message translates to:
  /// **'started following'**
  String get bizRestaurantFollower;

  /// No description provided for @bizNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notification preferences'**
  String get bizNotifications;

  /// No description provided for @bizPushUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Push delivery is not configured. Activity notifications remain available.'**
  String get bizPushUnavailable;

  /// No description provided for @bizRestaurantFollowers.
  ///
  /// In en, this message translates to:
  /// **'New restaurant followers'**
  String get bizRestaurantFollowers;

  /// No description provided for @bizVerificationUpdates.
  ///
  /// In en, this message translates to:
  /// **'Verification updates'**
  String get bizVerificationUpdates;

  /// No description provided for @bizCompletion.
  ///
  /// In en, this message translates to:
  /// **'Profile completion'**
  String get bizCompletion;

  /// No description provided for @bizSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get bizSave;

  /// No description provided for @bizCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bizCancel;

  /// No description provided for @bizProfile.
  ///
  /// In en, this message translates to:
  /// **'Restaurant profile'**
  String get bizProfile;

  /// No description provided for @bizDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover restaurants'**
  String get bizDiscover;

  /// No description provided for @bizDays.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get bizDays;

  /// No description provided for @bizComments.
  ///
  /// In en, this message translates to:
  /// **'Comments and replies'**
  String get bizComments;

  /// No description provided for @bizLikes.
  ///
  /// In en, this message translates to:
  /// **'Post likes'**
  String get bizLikes;

  /// No description provided for @bizEmptyFollowing.
  ///
  /// In en, this message translates to:
  /// **'Follow people and restaurants to build your community.'**
  String get bizEmptyFollowing;

  /// No description provided for @bizVerificationUpdate.
  ///
  /// In en, this message translates to:
  /// **'Your restaurant verification was updated'**
  String get bizVerificationUpdate;

  /// No description provided for @bizMentionNotification.
  ///
  /// In en, this message translates to:
  /// **'tagged your restaurant'**
  String get bizMentionNotification;

  /// No description provided for @bizReviewNotification.
  ///
  /// In en, this message translates to:
  /// **'reviewed your restaurant'**
  String get bizReviewNotification;

  /// No description provided for @googleSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in could not be completed. Please try again.'**
  String get googleSignInFailed;

  /// No description provided for @bizDraftStatus.
  ///
  /// In en, this message translates to:
  /// **'Private draft'**
  String get bizDraftStatus;

  /// No description provided for @bizDraftHint.
  ///
  /// In en, this message translates to:
  /// **'Submit your restaurant details for verification. Your draft stays private until review is complete.'**
  String get bizDraftHint;

  /// No description provided for @bizValidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid business email.'**
  String get bizValidEmail;

  /// No description provided for @bizValidPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid business phone number.'**
  String get bizValidPhone;

  /// No description provided for @bizMoreDetails.
  ///
  /// In en, this message translates to:
  /// **'Please provide more detail.'**
  String get bizMoreDetails;

  /// No description provided for @emailDelivery.
  ///
  /// In en, this message translates to:
  /// **'Email delivery'**
  String get emailDelivery;

  /// No description provided for @emailPublicReason.
  ///
  /// In en, this message translates to:
  /// **'Message for the business owner'**
  String get emailPublicReason;

  /// No description provided for @emailPrivateNotes.
  ///
  /// In en, this message translates to:
  /// **'Private administrator notes (not emailed)'**
  String get emailPrivateNotes;

  /// No description provided for @emailVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email for application updates'**
  String get emailVerifyTitle;

  /// No description provided for @emailVerifyBody.
  ///
  /// In en, this message translates to:
  /// **'We saved your application. Add and verify your sign-in email to receive review updates. Your business contact email is separate.'**
  String get emailVerifyBody;

  /// No description provided for @emailVerifySend.
  ///
  /// In en, this message translates to:
  /// **'Send verification email'**
  String get emailVerifySend;

  /// No description provided for @emailVerifyCheck.
  ///
  /// In en, this message translates to:
  /// **'I verified my email'**
  String get emailVerifyCheck;

  /// No description provided for @emailVerifyNew.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get emailVerifyNew;

  /// No description provided for @emailVerifySent.
  ///
  /// In en, this message translates to:
  /// **'Check your inbox, then return here to confirm.'**
  String get emailVerifySent;

  /// No description provided for @emailVerifyError.
  ///
  /// In en, this message translates to:
  /// **'Could not verify your email. Try again or sign in again if requested.'**
  String get emailVerifyError;

  /// No description provided for @emailVerifyStill.
  ///
  /// In en, this message translates to:
  /// **'Your email is not verified yet. Open the verification link first.'**
  String get emailVerifyStill;

  /// No description provided for @emailStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get emailStatusQueued;

  /// No description provided for @emailStatusBlocked.
  ///
  /// In en, this message translates to:
  /// **'Setup or verified email required'**
  String get emailStatusBlocked;

  /// No description provided for @emailStatusSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get emailStatusSending;

  /// No description provided for @emailStatusRetry.
  ///
  /// In en, this message translates to:
  /// **'Waiting to retry'**
  String get emailStatusRetry;

  /// No description provided for @emailStatusAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted by email provider'**
  String get emailStatusAccepted;

  /// No description provided for @emailStatusSent.
  ///
  /// In en, this message translates to:
  /// **'Sent by provider'**
  String get emailStatusSent;

  /// No description provided for @emailStatusDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered (provider confirmed)'**
  String get emailStatusDelivered;

  /// No description provided for @emailStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get emailStatusFailed;

  /// No description provided for @emailStatusReview.
  ///
  /// In en, this message translates to:
  /// **'Needs administrator review'**
  String get emailStatusReview;

  /// No description provided for @emailStatusSuperseded.
  ///
  /// In en, this message translates to:
  /// **'Historical or superseded request'**
  String get emailStatusSuperseded;

  /// No description provided for @emailStatusBounced.
  ///
  /// In en, this message translates to:
  /// **'Bounced'**
  String get emailStatusBounced;

  /// No description provided for @emailStatusComplained.
  ///
  /// In en, this message translates to:
  /// **'Reported as spam'**
  String get emailStatusComplained;

  /// No description provided for @emailDeliveryInfo.
  ///
  /// In en, this message translates to:
  /// **'Provider acceptance is not delivery confirmation. Open a record to see its event and attempts.'**
  String get emailDeliveryInfo;

  /// No description provided for @emailAttempts.
  ///
  /// In en, this message translates to:
  /// **'Attempts'**
  String get emailAttempts;

  /// No description provided for @emailProviderId.
  ///
  /// In en, this message translates to:
  /// **'Provider message ID'**
  String get emailProviderId;

  /// No description provided for @emailNoRecords.
  ///
  /// In en, this message translates to:
  /// **'No email delivery records yet.'**
  String get emailNoRecords;

  /// No description provided for @emailTypeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Administrator review request'**
  String get emailTypeAdmin;

  /// No description provided for @emailTypePending.
  ///
  /// In en, this message translates to:
  /// **'Owner submission confirmation'**
  String get emailTypePending;

  /// No description provided for @emailTypeApproved.
  ///
  /// In en, this message translates to:
  /// **'Owner approval'**
  String get emailTypeApproved;

  /// No description provided for @emailTypeRejected.
  ///
  /// In en, this message translates to:
  /// **'Owner rejection'**
  String get emailTypeRejected;

  /// No description provided for @emailTypeChanges.
  ///
  /// In en, this message translates to:
  /// **'Owner corrections requested'**
  String get emailTypeChanges;

  /// No description provided for @emailActivityPending.
  ///
  /// In en, this message translates to:
  /// **'Your business verification request is pending review.'**
  String get emailActivityPending;

  /// No description provided for @emailActivityAdmin.
  ///
  /// In en, this message translates to:
  /// **'New business verification request'**
  String get emailActivityAdmin;

  /// No description provided for @emailActivityApproved.
  ///
  /// In en, this message translates to:
  /// **'Congratulations! Your restaurant is now verified.'**
  String get emailActivityApproved;

  /// No description provided for @emailActivityRejected.
  ///
  /// In en, this message translates to:
  /// **'Your business verification request was not approved.'**
  String get emailActivityRejected;

  /// No description provided for @emailActivityChanges.
  ///
  /// In en, this message translates to:
  /// **'Additional information is needed for your restaurant.'**
  String get emailActivityChanges;

  /// No description provided for @emailStatusOpened.
  ///
  /// In en, this message translates to:
  /// **'Opened (provider reported)'**
  String get emailStatusOpened;

  /// No description provided for @emailStatusClicked.
  ///
  /// In en, this message translates to:
  /// **'Link opened (provider reported)'**
  String get emailStatusClicked;

  /// No description provided for @mediaVideoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Video unavailable. Check your internet connection and try again.'**
  String get mediaVideoUnavailable;

  /// No description provided for @authCodeSent.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code sent to\n{number}'**
  String authCodeSent(String number);

  /// No description provided for @authSixDigitCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get authSixDigitCode;

  /// No description provided for @authEgypt.
  ///
  /// In en, this message translates to:
  /// **'Egypt'**
  String get authEgypt;

  /// No description provided for @authSaudiArabia.
  ///
  /// In en, this message translates to:
  /// **'Saudi Arabia'**
  String get authSaudiArabia;

  /// No description provided for @authUae.
  ///
  /// In en, this message translates to:
  /// **'United Arab Emirates'**
  String get authUae;

  /// No description provided for @authUnitedStates.
  ///
  /// In en, this message translates to:
  /// **'United States'**
  String get authUnitedStates;

  /// No description provided for @authUnitedKingdom.
  ///
  /// In en, this message translates to:
  /// **'United Kingdom'**
  String get authUnitedKingdom;

  /// No description provided for @authIndia.
  ///
  /// In en, this message translates to:
  /// **'India'**
  String get authIndia;

  /// No description provided for @authInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code does not match. Check the message and try again.'**
  String get authInvalidCode;

  /// No description provided for @authExpiredCode.
  ///
  /// In en, this message translates to:
  /// **'That code expired. Send a new one.'**
  String get authExpiredCode;

  /// No description provided for @authPhoneUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Phone sign-in is not configured for this iPhone build yet.'**
  String get authPhoneUnavailable;

  /// No description provided for @authCredentials.
  ///
  /// In en, this message translates to:
  /// **'That email or password does not match an account.'**
  String get authCredentials;

  /// No description provided for @authEmailInUse.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists. Log in instead.'**
  String get authEmailInUse;

  /// No description provided for @authDisabled.
  ///
  /// In en, this message translates to:
  /// **'This account has been disabled.'**
  String get authDisabled;

  /// No description provided for @authTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get authTooManyAttempts;

  /// No description provided for @authConnection.
  ///
  /// In en, this message translates to:
  /// **'Could not connect. Check your connection and try again.'**
  String get authConnection;

  /// No description provided for @authCodeFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not send the verification code. Please try again.'**
  String get authCodeFailure;

  /// No description provided for @permTitle.
  ///
  /// In en, this message translates to:
  /// **'Make the most of Dishcrave'**
  String get permTitle;

  /// No description provided for @permDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose how you share food and stay connected.'**
  String get permDescription;

  /// No description provided for @permNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get permNotifications;

  /// No description provided for @permNotificationsWhy.
  ///
  /// In en, this message translates to:
  /// **'Get updates about followers, comments and your food community. Authorization does not guarantee push delivery.'**
  String get permNotificationsWhy;

  /// No description provided for @permPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos and videos'**
  String get permPhotos;

  /// No description provided for @permPhotosWhy.
  ///
  /// In en, this message translates to:
  /// **'Choose specific items using the system picker. Dishcrave does not need access to your entire library.'**
  String get permPhotosWhy;

  /// No description provided for @permCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get permCamera;

  /// No description provided for @permCameraWhy.
  ///
  /// In en, this message translates to:
  /// **'Photograph a dish or scan your restaurant menu. You can still upload existing photos without camera access.'**
  String get permCameraWhy;

  /// No description provided for @permGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get permGranted;

  /// No description provided for @permLimited.
  ///
  /// In en, this message translates to:
  /// **'Selected photos only'**
  String get permLimited;

  /// No description provided for @permQuiet.
  ///
  /// In en, this message translates to:
  /// **'Quiet notifications allowed'**
  String get permQuiet;

  /// No description provided for @permPicker.
  ///
  /// In en, this message translates to:
  /// **'System picker ready · no library permission needed'**
  String get permPicker;

  /// No description provided for @permDenied.
  ///
  /// In en, this message translates to:
  /// **'Not allowed · you can try again'**
  String get permDenied;

  /// No description provided for @permSettings.
  ///
  /// In en, this message translates to:
  /// **'Not allowed · change in Settings'**
  String get permSettings;

  /// No description provided for @permRestricted.
  ///
  /// In en, this message translates to:
  /// **'Restricted by device policy'**
  String get permRestricted;

  /// No description provided for @permUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable on this device'**
  String get permUnavailable;

  /// No description provided for @permUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not requested'**
  String get permUnknown;

  /// No description provided for @permChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking device access…'**
  String get permChecking;

  /// No description provided for @permTryPicker.
  ///
  /// In en, this message translates to:
  /// **'Try the photo picker'**
  String get permTryPicker;

  /// No description provided for @permOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Manage in Settings'**
  String get permOpenSettings;

  /// No description provided for @permOptionalExplanation.
  ///
  /// In en, this message translates to:
  /// **'These features are optional. Continue becomes available when notifications, camera and photo selection are ready. You can also continue with limited features and enable access later in Settings.'**
  String get permOptionalExplanation;

  /// No description provided for @permContinueOptional.
  ///
  /// In en, this message translates to:
  /// **'Continue with limited features'**
  String get permContinueOptional;

  /// No description provided for @permSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get permSaving;

  /// No description provided for @permFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm or save access. Your progress is safe; try again.'**
  String get permFailure;

  /// No description provided for @onboardingAllSet.
  ///
  /// In en, this message translates to:
  /// **'You\'re All Set!'**
  String get onboardingAllSet;

  /// No description provided for @setupRating.
  ///
  /// In en, this message translates to:
  /// **'Rating preference'**
  String get setupRating;

  /// No description provided for @setupStars.
  ///
  /// In en, this message translates to:
  /// **'5-star ratings'**
  String get setupStars;

  /// No description provided for @setupStarsHint.
  ///
  /// In en, this message translates to:
  /// **'The scale Dishcrave reviews use today.'**
  String get setupStarsHint;

  /// No description provided for @setupTen.
  ///
  /// In en, this message translates to:
  /// **'1–10 ratings'**
  String get setupTen;

  /// No description provided for @setupTenHint.
  ///
  /// In en, this message translates to:
  /// **'Reviews don\'t support a 10-point scale yet.'**
  String get setupTenHint;

  /// No description provided for @setupMatters.
  ///
  /// In en, this message translates to:
  /// **'What matters most to you?'**
  String get setupMatters;

  /// No description provided for @setupPersonality.
  ///
  /// In en, this message translates to:
  /// **'Your review personality'**
  String get setupPersonality;

  /// No description provided for @setupCity.
  ///
  /// In en, this message translates to:
  /// **'Home city'**
  String get setupCity;

  /// No description provided for @setupNeighborhoods.
  ///
  /// In en, this message translates to:
  /// **'Favorite neighborhoods'**
  String get setupNeighborhoods;

  /// No description provided for @setupDestination.
  ///
  /// In en, this message translates to:
  /// **'Next food destination'**
  String get setupDestination;

  /// No description provided for @setupPublicEmailHint.
  ///
  /// In en, this message translates to:
  /// **'For collaborations. Separate from the email you sign in with.'**
  String get setupPublicEmailHint;

  /// No description provided for @setupCuisine.
  ///
  /// In en, this message translates to:
  /// **'Cuisine'**
  String get setupCuisine;

  /// No description provided for @setupDiet.
  ///
  /// In en, this message translates to:
  /// **'Dietary options'**
  String get setupDiet;

  /// No description provided for @setupNeighborhood.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood'**
  String get setupNeighborhood;

  /// No description provided for @setupService.
  ///
  /// In en, this message translates to:
  /// **'Service options'**
  String get setupService;

  /// No description provided for @setupOwnerWelcome.
  ///
  /// In en, this message translates to:
  /// **'Let\'s introduce your business to a world of hungry explorers.'**
  String get setupOwnerWelcome;

  /// No description provided for @setupReviewerWelcome.
  ///
  /// In en, this message translates to:
  /// **'Your next favorite bite is waiting to be discovered.'**
  String get setupReviewerWelcome;

  /// No description provided for @setupProfilePhoto.
  ///
  /// In en, this message translates to:
  /// **'Profile photo'**
  String get setupProfilePhoto;

  /// No description provided for @setupBusinessLogo.
  ///
  /// In en, this message translates to:
  /// **'Business logo'**
  String get setupBusinessLogo;

  /// No description provided for @setupSaveFailure.
  ///
  /// In en, this message translates to:
  /// **'Your profile could not be saved. Your details are still here.'**
  String get setupSaveFailure;

  /// No description provided for @setupHandleClash.
  ///
  /// In en, this message translates to:
  /// **'That username belongs to the other side of your account.'**
  String get setupHandleClash;

  /// No description provided for @setupHandleHint.
  ///
  /// In en, this message translates to:
  /// **'Use 3–24 letters, numbers, dots, or underscores.'**
  String get setupHandleHint;

  /// No description provided for @setupHandleTaken.
  ///
  /// In en, this message translates to:
  /// **'@{handle} is already at the table.'**
  String setupHandleTaken(String handle);

  /// No description provided for @setupHandleTakenIdeas.
  ///
  /// In en, this message translates to:
  /// **'@{handle} is already at the table. Try one of the ideas below.'**
  String setupHandleTakenIdeas(String handle);

  /// No description provided for @setupHandleFree.
  ///
  /// In en, this message translates to:
  /// **'@{handle} is open.'**
  String setupHandleFree(String handle);

  /// No description provided for @rpCommunity.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get rpCommunity;

  /// No description provided for @rpDirections.
  ///
  /// In en, this message translates to:
  /// **'Directions'**
  String get rpDirections;

  /// No description provided for @rpVerified.
  ///
  /// In en, this message translates to:
  /// **'Business ownership verified'**
  String get rpVerified;

  /// No description provided for @listingChecked.
  ///
  /// In en, this message translates to:
  /// **'Listing sources checked {date}'**
  String listingChecked(String date);

  /// No description provided for @listingLocationConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Branch location confirmed'**
  String get listingLocationConfirmed;

  /// No description provided for @listingHoursUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Opening hours unconfirmed'**
  String get listingHoursUnconfirmed;

  /// No description provided for @listingHoursUnconfirmedValue.
  ///
  /// In en, this message translates to:
  /// **'{hours} (unconfirmed)'**
  String listingHoursUnconfirmedValue(String hours);

  /// No description provided for @listingMenuChecked.
  ///
  /// In en, this message translates to:
  /// **'Menu source checked {date}'**
  String listingMenuChecked(String date);

  /// No description provided for @listingMenuUpdated.
  ///
  /// In en, this message translates to:
  /// **'Menu updated by the restaurant on {date}'**
  String listingMenuUpdated(String date);

  /// No description provided for @listingMenuUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Menu source or check date unavailable'**
  String get listingMenuUnconfirmed;

  /// No description provided for @rpUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This restaurant is unavailable.'**
  String get rpUnavailable;

  /// No description provided for @rpFollowError.
  ///
  /// In en, this message translates to:
  /// **'Could not update following. Try again.'**
  String get rpFollowError;

  /// No description provided for @rpSavedError.
  ///
  /// In en, this message translates to:
  /// **'Saved status unavailable. Retry'**
  String get rpSavedError;

  /// No description provided for @rpNoLocation.
  ///
  /// In en, this message translates to:
  /// **'This restaurant has not added an address yet.'**
  String get rpNoLocation;

  /// No description provided for @rpDirectionsError.
  ///
  /// In en, this message translates to:
  /// **'Could not open Maps. Please try again.'**
  String get rpDirectionsError;

  /// No description provided for @rpWriteReview.
  ///
  /// In en, this message translates to:
  /// **'Write a review'**
  String get rpWriteReview;

  /// No description provided for @rpFeedbackError.
  ///
  /// In en, this message translates to:
  /// **'Could not load customer feedback.'**
  String get rpFeedbackError;

  /// No description provided for @rpNoFeedback.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet'**
  String get rpNoFeedback;

  /// No description provided for @rpNoFeedbackBody.
  ///
  /// In en, this message translates to:
  /// **'Shared experiences from this restaurant will appear here.'**
  String get rpNoFeedbackBody;

  /// No description provided for @rpMoreReviews.
  ///
  /// In en, this message translates to:
  /// **'Show more reviews'**
  String get rpMoreReviews;

  /// No description provided for @rpMentionsError.
  ///
  /// In en, this message translates to:
  /// **'Could not load tagged posts.'**
  String get rpMentionsError;

  /// No description provided for @rpNoMentions.
  ///
  /// In en, this message translates to:
  /// **'No tagged posts yet'**
  String get rpNoMentions;

  /// No description provided for @rpNoMentionsBody.
  ///
  /// In en, this message translates to:
  /// **'Food posts that tag this restaurant will appear here.'**
  String get rpNoMentionsBody;

  /// No description provided for @rpMorePosts.
  ///
  /// In en, this message translates to:
  /// **'Show more posts'**
  String get rpMorePosts;

  /// No description provided for @rpManageMedia.
  ///
  /// In en, this message translates to:
  /// **'Manage photos & menu'**
  String get rpManageMedia;

  /// No description provided for @rpMenuHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a page to read the full menu. Pinch to zoom.'**
  String get rpMenuHint;

  /// No description provided for @rpNoMenu.
  ///
  /// In en, this message translates to:
  /// **'Menu coming soon'**
  String get rpNoMenu;

  /// No description provided for @rpNoMenuBody.
  ///
  /// In en, this message translates to:
  /// **'The restaurant has not shared a menu yet.'**
  String get rpNoMenuBody;

  /// No description provided for @rpNoPhotos.
  ///
  /// In en, this message translates to:
  /// **'No restaurant photos yet'**
  String get rpNoPhotos;

  /// No description provided for @rpNoPhotosBody.
  ///
  /// In en, this message translates to:
  /// **'Photos shared by the restaurant will appear here.'**
  String get rpNoPhotosBody;

  /// No description provided for @rpReadMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get rpReadMore;

  /// No description provided for @rpReadLess.
  ///
  /// In en, this message translates to:
  /// **'Read less'**
  String get rpReadLess;

  /// No description provided for @rpZoom.
  ///
  /// In en, this message translates to:
  /// **'Pinch to zoom. Swipe between pages when zoomed out.'**
  String get rpZoom;

  /// No description provided for @rpClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get rpClose;

  /// No description provided for @rpViewPost.
  ///
  /// In en, this message translates to:
  /// **'View post'**
  String get rpViewPost;

  /// No description provided for @rpFollowers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 follower} other{{count} followers}}'**
  String rpFollowers(int count);

  /// No description provided for @rpPage.
  ///
  /// In en, this message translates to:
  /// **'{page} of {total}'**
  String rpPage(int page, int total);

  /// No description provided for @bdRestricted.
  ///
  /// In en, this message translates to:
  /// **'Only this restaurant’s managers can view its dashboard.'**
  String get bdRestricted;

  /// No description provided for @bdCompleteProfile.
  ///
  /// In en, this message translates to:
  /// **'Complete your profile'**
  String get bdCompleteProfile;

  /// No description provided for @bdNoteError.
  ///
  /// In en, this message translates to:
  /// **'Could not load the review update.'**
  String get bdNoteError;

  /// No description provided for @bdReviewUpdate.
  ///
  /// In en, this message translates to:
  /// **'Verification update'**
  String get bdReviewUpdate;

  /// No description provided for @bdPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get bdPerformance;

  /// No description provided for @bdManage.
  ///
  /// In en, this message translates to:
  /// **'Manage your restaurant'**
  String get bdManage;

  /// No description provided for @bdNoMentions.
  ///
  /// In en, this message translates to:
  /// **'No mentions in this period'**
  String get bdNoMentions;

  /// No description provided for @bdNoMentionsBody.
  ///
  /// In en, this message translates to:
  /// **'Posts tagging your restaurant will appear here. Try a longer date range.'**
  String get bdNoMentionsBody;

  /// No description provided for @bdTopHint.
  ///
  /// In en, this message translates to:
  /// **'Top posts are ranked by engagement among up to 50 recent mentions.'**
  String get bdTopHint;

  /// No description provided for @bdTopError.
  ///
  /// In en, this message translates to:
  /// **'Could not rank the top posts.'**
  String get bdTopError;

  /// No description provided for @bdMetricError.
  ///
  /// In en, this message translates to:
  /// **'Could not load'**
  String get bdMetricError;

  /// No description provided for @bdPeriod.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String bdPeriod(int days);

  /// No description provided for @bdComparison.
  ///
  /// In en, this message translates to:
  /// **'Compared with the previous {days} days'**
  String bdComparison(int days);

  /// No description provided for @bdNewActivity.
  ///
  /// In en, this message translates to:
  /// **'New activity'**
  String get bdNewActivity;

  /// No description provided for @bdNoChange.
  ///
  /// In en, this message translates to:
  /// **'No change'**
  String get bdNoChange;

  /// No description provided for @bdTrendUp.
  ///
  /// In en, this message translates to:
  /// **'{percent} higher'**
  String bdTrendUp(String percent);

  /// No description provided for @bdTrendDown.
  ///
  /// In en, this message translates to:
  /// **'{percent} lower'**
  String bdTrendDown(String percent);

  /// No description provided for @bdTrendSummary.
  ///
  /// In en, this message translates to:
  /// **'Current period: {current}. Previous period: {previous}.'**
  String bdTrendSummary(String current, String previous);

  /// No description provided for @bdDailyTrend.
  ///
  /// In en, this message translates to:
  /// **'Recorded daily activity, earliest to latest'**
  String get bdDailyTrend;

  /// No description provided for @bdDailySummary.
  ///
  /// In en, this message translates to:
  /// **'{days} days. Lowest: {lowest}. Highest: {highest}.'**
  String bdDailySummary(int days, String lowest, String highest);

  /// No description provided for @msCurrency.
  ///
  /// In en, this message translates to:
  /// **'EGP'**
  String get msCurrency;

  /// No description provided for @msNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a dish name.'**
  String get msNameRequired;

  /// No description provided for @msPriceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid EGP price, with up to two decimal places.'**
  String get msPriceInvalid;

  /// No description provided for @msCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera is unavailable. Choose a photo or add items manually.'**
  String get msCamera;

  /// No description provided for @msNoItems.
  ///
  /// In en, this message translates to:
  /// **'No clear dish and price pairs were found. Try a clearer photo or add items manually.'**
  String get msNoItems;

  /// No description provided for @msReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Text recognition is unavailable for this image or device. Try another photo or add items manually.'**
  String get msReadFailed;

  /// No description provided for @msLimit.
  ///
  /// In en, this message translates to:
  /// **'A restaurant menu supports up to 100 items.'**
  String get msLimit;

  /// No description provided for @msSaved.
  ///
  /// In en, this message translates to:
  /// **'Restaurant menu saved.'**
  String get msSaved;

  /// No description provided for @msSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Your draft is still here. If another manager changed the menu, reopen it before trying again.'**
  String get msSaveFailed;

  /// No description provided for @msManage.
  ///
  /// In en, this message translates to:
  /// **'Restaurant menu'**
  String get msManage;

  /// No description provided for @msOwnersOnly.
  ///
  /// In en, this message translates to:
  /// **'Only this restaurant’s business managers can edit its menu.'**
  String get msOwnersOnly;

  /// No description provided for @msSetup.
  ///
  /// In en, this message translates to:
  /// **'Submit your restaurant profile before adding a menu.'**
  String get msSetup;

  /// No description provided for @msFor.
  ///
  /// In en, this message translates to:
  /// **'Menu for {restaurant}'**
  String msFor(String restaurant);

  /// No description provided for @msSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get msSaving;

  /// No description provided for @msSaveMenu.
  ///
  /// In en, this message translates to:
  /// **'Save restaurant menu'**
  String get msSaveMenu;

  /// No description provided for @msScanHint.
  ///
  /// In en, this message translates to:
  /// **'Your iPhone reads the menu text on your device. Review every dish and EGP price before saving it to your restaurant.'**
  String get msScanHint;

  /// No description provided for @msReview.
  ///
  /// In en, this message translates to:
  /// **'Review menu items'**
  String get msReview;

  /// No description provided for @msReviewHint.
  ///
  /// In en, this message translates to:
  /// **'Check names and EGP prices. Selected items will appear in your restaurant’s menu; unselected items will be removed when you save.'**
  String get msReviewHint;

  /// No description provided for @msClearConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove all menu items?'**
  String get msClearConfirm;

  /// No description provided for @msClearBody.
  ///
  /// In en, this message translates to:
  /// **'Your menu photos will remain. You can add new items later.'**
  String get msClearBody;

  /// No description provided for @placesCloudError.
  ///
  /// In en, this message translates to:
  /// **'Could not load community restaurants.'**
  String get placesCloudError;

  /// No description provided for @placesSave.
  ///
  /// In en, this message translates to:
  /// **'Save {restaurant}'**
  String placesSave(String restaurant);

  /// No description provided for @placesUnsave.
  ///
  /// In en, this message translates to:
  /// **'Unsave {restaurant}'**
  String placesUnsave(String restaurant);

  /// No description provided for @placesMore.
  ///
  /// In en, this message translates to:
  /// **'Show more restaurants'**
  String get placesMore;

  /// No description provided for @placesSearchPartial.
  ///
  /// In en, this message translates to:
  /// **'More restaurants are available to search.'**
  String get placesSearchPartial;

  /// No description provided for @placesClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear search and filters'**
  String get placesClearFilters;

  /// No description provided for @scanPriceNotListed.
  ///
  /// In en, this message translates to:
  /// **'Price not listed'**
  String get scanPriceNotListed;

  /// No description provided for @scanDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get scanDescription;

  /// No description provided for @scanCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get scanCurrency;

  /// No description provided for @scanBasePrice.
  ///
  /// In en, this message translates to:
  /// **'Base price'**
  String get scanBasePrice;

  /// No description provided for @scanVariants.
  ///
  /// In en, this message translates to:
  /// **'Sizes and variations'**
  String get scanVariants;

  /// No description provided for @scanAddOns.
  ///
  /// In en, this message translates to:
  /// **'Add-ons'**
  String get scanAddOns;

  /// No description provided for @scanAddVariant.
  ///
  /// In en, this message translates to:
  /// **'Add variation'**
  String get scanAddVariant;

  /// No description provided for @scanAddModifier.
  ///
  /// In en, this message translates to:
  /// **'Add add-on'**
  String get scanAddModifier;

  /// No description provided for @scanOptionName.
  ///
  /// In en, this message translates to:
  /// **'Option name'**
  String get scanOptionName;

  /// No description provided for @scanAppliesTo.
  ///
  /// In en, this message translates to:
  /// **'Applies to (only if listed)'**
  String get scanAppliesTo;

  /// No description provided for @scanRemoveOption.
  ///
  /// In en, this message translates to:
  /// **'Remove option'**
  String get scanRemoveOption;

  /// No description provided for @scanSourceText.
  ///
  /// In en, this message translates to:
  /// **'Source text'**
  String get scanSourceText;

  /// No description provided for @scanPriceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid price with up to two decimal places, or leave blank if not listed.'**
  String get scanPriceInvalid;

  /// No description provided for @scanApproveItem.
  ///
  /// In en, this message translates to:
  /// **'Approve item'**
  String get scanApproveItem;

  /// No description provided for @scanMissingPriceHint.
  ///
  /// In en, this message translates to:
  /// **'Leave a missing price blank. It will display as price not listed.'**
  String get scanMissingPriceHint;

  /// No description provided for @scanEvidenceMissing.
  ///
  /// In en, this message translates to:
  /// **'Source evidence is unavailable. Check the original menu.'**
  String get scanEvidenceMissing;

  /// No description provided for @scanReviewWarnings.
  ///
  /// In en, this message translates to:
  /// **'Check against the source menu'**
  String get scanReviewWarnings;

  /// No description provided for @scanOptionLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to 20 variations and 20 add-ons per item.'**
  String get scanOptionLimit;

  /// No description provided for @scanCurrencyRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose the currency printed on the menu.'**
  String get scanCurrencyRequired;

  /// No description provided for @scanChooseCurrency.
  ///
  /// In en, this message translates to:
  /// **'Choose currency'**
  String get scanChooseCurrency;

  /// No description provided for @scanAddPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get scanAddPhotos;

  /// No description provided for @scanAnalyze.
  ///
  /// In en, this message translates to:
  /// **'Scan menu pages'**
  String get scanAnalyze;

  /// No description provided for @scanReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review scanned menu'**
  String get scanReviewTitle;

  /// No description provided for @scanCaptureHint.
  ///
  /// In en, this message translates to:
  /// **'Add up to 6 pages. Capture small print clearly and keep the whole price row visible.'**
  String get scanCaptureHint;

  /// No description provided for @scanCloudHint.
  ///
  /// In en, this message translates to:
  /// **'Menu photos are sent securely to our AI service for extraction. Review every dish, drink and price before publishing.'**
  String get scanCloudHint;

  /// No description provided for @scanPageLimit.
  ///
  /// In en, this message translates to:
  /// **'A scan supports up to 6 pages.'**
  String get scanPageLimit;

  /// No description provided for @scanMoveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move page earlier'**
  String get scanMoveEarlier;

  /// No description provided for @scanMoveLater.
  ///
  /// In en, this message translates to:
  /// **'Move page later'**
  String get scanMoveLater;

  /// No description provided for @scanRemovePage.
  ///
  /// In en, this message translates to:
  /// **'Remove page'**
  String get scanRemovePage;

  /// No description provided for @scanPreviewPage.
  ///
  /// In en, this message translates to:
  /// **'Preview source page'**
  String get scanPreviewPage;

  /// No description provided for @scanScanning.
  ///
  /// In en, this message translates to:
  /// **'Reading food, coffee and prices…'**
  String get scanScanning;

  /// No description provided for @scanUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading menu pages…'**
  String get scanUploading;

  /// No description provided for @scanNoApproved.
  ///
  /// In en, this message translates to:
  /// **'Select the items you have checked and approved.'**
  String get scanNoApproved;

  /// No description provided for @scanApprovalHint.
  ///
  /// In en, this message translates to:
  /// **'Select an item only after checking its name, prices, options and source. Existing saved items stay selected.'**
  String get scanApprovalHint;

  /// No description provided for @scanPotentialDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Possible duplicate. Keep both only if the menu lists distinct products.'**
  String get scanPotentialDuplicate;

  /// No description provided for @scanSourcePage.
  ///
  /// In en, this message translates to:
  /// **'Source page'**
  String get scanSourcePage;

  /// No description provided for @scanNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs your review'**
  String get scanNeedsReview;

  /// No description provided for @scanMissingPrice.
  ///
  /// In en, this message translates to:
  /// **'Missing or unreadable price'**
  String get scanMissingPrice;

  /// No description provided for @scanUnknownCurrency.
  ///
  /// In en, this message translates to:
  /// **'Confirm the currency before approving.'**
  String get scanUnknownCurrency;

  /// No description provided for @scanServiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Menu analysis could not finish. Check the backend connection and AI configuration, then retry. Your pages and edits are kept.'**
  String get scanServiceFailed;

  /// No description provided for @scanInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'The scanner returned invalid results. Nothing was imported. Retry or add items manually.'**
  String get scanInvalidResponse;

  /// No description provided for @scanSaveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Save these approved items to the restaurant menu? Unselected existing items will be removed.'**
  String get scanSaveConfirm;

  /// No description provided for @scanRestoreDraft.
  ///
  /// In en, this message translates to:
  /// **'Your unfinished menu draft was restored.'**
  String get scanRestoreDraft;

  /// No description provided for @scanDraftChanged.
  ///
  /// In en, this message translates to:
  /// **'The restaurant menu changed while this draft was saved. Your draft is kept; reopen the latest menu before saving.'**
  String get scanDraftChanged;

  /// No description provided for @scanDiscardDraft.
  ///
  /// In en, this message translates to:
  /// **'Discard local draft'**
  String get scanDiscardDraft;

  /// No description provided for @scanRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove item from draft'**
  String get scanRemoveItem;

  /// No description provided for @scanLowResolution.
  ///
  /// In en, this message translates to:
  /// **'This image is small. Use a clearer photo or scan the menu in sections.'**
  String get scanLowResolution;

  /// No description provided for @scanReady.
  ///
  /// In en, this message translates to:
  /// **'Ready for owner review'**
  String get scanReady;

  /// No description provided for @scanPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Photos and extraction evidence are private to restaurant managers. Published menu details are visible on the restaurant profile.'**
  String get scanPrivacy;

  /// No description provided for @scanSaveApproved.
  ///
  /// In en, this message translates to:
  /// **'Save approved items'**
  String get scanSaveApproved;

  /// No description provided for @scanImportedHint.
  ///
  /// In en, this message translates to:
  /// **'New scan results start unselected. Missing prices stay blank; no values are estimated.'**
  String get scanImportedHint;

  /// No description provided for @scanItemCount.
  ///
  /// In en, this message translates to:
  /// **'Items in review'**
  String get scanItemCount;

  /// No description provided for @scanGenericWarning.
  ///
  /// In en, this message translates to:
  /// **'Some details need a closer check in the source image.'**
  String get scanGenericWarning;

  /// No description provided for @scanRescan.
  ///
  /// In en, this message translates to:
  /// **'Back to menu pages'**
  String get scanRescan;

  /// No description provided for @scanSaveConflict.
  ///
  /// In en, this message translates to:
  /// **'The menu changed on another device. Your draft is kept. Reopen this screen to review the latest menu.'**
  String get scanSaveConflict;

  /// No description provided for @scanDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Discard your unsaved local edits and load the current restaurant menu?'**
  String get scanDiscardBody;

  /// No description provided for @scanLoadLatest.
  ///
  /// In en, this message translates to:
  /// **'Load latest saved menu'**
  String get scanLoadLatest;

  /// No description provided for @scanNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Automatic scanning is not configured on the server. Add items manually, or ask the administrator to configure Gemini.'**
  String get scanNotConfigured;

  /// No description provided for @scanQuotaReached.
  ///
  /// In en, this message translates to:
  /// **'The daily scan limit has been reached. You can still add and edit items manually.'**
  String get scanQuotaReached;

  /// No description provided for @scanRetryNew.
  ///
  /// In en, this message translates to:
  /// **'The previous scan could not be confirmed. Start a new analysis only if you want to retry; it may use another scan credit.'**
  String get scanRetryNew;

  /// No description provided for @scanRetryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Start a new analysis?'**
  String get scanRetryConfirm;

  /// No description provided for @scanRetryBody.
  ///
  /// In en, this message translates to:
  /// **'The earlier request may have reached the AI provider. A new analysis may incur another charge. Your pages and edits will be kept.'**
  String get scanRetryBody;

  /// No description provided for @scanDraftFailed.
  ///
  /// In en, this message translates to:
  /// **'Local draft recovery is unavailable. Keep this screen open until your menu is saved.'**
  String get scanDraftFailed;

  /// No description provided for @dirSearch.
  ///
  /// In en, this message translates to:
  /// **'Search restaurants, cafés or menu items'**
  String get dirSearch;

  /// No description provided for @dirUnclaimed.
  ///
  /// In en, this message translates to:
  /// **'Unclaimed listing'**
  String get dirUnclaimed;

  /// No description provided for @dirPartialMenu.
  ///
  /// In en, this message translates to:
  /// **'Selected menu items · availability and prices may change'**
  String get dirPartialMenu;

  /// No description provided for @dirMenuItem.
  ///
  /// In en, this message translates to:
  /// **'Menu item (optional)'**
  String get dirMenuItem;

  /// No description provided for @dirChooseItem.
  ///
  /// In en, this message translates to:
  /// **'Choose a menu item'**
  String get dirChooseItem;

  /// No description provided for @dirNoItems.
  ///
  /// In en, this message translates to:
  /// **'No published menu items yet'**
  String get dirNoItems;

  /// No description provided for @dirChooseRestaurant.
  ///
  /// In en, this message translates to:
  /// **'Tag a restaurant (optional)'**
  String get dirChooseRestaurant;

  /// No description provided for @dirRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove restaurant tag'**
  String get dirRemove;

  /// No description provided for @dirSource.
  ///
  /// In en, this message translates to:
  /// **'Menu source'**
  String get dirSource;

  /// No description provided for @dirReviewed.
  ///
  /// In en, this message translates to:
  /// **'Research checked'**
  String get dirReviewed;

  /// No description provided for @itemReviews.
  ///
  /// In en, this message translates to:
  /// **'Item reviews'**
  String get itemReviews;

  /// No description provided for @itemNoReviews.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet. Be the first to share your experience.'**
  String get itemNoReviews;

  /// No description provided for @itemWriteReview.
  ///
  /// In en, this message translates to:
  /// **'Review this item'**
  String get itemWriteReview;

  /// No description provided for @itemEditReview.
  ///
  /// In en, this message translates to:
  /// **'Edit your review'**
  String get itemEditReview;

  /// No description provided for @deleteItemReview.
  ///
  /// In en, this message translates to:
  /// **'Delete review'**
  String get deleteItemReview;

  /// No description provided for @itemReviewDeleted.
  ///
  /// In en, this message translates to:
  /// **'Your review was deleted.'**
  String get itemReviewDeleted;

  /// No description provided for @writeRestaurantReview.
  ///
  /// In en, this message translates to:
  /// **'Write a review'**
  String get writeRestaurantReview;

  /// No description provided for @restaurantReviewPrompt.
  ///
  /// In en, this message translates to:
  /// **'Share what you tried and how it tasted.'**
  String get restaurantReviewPrompt;

  /// No description provided for @activityLikes.
  ///
  /// In en, this message translates to:
  /// **'Likes'**
  String get activityLikes;

  /// No description provided for @activityComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get activityComments;

  /// No description provided for @activityMentions.
  ///
  /// In en, this message translates to:
  /// **'Mentions'**
  String get activityMentions;

  /// No description provided for @connectionPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get connectionPeople;

  /// No description provided for @connectionRestaurants.
  ///
  /// In en, this message translates to:
  /// **'Restaurants'**
  String get connectionRestaurants;

  /// No description provided for @connectionNoFollowers.
  ///
  /// In en, this message translates to:
  /// **'No followers yet.'**
  String get connectionNoFollowers;

  /// No description provided for @connectionNoPeople.
  ///
  /// In en, this message translates to:
  /// **'No followed accounts to show.'**
  String get connectionNoPeople;

  /// No description provided for @connectionNoRestaurants.
  ///
  /// In en, this message translates to:
  /// **'Restaurants you follow will appear here.'**
  String get connectionNoRestaurants;

  /// No description provided for @menuSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No menu items match your search.'**
  String get menuSearchEmpty;

  /// No description provided for @reviewTextLabel.
  ///
  /// In en, this message translates to:
  /// **'Your review'**
  String get reviewTextLabel;

  /// No description provided for @showAllActivity.
  ///
  /// In en, this message translates to:
  /// **'Show all activity'**
  String get showAllActivity;

  /// No description provided for @activityFilterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No activity matches this filter.'**
  String get activityFilterEmpty;

  /// No description provided for @itemDeleteReview.
  ///
  /// In en, this message translates to:
  /// **'Delete your review?'**
  String get itemDeleteReview;

  /// No description provided for @itemReviewHint.
  ///
  /// In en, this message translates to:
  /// **'How was it? (optional)'**
  String get itemReviewHint;

  /// No description provided for @itemReviewSaved.
  ///
  /// In en, this message translates to:
  /// **'Your review is saved.'**
  String get itemReviewSaved;

  /// No description provided for @itemReviewError.
  ///
  /// In en, this message translates to:
  /// **'Could not save your review. Your text is kept; please retry.'**
  String get itemReviewError;

  /// No description provided for @itemRatingRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a rating from 1 to 5.'**
  String get itemRatingRequired;

  /// No description provided for @itemUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This menu item is no longer available.'**
  String get itemUnavailable;

  /// No description provided for @itemRateOwn.
  ///
  /// In en, this message translates to:
  /// **'Owners cannot review their own restaurant.'**
  String get itemRateOwn;

  /// No description provided for @itemDeleteError.
  ///
  /// In en, this message translates to:
  /// **'Could not delete your review. Please retry.'**
  String get itemDeleteError;

  /// No description provided for @itemReviewCount.
  ///
  /// In en, this message translates to:
  /// **'reviews'**
  String get itemReviewCount;

  /// No description provided for @mapZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get mapZoomIn;

  /// No description provided for @mapZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get mapZoomOut;

  /// No description provided for @mapReset.
  ///
  /// In en, this message translates to:
  /// **'Show restaurant results on the map'**
  String get mapReset;

  /// No description provided for @mapTilesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Map tiles are unavailable. You can still browse restaurants.'**
  String get mapTilesUnavailable;

  /// No description provided for @mapRestaurantsError.
  ///
  /// In en, this message translates to:
  /// **'Could not load restaurants.'**
  String get mapRestaurantsError;

  /// No description provided for @mapCachedRestaurants.
  ///
  /// In en, this message translates to:
  /// **'Showing saved map results. They may be out of date.'**
  String get mapCachedRestaurants;

  /// No description provided for @mapNoResults.
  ///
  /// In en, this message translates to:
  /// **'No restaurants match these filters.'**
  String get mapNoResults;

  /// No description provided for @mapNoPins.
  ///
  /// In en, this message translates to:
  /// **'Restaurant pins will appear as locations are verified.'**
  String get mapNoPins;

  /// No description provided for @mapMatchesWithoutPins.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 match has no verified pin.} other{{count} matches have no verified pin.}}'**
  String mapMatchesWithoutPins(int count);

  /// No description provided for @mapLoadingRestaurants.
  ///
  /// In en, this message translates to:
  /// **'Loading restaurants'**
  String get mapLoadingRestaurants;

  /// No description provided for @mapBrowseRestaurants.
  ///
  /// In en, this message translates to:
  /// **'Browse restaurants'**
  String get mapBrowseRestaurants;

  /// No description provided for @mapClosePreview.
  ///
  /// In en, this message translates to:
  /// **'Close restaurant preview'**
  String get mapClosePreview;

  /// No description provided for @mapViewRestaurant.
  ///
  /// In en, this message translates to:
  /// **'View restaurant'**
  String get mapViewRestaurant;

  /// No description provided for @mapGroupedPins.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 restaurant at this location} other{{count} restaurants at this location}}'**
  String mapGroupedPins(int count);

  /// No description provided for @dirPlaces.
  ///
  /// In en, this message translates to:
  /// **'Places worth knowing'**
  String get dirPlaces;

  /// No description provided for @dirAddressOnly.
  ///
  /// In en, this message translates to:
  /// **'Address-based directions'**
  String get dirAddressOnly;

  /// No description provided for @dirMenu.
  ///
  /// In en, this message translates to:
  /// **'Browse menu & item reviews'**
  String get dirMenu;

  /// No description provided for @dirGeneralPost.
  ///
  /// In en, this message translates to:
  /// **'Restaurant tagging is optional. Your story can stand on its own.'**
  String get dirGeneralPost;

  /// No description provided for @itemDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Your rating and review will be removed from this item.'**
  String get itemDeleteBody;

  /// No description provided for @dirMediaSelected.
  ///
  /// In en, this message translates to:
  /// **'Media selected'**
  String get dirMediaSelected;

  /// No description provided for @dirBrandMenuHint.
  ///
  /// In en, this message translates to:
  /// **'These items are documented for the brand. Confirm availability with this branch.'**
  String get dirBrandMenuHint;

  /// No description provided for @bizClaimExisting.
  ///
  /// In en, this message translates to:
  /// **'Claim an existing restaurant'**
  String get bizClaimExisting;

  /// No description provided for @bizClaimHelp.
  ///
  /// In en, this message translates to:
  /// **'If your restaurant is already listed, request management access. We’ll review your evidence before you can manage the listing.'**
  String get bizClaimHelp;

  /// No description provided for @bizClaimEmpty.
  ///
  /// In en, this message translates to:
  /// **'No available restaurants match your search.'**
  String get bizClaimEmpty;

  /// No description provided for @bizClaimSent.
  ///
  /// In en, this message translates to:
  /// **'Your request to manage this restaurant is pending review.'**
  String get bizClaimSent;

  /// No description provided for @bizClaimFailure.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t submit your request. Check your connection and whether the restaurant is still available to claim.'**
  String get bizClaimFailure;

  /// No description provided for @bizClaimEvidence.
  ///
  /// In en, this message translates to:
  /// **'Add at least 20 characters of verifiable ownership information.'**
  String get bizClaimEvidence;

  /// No description provided for @bizClaimApplicant.
  ///
  /// In en, this message translates to:
  /// **'Enter the owner or manager’s name.'**
  String get bizClaimApplicant;

  /// No description provided for @bizClaimReview.
  ///
  /// In en, this message translates to:
  /// **'Request to manage an existing listing'**
  String get bizClaimReview;

  /// No description provided for @ownerAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your account'**
  String get ownerAccountTitle;

  /// No description provided for @ownerAccountHint.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in details and manager name stay private.'**
  String get ownerAccountHint;

  /// No description provided for @ownerSwitchProfile.
  ///
  /// In en, this message translates to:
  /// **'Switch profile'**
  String get ownerSwitchProfile;

  /// No description provided for @ownerCustomerProfile.
  ///
  /// In en, this message translates to:
  /// **'Personal profile'**
  String get ownerCustomerProfile;

  /// No description provided for @ownerLogoSaved.
  ///
  /// In en, this message translates to:
  /// **'Restaurant logo updated.'**
  String get ownerLogoSaved;

  /// No description provided for @bizPendingDescription.
  ///
  /// In en, this message translates to:
  /// **'Your application is under review.'**
  String get bizPendingDescription;

  /// No description provided for @ownerPublicEmail.
  ///
  /// In en, this message translates to:
  /// **'Public business email'**
  String get ownerPublicEmail;

  /// No description provided for @ownerPublicPhone.
  ///
  /// In en, this message translates to:
  /// **'Public business phone'**
  String get ownerPublicPhone;

  /// No description provided for @ownerPublicContactInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid contact detail or leave this field blank.'**
  String get ownerPublicContactInvalid;

  /// No description provided for @feedOffline.
  ///
  /// In en, this message translates to:
  /// **'You’re offline. Connect to load the latest posts.'**
  String get feedOffline;

  /// No description provided for @feedRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t refresh the feed. Try again.'**
  String get feedRefreshFailed;

  /// No description provided for @feedNewPosts.
  ///
  /// In en, this message translates to:
  /// **'Show new posts'**
  String get feedNewPosts;

  /// No description provided for @feedLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the feed. Try again.'**
  String get feedLoadFailed;

  /// No description provided for @feedMoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load more posts.'**
  String get feedMoreFailed;

  /// No description provided for @feedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No posts yet'**
  String get feedEmpty;

  /// No description provided for @feedEmptyDetail.
  ///
  /// In en, this message translates to:
  /// **'New stories will appear here.'**
  String get feedEmptyDetail;

  /// No description provided for @feedPostUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This post is no longer available.'**
  String get feedPostUnavailable;

  /// No description provided for @safetyMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get safetyMoreActions;

  /// No description provided for @safetyReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get safetyReport;

  /// No description provided for @safetyReportPost.
  ///
  /// In en, this message translates to:
  /// **'Report post'**
  String get safetyReportPost;

  /// No description provided for @safetyReportComment.
  ///
  /// In en, this message translates to:
  /// **'Report comment'**
  String get safetyReportComment;

  /// No description provided for @safetyReportProfile.
  ///
  /// In en, this message translates to:
  /// **'Report profile'**
  String get safetyReportProfile;

  /// No description provided for @safetyReportRestaurant.
  ///
  /// In en, this message translates to:
  /// **'Report restaurant'**
  String get safetyReportRestaurant;

  /// No description provided for @safetyReportReview.
  ///
  /// In en, this message translates to:
  /// **'Report review'**
  String get safetyReportReview;

  /// No description provided for @safetyReportPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Choose a reason for your report. Dishcrave keeps your identity private from the person or business you report.'**
  String get safetyReportPrivacy;

  /// No description provided for @safetyReportExplanation.
  ///
  /// In en, this message translates to:
  /// **'Anything else? (optional)'**
  String get safetyReportExplanation;

  /// No description provided for @safetySendReport.
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get safetySendReport;

  /// No description provided for @safetyReportSending.
  ///
  /// In en, this message translates to:
  /// **'Sending report…'**
  String get safetyReportSending;

  /// No description provided for @safetyReportReceived.
  ///
  /// In en, this message translates to:
  /// **'Report received for review.'**
  String get safetyReportReceived;

  /// No description provided for @safetyReportFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t send your report. Check your connection and try again.'**
  String get safetyReportFailure;

  /// No description provided for @safetyReportLimit.
  ///
  /// In en, this message translates to:
  /// **'You’ve reached the daily report limit. Try again later.'**
  String get safetyReportLimit;

  /// No description provided for @safetyReportThrottled.
  ///
  /// In en, this message translates to:
  /// **'Wait a moment before sending another report.'**
  String get safetyReportThrottled;

  /// No description provided for @safetyReportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This content is no longer available to report.'**
  String get safetyReportUnavailable;

  /// No description provided for @safetyReportOwnContent.
  ///
  /// In en, this message translates to:
  /// **'You can\'t report your own account or content.'**
  String get safetyReportOwnContent;

  /// No description provided for @safetyReportIdentityUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t verify your restaurant permissions. Try again when you’re back online.'**
  String get safetyReportIdentityUnavailable;

  /// No description provided for @safetyReasonSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam or misleading content'**
  String get safetyReasonSpam;

  /// No description provided for @safetyReasonHarassment.
  ///
  /// In en, this message translates to:
  /// **'Harassment or bullying'**
  String get safetyReasonHarassment;

  /// No description provided for @safetyReasonHate.
  ///
  /// In en, this message translates to:
  /// **'Hate or abuse'**
  String get safetyReasonHate;

  /// No description provided for @safetyReasonSexual.
  ///
  /// In en, this message translates to:
  /// **'Sexual or inappropriate content'**
  String get safetyReasonSexual;

  /// No description provided for @safetyReasonViolence.
  ///
  /// In en, this message translates to:
  /// **'Violence or threats'**
  String get safetyReasonViolence;

  /// No description provided for @safetyReasonImpersonation.
  ///
  /// In en, this message translates to:
  /// **'Impersonation'**
  String get safetyReasonImpersonation;

  /// No description provided for @safetyReasonBusiness.
  ///
  /// In en, this message translates to:
  /// **'Misleading business information'**
  String get safetyReasonBusiness;

  /// No description provided for @safetyReasonReview.
  ///
  /// In en, this message translates to:
  /// **'Fake or fraudulent review'**
  String get safetyReasonReview;

  /// No description provided for @safetyReasonPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy violation'**
  String get safetyReasonPrivacy;

  /// No description provided for @safetyReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get safetyReasonOther;

  /// No description provided for @safetyBlock.
  ///
  /// In en, this message translates to:
  /// **'Block account'**
  String get safetyBlock;

  /// No description provided for @safetyUnblock.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get safetyUnblock;

  /// No description provided for @safetyBlocked.
  ///
  /// In en, this message translates to:
  /// **'Account blocked.'**
  String get safetyBlocked;

  /// No description provided for @safetyUnblocked.
  ///
  /// In en, this message translates to:
  /// **'Account unblocked.'**
  String get safetyUnblocked;

  /// No description provided for @safetyBlockedAccounts.
  ///
  /// In en, this message translates to:
  /// **'Blocked accounts'**
  String get safetyBlockedAccounts;

  /// No description provided for @safetyBlockedEmpty.
  ///
  /// In en, this message translates to:
  /// **'You haven’t blocked any accounts.'**
  String get safetyBlockedEmpty;

  /// No description provided for @safetyBlockedProfile.
  ///
  /// In en, this message translates to:
  /// **'You blocked this account.'**
  String get safetyBlockedProfile;

  /// No description provided for @safetyUnavailableAccount.
  ///
  /// In en, this message translates to:
  /// **'This account is unavailable.'**
  String get safetyUnavailableAccount;

  /// No description provided for @safetyBlockPolicy.
  ///
  /// In en, this message translates to:
  /// **'Personal follows between you will be removed and new direct interactions will be blocked. Their personal posts and comments will be hidden in your app. Public community content and restaurant profiles stay accessible.'**
  String get safetyBlockPolicy;

  /// No description provided for @safetyUnblockPolicy.
  ///
  /// In en, this message translates to:
  /// **'Their personal content can appear again. You can follow each other again if you choose.'**
  String get safetyUnblockPolicy;

  /// No description provided for @safetySavingBlock.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get safetySavingBlock;

  /// No description provided for @safetyBlockLimit.
  ///
  /// In en, this message translates to:
  /// **'Your blocked list is full. Unblock an account to add another.'**
  String get safetyBlockLimit;

  /// No description provided for @safetyBlockAccountChanged.
  ///
  /// In en, this message translates to:
  /// **'Your signed-in account changed. Reopen this screen to continue.'**
  String get safetyBlockAccountChanged;

  /// No description provided for @safetyBlockFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update the block. Check your connection and try again.'**
  String get safetyBlockFailure;

  /// No description provided for @safetyBlockLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load blocked accounts.'**
  String get safetyBlockLoadFailed;

  /// No description provided for @safetyBlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Block {name}?'**
  String safetyBlockTitle(String name);

  /// No description provided for @safetyUnblockTitle.
  ///
  /// In en, this message translates to:
  /// **'Unblock {name}?'**
  String safetyUnblockTitle(String name);

  /// No description provided for @modQueue.
  ///
  /// In en, this message translates to:
  /// **'Moderation queue'**
  String get modQueue;

  /// No description provided for @modFilters.
  ///
  /// In en, this message translates to:
  /// **'Filter cases'**
  String get modFilters;

  /// No description provided for @modCase.
  ///
  /// In en, this message translates to:
  /// **'Report details'**
  String get modCase;

  /// No description provided for @modPost.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get modPost;

  /// No description provided for @modComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get modComment;

  /// No description provided for @modRestaurantReview.
  ///
  /// In en, this message translates to:
  /// **'Restaurant review'**
  String get modRestaurantReview;

  /// No description provided for @modItemReview.
  ///
  /// In en, this message translates to:
  /// **'Menu item review'**
  String get modItemReview;

  /// No description provided for @modPending.
  ///
  /// In en, this message translates to:
  /// **'Pending review'**
  String get modPending;

  /// No description provided for @modDismissed.
  ///
  /// In en, this message translates to:
  /// **'Dismissed'**
  String get modDismissed;

  /// No description provided for @modResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get modResolved;

  /// No description provided for @modDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss report'**
  String get modDismiss;

  /// No description provided for @modResolve.
  ///
  /// In en, this message translates to:
  /// **'Resolve report'**
  String get modResolve;

  /// No description provided for @modHide.
  ///
  /// In en, this message translates to:
  /// **'Hide content'**
  String get modHide;

  /// No description provided for @modRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore content'**
  String get modRestore;

  /// No description provided for @modAccessRequired.
  ///
  /// In en, this message translates to:
  /// **'Moderator access is required.'**
  String get modAccessRequired;

  /// No description provided for @modCaseChanged.
  ///
  /// In en, this message translates to:
  /// **'This case changed. Review the latest details before deciding.'**
  String get modCaseChanged;

  /// No description provided for @modRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load or save this moderation request.'**
  String get modRequestFailed;

  /// No description provided for @modEmpty.
  ///
  /// In en, this message translates to:
  /// **'No reports match these filters.'**
  String get modEmpty;

  /// No description provided for @modAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get modAll;

  /// No description provided for @modStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get modStatus;

  /// No description provided for @modContentType.
  ///
  /// In en, this message translates to:
  /// **'Content type'**
  String get modContentType;

  /// No description provided for @modReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get modReason;

  /// No description provided for @modDates.
  ///
  /// In en, this message translates to:
  /// **'Date range (UTC)'**
  String get modDates;

  /// No description provided for @modApplyFilters.
  ///
  /// In en, this message translates to:
  /// **'Apply filters'**
  String get modApplyFilters;

  /// No description provided for @modReporterExplanation.
  ///
  /// In en, this message translates to:
  /// **'Reporter\'s explanation'**
  String get modReporterExplanation;

  /// No description provided for @modOriginalEvidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence at submission'**
  String get modOriginalEvidence;

  /// No description provided for @modCurrentEvidence.
  ///
  /// In en, this message translates to:
  /// **'Current published content'**
  String get modCurrentEvidence;

  /// No description provided for @modOpenPost.
  ///
  /// In en, this message translates to:
  /// **'Open published post'**
  String get modOpenPost;

  /// No description provided for @modHistory.
  ///
  /// In en, this message translates to:
  /// **'Decision history'**
  String get modHistory;

  /// No description provided for @modNoDecisions.
  ///
  /// In en, this message translates to:
  /// **'No decisions yet.'**
  String get modNoDecisions;

  /// No description provided for @modEvidenceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This media preview is unavailable.'**
  String get modEvidenceUnavailable;

  /// No description provided for @modDecisionReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for this decision'**
  String get modDecisionReason;

  /// No description provided for @modConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm decision'**
  String get modConfirm;

  /// No description provided for @modPublishedContent.
  ///
  /// In en, this message translates to:
  /// **'Published content'**
  String get modPublishedContent;

  /// No description provided for @modHiddenContent.
  ///
  /// In en, this message translates to:
  /// **'Hidden for moderation'**
  String get modHiddenContent;

  /// No description provided for @modUnavailableContent.
  ///
  /// In en, this message translates to:
  /// **'Published content is unavailable'**
  String get modUnavailableContent;

  /// No description provided for @closureDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get closureDeleteAccount;

  /// No description provided for @closureImpactTitle.
  ///
  /// In en, this message translates to:
  /// **'What account deletion means'**
  String get closureImpactTitle;

  /// No description provided for @closurePersonalImpact.
  ///
  /// In en, this message translates to:
  /// **'Your personal account, profile, posts, comments, reviews, and saved activity will be removed. When Dishcrave receives your request, you’ll be signed out and cleanup will continue in the background.'**
  String get closurePersonalImpact;

  /// No description provided for @closureRetention.
  ///
  /// In en, this message translates to:
  /// **'Dishcrave may keep limited records for safety, disputes, and legal obligations. Backup copies can remain until their retention period ends.'**
  String get closureRetention;

  /// No description provided for @closureBusinessTitle.
  ///
  /// In en, this message translates to:
  /// **'Your restaurants'**
  String get closureBusinessTitle;

  /// No description provided for @closureBusinessImpact.
  ///
  /// In en, this message translates to:
  /// **'Your management access will end. Restaurant listings and legitimate restaurant content can remain. If you are the last manager, Dishcrave will review management access separately.'**
  String get closureBusinessImpact;

  /// No description provided for @closureNeedsManager.
  ///
  /// In en, this message translates to:
  /// **'Management access will need review.'**
  String get closureNeedsManager;

  /// No description provided for @closureKeepsManagers.
  ///
  /// In en, this message translates to:
  /// **'Other managers can keep their access.'**
  String get closureKeepsManagers;

  /// No description provided for @closureContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue to account deletion'**
  String get closureContinue;

  /// No description provided for @closureConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete your account?'**
  String get closureConfirmTitle;

  /// No description provided for @closureConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This request starts permanent deletion of your personal account and content. You can use the receipt on this device to follow the request after signing out.'**
  String get closureConfirmBody;

  /// No description provided for @closureDeleteMine.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get closureDeleteMine;

  /// No description provided for @closureChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking account deletion'**
  String get closureChecking;

  /// No description provided for @closureUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The account deletion service is temporarily unavailable. Please try again.'**
  String get closureUnavailable;

  /// No description provided for @closureOtherReceipt.
  ///
  /// In en, this message translates to:
  /// **'A request already exists for this account. Check its status on the device used to submit it.'**
  String get closureOtherReceipt;

  /// No description provided for @closureSubmitError.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t confirm your request. You can try again with the same receipt.'**
  String get closureSubmitError;

  /// No description provided for @closureVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity'**
  String get closureVerifyTitle;

  /// No description provided for @closureVerifyBody.
  ///
  /// In en, this message translates to:
  /// **'For your security, confirm the sign-in method connected to this account.'**
  String get closureVerifyBody;

  /// No description provided for @closureVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get closureVerify;

  /// No description provided for @closureVerifyError.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t verify this account. Check your sign-in details and try again.'**
  String get closureVerifyError;

  /// No description provided for @closureVerifyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t find a supported sign-in method for this account.'**
  String get closureVerifyUnavailable;

  /// No description provided for @closureUsePhone.
  ///
  /// In en, this message translates to:
  /// **'Verify by text message'**
  String get closureUsePhone;

  /// No description provided for @closureSmsCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get closureSmsCode;

  /// No description provided for @closureResend.
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get closureResend;

  /// No description provided for @closureStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Account deletion status'**
  String get closureStatusTitle;

  /// No description provided for @closureReceiptInfo.
  ///
  /// In en, this message translates to:
  /// **'Use the receipt saved on this device to check your request. You can return here from the sign-in screen.'**
  String get closureReceiptInfo;

  /// No description provided for @closureReceiptMissing.
  ///
  /// In en, this message translates to:
  /// **'No active request was found for this receipt. It may have been saved before submission or expired.'**
  String get closureReceiptMissing;

  /// No description provided for @closureStatusError.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t check your request. Please check your connection and try again.'**
  String get closureStatusError;

  /// No description provided for @closureRequested.
  ///
  /// In en, this message translates to:
  /// **'Your deletion request was received. Cleanup is queued.'**
  String get closureRequested;

  /// No description provided for @closureProcessing.
  ///
  /// In en, this message translates to:
  /// **'Your account deletion is in progress.'**
  String get closureProcessing;

  /// No description provided for @closureRetrying.
  ///
  /// In en, this message translates to:
  /// **'Cleanup paused after a temporary issue. Dishcrave will retry it.'**
  String get closureRetrying;

  /// No description provided for @closureCompleted.
  ///
  /// In en, this message translates to:
  /// **'Dishcrave has completed your account deletion request.'**
  String get closureCompleted;

  /// No description provided for @closureFailed.
  ///
  /// In en, this message translates to:
  /// **'Your account deletion has an issue that needs review. You can check this receipt again for an update.'**
  String get closureFailed;

  /// No description provided for @closureCheckStatus.
  ///
  /// In en, this message translates to:
  /// **'Check status'**
  String get closureCheckStatus;

  /// No description provided for @closureAllReceipts.
  ///
  /// In en, this message translates to:
  /// **'All receipts'**
  String get closureAllReceipts;

  /// No description provided for @tasteMatch.
  ///
  /// In en, this message translates to:
  /// **'Taste Match'**
  String get tasteMatch;

  /// No description provided for @tastePeople.
  ///
  /// In en, this message translates to:
  /// **'People with your taste'**
  String get tastePeople;

  /// No description provided for @tasteEarly.
  ///
  /// In en, this message translates to:
  /// **'Early match'**
  String get tasteEarly;

  /// No description provided for @tasteCommon.
  ///
  /// In en, this message translates to:
  /// **'Shared interests'**
  String get tasteCommon;

  /// No description provided for @tasteNone.
  ///
  /// In en, this message translates to:
  /// **'Rate the same dishes or restaurants to compare tastes.'**
  String get tasteNone;

  /// No description provided for @tasteDiscover.
  ///
  /// In en, this message translates to:
  /// **'Rate dishes and restaurants to discover people with similar tastes.'**
  String get tasteDiscover;

  /// No description provided for @tasteDishes.
  ///
  /// In en, this message translates to:
  /// **'Shared dishes'**
  String get tasteDishes;

  /// No description provided for @tastePlaces.
  ///
  /// In en, this message translates to:
  /// **'Shared restaurants'**
  String get tastePlaces;

  /// No description provided for @tasteYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get tasteYou;

  /// No description provided for @tastePeer.
  ///
  /// In en, this message translates to:
  /// **'Them'**
  String get tastePeer;

  /// No description provided for @tasteAbout.
  ///
  /// In en, this message translates to:
  /// **'Compare public ratings and food posts. A percentage appears after five shared ratings.'**
  String get tasteAbout;

  /// No description provided for @tastePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Let others compare your public ratings and food posts. Your saves and diet stay private.'**
  String get tastePrivacy;

  /// No description provided for @tasteFailed.
  ///
  /// In en, this message translates to:
  /// **'Taste Match is unavailable right now.'**
  String get tasteFailed;

  /// No description provided for @tasteShared.
  ///
  /// In en, this message translates to:
  /// **'Ratings in common · {count}'**
  String tasteShared(int count);

  /// No description provided for @tasteEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated match'**
  String get tasteEstimate;

  /// No description provided for @tasteDetails.
  ///
  /// In en, this message translates to:
  /// **'See your comparison'**
  String get tasteDetails;

  /// No description provided for @tasteTopics.
  ///
  /// In en, this message translates to:
  /// **'Food interests in common · {count}'**
  String tasteTopics(int count);

  /// No description provided for @pickTitle.
  ///
  /// In en, this message translates to:
  /// **'What should I eat?'**
  String get pickTitle;

  /// No description provided for @pickHint.
  ///
  /// In en, this message translates to:
  /// **'Find a dish you’ll love'**
  String get pickHint;

  /// No description provided for @pickCraving.
  ///
  /// In en, this message translates to:
  /// **'What are you craving?'**
  String get pickCraving;

  /// No description provided for @pickMany.
  ///
  /// In en, this message translates to:
  /// **'Choose one or more, or let us surprise you.'**
  String get pickMany;

  /// No description provided for @pickComfort.
  ///
  /// In en, this message translates to:
  /// **'Comfort food'**
  String get pickComfort;

  /// No description provided for @pickLight.
  ///
  /// In en, this message translates to:
  /// **'Something light'**
  String get pickLight;

  /// No description provided for @pickPizza.
  ///
  /// In en, this message translates to:
  /// **'Pizza & pasta'**
  String get pickPizza;

  /// No description provided for @pickExplore.
  ///
  /// In en, this message translates to:
  /// **'Something new'**
  String get pickExplore;

  /// No description provided for @pickCoffee.
  ///
  /// In en, this message translates to:
  /// **'Coffee & drinks'**
  String get pickCoffee;

  /// No description provided for @pickSweet.
  ///
  /// In en, this message translates to:
  /// **'Something sweet'**
  String get pickSweet;

  /// No description provided for @pickStreet.
  ///
  /// In en, this message translates to:
  /// **'Street food'**
  String get pickStreet;

  /// No description provided for @pickSurprise.
  ///
  /// In en, this message translates to:
  /// **'Surprise me'**
  String get pickSurprise;

  /// No description provided for @pickQuick.
  ///
  /// In en, this message translates to:
  /// **'Just pick for me'**
  String get pickQuick;

  /// No description provided for @pickBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget per dish'**
  String get pickBudget;

  /// No description provided for @pickUnder.
  ///
  /// In en, this message translates to:
  /// **'Under 100'**
  String get pickUnder;

  /// No description provided for @pickAny.
  ///
  /// In en, this message translates to:
  /// **'No preference'**
  String get pickAny;

  /// No description provided for @pickWhere.
  ///
  /// In en, this message translates to:
  /// **'Where are you eating?'**
  String get pickWhere;

  /// No description provided for @pickArea.
  ///
  /// In en, this message translates to:
  /// **'Area or branch'**
  String get pickArea;

  /// No description provided for @pickAnywhere.
  ///
  /// In en, this message translates to:
  /// **'Anywhere'**
  String get pickAnywhere;

  /// No description provided for @pickNear.
  ///
  /// In en, this message translates to:
  /// **'Near me · 5 km'**
  String get pickNear;

  /// No description provided for @pickNoGps.
  ///
  /// In en, this message translates to:
  /// **'No verified map pins yet. Choose an area instead.'**
  String get pickNoGps;

  /// No description provided for @pickGpsFail.
  ///
  /// In en, this message translates to:
  /// **'Location unavailable. Choose an area or try again.'**
  String get pickGpsFail;

  /// No description provided for @pickFilters.
  ///
  /// In en, this message translates to:
  /// **'More filters'**
  String get pickFilters;

  /// No description provided for @pickMeal.
  ///
  /// In en, this message translates to:
  /// **'Meal'**
  String get pickMeal;

  /// No description provided for @pickMorning.
  ///
  /// In en, this message translates to:
  /// **'Breakfast'**
  String get pickMorning;

  /// No description provided for @pickLunch.
  ///
  /// In en, this message translates to:
  /// **'Lunch'**
  String get pickLunch;

  /// No description provided for @pickDinner.
  ///
  /// In en, this message translates to:
  /// **'Dinner'**
  String get pickDinner;

  /// No description provided for @pickDiet.
  ///
  /// In en, this message translates to:
  /// **'These options apply to the restaurant. Confirm the ingredients of each dish before ordering.'**
  String get pickDiet;

  /// No description provided for @pickNoHours.
  ///
  /// In en, this message translates to:
  /// **'No confirmed hours yet'**
  String get pickNoHours;

  /// No description provided for @pickFind.
  ///
  /// In en, this message translates to:
  /// **'Find my picks'**
  String get pickFind;

  /// No description provided for @pickNext.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get pickNext;

  /// No description provided for @pickBest.
  ///
  /// In en, this message translates to:
  /// **'Your best match'**
  String get pickBest;

  /// No description provided for @pickTry.
  ///
  /// In en, this message translates to:
  /// **'Worth exploring'**
  String get pickTry;

  /// No description provided for @pickDifferent.
  ///
  /// In en, this message translates to:
  /// **'Unexpected pick'**
  String get pickDifferent;

  /// No description provided for @pickReason.
  ///
  /// In en, this message translates to:
  /// **'Matches your craving'**
  String get pickReason;

  /// No description provided for @pickMenu.
  ///
  /// In en, this message translates to:
  /// **'From the restaurant’s menu'**
  String get pickMenu;

  /// No description provided for @pickPeer.
  ///
  /// In en, this message translates to:
  /// **'Highly rated by someone with similar taste'**
  String get pickPeer;

  /// No description provided for @pickBookmark.
  ///
  /// In en, this message translates to:
  /// **'Based on your saved dishes and places'**
  String get pickBookmark;

  /// No description provided for @pickPicks.
  ///
  /// In en, this message translates to:
  /// **'Your picks'**
  String get pickPicks;

  /// No description provided for @pickView.
  ///
  /// In en, this message translates to:
  /// **'View dish'**
  String get pickView;

  /// No description provided for @pickMore.
  ///
  /// In en, this message translates to:
  /// **'Show me something else'**
  String get pickMore;

  /// No description provided for @pickEdit.
  ///
  /// In en, this message translates to:
  /// **'Change filters'**
  String get pickEdit;

  /// No description provided for @pickSave.
  ///
  /// In en, this message translates to:
  /// **'Save dish'**
  String get pickSave;

  /// No description provided for @pickRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove saved dish'**
  String get pickRemove;

  /// No description provided for @pickSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved dishes'**
  String get pickSaved;

  /// No description provided for @pickEmptySaved.
  ///
  /// In en, this message translates to:
  /// **'Tap the bookmark on a dish to keep it here.'**
  String get pickEmptySaved;

  /// No description provided for @pickEmpty.
  ///
  /// In en, this message translates to:
  /// **'No dishes match those filters yet.'**
  String get pickEmpty;

  /// No description provided for @pickStrict.
  ///
  /// In en, this message translates to:
  /// **'Prices, hours and dietary details must be listed to match a filter.'**
  String get pickStrict;

  /// No description provided for @pickError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the menus. Please try again.'**
  String get pickError;

  /// No description provided for @pickSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update your saved dishes.'**
  String get pickSaveError;

  /// No description provided for @pickDistance.
  ///
  /// In en, this message translates to:
  /// **'{km} km away'**
  String pickDistance(String km);

  /// No description provided for @passportTitle.
  ///
  /// In en, this message translates to:
  /// **'Food passport'**
  String get passportTitle;

  /// No description provided for @passportHint.
  ///
  /// In en, this message translates to:
  /// **'Your visits, dishes and monthly recap'**
  String get passportHint;

  /// No description provided for @passportBadge.
  ///
  /// In en, this message translates to:
  /// **'Founding Foodie'**
  String get passportBadge;

  /// No description provided for @passportPlaces.
  ///
  /// In en, this message translates to:
  /// **'Restaurants'**
  String get passportPlaces;

  /// No description provided for @passportDishes.
  ///
  /// In en, this message translates to:
  /// **'Dishes'**
  String get passportDishes;

  /// No description provided for @passportAreas.
  ///
  /// In en, this message translates to:
  /// **'Neighborhoods'**
  String get passportAreas;

  /// No description provided for @passportLog.
  ///
  /// In en, this message translates to:
  /// **'Log a visit'**
  String get passportLog;

  /// No description provided for @passportStamp.
  ///
  /// In en, this message translates to:
  /// **'Stamp passport'**
  String get passportStamp;

  /// No description provided for @passportWhen.
  ///
  /// In en, this message translates to:
  /// **'Visit date'**
  String get passportWhen;

  /// No description provided for @passportDish.
  ///
  /// In en, this message translates to:
  /// **'Dish tried (optional)'**
  String get passportDish;

  /// No description provided for @passportPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid in EGP (optional)'**
  String get passportPaid;

  /// No description provided for @passportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount with up to two decimal places.'**
  String get passportInvalid;

  /// No description provided for @passportArea.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood (optional)'**
  String get passportArea;

  /// No description provided for @passportCuisine.
  ///
  /// In en, this message translates to:
  /// **'Cuisine (optional)'**
  String get passportCuisine;

  /// No description provided for @passportRate.
  ///
  /// In en, this message translates to:
  /// **'Your rating (optional)'**
  String get passportRate;

  /// No description provided for @passportSaved.
  ///
  /// In en, this message translates to:
  /// **'Passport stamped'**
  String get passportSaved;

  /// No description provided for @passportSync.
  ///
  /// In en, this message translates to:
  /// **'Sync this visit'**
  String get passportSync;

  /// No description provided for @passportPrivate.
  ///
  /// In en, this message translates to:
  /// **'Save privately to your account, including the amount paid.'**
  String get passportPrivate;

  /// No description provided for @passportLocal.
  ///
  /// In en, this message translates to:
  /// **'This visit stays on this device.'**
  String get passportLocal;

  /// No description provided for @passportError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t update your passport. Please retry.'**
  String get passportError;

  /// No description provided for @passportOffline.
  ///
  /// In en, this message translates to:
  /// **'Some activity couldn’t load. Only local visits are shown.'**
  String get passportOffline;

  /// No description provided for @passportEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your first stamp awaits'**
  String get passportEmpty;

  /// No description provided for @passportIntro.
  ///
  /// In en, this message translates to:
  /// **'Visit a restaurant and log it here. Your reviews and tagged posts add stamps automatically.'**
  String get passportIntro;

  /// No description provided for @passportExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore nearby spots'**
  String get passportExplore;

  /// No description provided for @passportStamps.
  ///
  /// In en, this message translates to:
  /// **'Stamps'**
  String get passportStamps;

  /// No description provided for @passportMap.
  ///
  /// In en, this message translates to:
  /// **'Food map'**
  String get passportMap;

  /// No description provided for @passportRecap.
  ///
  /// In en, this message translates to:
  /// **'Recap'**
  String get passportRecap;

  /// No description provided for @passportFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorite cuisines'**
  String get passportFavorites;

  /// No description provided for @passportDistricts.
  ///
  /// In en, this message translates to:
  /// **'Neighborhoods explored'**
  String get passportDistricts;

  /// No description provided for @passportNoArea.
  ///
  /// In en, this message translates to:
  /// **'Add a neighborhood to your next stamp to unlock an area.'**
  String get passportNoArea;

  /// No description provided for @passportNoDish.
  ///
  /// In en, this message translates to:
  /// **'Log a dish or rate a menu item to see it here.'**
  String get passportNoDish;

  /// No description provided for @passportNoPins.
  ///
  /// In en, this message translates to:
  /// **'Visited spots appear here once their locations are verified.'**
  String get passportNoPins;

  /// No description provided for @passportPins.
  ///
  /// In en, this message translates to:
  /// **'Only verified locations are shown.'**
  String get passportPins;

  /// No description provided for @passportMonth.
  ///
  /// In en, this message translates to:
  /// **'Your month in food'**
  String get passportMonth;

  /// No description provided for @passportTop.
  ///
  /// In en, this message translates to:
  /// **'Top spot'**
  String get passportTop;

  /// No description provided for @passportBest.
  ///
  /// In en, this message translates to:
  /// **'Top cuisine'**
  String get passportBest;

  /// No description provided for @passportSpent.
  ///
  /// In en, this message translates to:
  /// **'Logged spending'**
  String get passportSpent;

  /// No description provided for @passportNew.
  ///
  /// In en, this message translates to:
  /// **'New neighborhoods'**
  String get passportNew;

  /// No description provided for @passportShare.
  ///
  /// In en, this message translates to:
  /// **'Share recap'**
  String get passportShare;

  /// No description provided for @passportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t share the recap. Try again.'**
  String get passportFailed;

  /// No description provided for @passportUnknown.
  ///
  /// In en, this message translates to:
  /// **'Date unavailable'**
  String get passportUnknown;

  /// No description provided for @passportNoMonth.
  ///
  /// In en, this message translates to:
  /// **'Log a dated visit for your first monthly recap.'**
  String get passportNoMonth;

  /// No description provided for @passportNoCuisine.
  ///
  /// In en, this message translates to:
  /// **'Add a cuisine to a visit to see your favorites.'**
  String get passportNoCuisine;

  /// No description provided for @passportOpen.
  ///
  /// In en, this message translates to:
  /// **'Tap to open'**
  String get passportOpen;

  /// No description provided for @passportClose.
  ///
  /// In en, this message translates to:
  /// **'Close passport'**
  String get passportClose;

  /// No description provided for @passportIdentity.
  ///
  /// In en, this message translates to:
  /// **'Identity'**
  String get passportIdentity;

  /// No description provided for @passportHolder.
  ///
  /// In en, this message translates to:
  /// **'Holder'**
  String get passportHolder;

  /// No description provided for @passportNumber.
  ///
  /// In en, this message translates to:
  /// **'Passport no.'**
  String get passportNumber;

  /// No description provided for @passportIssued.
  ///
  /// In en, this message translates to:
  /// **'Date of issue'**
  String get passportIssued;

  /// No description provided for @passportHome.
  ///
  /// In en, this message translates to:
  /// **'Top neighborhood'**
  String get passportHome;

  /// No description provided for @passportFirst.
  ///
  /// In en, this message translates to:
  /// **'First stamp goes here'**
  String get passportFirst;

  /// No description provided for @passportFirstAction.
  ///
  /// In en, this message translates to:
  /// **'Stamp your first table'**
  String get passportFirstAction;

  /// No description provided for @passportInspect.
  ///
  /// In en, this message translates to:
  /// **'Open restaurant'**
  String get passportInspect;

  /// No description provided for @passportManifest.
  ///
  /// In en, this message translates to:
  /// **'Tasting manifest'**
  String get passportManifest;

  /// No description provided for @passportVisas.
  ///
  /// In en, this message translates to:
  /// **'Exploration visas'**
  String get passportVisas;

  /// No description provided for @passportAtlas.
  ///
  /// In en, this message translates to:
  /// **'Food atlas'**
  String get passportAtlas;

  /// No description provided for @passportPass.
  ///
  /// In en, this message translates to:
  /// **'Boarding pass'**
  String get passportPass;

  /// No description provided for @passportPostcard.
  ///
  /// In en, this message translates to:
  /// **'Share postcard'**
  String get passportPostcard;

  /// No description provided for @passportVolume.
  ///
  /// In en, this message translates to:
  /// **'Personal edition'**
  String get passportVolume;

  /// No description provided for @passportEntry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get passportEntry;

  /// No description provided for @passportTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn the page'**
  String get passportTurn;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
