import 'dart:async';

import 'package:rxdart/src/utils/forwarding_sink.dart';
import 'package:rxdart/src/utils/forwarding_stream.dart';
import 'package:rxdart/src/utils/notification.dart';

class _DoStreamSink<S> extends ForwardingSink<S, S> {
  final FutureOr<void> Function()? _onCancel;
  final void Function(S event)? _onData;
  final void Function()? _onDone;
  final void Function(StreamNotification<S> notification)? _onEach;
  final void Function(Object, StackTrace)? _onError;
  final void Function()? _onListen;
  final void Function()? _onPause;
  final void Function()? _onResume;

  _DoStreamSink(
    this._onCancel,
    this._onData,
    this._onDone,
    this._onEach,
    this._onError,
    this._onListen,
    this._onPause,
    this._onResume,
  );

  @override
  void onData(S data) {
    try {
      _onData?.call(data);
    } catch (e, s) {
      sink.addError(e, s);
    }
    try {
      _onEach?.call(StreamNotification.data(data));
    } catch (e, s) {
      sink.addError(e, s);
    }
    sink.add(data);
  }

  @override
  void onError(Object e, StackTrace st) {
    try {
      _onError?.call(e, st);
    } catch (e, s) {
      sink.addError(e, s);
    }
    try {
      _onEach?.call(StreamNotification.error(e, st));
    } catch (e, s) {
      sink.addError(e, s);
    }
    sink.addError(e, st);
  }

  @override
  void onDone() {
    try {
      _onDone?.call();
    } catch (e, s) {
      sink.addError(e, s);
    }
    try {
      _onEach?.call(StreamNotification.done());
    } catch (e, s) {
      sink.addError(e, s);
    }
    sink.close();
  }

  @override
  FutureOr<void> onCancel() => _onCancel?.call();

  @override
  void onListen() {
    try {
      _onListen?.call();
    } catch (e, s) {
      sink.addError(e, s);
    }
  }

  @override
  void onPause() {
    try {
      _onPause?.call();
    } catch (e, s) {
      sink.addError(e, s);
    }
  }

  @override
  void onResume() {
    try {
      _onResume?.call();
    } catch (e, s) {
      sink.addError(e, s);
    }
  }
}

/// Determines whether a doOn* operator shares or owns its execution per
/// subscription when applied to a broadcast stream.
///
/// For a non-broadcast source, both modes use a single-subscription stream.
enum DoStreamExecution {
  /// Preserve the historical behavior: share one upstream subscription
  /// among downstream listeners. Callbacks run once per upstream event,
  /// onListen runs when the first listener subscribes, and onCancel runs
  /// when the last listener leaves.
  ///
  /// Pause and resume callbacks are not supported for shared broadcast
  /// streams. Late listeners may not receive values that the source normally
  /// replays per subscription (for example, a BehaviorSubject or ReplaySubject).
  shared,

  /// Subscribe to the source separately for each downstream listener.
  /// Callbacks run for each subscription, including source replay and
  /// subscription-specific pause and resume notifications.
  ///
  /// Pausing a downstream broadcast subscription buffers its output without
  /// pausing the operator's inputs. Data callbacks can therefore run while
  /// that subscription is paused.
  perSubscription,
}

/// Invokes the given callback at the corresponding point the stream
/// lifecycle. For example, if you pass in an onDone callback, it will
/// be invoked when the stream finishes emitting items.
///
/// This transformer can be used for debugging, logging, etc. by intercepting
/// the stream at different points to run arbitrary actions.
///
/// It is possible to hook onto the following parts of the stream lifecycle:
///
///   - onCancel
///   - onData
///   - onDone
///   - onError
///   - onListen
///   - onPause
///   - onResume
///
/// In addition, the `onEach` argument is called at `onData`, `onDone`, and
/// `onError` with a [StreamNotification] passed in. The [StreamNotification] argument
/// contains the [NotificationKind] of event (OnData, OnDone, OnError), and the item or
/// error that was emitted. In the case of onDone, no data is emitted as part
/// of the [StreamNotification].
///
/// On broadcast streams, [execution] controls whether callbacks and the
/// upstream subscription are shared or created per listener. The default is
/// [DoStreamExecution.shared] for backward compatibility. To preserve
/// per-subscription source behavior such as replay, select
/// [DoStreamExecution.perSubscription].
///
/// If no callbacks are passed in, a runtime error will be thrown in dev mode
/// in order to 'fail fast' and alert the developer that the transformer should
/// be used or safely removed.
///
/// ### Example
///
///     Stream.fromIterable([1])
///         .transform(DoStreamTransformer(
///           onData: print,
///           onError: (e, s) => print('Oh no!'),
///           onDone: () => print('Done')))
///         .listen(null); // Prints: 1, 'Done'
class DoStreamTransformer<S> extends StreamTransformerBase<S, S> {
  /// Fires when the last shared subscription or each individual subscription
  /// is cancelled, depending on [execution].
  final FutureOr<void> Function()? onCancel;

  /// fires when data is emitted
  final void Function(S event)? onData;

  /// fires on close
  final void Function()? onDone;

  /// fires on data, close and error
  final void Function(StreamNotification<S> notification)? onEach;

  /// fires on errors
  final void Function(Object, StackTrace)? onError;

  /// fires when a subscription first starts
  final void Function()? onListen;

  /// fires when the subscription pauses
  final void Function()? onPause;

