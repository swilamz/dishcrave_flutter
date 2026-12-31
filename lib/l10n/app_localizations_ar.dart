// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String activityPostLike(String name) {
    return 'أعجب $name بمنشورك';
  }

  @override
  String activityPostComment(String name) {
    return 'علّق $name على منشورك';
  }

  @override
  String activityPostReply(String name) {
    return 'ردّ $name على تعليقك';
  }

  @override
  String postPhotoPosition(int index, int count) {
    return 'صورة $index من $count';
  }

  @override
  String postVideoPosition(int index, int count) {
    return 'فيديو $index من $count';
  }

  @override
  String get loadingContent => 'جارٍ التحميل';

  @override
  String get profileNamePreview => 'اسمك';

  @override
  String get profileHandlePreview => 'اسم المستخدم';

  @override
  String get profileNoSharedEmail => 'لم تتم مشاركة بريد إلكتروني';

  @override
  String profileEmailMissing(String provider) {
    return 'لم يشارك $provider بريدًا إلكترونيًا. يمكنك إضافة وسيلة تواصل عامة لاحقًا.';
  }

  @override
  String profileEmailConnected(String provider) {
    return 'مرتبط بحسابك على $provider 🔒';
  }

  @override
  String get profileEmailLocked =>
      'هذا بريد تسجيل الدخول. يتطلب تغييره التحقق، وهو غير متاح حاليًا.';

  @override
  String get profileOptionalEmail =>
      'اختياري، ولن يظهر ضمن معلومات التواصل العامة.';

  @override
  String get findMyTable => 'اعثر على طاولتي';

  @override
  String get recommendationsForYou => 'أماكن تناسب ذوقك';

  @override
  String get recommendationsDiscover => 'أماكن تستحق الاكتشاف';

  @override
  String get recommendationsTaste => 'يناسب المأكولات التي اخترتها';

  @override
  String get recommendationsFollowed => 'أنت تتابع هذا المطعم';

  @override
  String get recommendationsSaved => 'لقد حفظت هذا المطعم';

  @override
  String get recommendationsLocal => 'في منطقة اخترتها';

  @override
  String get recommendationsSimilar =>
      'مأكولات تشبه ما في الأماكن التي حفظتها أو تابعتها';

  @override
  String get recommendationsChecked => 'تم التحقق من الموقع أو القائمة';

  @override
  String get popularCommunityStories => 'قصص رائجة من المجتمع';

  @override
  String get collectionsTitle => 'المجموعات';

  @override
  String get collectionsAllSaved => 'كل الأماكن المحفوظة';

  @override
  String get collectionsCreate => 'مجموعة جديدة';

  @override
  String get collectionsName => 'اسم المجموعة';

  @override
  String get collectionsEmpty => 'أنشئ مجموعتك الأولى';

  @override
  String get collectionsEmptyBody =>
      'اجمع الأماكن التي تناسب خططك في مجموعة واحدة.';

  @override
  String get collectionsNoSaved => 'لا توجد أماكن محفوظة بعد';

  @override
  String get collectionsNoSavedBody => 'احفظ مطعمًا لتعود إليه من هنا لاحقًا.';

  @override
  String get collectionsNoPlaces => 'هذه المجموعة فارغة';

  @override
  String get collectionsNoPlacesBody => 'أضف مطعمًا لتبدأ قائمتك.';

  @override
  String get collectionsAddPlace => 'أضف مطعمًا';

  @override
  String get collectionsRemovePlace => 'إزالة من المجموعة';

  @override
  String get collectionsRename => 'إعادة تسمية المجموعة';

  @override
  String get collectionsDelete => 'حذف المجموعة';

  @override
  String get collectionsDeleteBody =>
      'سيُحذف هذا التجميع وتبقى المطاعم التي حفظتها في قائمة كل الأماكن المحفوظة.';

  @override
  String get collectionsError => 'تعذّر تحديث مجموعاتك';

  @override
  String get collectionsRetryBody => 'تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get collectionsAccountChanged =>
      'تغيّر الحساب الذي سجّلت الدخول به. أعد فتح المجموعات للمتابعة.';

  @override
  String get collectionsChanged =>
      'تغيّرت هذه المجموعة على جهاز آخر. راجعها وحاول مرة أخرى.';

  @override
  String get collectionsFull => 'تضم هذه المجموعة 100 مطعم بالفعل.';

  @override
  String collectionsPlaceCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString مكان',
      many: '$countString مكانًا',
      few: '$countString أماكن',
      two: 'مكانان',
      one: 'مكان واحد',
      zero: 'بلا أماكن',
    );
    return '$_temp0';
  }

  @override
  String get reviewOverall => 'التقييم العام';

  @override
  String get reviewYes => 'نعم';

  @override
  String get reviewNo => 'لا';

  @override
  String get reviewTaste => 'المذاق';

  @override
  String get reviewValue => 'القيمة مقابل السعر';

  @override
  String get reviewService => 'الخدمة';

  @override
  String get reviewAtmosphere => 'الأجواء';

  @override
  String get reviewPortion => 'حجم الوجبة';

  @override
  String get reviewOptionalDetails => 'أضف تفاصيل (اختياري)';

  @override
  String get reviewNoScore => 'بلا تقييم';

  @override
  String get reviewWouldRecommend => 'هل تنصح بهذا المطعم؟';

  @override
  String get reviewRecommends => 'ينصح بهذا المطعم';

  @override
  String get reviewWouldNotRecommend => 'لا ينصح بهذا المطعم';

  @override
  String get reviewFromBusiness => 'مراجعة من حساب تجاري';

  @override
  String get reviewSummaryRetry => 'أعد محاولة تحميل ملخص التقييمات';

  @override
  String get editRestaurantReview => 'تعديل تقييمك';

  @override
  String get restaurantUnrated => 'لا توجد تقييمات بعد';

  @override
  String restaurantRatingCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString تقييمًا',
      few: '$countString تقييمات',
      two: 'تقييمان',
      one: 'تقييم واحد',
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

    return '$starsString من ٥، $countString تقييمات';
  }

  @override
  String get reviewSummaryUnavailable => 'ملخص تقييمات العملاء غير متاح.';

  @override
  String get itemNoCustomerReviews => 'لا توجد تقييمات من العملاء حتى الآن.';

  @override
  String get restaurantOwnStories => 'من المطعم';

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
      other: '$countString تقييم من العملاء',
      many: '$countString تقييمًا من العملاء',
      few: '$countString تقييمات من العملاء',
      two: 'تقييمان من العملاء',
      one: 'تقييم واحد من العملاء',
      zero: 'بلا تقييمات من العملاء',
    );
    return 'تقييم العملاء: $score · $_temp0';
  }

  @override
  String get guestBrowse => 'تصفّح المطاعم كضيف';

  @override
  String get guestSearchHint => 'مطعم أو حي أو طبق';

  @override
  String get guestSaveSignIn => 'سجّل الدخول لحفظ هذا المطعم.';

  @override
  String get guestReviewSignIn => 'سجّل الدخول لكتابة مراجعة.';

  @override
  String get guestSaveResume => 'هل تريد حفظ هذا المطعم؟';

  @override
  String guestRating(int rating) {
    final intl.NumberFormat ratingNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String ratingString = ratingNumberFormat.format(rating);

    return '$ratingString من 5 نجوم';
  }

  @override
  String get discoveryClearFilters => 'مسح عوامل التصفية';

  @override
  String get discoveryFilters => 'عوامل التصفية';

  @override
  String get discoveryFilterAny => 'أي خيار';

  @override
  String get discoveryCuisine => 'نوع المطبخ';

  @override
  String get discoveryCity => 'المدينة';

  @override
  String get discoveryNeighborhood => 'الحي';

  @override
  String get discoveryAvailability => 'حالة المطعم';

  @override
  String get discoveryOperating => 'يعمل';

  @override
  String get discoveryTemporarilyClosed => 'مغلق مؤقتًا';

  @override
  String get discoveryPermanentlyClosed => 'مغلق نهائيًا';

  @override
  String get discoveryDining => 'خيارات تناول الطعام';

  @override
  String get discoveryDineIn => 'تناول الطعام داخل المطعم';

  @override
  String get discoveryTakeaway => 'طلبات خارجية';

  @override
  String get discoveryDietary => 'الخيارات الغذائية';

  @override
  String get discoveryVegan => 'نباتي صرف';

  @override
  String get discoveryVegetarian => 'نباتي';

  @override
  String get discoveryHalal => 'حلال';

  @override
  String get discoveryGlutenFree => 'خالٍ من الغلوتين';

  @override
  String get discoveryMenuBudget => 'أقل سعر لصنف منشور بالقائمة (جنيه مصري)';

  @override
  String discoveryBudgetLimit(String amount) {
    return 'حتى $amount';
  }

  @override
  String get discoveryBudgetExplanation =>
      'يعتمد على أقل سعر منشور لصنف واحد بالجنيه المصري، وليس متوسط تكلفة الوجبة.';

  @override
  String get discoveryOpenNow => 'مفتوح الآن';

  @override
  String get discoveryHoursEvidence =>
      'تظهر النتائج فقط للمطاعم التي تمت مراجعة ساعات عملها المحلية.';

  @override
  String get discoveryApplyFilters => 'تطبيق عوامل التصفية';

  @override
  String get discoveryFiltersEmpty => 'لا توجد مطاعم تطابق عوامل التصفية.';

  @override
  String get listingOpenNow => 'مفتوح الآن';

  @override
  String get listingClosedNow => 'مغلق الآن';

  @override
  String get dirCompleteMenu => 'القائمة محددة على أنها كاملة من قِبل المطعم';

  @override
  String get telemetrySettings => 'التحليلات والتشخيصات';

  @override
  String get telemetryExplanation =>
      'الخياران متوقفان افتراضيًا. تسري اختياراتك على هذا الجهاز ويمكن تغييرها في أي وقت.';

  @override
  String get telemetryUsage => 'مشاركة تحليلات الاستخدام';

  @override
  String get telemetryUsageDetail =>
      'شارك بيانات الميزات التي تستخدمها، مثل فتح القوائم أو حفظ المطاعم. تستخدم التقارير معرّفًا لتثبيت التطبيق.';

  @override
  String get telemetryDiagnostics => 'مشاركة تشخيصات الأعطال';

  @override
  String get telemetryDiagnosticsDetail =>
      'شارك تقارير تقنية لمساعدتنا في إعادة إنتاج الأعطال وأخطاء التطبيق.';

  @override
  String get telemetryError => 'تعذّر تحديث هذا التفضيل. حاول مرة أخرى.';

  @override
  String get correctionTitle => 'اقترح تصحيحًا';

  @override
  String get correctionAddress => 'العنوان غير صحيح';

  @override
  String get correctionPin => 'الموقع على الخريطة غير صحيح';

  @override
  String get correctionClosed => 'المطعم مغلق نهائيًا';

  @override
  String get correctionHours => 'ساعات العمل غير صحيحة';

  @override
  String get correctionMenu => 'قائمة الطعام قديمة';

  @override
  String get correctionPrice => 'السعر غير صحيح';

  @override
  String get correctionDuplicate => 'صفحة مكررة للمطعم';

  @override
  String get correctionBranch => 'بيانات الفرع غير صحيحة';

  @override
  String get correctionContact => 'بيانات التواصل غير صحيحة';

  @override
  String get correctionPrivacy =>
      'أخبرنا بما يحتاج إلى تحديث وأرفق مصدرًا عامًا إن توفر. سيراجع فريق Dishcrave اقتراحك.';

  @override
  String get correctionExplanation => 'ما الذي يحتاج إلى تصحيح؟';

  @override
  String get correctionSelect => 'ما المعلومة غير الصحيحة؟';

  @override
  String get correctionSend => 'أرسل الاقتراح';

  @override
  String get correctionReceived => 'شكرًا لك. أُرسل اقتراحك للمراجعة.';

  @override
  String get correctionSignIn => 'سجّل الدخول لاقتراح تصحيح.';

  @override
  String get correctionApprove => 'قبول الاقتراح';

  @override
  String get correctionApplyVerified => 'تطبيق التصحيح الموثّق';

  @override
  String get correctionVerifiedApplied => 'تم تطبيق التصحيح الموثّق';

  @override
  String get correctionEditChange => 'تعديل التصحيح الموثّق';

  @override
  String get correctionCurrentListing => 'بيانات الفرع الحالية';

  @override
  String get correctionLatitude => 'خط العرض';

  @override
  String get correctionLongitude => 'خط الطول';

  @override
  String get correctionUpdatedHours => 'ساعات العمل المحدّثة';

  @override
  String get correctionOperatingStatus => 'حالة العمل';

  @override
  String get correctionOperating => 'يعمل';

  @override
  String get correctionTemporarilyClosed => 'مغلق مؤقتًا';

  @override
  String get correctionPermanentlyClosed => 'مغلق نهائيًا';

  @override
  String get correctionEvidenceUrl => 'رابط المصدر العام';

  @override
  String get correctionSourceType => 'نوع المصدر';

  @override
  String get correctionSourceOfficial => 'دليل الفروع الرسمي';

  @override
  String get correctionSourceOwner => 'معلومات من صاحب النشاط';

  @override
  String get correctionSourceMap => 'مصدر خرائط مرخّص';

  @override
  String get correctionSourceField => 'تحقّق ميداني';

  @override
  String get correctionConfidence => 'درجة الثقة بالمصدر';

  @override
  String get correctionConfidenceHigh => 'مرتفعة';

  @override
  String get correctionConfidenceMedium => 'متوسطة';

  @override
  String get correctionDateChecked => 'تاريخ التحقّق';

  @override
  String get correctionAttestation => 'تحقّقت من المصدر لهذا الفرع تحديدًا.';

  @override
  String get correctionRequired => 'أكمل هذا الحقل.';

  @override
  String get correctionReasonRequired => 'أدخل سبب القرار.';

  @override
  String get correctionInvalidCoordinates => 'أدخل إحداثيات صالحة للفرع.';

  @override
  String get correctionInvalidUrl => 'أدخل رابط HTTPS عامًا.';

  @override
  String get correctionEvidenceInvalid =>
      'تأكّد من مطابقة المصدر والقيم لهذا الفرع.';

  @override
  String get correctionReject => 'رفض الاقتراح';

  @override
  String get home => 'الرئيسية';

  @override
  String get explore => 'استكشف';

  @override
  String get create => 'إنشاء';

  @override
  String get activity => 'النشاط';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get forYou => 'لك';

  @override
  String get following => 'أتابعهم';

  @override
  String get follow => 'متابعة';

  @override
  String get settings => 'الإعدادات';

  @override
  String get language => 'اللغة';

  @override
  String get appearance => 'المظهر';

  @override
  String get light => 'فاتح';

  @override
  String get dark => 'داكن';

  @override
  String get system => 'حسب النظام';

  @override
  String get settingsAdminTools => 'أدوات الإدارة';

  @override
  String get preferences => 'التفضيلات';

  @override
  String get account => 'الحساب';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get permissions => 'الأذونات';

  @override
  String get privacy => 'الخصوصية';

  @override
  String get editProfile => 'تعديل الملف الشخصي';

  @override
  String get editPost => 'تعديل المنشور';

  @override
  String get deletePost => 'حذف المنشور';

  @override
  String get cancel => 'إلغاء';

  @override
  String get delete => 'حذف';

  @override
  String get commentOptions => 'خيارات التعليق';

  @override
  String get editComment => 'تعديل التعليق';

  @override
  String get deleteComment => 'حذف التعليق';

  @override
  String get deleteCommentTitle => 'حذف هذا التعليق؟';

  @override
  String get deleteCommentWarning => 'لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get commentWait =>
      'انتهت مهلة التعديل البالغة عشر دقائق. لا يزال بإمكانك حذف تعليقك.';

  @override
  String get commentChangeFailed => 'تعذّر تحديث التعليق. حاول مرة أخرى.';

  @override
  String get commentEdited => 'تم التعديل';

  @override
  String get saveChanges => 'حفظ التغييرات';

  @override
  String get saving => 'جارٍ الحفظ…';

  @override
  String get profileReadFailed =>
      'تعذر تحميل ملفك الشخصي. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get caption => 'الوصف';

  @override
  String get location => 'الموقع';

  @override
  String get posts => 'المنشورات';

  @override
  String get saved => 'المحفوظات';

  @override
  String get places => 'الأماكن';

  @override
  String get comments => 'حول المائدة';

  @override
  String get reply => 'رد';

  @override
  String get addComment => 'أضف تعليقًا…';

  @override
  String get writeReply => 'اكتب ردًا…';

  @override
  String get conversation => 'شارك في الحوار';

  @override
  String get viewComments => 'عرض التعليقات والردود';

  @override
  String get startConversation => 'ابدأ الحوار';

  @override
  String get sendComment => 'إرسال التعليق';

  @override
  String get likeComment => 'إعجاب بالتعليق';

  @override
  String get unlikeComment => 'إلغاء الإعجاب بالتعليق';

  @override
  String get likePost => 'إعجاب بالمنشور';

  @override
  String get unlikePost => 'إلغاء الإعجاب بالمنشور';

  @override
  String get sharePost => 'مشاركة المنشور';

  @override
  String get savePost => 'حفظ المنشور';

  @override
  String get unsavePost => 'إلغاء حفظ المنشور';

  @override
  String get postOptions => 'خيارات المنشور';

  @override
  String get yourStory => 'تجربتك مع الطعام';

  @override
  String get skip => 'تخطَّ';

  @override
  String get continueButton => 'متابعة';

  @override
  String get login => 'تسجيل الدخول';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get name => 'الاسم';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get bio => 'نبذة عنك';

  @override
  String get changePhoto => 'تغيير الصورة';

  @override
  String get google => 'المتابعة باستخدام Google';

  @override
  String get apple => 'المتابعة باستخدام Apple';

  @override
  String get guest => 'المتابعة كضيف';

  @override
  String get forgot => 'نسيت كلمة المرور؟';

  @override
  String get chooseMedia => 'اختيار صور وفيديوهات';

  @override
  String get addMore => 'إضافة المزيد';

  @override
  String get previewPost => 'معاينة المنشور';

  @override
  String get publishStory => 'نشر التجربة';

  @override
  String get foodCategory => 'فئة الطعام';

  @override
  String get hashtags => 'الوسوم';

  @override
  String get all => 'الكل';

  @override
  String get pasta => 'مكرونة';

  @override
  String get pizza => 'بيتزا';

  @override
  String get burgers => 'برجر';

  @override
  String get sushi => 'سوشي';

  @override
  String get dessert => 'حلويات';

  @override
  String get coffee => 'قهوة';

  @override
  String get other => 'أخرى';

  @override
  String get deleteTitle => 'حذف هذا المنشور؟';

  @override
  String get deleteWarning =>
      'سيُحذف المنشور وتعليقاته وصوره وفيديوهاته. لا يمكن التراجع عن ذلك.';

  @override
  String get editWindow => 'متاح خلال أول ١٠ دقائق بعد النشر';

  @override
  String get deleted => 'تم حذف المنشور.';

  @override
  String get noRecent => 'لا توجد منشورات حديثة';

  @override
  String get newStories => 'ستظهر تجارب الطعام الجديدة هنا.';

  @override
  String get profileUnavailable => 'هذا الملف الشخصي غير متاح.';

  @override
  String get justNow => 'الآن';

  @override
  String get yesterday => 'أمس';

  @override
  String minutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count دقيقة',
      many: 'منذ $count دقيقة',
      few: 'منذ $count دقائق',
      two: 'منذ دقيقتين',
      one: 'منذ دقيقة',
      zero: 'الآن',
    );
    return '$_temp0';
  }

  @override
  String hoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count ساعة',
      few: 'منذ $count ساعات',
      two: 'منذ ساعتين',
      one: 'منذ ساعة',
    );
    return '$_temp0';
  }

  @override
  String daysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'منذ $count يومًا',
      few: 'منذ $count أيام',
      two: 'منذ يومين',
      one: 'أمس',
    );
    return '$_temp0';
  }

  @override
  String get ui0 => 'إضافة';

  @override
  String get ui1 => 'إضافة صنف';

  @override
  String get ui2 => 'إضافة صنف يدويًا';

  @override
  String get ui3 => 'إضافة صور';

  @override
  String get ui4 => 'المبلغ المدفوع (جنيه مصري، اختياري)';

  @override
  String get ui5 => 'جارٍ تحليل القائمة…';

  @override
  String get ui6 => 'على المائدة';

  @override
  String get ui7 => 'هاتف النشاط التجاري';

  @override
  String get ui8 => 'اسم مستخدم النشاط التجاري';

  @override
  String get ui9 => 'الكاميرا والصور والإشعارات.';

  @override
  String get ui10 => 'إلغاء الرد';

  @override
  String get ui11 => 'الفئة';

  @override
  String get ui12 => 'التواصل لخدمات الطعام والمناسبات';

  @override
  String get ui13 => 'اختر مطعمًا ورشّح وجبة';

  @override
  String get ui14 => 'اختيار من الصور';

  @override
  String get ui15 => 'مسح البحث';

  @override
  String get ui16 => 'امسح البحث أو اختر فئة أخرى.';

  @override
  String get ui17 => 'أغلق هذه النافذة وحاول مجددًا.';

  @override
  String get ui18 => 'التعليق على المنشور';

  @override
  String get ui19 => 'التعليقات غير متاحة';

  @override
  String get ui20 => 'المتابعة برقم الهاتف';

  @override
  String get ui21 => 'تعذّر تحميل التعليقات';

  @override
  String get ui22 => 'رمز الدولة';

  @override
  String get ui23 => 'إنشاء حساب';

  @override
  String get ui24 => 'إنشاء منشور طعام';

  @override
  String get ui25 => 'اكتشف صُنّاع المحتوى';

  @override
  String get ui26 => 'اكتشف الطعام';

  @override
  String get ui27 => 'الاسم الظاهر';

  @override
  String get ui28 => 'تم';

  @override
  String get ui29 => 'تعديل الصنف';

  @override
  String get ui30 => 'تابع بعض صُنّاع المحتوى لتظهر تجاربهم هنا.';

  @override
  String get ui31 => 'المتابعون والإعجابات والتعليقات. اختياري.';

  @override
  String get ui32 => 'تجربة طعام';

  @override
  String get ui33 => 'طعام، أشخاص، أماكن…';

  @override
  String get ui34 => 'طعام رائع.\nأجمل معًا.';

  @override
  String get ui35 => 'إنجازات أو جوائز';

  @override
  String get ui36 => 'رابط إنستغرام أو حساب اجتماعي آخر';

  @override
  String get ui37 => 'احتفظ بأماكنك المفضلة';

  @override
  String get ui38 => 'لنبدأ الإعداد! 🚀';

  @override
  String get ui39 => 'الموقع (اختياري)';

  @override
  String get ui40 => 'اجعل هذه المساحة تناسب ذوقك';

  @override
  String get ui41 => 'تحديد الكل كمقروء';

  @override
  String get ui42 => 'ربما لاحقًا';

  @override
  String get ui43 =>
      'الوسائط غير متاحة. تحقق من اتصالك بالإنترنت وحاول مجددًا.';

  @override
  String get ui44 => 'تم تحديث القائمة!';

  @override
  String get ui45 => 'الحي أو المدينة';

  @override
  String get ui46 => 'لم نعثر على صُنّاع محتوى';

  @override
  String get ui47 => 'لا توجد نتائج قريبة';

  @override
  String get ui48 => 'لم نعثر على أماكن';

  @override
  String get ui49 => 'لا يوجد شيء هنا بعد';

  @override
  String get ui50 => 'الاسم الرسمي للنشاط التجاري';

  @override
  String get ui51 => 'الموقع الإلكتروني الرسمي';

  @override
  String get ui52 => 'على هذا الهاتف';

  @override
  String get playFeedVideo => 'تشغيل الفيديو';

  @override
  String get videoReplay => 'إعادة تشغيل الفيديو';

  @override
  String get videoMute => 'كتم صوت الفيديو';

  @override
  String get videoUnmute => 'تشغيل صوت الفيديو';

  @override
  String get videoExit => 'الخروج من ملء الشاشة';

  @override
  String get videoSeek => 'تغيير موضع الفيديو';

  @override
  String get videoBuffering => 'جارٍ تحميل الفيديو';

  @override
  String get videoRemaining => 'الوقت المتبقي';

  @override
  String get videoDuration => 'مدة الفيديو';

  @override
  String get pauseFeedVideo => 'إيقاف الفيديو مؤقتًا';

  @override
  String get ui53 => 'فتح الفيديو';

  @override
  String get ui54 => 'تفضيل آخر';

  @override
  String get ui55 => 'كلمة المالك';

  @override
  String get ui56 => 'رقم الهاتف';

  @override
  String get ui57 => 'السعر (جنيه مصري)';

  @override
  String get ui58 => 'إعدادات الملف الشخصي';

  @override
  String get ui59 => 'البريد الإلكتروني العام للنشاط';

  @override
  String get ui60 => 'بريد التواصل العام';

  @override
  String get ui61 => 'إعادة إرسال الرمز';

  @override
  String get ui62 => 'رابط الحجز أو الطلب';

  @override
  String get ui63 => 'حفظ';

  @override
  String get ui64 => 'احفظ مطعمًا أثناء الاستكشاف.';

  @override
  String get ui65 => 'حفظ التوصية';

  @override
  String get ui66 => 'مسح مجددًا';

  @override
  String get ui67 => 'مسح القائمة';

  @override
  String get ui68 => 'امسح قائمتك';

  @override
  String get ui69 => 'إرسال رمز التحقق';

  @override
  String get ui70 => 'شارك حتى ست صور وفيديوهات';

  @override
  String get ui71 => 'شارك تجربتك';

  @override
  String get ui72 => 'نبذة قصيرة';

  @override
  String get ui73 => 'سجّل الدخول للمشاركة في الحوار.';

  @override
  String get ui74 => 'تسجيل الخروج من Dishcrave؟';

  @override
  String get ui75 => 'الطبق المميز';

  @override
  String get ui76 => 'رابط اجتماعي';

  @override
  String get ui77 => 'البقاء';

  @override
  String get ui78 => 'عنوان الشارع';

  @override
  String get ui79 => 'إضافة مطعم (اختياري)';

  @override
  String get ui80 => 'الشعار التعريفي';

  @override
  String get ui81 => 'التقاط صورة';

  @override
  String get ui82 => 'اضغط على إنشاء لمشاركة أول صورة أو فيديو لطعامك.';

  @override
  String get ui83 => 'اضغط لتقييم هذه الوجبة';

  @override
  String get ui84 => 'ما الذي جعل هذه التجربة مميزة؟';

  @override
  String get ui85 => 'أخبرنا بتفضيلك الآخر';

  @override
  String get ui86 => 'جرّب مطبخًا آخر أو امسح البحث.';

  @override
  String get ui87 => 'جرّب اسمًا أو اسم مستخدم آخر.';

  @override
  String get ui88 => 'جرّب بحثًا آخر أو شارك اكتشافك الخاص.';

  @override
  String get ui89 => 'تحقّق';

  @override
  String get ui90 => 'موقع إلكتروني أو مدونة طعام';

  @override
  String get ui91 => 'ما الذي تحبه؟';

  @override
  String get ui92 => 'ما نوع هذا المكان؟';

  @override
  String get ui93 => 'بماذا تنصح؟';

  @override
  String get ui94 => 'ماذا على مائدتك؟';

  @override
  String get ui95 => 'أي وجبة؟';

  @override
  String get ui96 => 'كتابة تقييم مطعم';

  @override
  String get ui97 =>
      'يمكنك العودة بالحساب نفسه. التجارب المحفوظة على هذا الهاتف ستبقى هنا.';

  @override
  String get ui98 => 'توصيتك تهمنا';

  @override
  String get ui99 => 'تجربتك';

  @override
  String get ui100 => 'مائدتك وتجاربك';

  @override
  String get ui101 => 'هدوء قليل في الوقت الحالي';

  @override
  String get ui102 => 'ماسح قوائم الطعام الذكي';

  @override
  String get ui103 => 'الخريطة';

  @override
  String get ui104 => 'الرائج';

  @override
  String get ui105 => 'صُنّاع المحتوى';

  @override
  String get onboardDiscoverTitle => 'عالم يستحق\nأن تتذوقه.';

  @override
  String get onboardShareTitle => 'وراء كل طبق\nحكاية.';

  @override
  String get onboardConnectTitle => 'اعثر على من\nيشاركونك شغفك.';

  @override
  String get onboardExploreTitle => 'اتبع\nشهيتك.';

  @override
  String get onboardDiscoverBody =>
      'اكتشف أطباقًا مميزة وأماكن خفية في حيّك والحكايات وراء كل طبق.';

  @override
  String get onboardShareBody =>
      'التقط أول لقمة وشارك صورك وفيديوهاتك والأماكن التي أحببتها.';

  @override
  String get onboardConnectBody =>
      'تابع محبّي الطعام وصُنّاع المحتوى. هناك دائمًا مكان لك على مائدتنا.';

  @override
  String get onboardExploreBody =>
      'احفظ أطباقك المفضلة واستكشف مطابخ جديدة. دع فضولك يقودك إلى مذاق رائع.';

  @override
  String get storyHeading => 'تجربة تستحق المشاركة.';

  @override
  String get storyBody => 'أول لقمة. أجمل ضوء. رؤيتك الخاصة.';

  @override
  String get storyBusinessHeading => 'أنشئ قصة لمطعمك';

  @override
  String get storyBusinessCaption =>
      'اعرض طبقًا، شارك عرضًا، أو أعلن عن جديد مطعمك.';

  @override
  String get storyTagProduct => 'أضف صنفًا من القائمة (اختياري)';

  @override
  String get storyLocationMissing => 'لم يضف هذا المطعم موقعًا عامًا بعد.';

  @override
  String get storyChooseBusiness => 'اختر مطعمًا تديره';

  @override
  String get storyDraftIdentityMismatch =>
      'هذه المسودة مرتبطة بهوية نشر أخرى، وقد احتفظنا بها.';

  @override
  String get storyLegacyTagRemoval =>
      'سيؤدي حفظ التعديل إلى إزالة إشارة المطعم السابقة من هذه القصة.';

  @override
  String get addStory => 'أضف قصة';

  @override
  String storyPostingAs(String restaurant) {
    return 'النشر باسم $restaurant';
  }

  @override
  String get storyBusinessLoading =>
      'جارٍ التحقق من صلاحية إدارة المطعم. جرّب زر الإنشاء بعد لحظات.';

  @override
  String get storyBusinessUnavailable =>
      'اختر مطعمًا موثّقًا تديره لتنشر قصة باسم المطعم.';

  @override
  String get storyReviewPersonalOnly => 'انتقل إلى ملفك الشخصي لكتابة تقييم.';

  @override
  String get storyRecoverOlderDraft => 'استرجاع مسودة سابقة';

  @override
  String get storyRecoverOlderDraftBody =>
      'حُفظت هذه المسودة من دون تحديد هوية النشر. هل تود استرجاعها في شاشة الإنشاء الحالية؟';

  @override
  String get storyRecoverDraft => 'استرجاع المسودة';

  @override
  String get storyDraftSaveError =>
      'تعذّر حفظ المسودة على هذا الجهاز. حاول مرة أخرى.';

  @override
  String get storyPublishError => 'تعذّر نشر القصة. لا تزال مسودتك محفوظة هنا.';

  @override
  String get storyPublished => 'تم نشر قصتك.';

  @override
  String get storySavedLocally => 'تم حفظ قصتك على هذا الجهاز.';

  @override
  String get sixMedia => 'حتى ٦ صور وفيديوهات بأي ترتيب';

  @override
  String get reorder => 'اسحب لترتيب صور تجربتك';

  @override
  String get previewHeading => 'نظرة أخيرة';

  @override
  String get preparing => 'جارٍ تجهيز منشورك…';

  @override
  String get foodStory => 'تجربة طعام';

  @override
  String get noRestaurant => 'بدون مطعم';

  @override
  String get limitReached => 'وصلت إلى الحد الأقصى';

  @override
  String get accountInfo =>
      'يُحفظ اسمك ونوع حسابك وتفضيلاتك مع حساب Dishcrave عند تسجيل الدخول.';

  @override
  String get privacyInfo =>
      'تفاصيل حسابك خاصة. تُشارك المنشورات والتعليقات مع أعضاء المجتمع المسجّلين.';

  @override
  String get discoverBadge => 'اكتشف شيئًا لذيذًا';

  @override
  String get shareBadge => 'شارك لحظة جميلة';

  @override
  String get connectBadge => 'الطعام الجميل يجمعنا';

  @override
  String get exploreBadge => 'مذاقك المفضل التالي ينتظرك';

  @override
  String get deleteFailure => 'تعذّر حذف المنشور. حاول مجددًا.';

  @override
  String get profileFailure => 'تعذّر الحفظ. تعديلاتك ما زالت موجودة.';

  @override
  String get editExpired =>
      'انتهت فترة التعديل البالغة ١٠ دقائق. تم الاحتفاظ بنصك.';

  @override
  String get editConflict =>
      'تم تعديل المنشور على جهاز آخر. انسخ تعديلاتك ثم افتح أحدث نسخة.';

  @override
  String get uploadInterrupted =>
      'توقف الرفع. حُفظت مسودتك. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get mediaNetwork =>
      'تعذّر الاتصال بخدمة الوسائط. تحقق من اتصالك بالإنترنت وحاول مجددًا.';

  @override
  String get sendFailure => 'تعذّر الإرسال. نصك ما زال موجودًا؛ حاول مجددًا.';

  @override
  String get likeFailure => 'تعذّر حفظ الإعجاب. حاول مجددًا.';

  @override
  String get followers => 'المتابعون';

  @override
  String get replayIntro => 'عرض المقدمة مجددًا';

  @override
  String likesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إعجابًا',
      few: '$count إعجابات',
      two: 'إعجابان',
      one: 'إعجاب واحد',
      zero: 'لا إعجابات بعد',
    );
    return '$_temp0';
  }

  @override
  String get completion0 =>
      'تساعدنا بعض الأذونات على تقديم تجربة أفضل. القرار لك دائمًا!';

  @override
  String get completion1 => 'مكان يجمعنا لنكتشف ونعود للقمة أخرى.';

  @override
  String get completion2 =>
      'يمكن أن يحتوي المنشور على ٦ صور وفيديوهات كحد أقصى.';

  @override
  String get completion3 => 'أضف وصفًا لتحكي تجربتك مع الطعام.';

  @override
  String get completion4 => 'إضافة صورة غلاف';

  @override
  String get completion5 => 'حول مائدتك.';

  @override
  String get completion6 => 'اسأل عن الطبق أو شارك توصية.';

  @override
  String get completion7 =>
      'كن أول من يكتب تقييمًا. تُحفظ التقييمات على هذا الهاتف حاليًا.';

  @override
  String get completion8 => 'شاركنا شيئًا على المائدة';

  @override
  String get completion9 => 'تعذّر حفظ التغييرات على هذا الجهاز.';

  @override
  String get completion10 =>
      'راجع بريدك الإلكتروني لمعرفة خطوات إعادة تعيين كلمة المرور.';

  @override
  String get completion11 => 'اختر صورة أو فيديو أولًا.';

  @override
  String get completion12 => 'اختر الوجبة التي تقيّمها.';

  @override
  String get completion13 => 'امسح البحث أو اختر فئة أخرى.';

  @override
  String get completion14 =>
      'جارٍ تحميل منشورات المجتمع. اسحب لأسفل للمحاولة مجددًا إذا انقطع الاتصال.';

  @override
  String get completion15 => 'حوارات وعلاقات ولحظات جميلة.';

  @override
  String get completion16 =>
      'تعذّر الوصول إلى الكاميرا أو الصور. راجع الأذونات في الإعدادات.';

  @override
  String get completion17 => 'تعذّر فتح الصور. راجع إذن الوصول في الإعدادات.';

  @override
  String get completion18 => 'تعذّر استعادة الوسائط. اخترها مجددًا.';

  @override
  String get completion19 => 'تجريبي';

  @override
  String get completion20 => 'حي تجريبي · مواقع توضيحية';

  @override
  String get completion21 =>
      'كل هذه الأذونات اختيارية. يمكنك استخدام Dishcrave دون تفعيلها.';

  @override
  String get completion22 => 'أدخل مبلغًا صحيحًا.';

  @override
  String get completion23 => 'ناقد خيالي · منشور تجريبي';

  @override
  String get completion24 =>
      'اعثر على من يشاركونك شغفك. شارك مائدتك.\nعالم من المذاقات ينتظرك.';

  @override
  String get completion25 => 'اتبع شهيتك.';

  @override
  String get completion26 => 'الذوق الجميل يأخذك لأماكن جديدة.';

  @override
  String get completion27 => 'لنجعل Dishcrave أجمل! 🍽️';

  @override
  String get completion28 =>
      'ستظهر هنا الإعجابات والتعليقات والمتابعون الجدد والإشارات.';

  @override
  String get completion29 => 'أصناف القائمة · الأسعار بالجنيه المصري';

  @override
  String get completion30 => 'أماكن قريبة';

  @override
  String get completion31 => 'لا توجد نتائج قريبة';

  @override
  String get completion32 => 'فتح الفيديو';

  @override
  String get completion33 => 'أو المتابعة باستخدام';

  @override
  String get completion34 =>
      'يستخرج الذكاء الاصطناعي الأصناف والفئات\nوالأسعار من قائمتك.';

  @override
  String get completion35 => 'مكان تجريبي';

  @override
  String get completion36 => 'مسح القائمة بالذكاء الاصطناعي';

  @override
  String get completion37 => 'اختر صنفًا واحدًا على الأقل لإضافته.';

  @override
  String get completion38 => 'المشاركة غير متاحة. حاول مجددًا.';

  @override
  String get completion39 => 'سجّل الدخول\nبرقم هاتفك.';

  @override
  String get completion40 =>
      'يدعم القوائم المطبوعة والمكتوبة يدويًا\nوالقوائم الرقمية.';

  @override
  String get completion41 =>
      'اسحب لأعلى هنا لتحديث مزيج المنشورات الرائجة والجديدة.';

  @override
  String get completion42 =>
      'صوّر قائمة مطعمك ليستخرج الذكاء الاصطناعي الأصناف والأسعار تلقائيًا.';

  @override
  String get completion43 => 'أضف صنفًا لم يتعرّف عليه الماسح';

  @override
  String get completion44 => 'تحقّق من\nرقم هاتفك.';

  @override
  String get completion45 => 'أين أكلت؟';

  @override
  String get completion46 => 'اكتب بعض الكلمات عن تجربتك.';

  @override
  String get completion47 =>
      'انتقل إلى لوحة التحكم لتسجيل مطعمك أو طلب إدارة مطعم مدرج.';

  @override
  String get completion48 => 'تساعد اختياراتك في تخصيص المنشورات المقترحة لك.';

  @override
  String get completion49 => 'ابقَ متصلًا بالإنترنت حتى يكتمل نشر منشورك.';

  @override
  String get completion50 => 'أهلًا بمحب الطعام! 👋';

  @override
  String get completion51 =>
      'قبل أن نكتشف المذاقات الجميلة معًا، لنتعرّف عليك.';

  @override
  String get completion52 => 'ما الذي يناسب ذوقك؟ 🍽️';

  @override
  String get completion53 => 'لكل محب للطعام حكاية. كيف ستستخدم Dishcrave؟';

  @override
  String get completion54 => 'لنُضف شخصيتك إلى ذوقك 🍽️';

  @override
  String get completion55 =>
      'اسمك وصورتك موجودان بالفعل. عدّل ما تشاء ليعبّر عنك.';

  @override
  String get completion56 => 'ما المذاقات التي تحبها؟ 🌮';

  @override
  String get completion57 => 'اختر ما تحب. يمكنك تعديل اختياراتك لاحقًا.';

  @override
  String get completion58 => 'ما أسلوبك في تقييم الطعام؟ ⭐';

  @override
  String get completion59 => 'هذا يصف أسلوبك ولا يقيّد تقييمك الصادق.';

  @override
  String get completion60 => 'أين تبدأ رحلتك مع الطعام؟ 📍';

  @override
  String get completion61 => 'ابحث عن مدينة أو حي. لا نطلب الوصول إلى موقعك.';

  @override
  String get completion62 => 'ابقَ على تواصل 🔗';

  @override
  String get completion63 =>
      'أضف الروابط التي تريد مشاركتها. يبقى بريد تسجيل الدخول خاصًا.';

  @override
  String get completion64 => 'لنضع مكانك على الخريطة! 📍';

  @override
  String get completion65 => 'يبقى حسابك الشخصي منفصلًا عن نشاطك التجاري.';

  @override
  String get completion66 => 'ماذا تقدّم؟ 🍕';

  @override
  String get completion67 => 'أخبر الزوار بما ينتظرهم قبل الزيارة.';

  @override
  String get completion68 => 'ساعد محبي الطعام في العثور عليك! 🗺️';

  @override
  String get completion69 =>
      'ابدأ بالعنوان ومواعيد العمل. ستتوفر علامة الخريطة مع خدمة المطاعم.';

  @override
  String get completion70 => 'وراء كل لقمة جميلة حكاية ❤️';

  @override
  String get completion71 => 'أخبر الجميع بما يميز مكانك.';

  @override
  String get completion72 => 'لنساعد الناس على زيارتك! 🚀';

  @override
  String get completion73 =>
      'تفتح الروابط موقعك أو صفحة الحجز. الحجز داخل Dishcrave غير متاح حاليًا.';

  @override
  String get completion74 => 'المطابخ المفضلة';

  @override
  String get completion75 => 'التفضيلات الغذائية';

  @override
  String get completion76 => 'نطاق الأسعار المفضل';

  @override
  String get completion77 => 'محب الطعام';

  @override
  String get completion78 => 'صاحب النشاط التجاري';

  @override
  String get completion79 => 'أنا هنا من أجل الطعام!';

  @override
  String get completion80 => 'أقدّم شيئًا مميزًا!';

  @override
  String get completion81 =>
      'أحب اكتشاف الأماكن المميزة ومشاركة التقييمات الصادقة والعثور على مذاقي المفضل التالي.';

  @override
  String get completion82 =>
      'أملك مطعمًا أو مقهى أو مخبزًا أو نشاطًا غذائيًا وأريد أن يكتشف الناس ما يميّزه.';

  @override
  String get completion83 => 'لنكمل معًا';

  @override
  String get completion84 => 'الانتقال إلى لوحة النشاط التجاري';

  @override
  String get completion85 => 'لنستكشف 🍔';

  @override
  String get completion86 => 'ناقد طعام';

  @override
  String get completion87 => 'تعديل تفضيلات الطعام';

  @override
  String get completion88 => 'تعديل تفاصيل النشاط التجاري';

  @override
  String get completion89 =>
      'تفضيلات الطعام جزء من ملفك في Dishcrave. حدّث ذوقك في أي وقت!';

  @override
  String get option0 => 'إيطالي';

  @override
  String get option1 => 'مصري';

  @override
  String get option2 => 'آسيوي';

  @override
  String get option3 => 'ياباني';

  @override
  String get option4 => 'مكسيكي';

  @override
  String get option5 => 'أمريكي';

  @override
  String get option6 => 'مأكولات بحرية';

  @override
  String get option7 => 'أكلات الشارع';

  @override
  String get option8 => 'حلويات';

  @override
  String get option9 => 'مخبز';

  @override
  String get option10 => 'مشويات';

  @override
  String get option11 => 'كل الأطعمة تناسبني!';

  @override
  String get option12 => 'نباتي';

  @override
  String get option13 => 'نباتي صرف';

  @override
  String get option14 => 'حلال';

  @override
  String get option15 => 'خالٍ من الغلوتين';

  @override
  String get option16 => 'المذاق والجودة';

  @override
  String get option17 => 'القيمة مقابل السعر';

  @override
  String get option18 => 'التقديم';

  @override
  String get option19 => 'الأجواء';

  @override
  String get option20 => 'الخدمة';

  @override
  String get option21 => 'أماكن خفية مميزة';

  @override
  String get option22 => 'حجم الوجبة';

  @override
  String get option23 => 'صريح تمامًا 🎯';

  @override
  String get option24 => 'تقول رأيك في الطبق بكل صدق.';

  @override
  String get option25 => 'روح إيجابية 🍽️';

  @override
  String get option26 => 'تبحث عمّا يستحق التجربة.';

  @override
  String get option27 => 'حكّاء يهتم بالتفاصيل 📖';

  @override
  String get option28 => 'تروي تجربة الوجبة بكل تفاصيلها.';

  @override
  String get option29 => 'سريع وبسيط ⚡';

  @override
  String get option30 => 'بضع كلمات صادقة ثم اللقمة التالية.';

  @override
  String get option31 => 'وجبات اقتصادية';

  @override
  String get option32 => 'طعام يومي';

  @override
  String get option33 => 'دلّل نفسك';

  @override
  String get option34 => 'مطاعم فاخرة';

  @override
  String get option35 => 'مطعم';

  @override
  String get option36 => 'مقهى';

  @override
  String get option37 => 'عربة طعام';

  @override
  String get option38 => 'كشك طعام';

  @override
  String get option39 => 'دافئ وهادئ';

  @override
  String get option40 => 'سهرة رومانسية';

  @override
  String get option41 => 'مناسب للعائلات';

  @override
  String get option42 => 'عصري واجتماعي';

  @override
  String get option43 => 'جلسات خارجية';

  @override
  String get option44 => 'وجبات سريعة';

  @override
  String get option45 => 'تناول الطعام بالمكان';

  @override
  String get option46 => 'استلام الطلب';

  @override
  String get option47 => 'توصيل';

  @override
  String get option48 => 'حجوزات';

  @override
  String get option49 => 'الاثنين';

  @override
  String get option50 => 'الثلاثاء';

  @override
  String get option51 => 'الأربعاء';

  @override
  String get option52 => 'الخميس';

  @override
  String get option53 => 'الجمعة';

  @override
  String get option54 => 'السبت';

  @override
  String get option55 => 'الأحد';

  @override
  String get option56 => 'أضف الاسم الذي تريد أن يعرفك الناس به.';

  @override
  String get option57 =>
      'اختر اسم مستخدم من ٣ إلى ٢٤ حرفًا أو رقمًا أو نقطة أو شرطة سفلية.';

  @override
  String get option58 => 'أدخل بريدًا إلكترونيًا صحيحًا أو اتركه فارغًا.';

  @override
  String get option59 => 'اختر كيف ستستخدم Dishcrave.';

  @override
  String get option60 => 'أضف اسم نشاطك التجاري.';

  @override
  String get option61 =>
      'اختر اسم مستخدم للنشاط من ٣ إلى ٢٤ حرفًا أو رقمًا أو نقطة أو شرطة سفلية.';

  @override
  String get option62 => 'أدخل رقم هاتف صحيحًا.';

  @override
  String get option63 => 'أدخل اسمك.';

  @override
  String get option64 => 'أدخل بريدًا إلكترونيًا صحيحًا.';

  @override
  String get option65 => 'استخدم ٨ أحرف على الأقل.';

  @override
  String get option66 => 'إظهار كلمة المرور';

  @override
  String get option67 => 'إخفاء كلمة المرور';

  @override
  String get option68 => 'أدخل اسمك';

  @override
  String get option69 =>
      'استخدم من ٣ إلى ٢٤ حرفًا أو رقمًا أو نقطة أو شرطة سفلية.';

  @override
  String get option70 => 'صورة الملف الشخصي';

  @override
  String get option71 => 'شعار النشاط التجاري';

  @override
  String get option72 => 'صورة الغلاف';

  @override
  String get option73 => 'صور النشاط التجاري';

  @override
  String get option74 => 'ما الذي يهمك؟';

  @override
  String get option75 => 'مواعيد العمل';

  @override
  String get option76 => 'الخدمات';

  @override
  String get option77 => 'العنوان';

  @override
  String get option78 => 'المدينة';

  @override
  String get option79 => 'الحي';

  @override
  String get static0 => '١٢:٠٠–٢٣:٠٠ أو مغلق';

  @override
  String get static1 =>
      'أبحث عن أفضل برجر في المدينة 🍔 | مذاق صادق وليالٍ جميلة.';

  @override
  String get static2 => 'سعادة مخبوزة طازجة كل يوم 🥐';

  @override
  String get static3 => 'عاشق محترف للبيتزا 🍕';

  @override
  String get static4 =>
      'هذه النسخة غير متصلة بخدمة تسجيل الدخول. تعذّر إنشاء الحساب.';

  @override
  String get static5 =>
      'هذا مطعم تجريبي من مجموعة Dishcrave. تصفّح تجارب الطعام واحفظه للإلهام. ستتوفر المواقع الموثقة ومواعيد العمل وتقييمات المجتمع مع خدمة المطاعم.';

  @override
  String get static6 =>
      'سنرسل إليك رمز تحقق. تتطلب الرسائل الفعلية خطة Firebase مدفوعة؛ يمكنك حاليًا تجربة الرقم 1000000000 والرمز 123456.';

  @override
  String get remaining0 => 'تفاصيل النشاط التجاري';

  @override
  String get remaining1 => 'تفضيلات الطعام';

  @override
  String get remaining2 => 'نطاق الأسعار';

  @override
  String get remaining3 => 'ما الذي يهمك؟';

  @override
  String get remaining4 => 'أسلوب التقييم';

  @override
  String get remaining5 => 'نوع النشاط التجاري';

  @override
  String get remaining6 => 'فئة الطعام';

  @override
  String get remaining7 => 'مواعيد العمل';

  @override
  String get remaining8 => 'مدينة النشاط التجاري';

  @override
  String get remaining9 => 'المنطقة';

  @override
  String get remaining10 => 'التواصل';

  @override
  String get remaining11 => 'أسلوبك';

  @override
  String get remaining12 => 'روابطك';

  @override
  String get remaining13 => 'الصور';

  @override
  String get remaining14 => 'النشاط التجاري غير موثّق';

  @override
  String get remaining15 => 'المدينة أو الحي';

  @override
  String get last0 => 'نشاط تجاري';

  @override
  String get last1 => 'مكان لك على المائدة.';

  @override
  String get last2 => 'عُد إلى حسابك.';

  @override
  String get last3 => 'أهلًا بعودتك.';

  @override
  String get last4 => 'ابدأ حكايتك مع الطعام.';

  @override
  String get last5 =>
      'أدخل بريد حسابك للحصول على رابط إعادة تعيين كلمة المرور.';

  @override
  String get last6 => 'اكتشافك التالي ينتظرك.';

  @override
  String get last7 => 'إرسال رابط إعادة التعيين';

  @override
  String get last8 => 'إنشاء حساب';

  @override
  String get last9 => 'التحقق من الهاتف';

  @override
  String get last10 => 'البريد الإلكتروني';

  @override
  String get last11 => 'اسم المستخدم غير متاح';

  @override
  String get last12 => 'تعذّر حفظ ملفك الشخصي. تفاصيلك ما زالت موجودة.';

  @override
  String replyingTo(String name) {
    return 'الرد على $name';
  }

  @override
  String hostedBy(String name) {
    return 'يدير النشاط $name. يبقى النشاط غير موثّق حتى تؤكده Dishcrave.';
  }

  @override
  String get closerLook => 'يستحق نظرة أقرب';

  @override
  String get bizDashboard => 'لوحة الأعمال';

  @override
  String get bizSetup => 'إعداد مطعمك';

  @override
  String get renamePending =>
      'أرسلنا الاسم للمراجعة. سيبقى الاسم الحالي ظاهرًا حتى الموافقة.';

  @override
  String get renameRequests => 'تغييرات الاسم';

  @override
  String proposedName(Object name) {
    return 'الاسم المقترح: $name';
  }

  @override
  String get bizName => 'اسم المطعم';

  @override
  String get bizCategory => 'نوع النشاط';

  @override
  String get bizDescription => 'الوصف';

  @override
  String get bizEmail => 'البريد الإلكتروني للنشاط';

  @override
  String get bizPhone => 'رقم هاتف النشاط';

  @override
  String get bizApplicant => 'اسم المالك أو المدير';

  @override
  String get bizAddress => 'عنوان المطعم';

  @override
  String get bizLocation => 'الموقع';

  @override
  String get bizEvidence =>
      'إثبات الملكية: بيانات التسجيل أو مرجع تجاري يمكن التحقق منه';

  @override
  String get bizHours => 'مواعيد العمل';

  @override
  String get bizLogo => 'اختيار شعار المطعم';

  @override
  String get bizCover => 'اختيار صورة الغلاف';

  @override
  String get bizMenus => 'اختيار صور القائمة (حتى ٦)';

  @override
  String get bizReview => 'مراجعة الطلب';

  @override
  String get bizSubmit => 'إرسال للتحقق';

  @override
  String get bizDraft => 'حفظ المسودة';

  @override
  String get bizAlmost => 'أوشكت على الانتهاء!';

  @override
  String get bizSubmitted => 'تم إنشاء ملف نشاطك وإرساله للتحقق.';

  @override
  String get bizPending => 'التحقق قيد الانتظار';

  @override
  String get bizApproved => 'تم التحقق';

  @override
  String get bizRejected => 'مرفوض';

  @override
  String get bizChanges => 'مطلوب تعديلات';

  @override
  String get bizGo => 'الانتقال إلى لوحة الأعمال';

  @override
  String get bizGreeting => 'إليك أداء مطعمك.';

  @override
  String get bizViews => 'زيارات الملف';

  @override
  String get bizSaves => 'حفظ المطعم';

  @override
  String get bizTagged => 'المنشورات المشار فيها للمطعم';

  @override
  String get bizDirections => 'طلبات الاتجاهات';

  @override
  String get bizMentions => 'الإشارات الأخيرة';

  @override
  String get bizTop => 'أفضل المنشورات';

  @override
  String get bizFeedback => 'آراء العملاء';

  @override
  String get bizEdit => 'تعديل ملف المطعم';

  @override
  String get demoStories => 'القصص';

  @override
  String get demoReviews => 'التقييمات';

  @override
  String get demoAbout => 'نبذة';

  @override
  String get bizMenu => 'القائمة';

  @override
  String get bizPhotos => 'صور المطعم';

  @override
  String get bizNoData => 'لا يوجد نشاط بعد';

  @override
  String get bizLoadError => 'تعذر تحميل هذه المعلومات. حاول مجددًا.';

  @override
  String get bizSaveError =>
      'تعذر الحفظ. تحقق من البيانات والاتصال ثم حاول مجددًا.';

  @override
  String get bizRequired => 'يرجى إكمال هذا الحقل';

  @override
  String get bizMediaRequired => 'اختر شعارًا وصورة غلاف قبل الإرسال.';

  @override
  String get bizAdmin => 'التحقق من الأنشطة';

  @override
  String get bizApprove => 'موافقة';

  @override
  String get bizReject => 'رفض';

  @override
  String get bizRequestChanges => 'طلب تعديلات';

  @override
  String get bizNote => 'ملاحظات القرار';

  @override
  String get bizFollowers => 'المتابعون';

  @override
  String get bizFollow => 'متابعة';

  @override
  String get bizUnfollow => 'إلغاء المتابعة';

  @override
  String get bizLoadMore => 'تحميل المزيد';

  @override
  String get bizNewFollower => 'بدأ بمتابعتك';

  @override
  String get bizRestaurantFollower => 'بدأ بمتابعة';

  @override
  String get bizNotifications => 'تفضيلات الإشعارات';

  @override
  String get bizPushUnavailable =>
      'إشعارات الهاتف غير مهيأة. تظل إشعارات النشاط متاحة.';

  @override
  String get bizRestaurantFollowers => 'متابعو المطعم الجدد';

  @override
  String get bizVerificationUpdates => 'تحديثات التحقق';

  @override
  String get bizCompletion => 'اكتمال الملف';

  @override
  String get bizSave => 'حفظ';

  @override
  String get bizCancel => 'إلغاء';

  @override
  String get bizProfile => 'ملف المطعم';

  @override
  String get bizDiscover => 'اكتشف المطاعم';

  @override
  String get bizDays => 'أيام';

  @override
  String get bizComments => 'التعليقات والردود';

  @override
  String get bizLikes => 'إعجابات المنشورات';

  @override
  String get bizEmptyFollowing => 'تابع الأشخاص والمطاعم لبناء مجتمعك.';

  @override
  String get bizVerificationUpdate => 'تم تحديث حالة التحقق من مطعمك';

  @override
  String get bizMentionNotification => 'أشار إلى مطعمك';

  @override
  String get bizReviewNotification => 'كتب تقييمًا لمطعمك';

  @override
  String get googleSignInFailed =>
      'تعذر إكمال تسجيل الدخول باستخدام Google. حاول مجددًا.';

  @override
  String get bizDraftStatus => 'مسودة خاصة';

  @override
  String get bizDraftHint =>
      'أرسل بيانات مطعمك للتحقق منها. تبقى المسودة خاصة حتى تكتمل المراجعة.';

  @override
  String get bizValidEmail => 'أدخل بريدًا إلكترونيًا صالحًا للنشاط.';

  @override
  String get bizValidPhone => 'أدخل رقم هاتف صالحًا للنشاط.';

  @override
  String get bizMoreDetails => 'يرجى إضافة تفاصيل أكثر.';

  @override
  String get emailDelivery => 'حالة رسائل البريد';

  @override
  String get emailPublicReason => 'رسالة لصاحب النشاط التجاري';

  @override
  String get emailPrivateNotes => 'ملاحظات خاصة للمسؤول (لا تُرسل بالبريد)';

  @override
  String get emailVerifyTitle => 'أكّد بريدك الإلكتروني لتلقي تحديثات الطلب';

  @override
  String get emailVerifyBody =>
      'حفظنا طلبك. أضف بريد تسجيل الدخول وأكّده لتلقي تحديثات المراجعة. بريد التواصل الخاص بالنشاط منفصل عن بريد حسابك.';

  @override
  String get emailVerifySend => 'إرسال رسالة تأكيد البريد';

  @override
  String get emailVerifyCheck => 'أكدت بريدي الإلكتروني';

  @override
  String get emailVerifyNew => 'عنوان البريد الإلكتروني';

  @override
  String get emailVerifySent => 'راجع صندوق بريدك، ثم عُد إلى هنا للتأكيد.';

  @override
  String get emailVerifyError =>
      'تعذر تأكيد البريد. حاول مجددًا أو أعد تسجيل الدخول إذا طُلب منك ذلك.';

  @override
  String get emailVerifyStill =>
      'لم يتم تأكيد بريدك بعد. افتح رابط التأكيد أولًا.';

  @override
  String get emailStatusQueued => 'في قائمة الإرسال';

  @override
  String get emailStatusBlocked => 'يلزم إكمال الإعداد أو تأكيد البريد';

  @override
  String get emailStatusSending => 'جارٍ الإرسال';

  @override
  String get emailStatusRetry => 'بانتظار إعادة المحاولة';

  @override
  String get emailStatusAccepted => 'قبله مزود البريد';

  @override
  String get emailStatusSent => 'أرسله مزود البريد';

  @override
  String get emailStatusDelivered => 'تم التسليم بتأكيد المزود';

  @override
  String get emailStatusFailed => 'فشل الإرسال';

  @override
  String get emailStatusReview => 'يحتاج إلى مراجعة المسؤول';

  @override
  String get emailStatusSuperseded => 'طلب سابق أو مستبدل';

  @override
  String get emailStatusBounced => 'تعذر تسليم الرسالة';

  @override
  String get emailStatusComplained => 'أُبلغ عنه كبريد مزعج';

  @override
  String get emailDeliveryInfo =>
      'قبول مزود البريد للرسالة لا يؤكد تسليمها. افتح السجل لعرض الحدث والمحاولات.';

  @override
  String get emailAttempts => 'المحاولات';

  @override
  String get emailProviderId => 'معرّف الرسالة لدى المزود';

  @override
  String get emailNoRecords => 'لا توجد سجلات بريد بعد.';

  @override
  String get emailTypeAdmin => 'طلب مراجعة للمسؤول';

  @override
  String get emailTypePending => 'تأكيد استلام طلب المالك';

  @override
  String get emailTypeApproved => 'موافقة للمالك';

  @override
  String get emailTypeRejected => 'رفض للمالك';

  @override
  String get emailTypeChanges => 'طلب تعديلات من المالك';

  @override
  String get emailActivityPending => 'طلب توثيق نشاطك التجاري قيد المراجعة.';

  @override
  String get emailActivityAdmin => 'طلب جديد لتوثيق نشاط تجاري';

  @override
  String get emailActivityApproved => 'تهانينا! أصبح مطعمك موثقًا.';

  @override
  String get emailActivityRejected =>
      'لم تتم الموافقة على طلب توثيق نشاطك التجاري.';

  @override
  String get emailActivityChanges => 'نحتاج إلى معلومات إضافية عن مطعمك.';

  @override
  String get emailStatusOpened => 'فُتحت الرسالة بحسب المزود';

  @override
  String get emailStatusClicked => 'فُتح الرابط بحسب المزود';

  @override
  String get mediaVideoUnavailable =>
      'الفيديو غير متاح. تحقق من اتصالك بالإنترنت وحاول مجددًا.';

  @override
  String authCodeSent(String number) {
    return 'أدخل الرمز المكوّن من ٦ أرقام المُرسل إلى\n$number';
  }

  @override
  String get authSixDigitCode => 'أدخل الرمز المكوّن من ٦ أرقام.';

  @override
  String get authEgypt => 'مصر';

  @override
  String get authSaudiArabia => 'السعودية';

  @override
  String get authUae => 'الإمارات العربية المتحدة';

  @override
  String get authUnitedStates => 'الولايات المتحدة';

  @override
  String get authUnitedKingdom => 'المملكة المتحدة';

  @override
  String get authIndia => 'الهند';

  @override
  String get authInvalidCode =>
      'الرمز غير مطابق. تحقق من الرسالة وحاول مجددًا.';

  @override
  String get authExpiredCode => 'انتهت صلاحية الرمز. أرسل رمزًا جديدًا.';

  @override
  String get authPhoneUnavailable =>
      'تسجيل الدخول بالهاتف غير مُعدّ لهذا الإصدار على آيفون بعد.';

  @override
  String get authCredentials => 'البريد الإلكتروني أو كلمة المرور غير صحيحين.';

  @override
  String get authEmailInUse =>
      'يوجد حساب بهذا البريد الإلكتروني. سجّل الدخول بدلًا من ذلك.';

  @override
  String get authDisabled => 'تم تعطيل هذا الحساب.';

  @override
  String get authTooManyAttempts => 'محاولات كثيرة. انتظر قليلًا وحاول مجددًا.';

  @override
  String get authConnection => 'تعذّر الاتصال. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get authCodeFailure => 'تعذّر إرسال رمز التحقق. حاول مجددًا.';

  @override
  String get permTitle => 'استمتع بكل مزايا ديشكريف';

  @override
  String get permDescription => 'اختر كيف تشارك تجارب الطعام وتبقى على تواصل.';

  @override
  String get permNotifications => 'الإشعارات';

  @override
  String get permNotificationsWhy =>
      'تابع تحديثات المتابعين والتعليقات ومجتمع الطعام. منح الإذن لا يضمن وصول الإشعارات الفورية.';

  @override
  String get permPhotos => 'الصور والفيديوهات';

  @override
  String get permPhotosWhy =>
      'اختر عناصر محددة عبر منتقي النظام. لا يحتاج ديشكريف إلى الوصول إلى مكتبتك بالكامل.';

  @override
  String get permCamera => 'الكاميرا';

  @override
  String get permCameraWhy =>
      'صوّر طبقًا أو امسح قائمة مطعمك. يمكنك رفع صور موجودة دون منح إذن الكاميرا.';

  @override
  String get permGranted => 'مسموح';

  @override
  String get permLimited => 'الصور المحددة فقط';

  @override
  String get permQuiet => 'الإشعارات الهادئة مسموحة';

  @override
  String get permPicker => 'منتقي النظام جاهز · لا حاجة إلى إذن المكتبة';

  @override
  String get permDenied => 'غير مسموح · يمكنك المحاولة مجددًا';

  @override
  String get permSettings => 'غير مسموح · غيّره في الإعدادات';

  @override
  String get permRestricted => 'مقيّد بسياسة الجهاز';

  @override
  String get permUnavailable => 'غير متاح على هذا الجهاز';

  @override
  String get permUnknown => 'لم يُطلب بعد';

  @override
  String get permChecking => 'جارٍ التحقق من أذونات الجهاز…';

  @override
  String get permTryPicker => 'جرّب منتقي الصور';

  @override
  String get permOpenSettings => 'إدارة في الإعدادات';

  @override
  String get permOptionalExplanation =>
      'هذه المزايا اختيارية. يتاح زر المتابعة عند جاهزية الإشعارات والكاميرا واختيار الصور. ويمكنك المتابعة بمزايا محدودة وتفعيل الأذونات لاحقًا في الإعدادات.';

  @override
  String get permContinueOptional => 'المتابعة بمزايا محدودة';

  @override
  String get permSaving => 'جارٍ الحفظ…';

  @override
  String get permFailure =>
      'تعذّر تأكيد الأذونات أو حفظها. تقدمك محفوظ؛ حاول مجددًا.';

  @override
  String get onboardingAllSet => 'كل شيء جاهز!';

  @override
  String get setupRating => 'تفضيل التقييم';

  @override
  String get setupStars => 'تقييم من خمس نجوم';

  @override
  String get setupStarsHint => 'مقياس التقييم المستخدم حاليًا في ديشكريف.';

  @override
  String get setupTen => 'تقييم من ١ إلى ١٠';

  @override
  String get setupTenHint => 'التقييم من عشر درجات غير مدعوم بعد.';

  @override
  String get setupMatters => 'ما الذي يهمك أكثر؟';

  @override
  String get setupPersonality => 'أسلوبك في كتابة التقييمات';

  @override
  String get setupCity => 'مدينتك';

  @override
  String get setupNeighborhoods => 'الأحياء المفضلة';

  @override
  String get setupDestination => 'وجهتك القادمة للطعام';

  @override
  String get setupPublicEmailHint =>
      'للتعاون والشراكات. منفصل عن بريد تسجيل الدخول.';

  @override
  String get setupCuisine => 'نوع المطبخ';

  @override
  String get setupDiet => 'الخيارات الغذائية';

  @override
  String get setupNeighborhood => 'الحي';

  @override
  String get setupService => 'خيارات الخدمة';

  @override
  String get setupOwnerWelcome => 'لنعرّف عشاق الطعام بنشاطك التجاري.';

  @override
  String get setupReviewerWelcome => 'لقمتك المفضلة القادمة تنتظر أن تكتشفها.';

  @override
  String get setupProfilePhoto => 'الصورة الشخصية';

  @override
  String get setupBusinessLogo => 'شعار النشاط التجاري';

  @override
  String get setupSaveFailure =>
      'تعذّر حفظ ملفك الشخصي. بياناتك ما زالت محفوظة هنا.';

  @override
  String get setupHandleClash =>
      'اسم المستخدم مستخدم في الجانب الآخر من حسابك.';

  @override
  String get setupHandleHint =>
      'استخدم من ٣ إلى ٢٤ حرفًا أو رقمًا أو نقطة أو شرطة سفلية.';

  @override
  String setupHandleTaken(String handle) {
    return 'اسم المستخدم @$handle مستخدم بالفعل.';
  }

  @override
  String setupHandleTakenIdeas(String handle) {
    return 'اسم المستخدم @$handle مستخدم بالفعل. جرّب أحد الاقتراحات أدناه.';
  }

  @override
  String setupHandleFree(String handle) {
    return 'اسم المستخدم @$handle متاح.';
  }

  @override
  String get rpCommunity => 'المجتمع';

  @override
  String get rpDirections => 'الاتجاهات';

  @override
  String get rpVerified => 'ملكية النشاط التجاري موثّقة';

  @override
  String listingChecked(String date) {
    return 'تاريخ مراجعة مصادر المعلومات $date';
  }

  @override
  String get listingLocationConfirmed => 'تم التحقق من موقع الفرع';

  @override
  String get listingHoursUnconfirmed => 'ساعات العمل غير مؤكدة';

  @override
  String listingHoursUnconfirmedValue(String hours) {
    return '$hours (غير مؤكدة)';
  }

  @override
  String listingMenuChecked(String date) {
    return 'تاريخ مراجعة مصدر القائمة $date';
  }

  @override
  String listingMenuUpdated(String date) {
    return 'حدّث المطعم القائمة في $date';
  }

  @override
  String get listingMenuUnconfirmed =>
      'مصدر القائمة أو تاريخ مراجعتها غير متاح';

  @override
  String get rpUnavailable => 'هذا المطعم غير متاح.';

  @override
  String get rpFollowError => 'تعذّر تحديث المتابعة. حاول مجددًا.';

  @override
  String get rpSavedError => 'تعذّر تحميل حالة الحفظ. أعد المحاولة';

  @override
  String get rpNoLocation => 'لم يضف هذا المطعم عنوانًا بعد.';

  @override
  String get rpDirectionsError => 'تعذّر فتح الخرائط. حاول مجددًا.';

  @override
  String get rpWriteReview => 'اكتب تقييمًا';

  @override
  String get rpFeedbackError => 'تعذّر تحميل تقييمات العملاء.';

  @override
  String get rpNoFeedback => 'لا توجد تقييمات بعد';

  @override
  String get rpNoFeedbackBody => 'ستظهر هنا تجارب العملاء في هذا المطعم.';

  @override
  String get rpMoreReviews => 'عرض المزيد من التقييمات';

  @override
  String get rpMentionsError => 'تعذّر تحميل المنشورات التي تشير إلى المطعم.';

  @override
  String get rpNoMentions => 'لا توجد منشورات تشير إلى المطعم بعد';

  @override
  String get rpNoMentionsBody =>
      'ستظهر هنا منشورات الطعام التي تشير إلى هذا المطعم.';

  @override
  String get rpMorePosts => 'عرض المزيد من المنشورات';

  @override
  String get rpManageMedia => 'إدارة الصور والقائمة';

  @override
  String get rpMenuHint => 'اضغط على صفحة لقراءة القائمة كاملة. كبّر بإصبعين.';

  @override
  String get rpNoMenu => 'لم تُضف القائمة بعد';

  @override
  String get rpNoMenuBody => 'لم يشارك المطعم قائمة الطعام بعد.';

  @override
  String get rpNoPhotos => 'لا توجد صور للمطعم بعد';

  @override
  String get rpNoPhotosBody => 'ستظهر هنا الصور التي يشاركها المطعم.';

  @override
  String get rpReadMore => 'قراءة المزيد';

  @override
  String get rpReadLess => 'عرض أقل';

  @override
  String get rpZoom => 'كبّر بإصبعين. اسحب بين الصفحات بعد التصغير.';

  @override
  String get rpClose => 'إغلاق';

  @override
  String get rpViewPost => 'عرض المنشور';

  @override
  String rpFollowers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString متابع',
      many: '$countString متابعًا',
      few: '$countString متابعين',
      two: 'متابعان',
      one: 'متابع واحد',
      zero: 'لا متابعين بعد',
    );
    return '$_temp0';
  }

  @override
  String rpPage(int page, int total) {
    return '$page من $total';
  }

  @override
  String get bdRestricted => 'لوحة الأعمال متاحة لمديري هذا المطعم فقط.';

  @override
  String get bdCompleteProfile => 'أكمل ملف مطعمك';

  @override
  String get bdNoteError => 'تعذّر تحميل تحديث المراجعة.';

  @override
  String get bdReviewUpdate => 'تحديث التوثيق';

  @override
  String get bdPerformance => 'الأداء';

  @override
  String get bdManage => 'إدارة مطعمك';

  @override
  String get bdNoMentions => 'لا توجد إشارات خلال هذه الفترة';

  @override
  String get bdNoMentionsBody =>
      'ستظهر هنا المنشورات التي تشير إلى مطعمك. جرّب فترة زمنية أطول.';

  @override
  String get bdTopHint =>
      'تُرتَّب أفضل المنشورات حسب التفاعل ضمن أحدث 50 إشارة بحد أقصى.';

  @override
  String get bdTopError => 'تعذّر ترتيب أفضل المنشورات.';

  @override
  String get bdMetricError => 'تعذّر التحميل';

  @override
  String bdPeriod(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$daysString يومًا',
      few: '$daysString أيام',
    );
    return '$_temp0';
  }

  @override
  String bdComparison(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return 'مقارنةً بالأيام $daysString السابقة';
  }

  @override
  String get bdNewActivity => 'نشاط جديد';

  @override
  String get bdNoChange => 'دون تغيير';

  @override
  String bdTrendUp(String percent) {
    return 'زيادة $percent';
  }

  @override
  String bdTrendDown(String percent) {
    return 'انخفاض $percent';
  }

  @override
  String bdTrendSummary(String current, String previous) {
    return 'الفترة الحالية: $current. الفترة السابقة: $previous.';
  }

  @override
  String get bdDailyTrend => 'النشاط اليومي المسجّل، من الأقدم إلى الأحدث';

  @override
  String bdDailySummary(int days, String lowest, String highest) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return '$daysString يومًا. أقل قيمة: $lowest. أعلى قيمة: $highest.';
  }

  @override
  String get msCurrency => 'ج.م';

  @override
  String get msNameRequired => 'أدخل اسم الطبق.';

  @override
  String get msPriceInvalid =>
      'أدخل سعرًا صحيحًا بالجنيه المصري، بمنزلتين عشريتين كحد أقصى.';

  @override
  String get msCamera => 'الكاميرا غير متاحة. اختر صورة أو أضف الأصناف يدويًا.';

  @override
  String get msNoItems =>
      'لم يُعثر على أسماء أطباق وأسعار واضحة. جرّب صورة أوضح أو أضف الأصناف يدويًا.';

  @override
  String get msReadFailed =>
      'تعذّرت قراءة النص من هذه الصورة أو على هذا الجهاز. جرّب صورة أخرى أو أضف الأصناف يدويًا.';

  @override
  String get msLimit => 'يمكن لقائمة المطعم أن تضم 100 صنف كحد أقصى.';

  @override
  String get msSaved => 'حُفظت قائمة المطعم.';

  @override
  String get msSaveFailed =>
      'تعذّر الحفظ. مسودتك ما زالت موجودة. إذا عدّل مدير آخر القائمة، أعد فتحها قبل المحاولة مجددًا.';

  @override
  String get msManage => 'قائمة المطعم';

  @override
  String get msOwnersOnly => 'يمكن لمديري هذا المطعم فقط تعديل قائمته.';

  @override
  String get msSetup => 'أرسل ملف مطعمك قبل إضافة قائمة الطعام.';

  @override
  String msFor(String restaurant) {
    return 'قائمة $restaurant';
  }

  @override
  String get msSaving => 'جارٍ الحفظ…';

  @override
  String get msSaveMenu => 'حفظ قائمة المطعم';

  @override
  String get msScanHint =>
      'يقرأ iPhone نص القائمة على جهازك. راجع كل طبق وسعره بالجنيه المصري قبل حفظه في قائمة مطعمك.';

  @override
  String get msReview => 'مراجعة أصناف القائمة';

  @override
  String get msReviewHint =>
      'راجع الأسماء والأسعار بالجنيه المصري. ستظهر الأصناف المحددة في قائمة مطعمك، وستُحذف الأصناف غير المحددة عند الحفظ.';

  @override
  String get msClearConfirm => 'هل تريد حذف جميع أصناف القائمة؟';

  @override
  String get msClearBody =>
      'ستبقى صور القائمة. يمكنك إضافة أصناف جديدة لاحقًا.';

  @override
  String get placesCloudError => 'تعذّر تحميل مطاعم المجتمع.';

  @override
  String placesSave(String restaurant) {
    return 'حفظ $restaurant';
  }

  @override
  String placesUnsave(String restaurant) {
    return 'إلغاء حفظ $restaurant';
  }

  @override
  String get placesMore => 'عرض المزيد من المطاعم';

  @override
  String get placesSearchPartial => 'يمكن البحث في مزيد من المطاعم.';

  @override
  String get placesClearFilters => 'مسح البحث وعوامل التصفية';

  @override
  String get scanPriceNotListed => 'السعر غير مذكور';

  @override
  String get scanDescription => 'الوصف';

  @override
  String get scanCurrency => 'العملة';

  @override
  String get scanBasePrice => 'السعر الأساسي';

  @override
  String get scanVariants => 'الأحجام والخيارات';

  @override
  String get scanAddOns => 'الإضافات';

  @override
  String get scanAddVariant => 'إضافة خيار';

  @override
  String get scanAddModifier => 'إضافة مكوّن إضافي';

  @override
  String get scanOptionName => 'اسم الخيار';

  @override
  String get scanAppliesTo => 'ينطبق على (إذا ذُكر في القائمة)';

  @override
  String get scanRemoveOption => 'حذف الخيار';

  @override
  String get scanSourceText => 'النص الأصلي';

  @override
  String get scanPriceInvalid =>
      'أدخل سعرًا صحيحًا بمنزلتين عشريتين كحد أقصى، أو اتركه فارغًا إذا لم يُذكر.';

  @override
  String get scanApproveItem => 'اعتماد الصنف';

  @override
  String get scanMissingPriceHint =>
      'اترك السعر غير المذكور فارغًا. سيظهر أن السعر غير مذكور.';

  @override
  String get scanEvidenceMissing =>
      'النص المرجعي غير متاح. راجع صورة القائمة الأصلية.';

  @override
  String get scanReviewWarnings => 'راجع التفاصيل في القائمة الأصلية';

  @override
  String get scanOptionLimit => 'بحد أقصى ٢٠ خيارًا و٢٠ إضافة لكل صنف.';

  @override
  String get scanCurrencyRequired => 'اختر العملة المطبوعة في القائمة.';

  @override
  String get scanChooseCurrency => 'اختر العملة';

  @override
  String get scanAddPhotos => 'إضافة صور';

  @override
  String get scanAnalyze => 'مسح صفحات القائمة';

  @override
  String get scanReviewTitle => 'مراجعة القائمة الممسوحة';

  @override
  String get scanCaptureHint =>
      'أضف حتى ٦ صفحات. صوّر الكتابة الصغيرة بوضوح وأظهر صف السعر كاملًا.';

  @override
  String get scanCloudHint =>
      'تُرسل صور القائمة بأمان إلى خدمة الذكاء الاصطناعي للاستخراج. راجع كل صنف ومشروب وسعر قبل النشر.';

  @override
  String get scanPageLimit => 'يمكن مسح ٦ صفحات كحد أقصى.';

  @override
  String get scanMoveEarlier => 'تقديم الصفحة';

  @override
  String get scanMoveLater => 'تأخير الصفحة';

  @override
  String get scanRemovePage => 'حذف الصفحة';

  @override
  String get scanPreviewPage => 'عرض الصفحة الأصلية';

  @override
  String get scanScanning => 'جارٍ قراءة الأطعمة والقهوة والأسعار…';

  @override
  String get scanUploading => 'جارٍ رفع صفحات القائمة…';

  @override
  String get scanNoApproved => 'حدد الأصناف التي راجعتها واعتمدتها.';

  @override
  String get scanApprovalHint =>
      'حدد الصنف بعد مراجعة اسمه وأسعاره وخياراته ومصدره. تبقى الأصناف المحفوظة محددة.';

  @override
  String get scanPotentialDuplicate =>
      'قد يكون صنفًا مكررًا. احتفظ بالاثنين فقط إذا كانا منتجين مختلفين في القائمة.';

  @override
  String get scanSourcePage => 'الصفحة الأصلية';

  @override
  String get scanNeedsReview => 'يحتاج إلى مراجعتك';

  @override
  String get scanMissingPrice => 'السعر غير مذكور أو غير مقروء';

  @override
  String get scanUnknownCurrency => 'أكد العملة قبل الاعتماد.';

  @override
  String get scanServiceFailed =>
      'تعذر إكمال تحليل القائمة. تحقق من الاتصال بالخادم وإعدادات الذكاء الاصطناعي ثم أعد المحاولة. صورك وتعديلاتك محفوظة.';

  @override
  String get scanInvalidResponse =>
      'أعاد الماسح نتائج غير صالحة. لم تُضف أي أصناف. أعد المحاولة أو أضفها يدويًا.';

  @override
  String get scanSaveConfirm =>
      'هل تريد حفظ هذه الأصناف المعتمدة في قائمة المطعم؟ ستُحذف الأصناف المحفوظة غير المحددة.';

  @override
  String get scanRestoreDraft => 'تمت استعادة مسودة القائمة غير المكتملة.';

  @override
  String get scanDraftChanged =>
      'تغيرت قائمة المطعم منذ حفظ المسودة. مسودتك محفوظة؛ افتح أحدث نسخة قبل الحفظ.';

  @override
  String get scanDiscardDraft => 'حذف المسودة المحلية';

  @override
  String get scanRemoveItem => 'حذف الصنف من المسودة';

  @override
  String get scanLowResolution =>
      'هذه الصورة صغيرة. استخدم صورة أوضح أو صوّر القائمة على أجزاء.';

  @override
  String get scanReady => 'جاهز لمراجعة صاحب النشاط';

  @override
  String get scanPrivacy =>
      'صور المسح وأدلة الاستخراج خاصة بمديري المطعم. تظهر تفاصيل القائمة المنشورة في ملف المطعم.';

  @override
  String get scanSaveApproved => 'حفظ الأصناف المعتمدة';

  @override
  String get scanImportedHint =>
      'تبدأ نتائج المسح الجديدة دون تحديد. تبقى الأسعار غير المذكورة فارغة ولا تُقدّر أي قيم.';

  @override
  String get scanItemCount => 'أصناف للمراجعة';

  @override
  String get scanGenericWarning =>
      'بعض التفاصيل تحتاج إلى مراجعة أدق في الصورة الأصلية.';

  @override
  String get scanRescan => 'العودة إلى صفحات القائمة';

  @override
  String get scanSaveConflict =>
      'تغيرت القائمة على جهاز آخر. مسودتك محفوظة. أعد فتح الشاشة لمراجعة أحدث قائمة.';

  @override
  String get scanDiscardBody =>
      'هل تريد حذف تعديلاتك المحلية غير المحفوظة وتحميل قائمة المطعم الحالية؟';

  @override
  String get scanLoadLatest => 'تحميل أحدث قائمة محفوظة';

  @override
  String get scanNotConfigured =>
      'المسح التلقائي غير مُعد على الخادم. أضف الأصناف يدويًا أو اطلب من المسؤول إعداد Gemini.';

  @override
  String get scanQuotaReached =>
      'بلغت الحد اليومي للمسح. لا يزال بإمكانك إضافة الأصناف وتعديلها يدويًا.';

  @override
  String get scanRetryNew =>
      'تعذر تأكيد المسح السابق. ابدأ تحليلًا جديدًا فقط إذا أردت المحاولة مجددًا؛ فقد يستهلك رصيد مسح إضافيًا.';

  @override
  String get scanRetryConfirm => 'بدء تحليل جديد؟';

  @override
  String get scanRetryBody =>
      'قد يكون الطلب السابق وصل إلى خدمة الذكاء الاصطناعي. قد يترتب على التحليل الجديد تكلفة إضافية. ستبقى صورك وتعديلاتك محفوظة.';

  @override
  String get scanDraftFailed =>
      'استعادة المسودة محليًا غير متاحة. أبقِ هذه الشاشة مفتوحة حتى حفظ القائمة.';

  @override
  String get dirSearch => 'ابحث عن مطعم أو مقهى أو صنف';

  @override
  String get dirUnclaimed => 'صفحة لم يطالب بها المالك';

  @override
  String get dirPartialMenu =>
      'أصناف مختارة من القائمة · قد تتغير الأسعار والتوافر';

  @override
  String get dirMenuItem => 'صنف من القائمة (اختياري)';

  @override
  String get dirChooseItem => 'اختر صنفًا من القائمة';

  @override
  String get dirNoItems => 'لا توجد أصناف منشورة بعد';

  @override
  String get dirChooseRestaurant => 'أضف مطعمًا (اختياري)';

  @override
  String get dirRemove => 'إزالة المطعم';

  @override
  String get dirSource => 'مصدر القائمة';

  @override
  String get dirReviewed => 'تاريخ مراجعة المصادر';

  @override
  String get itemReviews => 'تقييمات الصنف';

  @override
  String get itemNoReviews => 'لا توجد تقييمات بعد. كن أول من يشارك تجربته.';

  @override
  String get itemWriteReview => 'قيّم هذا الصنف';

  @override
  String get itemEditReview => 'تعديل تقييمك';

  @override
  String get deleteItemReview => 'حذف التقييم';

  @override
  String get itemReviewDeleted => 'تم حذف تقييمك.';

  @override
  String get writeRestaurantReview => 'اكتب تقييمًا';

  @override
  String get restaurantReviewPrompt => 'ماذا جرّبت؟ وكيف كان المذاق؟';

  @override
  String get activityLikes => 'الإعجابات';

  @override
  String get activityComments => 'التعليقات';

  @override
  String get activityMentions => 'الإشارات';

  @override
  String get connectionPeople => 'الأشخاص';

  @override
  String get connectionRestaurants => 'المطاعم';

  @override
  String get connectionNoFollowers => 'لا يوجد متابعون حتى الآن.';

  @override
  String get connectionNoPeople => 'لا توجد حسابات متابَعة لعرضها.';

  @override
  String get connectionNoRestaurants => 'ستظهر هنا المطاعم التي تتابعها.';

  @override
  String get menuSearchEmpty => 'لا توجد أصناف تطابق بحثك.';

  @override
  String get reviewTextLabel => 'تقييمك';

  @override
  String get showAllActivity => 'عرض كل الأنشطة';

  @override
  String get activityFilterEmpty => 'لا توجد أنشطة تطابق هذا الفلتر.';

  @override
  String get itemDeleteReview => 'هل تريد حذف تقييمك؟';

  @override
  String get itemReviewHint => 'كيف كانت تجربتك؟ (اختياري)';

  @override
  String get itemReviewSaved => 'تم حفظ تقييمك.';

  @override
  String get itemReviewError => 'تعذر حفظ تقييمك. احتفظنا بالنص؛ حاول مجددًا.';

  @override
  String get itemRatingRequired => 'اختر تقييمًا من ١ إلى ٥.';

  @override
  String get itemUnavailable => 'هذا الصنف لم يعد متاحًا.';

  @override
  String get itemRateOwn => 'لا يمكن للمالكين تقييم مطعمهم.';

  @override
  String get itemDeleteError => 'تعذر حذف تقييمك. حاول مجددًا.';

  @override
  String get itemReviewCount => 'تقييمات';

  @override
  String get mapZoomIn => 'تكبير الخريطة';

  @override
  String get mapZoomOut => 'تصغير الخريطة';

  @override
  String get mapReset => 'عرض المطاعم على الخريطة';

  @override
  String get mapTilesUnavailable =>
      'الخريطة غير متاحة مؤقتًا. يمكنك تصفح المطاعم.';

  @override
  String get mapRestaurantsError => 'تعذّر تحميل المطاعم.';

  @override
  String get mapCachedRestaurants =>
      'تُعرض نتائج الخريطة المحفوظة، وقد تكون قديمة.';

  @override
  String get mapNoResults => 'لا توجد مطاعم تطابق خيارات البحث.';

  @override
  String get mapNoPins => 'ستظهر علامات المطاعم بعد التحقق من مواقعها.';

  @override
  String mapMatchesWithoutPins(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مطعمًا مطابقًا بلا علامات موثّقة.',
      few: '$count مطاعم مطابقة بلا علامات موثّقة.',
      two: 'مطعمان مطابقان بلا علامات موثّقة.',
      one: 'مطعم واحد مطابق بلا علامة موثّقة.',
    );
    return '$_temp0';
  }

  @override
  String get mapLoadingRestaurants => 'جارٍ تحميل المطاعم';

  @override
  String get mapBrowseRestaurants => 'تصفح المطاعم';

  @override
  String get mapClosePreview => 'إغلاق معاينة المطعم';

  @override
  String get mapViewRestaurant => 'عرض المطعم';

  @override
  String mapGroupedPins(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مطعم في هذا الموقع',
      many: '$count مطعمًا في هذا الموقع',
      few: '$count مطاعم في هذا الموقع',
      two: 'مطعمان في هذا الموقع',
      one: 'مطعم واحد في هذا الموقع',
    );
    return '$_temp0';
  }

  @override
  String get dirPlaces => 'أماكن تستحق الزيارة';

  @override
  String get dirAddressOnly => 'الاتجاهات حسب العنوان';

  @override
  String get dirMenu => 'تصفح القائمة وتقييمات الأصناف';

  @override
  String get dirGeneralPost =>
      'إضافة مطعم اختيارية. يمكنك مشاركة قصتك دون مطعم.';

  @override
  String get itemDeleteBody => 'سيتم حذف تقييمك ونص مراجعتك من هذا الصنف.';

  @override
  String get dirMediaSelected => 'الوسائط المحددة';

  @override
  String get dirBrandMenuHint =>
      'هذه الأصناف موثقة للعلامة التجارية. تأكد من توافرها في هذا الفرع.';

  @override
  String get bizClaimExisting => 'طلب إدارة مطعم مُدرج';

  @override
  String get bizClaimHelp =>
      'إذا كان مطعمك مُدرجًا بالفعل، اطلب صلاحية إدارته. سنراجع إثباتك قبل منحك صلاحية إدارة الصفحة.';

  @override
  String get bizClaimEmpty => 'لا توجد مطاعم متاحة تطابق بحثك.';

  @override
  String get bizClaimSent => 'طلب إدارة هذا المطعم قيد المراجعة.';

  @override
  String get bizClaimFailure =>
      'تعذّر إرسال طلبك. تحقّق من الاتصال ومن أن المطعم لا يزال متاحًا لطلب الإدارة.';

  @override
  String get bizClaimEvidence =>
      'أدخل ٢٠ حرفًا على الأقل من معلومات الملكية القابلة للتحقق.';

  @override
  String get bizClaimApplicant => 'أدخل اسم المالك أو المدير.';

  @override
  String get bizClaimReview => 'طلب إدارة صفحة مطعم مُدرج';

  @override
  String get ownerAccountTitle => 'إعداد حسابك';

  @override
  String get ownerAccountHint => 'تبقى بيانات تسجيل الدخول واسم المدير خاصة.';

  @override
  String get ownerSwitchProfile => 'تبديل الملف الشخصي';

  @override
  String get ownerCustomerProfile => 'الملف الشخصي';

  @override
  String get ownerLogoSaved => 'تم تحديث شعار المطعم.';

  @override
  String get bizPendingDescription => 'طلبك قيد المراجعة.';

  @override
  String get ownerPublicEmail => 'البريد الإلكتروني العام للمطعم';

  @override
  String get ownerPublicPhone => 'رقم الهاتف العام للمطعم';

  @override
  String get ownerPublicContactInvalid =>
      'أدخل بيانات اتصال صالحة أو اترك هذا الحقل فارغًا.';

  @override
  String get feedOffline =>
      'أنت غير متصل بالإنترنت. اتصل لتحميل أحدث المنشورات.';

  @override
  String get feedRefreshFailed => 'تعذّر تحديث الخلاصة. أعد المحاولة.';

  @override
  String get feedNewPosts => 'عرض المنشورات الجديدة';

  @override
  String get feedLoadFailed => 'تعذّر تحميل الخلاصة. أعد المحاولة.';

  @override
  String get feedMoreFailed => 'تعذّر تحميل المزيد من المنشورات.';

  @override
  String get feedEmpty => 'لا توجد منشورات بعد';

  @override
  String get feedEmptyDetail => 'ستظهر القصص الجديدة هنا.';

  @override
  String get feedPostUnavailable => 'هذا المنشور لم يعد متاحًا.';

  @override
  String get safetyMoreActions => 'مزيد من الخيارات';

  @override
  String get safetyReport => 'إبلاغ';

  @override
  String get safetyReportPost => 'الإبلاغ عن المنشور';

  @override
  String get safetyReportComment => 'الإبلاغ عن التعليق';

  @override
  String get safetyReportProfile => 'الإبلاغ عن الملف الشخصي';

  @override
  String get safetyReportRestaurant => 'الإبلاغ عن المطعم';

  @override
  String get safetyReportReview => 'الإبلاغ عن التقييم';

  @override
  String get safetyReportPrivacy =>
      'اختر سبب الإبلاغ. يحافظ Dishcrave على سرية هويتك أمام الشخص أو النشاط التجاري الذي تُبلّغ عنه.';

  @override
  String get safetyReportExplanation => 'هل هناك تفاصيل أخرى؟ (اختياري)';

  @override
  String get safetySendReport => 'إرسال البلاغ';

  @override
  String get safetyReportSending => 'جارٍ إرسال البلاغ…';

  @override
  String get safetyReportReceived => 'استلمنا البلاغ للمراجعة.';

  @override
  String get safetyReportFailure =>
      'تعذّر إرسال البلاغ. تحقّق من اتصالك وحاول مجددًا.';

  @override
  String get safetyReportLimit =>
      'بلغت الحد اليومي للإبلاغ. حاول مرة أخرى لاحقًا.';

  @override
  String get safetyReportThrottled => 'انتظر قليلًا قبل إرسال بلاغ آخر.';

  @override
  String get safetyReportUnavailable => 'لم يعد هذا المحتوى متاحًا للإبلاغ.';

  @override
  String get safetyReportOwnContent =>
      'لا يمكنك الإبلاغ عن حسابك أو المحتوى الخاص بك.';

  @override
  String get safetyReportIdentityUnavailable =>
      'تعذّر التحقق من صلاحياتك لإدارة المطعم. حاول مجددًا عند الاتصال بالإنترنت.';

  @override
  String get safetyReasonSpam => 'محتوى مزعج أو مضلّل';

  @override
  String get safetyReasonHarassment => 'مضايقة أو تنمّر';

  @override
  String get safetyReasonHate => 'كراهية أو إساءة';

  @override
  String get safetyReasonSexual => 'محتوى جنسي أو غير لائق';

  @override
  String get safetyReasonViolence => 'عنف أو تهديد';

  @override
  String get safetyReasonImpersonation => 'انتحال الهوية';

  @override
  String get safetyReasonBusiness => 'معلومات تجارية مضلّلة';

  @override
  String get safetyReasonReview => 'تقييم مزيف أو احتيالي';

  @override
  String get safetyReasonPrivacy => 'انتهاك الخصوصية';

  @override
  String get safetyReasonOther => 'سبب آخر';

  @override
  String get safetyBlock => 'حظر الحساب';

  @override
  String get safetyUnblock => 'إلغاء الحظر';

  @override
  String get safetyBlocked => 'تم حظر الحساب.';

  @override
  String get safetyUnblocked => 'تم إلغاء حظر الحساب.';

  @override
  String get safetyBlockedAccounts => 'الحسابات المحظورة';

  @override
  String get safetyBlockedEmpty => 'لم تحظر أي حساب بعد.';

  @override
  String get safetyBlockedProfile => 'لقد حظرت هذا الحساب.';

  @override
  String get safetyUnavailableAccount => 'هذا الحساب غير متاح.';

  @override
  String get safetyBlockPolicy =>
      'ستُزال المتابعات الشخصية بينكما وستُمنع التفاعلات المباشرة الجديدة. ستُخفى منشورات هذا الحساب وتعليقاته الشخصية في تطبيقك. سيظل بإمكانك تصفّح محتوى المجتمع العام وملفات المطاعم.';

  @override
  String get safetyUnblockPolicy =>
      'قد يظهر محتواهم الشخصي مجددًا. يمكنكما متابعة بعضكما من جديد إذا رغبتما.';

  @override
  String get safetySavingBlock => 'جارٍ الحفظ…';

  @override
  String get safetyBlockLimit =>
      'قائمة الحظر ممتلئة. ألغِ حظر أحد الحسابات لإضافة حساب آخر.';

  @override
  String get safetyBlockAccountChanged =>
      'تغيّر الحساب الذي سجلت الدخول به. افتح هذه الشاشة مرة أخرى للمتابعة.';

  @override
  String get safetyBlockFailure =>
      'تعذّر تحديث الحظر. تحقّق من اتصالك وحاول مجددًا.';

  @override
  String get safetyBlockLoadFailed => 'تعذّر تحميل الحسابات المحظورة.';

  @override
  String safetyBlockTitle(String name) {
    return 'هل تريد حظر $name؟';
  }

  @override
  String safetyUnblockTitle(String name) {
    return 'هل تريد إلغاء حظر $name؟';
  }

  @override
  String get modQueue => 'قائمة مراجعة البلاغات';

  @override
  String get modFilters => 'تصفية البلاغات';

  @override
  String get modCase => 'تفاصيل البلاغ';

  @override
  String get modPost => 'منشور';

  @override
  String get modComment => 'تعليق';

  @override
  String get modRestaurantReview => 'تقييم مطعم';

  @override
  String get modItemReview => 'تقييم صنف من القائمة';

  @override
  String get modPending => 'بانتظار المراجعة';

  @override
  String get modDismissed => 'مرفوض';

  @override
  String get modResolved => 'مغلق';

  @override
  String get modDismiss => 'رفض البلاغ';

  @override
  String get modResolve => 'إغلاق البلاغ';

  @override
  String get modHide => 'إخفاء المحتوى';

  @override
  String get modRestore => 'إعادة إظهار المحتوى';

  @override
  String get modAccessRequired => 'يلزم الحصول على صلاحية الإشراف.';

  @override
  String get modCaseChanged =>
      'تغيّر هذا البلاغ. راجع أحدث التفاصيل قبل اتخاذ القرار.';

  @override
  String get modRequestFailed => 'تعذّر تحميل طلب المراجعة أو حفظه.';

  @override
  String get modEmpty => 'لا توجد بلاغات مطابقة لهذه التصفية.';

  @override
  String get modAll => 'الكل';

  @override
  String get modStatus => 'الحالة';

  @override
  String get modContentType => 'نوع المحتوى';

  @override
  String get modReason => 'السبب';

  @override
  String get modDates => 'نطاق التاريخ (بالتوقيت العالمي)';

  @override
  String get modApplyFilters => 'تطبيق التصفية';

  @override
  String get modReporterExplanation => 'توضيح مقدّم البلاغ';

  @override
  String get modOriginalEvidence => 'الأدلة وقت تقديم البلاغ';

  @override
  String get modCurrentEvidence => 'المحتوى المنشور حاليًا';

  @override
  String get modOpenPost => 'فتح المنشور المتاح';

  @override
  String get modHistory => 'سجل القرارات';

  @override
  String get modNoDecisions => 'لم تُتخذ قرارات بعد.';

  @override
  String get modEvidenceUnavailable => 'معاينة الوسائط هذه غير متاحة.';

  @override
  String get modDecisionReason => 'سبب هذا القرار';

  @override
  String get modConfirm => 'تأكيد القرار';

  @override
  String get modPublishedContent => 'المحتوى منشور';

  @override
  String get modHiddenContent => 'المحتوى مخفي للمراجعة';

  @override
  String get modUnavailableContent => 'المحتوى المنشور غير متاح';

  @override
  String get closureDeleteAccount => 'حذف الحساب';

  @override
  String get closureImpactTitle => 'ماذا يعني حذف الحساب؟';

  @override
  String get closurePersonalImpact =>
      'سيُحذف حسابك الشخصي وملفك ومنشوراتك وتعليقاتك وتقييماتك ونشاطك المحفوظ. بعد استلام طلبك، ستُسجّل خروجك وتستمر عملية الحذف في الخلفية.';

  @override
  String get closureRetention =>
      'قد تحتفظ Dishcrave بسجلات محدودة لأغراض السلامة والنزاعات والالتزامات القانونية. وقد تبقى النسخ الاحتياطية حتى تنتهي مدة الاحتفاظ بها.';

  @override
  String get closureBusinessTitle => 'مطاعمك';

  @override
  String get closureBusinessImpact =>
      'ستنتهي صلاحية إدارتك. يمكن أن تبقى صفحات المطاعم ومحتواها المعتمد. إذا كنت المدير الأخير، فستراجع Dishcrave صلاحيات الإدارة بشكل منفصل.';

  @override
  String get closureNeedsManager => 'تحتاج صلاحيات الإدارة إلى مراجعة.';

  @override
  String get closureKeepsManagers =>
      'يمكن للمديرين الآخرين الاحتفاظ بصلاحياتهم.';

  @override
  String get closureContinue => 'المتابعة إلى حذف الحساب';

  @override
  String get closureConfirmTitle => 'هل تريد حذف حسابك نهائيًا؟';

  @override
  String get closureConfirmBody =>
      'يبدأ هذا الطلب حذف حسابك الشخصي ومحتواك نهائيًا. يمكنك متابعة الطلب بعد تسجيل الخروج باستخدام الإيصال المحفوظ على هذا الجهاز.';

  @override
  String get closureDeleteMine => 'احذف حسابي';

  @override
  String get closureChecking => 'جارٍ التحقق من طلب حذف الحساب';

  @override
  String get closureUnavailable =>
      'خدمة حذف الحساب غير متاحة مؤقتًا. يُرجى المحاولة مجددًا.';

  @override
  String get closureOtherReceipt =>
      'يوجد طلب لهذا الحساب بالفعل. تحقّق من حالته على الجهاز الذي أرسلت الطلب منه.';

  @override
  String get closureSubmitError =>
      'تعذّر تأكيد طلبك. يمكنك المحاولة مجددًا باستخدام الإيصال نفسه.';

  @override
  String get closureVerifyTitle => 'التحقق من هويتك';

  @override
  String get closureVerifyBody =>
      'لحماية حسابك، أكّد طريقة تسجيل الدخول المرتبطة به.';

  @override
  String get closureVerify => 'تحقّق';

  @override
  String get closureVerifyError =>
      'تعذّر التحقق من هذا الحساب. راجع بيانات تسجيل الدخول وحاول مجددًا.';

  @override
  String get closureVerifyUnavailable =>
      'تعذّر العثور على طريقة تسجيل دخول مدعومة لهذا الحساب.';

  @override
  String get closureUsePhone => 'التحقق برسالة نصية';

  @override
  String get closureSmsCode => 'رمز التحقق';

  @override
  String get closureResend => 'إرسال رمز جديد';

  @override
  String get closureStatusTitle => 'حالة حذف الحساب';

  @override
  String get closureReceiptInfo =>
      'تحقّق من طلبك باستخدام الإيصال المحفوظ على هذا الجهاز. يمكنك الرجوع إلى هنا من شاشة تسجيل الدخول.';

  @override
  String get closureReceiptMissing =>
      'لم يُعثر على طلب نشط لهذا الإيصال. قد يكون حُفظ قبل إرسال الطلب أو انتهت صلاحيته.';

  @override
  String get closureStatusError =>
      'تعذّر التحقق من طلبك. تأكّد من الاتصال وحاول مجددًا.';

  @override
  String get closureRequested =>
      'تم استلام طلب حذف حسابك. ستبدأ المعالجة قريبًا.';

  @override
  String get closureProcessing => 'جارٍ حذف حسابك.';

  @override
  String get closureRetrying =>
      'توقفت المعالجة بسبب مشكلة مؤقتة. ستعيد Dishcrave المحاولة.';

  @override
  String get closureCompleted => 'أكملت Dishcrave طلب حذف حسابك.';

  @override
  String get closureFailed =>
      'توجد مشكلة في طلب حذف حسابك وتتطلب المراجعة. يمكنك التحقق مجددًا من حالة هذا الإيصال.';

  @override
  String get closureCheckStatus => 'التحقق من الحالة';

  @override
  String get closureAllReceipts => 'كل الإيصالات';

  @override
  String get tasteMatch => 'توافق الذوق';

  @override
  String get tastePeople => 'أشخاص يشاركونك الذوق';

  @override
  String get tasteEarly => 'توافق مبدئي';

  @override
  String get tasteCommon => 'اهتمامات مشتركة';

  @override
  String get tasteNone => 'قيّما نفس الأطباق أو المطاعم لمقارنة ذوقكما.';

  @override
  String get tasteDiscover =>
      'قيّم الأطباق والمطاعم لاكتشاف أشخاص يشاركونك الذوق.';

  @override
  String get tasteDishes => 'أطباق مشتركة';

  @override
  String get tastePlaces => 'مطاعم مشتركة';

  @override
  String get tasteYou => 'أنت';

  @override
  String get tastePeer => 'الطرف الآخر';

  @override
  String get tasteAbout =>
      'قارن التقييمات ومنشورات الطعام العامة. تظهر نسبة التوافق بعد خمسة تقييمات مشتركة.';

  @override
  String get tastePrivacy =>
      'اسمح للآخرين بمقارنة تقييماتك ومنشورات الطعام العامة. تبقى محفوظاتك ونظامك الغذائي خاصين.';

  @override
  String get tasteFailed => 'توافق الذوق غير متاح حالياً.';

  @override
  String tasteShared(int count) {
    return 'تقييمات مشتركة · $count';
  }

  @override
  String get tasteEstimate => 'توافق تقديري';

  @override
  String get tasteDetails => 'عرض المقارنة';

  @override
  String tasteTopics(int count) {
    return 'اهتمامات طعام مشتركة · $count';
  }

  @override
  String get pickTitle => 'آكل إيه؟';

  @override
  String get pickHint => 'اكتشف طبق يعجبك';

  @override
  String get pickCraving => 'نفسك في إيه؟';

  @override
  String get pickMany => 'اختار حاجة أو أكتر، أو سيبها علينا.';

  @override
  String get pickComfort => 'أكل بيتي';

  @override
  String get pickLight => 'حاجة خفيفة';

  @override
  String get pickPizza => 'بيتزا وباستا';

  @override
  String get pickExplore => 'حاجة جديدة';

  @override
  String get pickCoffee => 'قهوة ومشروبات';

  @override
  String get pickSweet => 'حاجة حلوة';

  @override
  String get pickStreet => 'أكل شعبي';

  @override
  String get pickSurprise => 'فاجئني';

  @override
  String get pickQuick => 'اختار لي';

  @override
  String get pickBudget => 'ميزانية الطبق';

  @override
  String get pickUnder => 'أقل من ١٠٠';

  @override
  String get pickAny => 'بدون تفضيل';

  @override
  String get pickWhere => 'هتاكل فين؟';

  @override
  String get pickArea => 'المنطقة أو الفرع';

  @override
  String get pickAnywhere => 'أي مكان';

  @override
  String get pickNear => 'بالقرب مني · ٥ كم';

  @override
  String get pickNoGps => 'لا توجد مواقع مؤكدة بعد. اختار منطقة.';

  @override
  String get pickGpsFail => 'الموقع غير متاح. اختار منطقة أو حاول مرة أخرى.';

  @override
  String get pickFilters => 'فلاتر إضافية';

  @override
  String get pickMeal => 'الوجبة';

  @override
  String get pickMorning => 'فطار';

  @override
  String get pickLunch => 'غداء';

  @override
  String get pickDinner => 'عشاء';

  @override
  String get pickDiet =>
      'هذه الخيارات تخص المطعم. تأكد من مكونات كل طبق قبل الطلب.';

  @override
  String get pickNoHours => 'لا توجد مواعيد مؤكدة بعد';

  @override
  String get pickFind => 'اعرض اختياراتي';

  @override
  String get pickNext => 'متابعة';

  @override
  String get pickBest => 'الأنسب لك';

  @override
  String get pickTry => 'يستحق التجربة';

  @override
  String get pickDifferent => 'اختيار غير متوقع';

  @override
  String get pickReason => 'يناسب اللي نفسك فيه';

  @override
  String get pickMenu => 'من قائمة المطعم';

  @override
  String get pickPeer => 'تقييم عالٍ من شخص ذوقه قريب منك';

  @override
  String get pickBookmark => 'بناءً على الأطباق والأماكن المحفوظة لديك';

  @override
  String get pickPicks => 'اختياراتك';

  @override
  String get pickView => 'عرض الطبق';

  @override
  String get pickMore => 'اعرض اختيارات أخرى';

  @override
  String get pickEdit => 'تعديل الفلاتر';

  @override
  String get pickSave => 'احفظ الطبق';

  @override
  String get pickRemove => 'إزالة الطبق من المحفوظات';

  @override
  String get pickSaved => 'الأطباق المحفوظة';

  @override
  String get pickEmptySaved => 'اضغط على علامة الحفظ بجانب الطبق ليظهر هنا.';

  @override
  String get pickEmpty => 'لا توجد أطباق تناسب هذه الفلاتر حالياً.';

  @override
  String get pickStrict =>
      'يشترط توفر معلومات السعر والمواعيد والنظام الغذائي لتطبيق الفلاتر.';

  @override
  String get pickError => 'تعذر تحميل القوائم. حاول مرة أخرى.';

  @override
  String get pickSaveError => 'تعذر تحديث الأطباق المحفوظة.';

  @override
  String pickDistance(String km) {
    return 'على بعد $km كم';
  }

  @override
  String get passportTitle => 'جواز الطعام';

  @override
  String get passportHint => 'زياراتك وأطباقك وملخص كل شهر';

  @override
  String get passportBadge => 'من روّاد التذوق';

  @override
  String get passportPlaces => 'مطاعم';

  @override
  String get passportDishes => 'أطباق';

  @override
  String get passportAreas => 'الأحياء';

  @override
  String get passportLog => 'سجّل زيارة';

  @override
  String get passportStamp => 'أضف ختمًا';

  @override
  String get passportWhen => 'تاريخ الزيارة';

  @override
  String get passportDish => 'الطبق الذي جرّبته (اختياري)';

  @override
  String get passportPaid => 'المبلغ بالجنيه (اختياري)';

  @override
  String get passportInvalid => 'أدخل مبلغًا صحيحًا بمنزلتين عشريتين كحد أقصى.';

  @override
  String get passportArea => 'الحي (اختياري)';

  @override
  String get passportCuisine => 'المطبخ (اختياري)';

  @override
  String get passportRate => 'تقييمك (اختياري)';

  @override
  String get passportSaved => 'تم ختم جوازك';

  @override
  String get passportSync => 'مزامنة هذه الزيارة';

  @override
  String get passportPrivate =>
      'احفظ الزيارة في حسابك بشكل خاص، بما في ذلك المبلغ المدفوع.';

  @override
  String get passportLocal => 'ستبقى هذه الزيارة على هذا الجهاز فقط.';

  @override
  String get passportError => 'تعذّر تحديث جوازك. حاول مجددًا.';

  @override
  String get passportOffline =>
      'تعذّر تحميل بعض الأنشطة. تظهر الزيارات المحلية فقط.';

  @override
  String get passportEmpty => 'ختمك الأول في انتظارك';

  @override
  String get passportIntro =>
      'سجّل زيارتك لأحد المطاعم هنا. تضيف تقييماتك ومنشوراتك المرتبطة بمطاعم أختامًا تلقائيًا.';

  @override
  String get passportExplore => 'استكشف المطاعم القريبة';

  @override
  String get passportStamps => 'الأختام';

  @override
  String get passportMap => 'خريطة الطعام';

  @override
  String get passportRecap => 'الملخص';

  @override
  String get passportFavorites => 'المطابخ المفضلة';

  @override
  String get passportDistricts => 'أحياء استكشفتها';

  @override
  String get passportNoArea =>
      'أضف الحي عند تسجيل زيارتك التالية لاستكشاف منطقة.';

  @override
  String get passportNoDish => 'سجّل طبقًا أو قيّم صنفًا من القائمة ليظهر هنا.';

  @override
  String get passportNoPins => 'تظهر المطاعم التي زرتها هنا بعد تأكيد مواقعها.';

  @override
  String get passportPins => 'تظهر المواقع المؤكدة فقط.';

  @override
  String get passportMonth => 'حصاد الشهر';

  @override
  String get passportTop => 'أبرز مطعم';

  @override
  String get passportBest => 'المطبخ المفضل';

  @override
  String get passportSpent => 'الإنفاق المسجّل';

  @override
  String get passportNew => 'أحياء جديدة';

  @override
  String get passportShare => 'شارك الملخص';

  @override
  String get passportFailed => 'تعذّرت مشاركة الملخص. حاول مجددًا.';

  @override
  String get passportUnknown => 'التاريخ غير متوفر';

  @override
  String get passportNoMonth =>
      'سجّل زيارة بتاريخ محدد لعرض ملخصك الشهري الأول.';

  @override
  String get passportNoCuisine => 'أضف نوع المطبخ إلى زيارتك لعرض مفضلاتك.';

  @override
  String get passportOpen => 'اضغط للفتح';

  @override
  String get passportClose => 'إغلاق الجواز';

  @override
  String get passportIdentity => 'الهوية';

  @override
  String get passportHolder => 'حامل الجواز';

  @override
  String get passportNumber => 'رقم الجواز';

  @override
  String get passportIssued => 'تاريخ الإصدار';

  @override
  String get passportHome => 'الحي الأكثر زيارة';

  @override
  String get passportFirst => 'هنا مكان أول ختم';

  @override
  String get passportFirstAction => 'سجّل زيارتك الأولى';

  @override
  String get passportInspect => 'افتح المطعم';

  @override
  String get passportManifest => 'سجل التذوق';

  @override
  String get passportVisas => 'تأشيرات الاستكشاف';

  @override
  String get passportAtlas => 'أطلس الطعام';

  @override
  String get passportPass => 'بطاقة الصعود';

  @override
  String get passportPostcard => 'شارك البطاقة';

  @override
  String get passportVolume => 'نسخة شخصية';

  @override
  String get passportEntry => 'دخول';

  @override
  String get passportTurn => 'اقلب الصفحة';
}
