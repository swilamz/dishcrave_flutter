import 'package:url_launcher/url_launcher.dart';

Future<bool> launchRestaurantDirections(Uri destination) =>
    launchUrl(destination, mode: LaunchMode.externalApplication);