  /// fires when the subscription resumes
  final void Function()? onResume;

  /// The execution mode for broadcast sources.
  final DoStreamExecution execution;

  /// Constructs a [StreamTransformer] which will trigger any of the provided
  /// handlers as they occur.
  DoStreamTransformer({
    this.onCancel,
    this.onData,
    this.onDone,
    this.onEach,
    this.onError,
    this.onListen,
    this.onPause,
    this.onResume,
    this.execution = DoStreamExecution.shared,
  }) {
    if (onCancel == null &&
        onData == null &&
        onDone == null &&
        onEach == null &&
        onError == null &&
        onListen == null &&
        onPause == null &&
        onResume == null) {
      throw ArgumentError('Must provide at least one handler');
    }
  }

  @override
  Stream<S> bind(Stream<S> stream) => forwardStream<S, S>(
        stream,
        () => _DoStreamSink<S>(
          onCancel,
          onData,
          onDone,
          onEach,
          onError,
          onListen,
          onPause,
          onResume,
        ),
        execution == DoStreamExecution.shared,
      );
}

/// Extends the Stream class with the ability to execute a callback function
/// at different points in the Stream's lifecycle.
///
/// On broadcast streams, these operators share execution by default. Pass
/// `execution: DoStreamExecution.perSubscription` to subscribe upstream and
/// invoke callbacks independently for each listener. See [DoStreamExecution]
/// for lifecycle and replay semantics.
extension DoExtensions<T> on Stream<T> {
  /// Invokes the given callback function when the stream subscription is
  /// cancelled. Often called doOnUnsubscribe or doOnDispose in other
  /// implementations.
  ///
  /// ### Example
  ///
  ///     final subscription = TimerStream(1, Duration(minutes: 1))
  ///       .doOnCancel(() => print('hi'))
  ///       .listen(null);
  ///
  ///     subscription.cancel(); // prints 'hi'
  Stream<T> doOnCancel(
    FutureOr<void> Function() onCancel, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(
        onCancel: onCancel,
        execution: execution,
      ).bind(this);

  /// Invokes the given callback function when the stream emits an item. In
  /// other implementations, this is called doOnNext.
  ///
  /// ### Example
  ///
  ///     Stream.fromIterable([1, 2, 3])
  ///       .doOnData(print)
  ///       .listen(null); // prints 1, 2, 3
  Stream<T> doOnData(
    void Function(T event) onData, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(onData: onData, execution: execution).bind(this);

  /// Invokes the given callback function when the stream finishes emitting
  /// items. In other implementations, this is called doOnComplete(d).
  ///
  /// ### Example
  ///
  ///     Stream.fromIterable([1, 2, 3])
  ///       .doOnDone(() => print('all set'))
  ///       .listen(null); // prints 'all set'
  Stream<T> doOnDone(
    void Function() onDone, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(onDone: onDone, execution: execution).bind(this);

  /// Invokes the given callback function when the stream emits data, emits
  /// an error, or emits done. The callback receives a [StreamNotification] object.
  ///
  /// The [StreamNotification] object contains the [NotificationKind] of event (OnData, onDone,
  /// or OnError), and the item or error that was emitted. In the case of
  /// onDone, no data is emitted as part of the [StreamNotification].
  ///
  /// ### Example
  ///
  ///     Stream.fromIterable([1])
  ///       .doOnEach(print)
  ///       .listen(null); // Prints DataNotification{value: 1}, DoneNotification{}
  Stream<T> doOnEach(
    void Function(StreamNotification<T> notification) onEach, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(onEach: onEach, execution: execution).bind(this);

  /// Invokes the given callback function when the stream emits an error.
  ///
  /// ### Example
  ///
  ///     Stream.error(Exception())
  ///       .doOnError((error, stacktrace) => print('oh no'))
  ///       .listen(null); // prints 'Oh no'
  Stream<T> doOnError(
    void Function(Object, StackTrace) onError, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(onError: onError, execution: execution).bind(this);

  /// Invokes the given callback function when the stream is first listened to.
  ///
  /// ### Example
  ///
  ///     Stream.fromIterable([1])
  ///       .doOnListen(() => print('Is someone there?'))
  ///       .listen(null); // prints 'Is someone there?'
  Stream<T> doOnListen(
    void Function() onListen, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(
        onListen: onListen,
        execution: execution,
      ).bind(this);

  /// Invokes the given callback function when the stream subscription is
  /// paused.
  ///
  /// ### Example
  ///
  ///     final subscription = Stream.fromIterable([1])
  ///       .doOnPause(() => print('Gimme a minute please'))
  ///       .listen(null);
  ///
  ///     subscription.pause(); // prints 'Gimme a minute please'
  Stream<T> doOnPause(
    void Function() onPause, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(onPause: onPause, execution: execution).bind(this);

  /// Invokes the given callback function when the stream subscription
  /// resumes receiving items.
  ///
  /// ### Example
  ///
  ///     final subscription = Stream.fromIterable([1])
  ///       .doOnResume(() => print('Let's do this!'))
  ///       .listen(null);
  ///
  ///     subscription.pause();
  ///     subscription.resume(); 'Let's do this!'
  Stream<T> doOnResume(
    void Function() onResume, {
    DoStreamExecution execution = DoStreamExecution.shared,
  }) =>
      DoStreamTransformer<T>(
        onResume: onResume,
        execution: execution,
      ).bind(this);
}
