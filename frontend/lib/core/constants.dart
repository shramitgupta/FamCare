import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

final String kBaseUrl = kIsWeb
    ? 'http://localhost:8000'
    : (Platform.isAndroid ? 'http://10.0.2.2:8000' : 'http://localhost:8000');

