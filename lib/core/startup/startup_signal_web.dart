import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Lets the HTML loading screen finish its loop and leave.
void signalStartupContentReady() {
  final event = globalContext
      .getProperty<JSFunction>('Event'.toJS)
      .callAsConstructor<JSObject>('hisab-content-ready'.toJS);
  globalContext.callMethod<JSAny?>('dispatchEvent'.toJS, event);
}
