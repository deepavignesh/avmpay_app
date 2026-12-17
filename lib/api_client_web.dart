import 'package:http/browser_client.dart';

BrowserClient createApiClient() => BrowserClient()..withCredentials = true;
