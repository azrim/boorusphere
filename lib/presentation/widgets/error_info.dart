import 'dart:async';
import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

/// How much of the screen a stack trace may take when expanded. It is a
/// reading pane, not the page: past this the message it belongs to scrolls away.
const double _kStackTraceMaxHeight = 128.0;

/// The one-line reading of a failed request, shared by the surfaces that
/// report it: the error card and the toast that answers a failed page step.
String describeError(BuildContext context, Object? error) {
  final t = TranslationProvider.of(context).translations;
  dynamic e = error;
  String? host;
  if (e == null) {
    return t.error.unknown;
  }

  while (true) {
    if (e == null) {
      // A [DioException] can end the chain without an inner error, so the
      // loop reports what it has instead of reading a message off null.
      return host != null
          ? t.error.connectionFailedHost(host: host)
          : t.error.unknown;
    } else if (e is HandshakeException) {
      return host != null
          ? t.error.insecureConnectionHost(host: host)
          : t.error.insecureConnection;
    } else if (e is HttpException || e is SocketException) {
      if (host == null && e is SocketException) {
        host = e.address?.host;
      }
      return host != null
          ? t.error.connectionFailedHost(host: host)
          : t.error.connectionFailed;
    } else if (e is TimeoutException) {
      return t.error.connectionTimeout;
    } else if (e is DioException && _isTimeout(e)) {
      // A timeout carries no inner error, so unwrapping it would land on
      // null and print "null" as the message.
      return t.error.connectionTimeout;
    } else if (e is! DioException) {
      try {
        // let's try to obtain exception message
        return e.message;
      } catch (_) {
        return '$e';
      }
    }
    host = e.requestOptions.uri.host;
    e = e.error;
  }
}

bool _isTimeout(DioException error) {
  return switch (error.type) {
    DioExceptionType.receiveTimeout ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout => true,
    _ => false,
  };
}

class ErrorInfo extends HookWidget {
  const ErrorInfo({
    super.key,
    this.error,
    this.stackTrace,
    this.textAlign = TextAlign.center,
    this.style,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.padding = const EdgeInsets.symmetric(vertical: DesignTokens.spacingMd),
  });

  final Object? error;
  final StackTrace? stackTrace;
  final TextAlign textAlign;
  final CrossAxisAlignment crossAxisAlignment;
  final TextStyle? style;
  final EdgeInsets padding;

  /// Whether the message carries a trace the reader may expand.
  ///
  /// A failed request already names what to do about it, and its trace is
  /// plumbing: message text with a tap handler but no visible affordance
  /// reads as a broken control to a screen reader. Only an unexpected error
  /// keeps the tap-to-trace.
  bool get traceable =>
      stackTrace != null &&
      error is! TimeoutException &&
      error is! BooruError &&
      error is! DioException &&
      error is! SocketException &&
      error is! HandshakeException &&
      error is! HttpException;

  @override
  Widget build(BuildContext context) {
    final showTrace = useState(false);
    toggleStacktrace() {
      showTrace.value = !showTrace.value;
    }

    return Padding(
      padding: padding,
      // Merged so the message itself becomes the name of the stack-trace
      // toggle; the tap is otherwise invisible to a screen reader.
      child: MergeSemantics(
        child: InkWell(
          onTap: traceable ? toggleStacktrace : null,
          child: Column(
            crossAxisAlignment: crossAxisAlignment,
            children: [
              DefaultTextStyle(
                style: style ?? DefaultTextStyle.of(context).style,
                child: Text(
                  describeError(context, error),
                  textAlign: textAlign,
                ),
              ),
              if (showTrace.value && stackTrace != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        top: DesignTokens.spacingMd,
                        bottom: DesignTokens.spacingSm,
                      ),
                      child: Text(
                        TranslationProvider.of(
                          context,
                        ).translations.error.stacktrace,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxHeight: _kStackTraceMaxHeight,
                      ),
                      child: SingleChildScrollView(
                        child: Text(stackTrace.toString()),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
