import 'package:flutter/foundation.dart';

void reportAppError(
  Object error,
  StackTrace stackTrace,
  String context,
) {
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stackTrace,
      library: 'heartlake',
      context: ErrorDescription(context),
    ),
  );
}
