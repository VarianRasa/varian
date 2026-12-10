import 'package:web/web.dart' as web;

import 'web_host.dart';

Uri get _currentUri => Uri.tryParse(web.window.location.href) ?? Uri.base;

bool get isPlusWebHostPlatform => isPlusHostName(_currentUri.host);

UriOrString get canvasEntryTargetPlatform => canvasEntryFor(_currentUri);

Uri? get landingUrlPlatform => landingUriForHost(_currentUri);
