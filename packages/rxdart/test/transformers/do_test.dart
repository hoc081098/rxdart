import 'dart:async';

import 'package:rxdart/rxdart.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main() {
  group('DoStreamTranformer', () {
    test('calls onDone when the stream is finished', () async {
      var onDoneCalled = false;
      final stream = Stream<void>.empty().doOnDone(() => onDoneCalled = true);

      await expectLater(stream, emitsDone);
      await expectLater(onDoneCalled, isTrue);
    });

    test('calls onError when an error is emitted', () async {
      var onErrorCalled = false;
      final stream = Stream<void>.error(Exception())
          .doOnError((e, s) => onErrorCalled = true);

      await expectLater(stream, emitsError(isException));
      await expectLater(onErrorCalled, isTrue);
    });

    test(
        'onError only called once when an error is emitted on a broadcast stream',
        () async {
      var count = 0;
      final subject = BehaviorSubject<int>(sync: true);
      final stream = subject.stream.doOnError((e, s) => count++);

      stream.listen(null, onError: (dynamic e, dynamic s) {});
      stream.listen(null, onError: (dynamic e, dynamic s) {});

      subject.addError(Exception());
      subject.addError(Exception());

      await expectLater(count, 2);
      await subject.close();
    });

    test('calls onCancel when the subscription is cancelled', () async {
      var onCancelCalled = false;
      final stream = Stream.value(1);

      await stream
          .doOnCancel(() => onCancelCalled = true)
          .listen(null)
          .cancel();

      await expectLater(onCancelCalled, isTrue);
    });

    test('awaits onCancel when the subscription is cancelled', () async {
      var onCancelCompleted = 10, onCancelHandled = 10, eventSequenceCount = 0;
      final stream = Stream.value(1);

      await stream
          .doOnCancel(() =>
              Future<void>.delayed(const Duration(milliseconds: 100))
                  .whenComplete(() => onCancelHandled = ++eventSequenceCount))
          .listen(null)
          .cancel()
          .whenComplete(() => onCancelCompleted = ++eventSequenceCount);

      await expectLater(onCancelCompleted > onCancelHandled, isTrue);
    });

    test(
        'onCancel called only once when the subscription is multiple listeners',
        () async {
      var count = 0;
      final subject = BehaviorSubject<int>(sync: true);
      final stream = subject.doOnCancel(() => count++);

      await stream.listen(null).cancel();
      await stream.listen(null).cancel();

      await expectLater(count, 2);
      await subject.close();
    });

    test('calls onData when the stream emits an item', () async {
      var onDataCalled = false;
      final stream = Stream.value(1).doOnData((_) => onDataCalled = true);

      await expectLater(stream, emits(1));
      await expectLater(onDataCalled, isTrue);
    });

    test('onData only emits once for broadcast streams with multiple listeners',
        () async {
      final actual = <int>[];
      final controller = StreamController<int>.broadcast(sync: true);
      final stream =
          controller.stream.transform(DoStreamTransformer(onData: actual.add));

      stream.listen(null);
      stream.listen(null);

      controller.add(1);
      controller.add(2);

      await expectLater(actual, const [1, 2]);
      await controller.close();
    });

    test('onData only emits once for subjects with multiple listeners',
        () async {
      final actual = <int>[];
      final controller = BehaviorSubject<int>(sync: true);
      final stream =
          controller.stream.transform(DoStreamTransformer(onData: actual.add));

      stream.listen(null);
      stream.listen(null);

      controller.add(1);
      controller.add(2);

      await expectLater(actual, const [1, 2]);
      await controller.close();
    });

    test('onData only emits correctly with ReplaySubject', () async {
      final controller = ReplaySubject<int>(sync: true)
        ..add(1)
        ..add(2);
      final actual = <int>[];

      await controller.close();

      expect(await controller.stream.doOnData(actual.add).drain(actual),
          const [1, 2]);

      actual.clear();

      expect(await controller.stream.doOnData(actual.add).drain(actual),
          const [1, 2]);
    });

    test('emits onEach Notifications for Data, Error, and Done', () async {
      StackTrace? stacktrace;
      final actual = <StreamNotification<int>>[];
      final exception = Exception();
      final stream = Stream.value(1)
          .concatWith([Stream<int>.error(exception)]).doOnEach((notification) {
        actual.add(notification);

        if (notification.isError) {
          stacktrace = notification.errorAndStackTraceOrNull?.stackTrace;
        }
      });

      await expectLater(stream,
          emitsInOrder(<dynamic>[1, emitsError(isException), emitsDone]));

      await expectLater(actual, [
        StreamNotification.data(1),
        StreamNotification<int>.error(exception, stacktrace),
        StreamNotification<int>.done()
      ]);
    });

    test('onEach only emits once for broadcast streams with multiple listeners',
        () async {
      var count = 0;
      final controller = StreamController<int>.broadcast(sync: true);
      final stream =
          controller.stream.transform(DoStreamTransformer(onEach: (_) {
        count++;
      }));

      stream.listen(null);
      stream.listen(null);

      controller.add(1);
      controller.add(2);

      await expectLater(count, 2);
      await controller.close();
    });

    test('calls onListen when a consumer listens', () async {
      var onListenCalled = false;
      final stream = Stream<void>.empty().doOnListen(() {
        onListenCalled = true;
      });

      await expectLater(stream, emitsDone);
      await expectLater(onListenCalled, isTrue);
    });

    test(
        'calls onListen once when multiple subscribers open, without cancelling',
        () async {
      var onListenCallCount = 0;
      final sc = StreamController<int>.broadcast()
        ..add(1)
        ..add(2)
        ..add(3);

      final stream = sc.stream.doOnListen(() => onListenCallCount++);

      stream.listen(null);
      stream.listen(null);

      await expectLater(onListenCallCount, 1);
      await sc.close();
    });

    test(
        'calls onListen every time after all previous subscribers have cancelled',
        () async {
      var onListenCallCount = 0;
      final sc = StreamController<int>.broadcast()
        ..add(1)
        ..add(2)
        ..add(3);

      final stream = sc.stream.doOnListen(() => onListenCallCount++);

      await stream.listen(null).cancel();
      await stream.listen(null).cancel();

      await expectLater(onListenCallCount, 2);
      await sc.close();
    });

    test('calls onPause and onResume when the subscription is', () async {
      var onPauseCalled = false, onResumeCalled = false;
      final stream = Stream.value(1).doOnPause(() {
        onPauseCalled = true;
      }).doOnResume(() {
        onResumeCalled = true;
      });

      stream.listen(null, onDone: expectAsync0(() {
        expect(onPauseCalled, isTrue);
        expect(onResumeCalled, isTrue);
      }))
        ..pause()
        ..resume();
    });

    test('should be reusable', () async {
      var callCount = 0;
      final transformer = DoStreamTransformer<int>(onData: (_) {
        callCount++;
      });

      final streamA = Stream.value(1).transform(transformer),
          streamB = Stream.value(1).transform(transformer);

      await expectLater(streamA, emitsInOrder(<dynamic>[1, emitsDone]));
      await expectLater(streamB, emitsInOrder(<dynamic>[1, emitsDone]));

      expect(callCount, 2);
    });

    test('throws an error when no arguments are provided', () {
      expect(() => DoStreamTransformer<void>(), throwsArgumentError);
    });

    test('should propagate errors', () {
      Stream.value(1)
          .doOnListen(() => throw Exception('catch me if you can! doOnListen'))
          .listen(
            null,
            onError: expectAsync2(
              (Exception e, StackTrace s) => expect(e, isException),
            ),
          );

      Stream.value(1)
          .doOnData((_) => throw Exception('catch me if you can! doOnData'))
          .listen(
            null,
            onError: expectAsync2(
              (Exception e, StackTrace s) => expect(e, isException),
            ),
          );

      Stream<void>.error(Exception('oh noes!'))
          .doOnError(
              (_, __) => throw Exception('catch me if you can! doOnError'))
          .listen(
            null,
            onError: expectAsync2(
              (Exception e, StackTrace s) => expect(e, isException),
              count: 2,
            ),
          );

      // a cancel() call may occur after the controller is already closed
      // in that case, the error is forwarded to the current [Zone]
      runZonedGuarded(
        () {
          Stream.value(1)
              .doOnCancel(() =>
                  throw Exception('catch me if you can! doOnCancel-zoned'))
              .listen(null);

          Stream.value(1)
              .doOnCancel(
                  () => throw Exception('catch me if you can! doOnCancel'))
              .listen(null)
              .cancel();
        },
        expectAsync2(
          (Object e, StackTrace s) => expect(e, isException),
          count: 2,
        ),
      );

      Stream.value(1)
          .doOnDone(() => throw Exception('catch me if you can! doOnDone'))
          .listen(
            null,
            onError: expectAsync2(
              (Exception e, StackTrace s) => expect(e, isException),
            ),
          );

      Stream.value(1)
          .doOnEach((_) => throw Exception('catch me if you can! doOnEach'))
          .listen(
            null,
            onError: expectAsync2(
              (Exception e, StackTrace s) => expect(e, isException),
              count: 2,
            ),
          );

      Stream.value(1)
          .doOnPause(() => throw Exception('catch me if you can! doOnPause'))
          .listen(null,
              onError: expectAsync2(
                (Exception e, StackTrace s) => expect(e, isException),
              ))
        ..pause()
        ..resume();

      Stream.value(1)
          .doOnResume(() => throw Exception('catch me if you can! doOnResume'))
          .listen(null,
              onError: expectAsync2(
                  (Exception e, StackTrace s) => expect(e, isException)))
        ..pause()
        ..resume();
    });

    test(
        'doOnListen correctly allows subscribing multiple times on a broadcast stream',
        () {
      final controller = StreamController<int>.broadcast();
      final stream = controller.stream.doOnListen(() {
        // do nothing
      });

      controller.close();

      expectLater(stream, emitsDone);
      expectLater(stream, emitsDone);
    });

    test('issue/389/1', () {
      final controller = StreamController<int>.broadcast();
      final stream = controller.stream.doOnListen(() {
        // do nothing
      });

      expectLater(stream, emitsDone);
      expectLater(stream, emitsDone); // #issue/389 : is being ignored/hangs up

      controller.close();
    });

    test('issue/389/2', () {
      final controller = StreamController<int>();
      var isListening = false;

      final stream = controller.stream.doOnListen(() {
        isListening = true;
      });

      controller.close();

      // should be done
      expectLater(stream, emitsDone);
      // should have called onX
      expect(isListening, true);
      // should not be converted to a broadcast Stream
      expect(() => stream.listen(null), throwsStateError);
    });

    test('Rx.do accidental broadcast', () async {
      final controller = StreamController<int>();

      final stream = controller.stream.doOnEach((_) {});

      stream.listen(null);
      expect(() => stream.listen(null), throwsStateError);

      controller.add(1);
    });

    test('nested doOnX', () async {
      final completer = Completer<void>();
      final stream =
          Rx.range(0, 30).interval(const Duration(milliseconds: 100));
      final result = <String>[];
      const expectedOutput = [
        'A: 0',
        'B: 0',
        'pause',
        'A: 1',
        'B: 1',
        'A: 2',
        'B: 2',
        'A: 3',
        'B: 3',
        'A: 4',
        'B: 4',
        'A: 5',
        'B: 5',
        'pause',
        'A: 6',
        'B: 6',
        'A: 7',
        'B: 7',
        'A: 8',
        'B: 8',
        'A: 9',
        'B: 9',
        'A: 10',
        'B: 10',
        'pause',
        'A: 11',
        'B: 11',
        'A: 12',
        'B: 12',
        'A: 13',
        'B: 13',
        'A: 14',
        'B: 14',
        'A: 15',
        'B: 15',
        'pause',
        'A: 16',
        'B: 16',
        'A: 17',
      ];
      late StreamSubscription<int> subscription;

      void addToResult(String value) {
        result.add(value);

        if (result.length == expectedOutput.length) {
          subscription.cancel();
          completer.complete();
        }
      }

      subscription = Stream.value(1)
          .exhaustMap((_) => stream.doOnData((data) => addToResult('A: $data')))
          .doOnPause(() => addToResult('pause'))
          .doOnData((data) => addToResult('B: $data'))
          .take(expectedOutput.length)
          .listen((value) {
        if (value % 5 == 0) {
          subscription.pause(Future<void>.delayed(const Duration(seconds: 2)));
        }
      });

      await completer.future;

      expect(result, expectedOutput);
    });

    group('execution mode', () {
      const perSubscription = DoStreamExecution.perSubscription;

      test('explicit shared preserves no replay for a late listener', () async {
        final subject = BehaviorSubject<int>.seeded(1, sync: true);
        final effects = <int>[];
        final aValues = <int>[];
        final bValues = <int>[];
        final stream = subject.doOnData(
          effects.add,
          execution: DoStreamExecution.shared,
        );
        expect(stream.isBroadcast, isTrue);

        final a = stream.listen(aValues.add);
        await pumpEventQueue();
        final b = stream.listen(bValues.add);
        await pumpEventQueue();

        expect(aValues, [1]);
        expect(bValues, isEmpty);
        expect(effects, [1]);

        subject.add(2);
        await pumpEventQueue();
        expect(aValues, [1, 2]);
        expect(bValues, [2]);
        expect(effects, [1, 2]);

        await a.cancel();
        await b.cancel();
        await subject.close();
      });

      test(
        'per-subscription doOnData preserves BehaviorSubject replay',
        () async {
          final subject = BehaviorSubject<int>.seeded(1, sync: true);
          final effects = <int>[];
          final aValues = <int>[];
          final bValues = <int>[];
          final stream = subject.doOnData(
            effects.add,
            execution: perSubscription,
          );
          expect(stream.isBroadcast, isTrue);

          final a = stream.listen(aValues.add);
          await pumpEventQueue();
          final b = stream.listen(bValues.add);
          await pumpEventQueue();
          expect(aValues, [1]);
          expect(bValues, [1]);
          expect(effects, [1, 1]);

          subject.add(2);
          await pumpEventQueue();
          expect(aValues, [1, 2]);
          expect(bValues, [1, 2]);
          expect(effects, [1, 1, 2, 2]);

          await a.cancel();
          subject.add(3);
          await pumpEventQueue();
          expect(aValues, [1, 2]);
          expect(bValues, [1, 2, 3]);
          expect(effects, [1, 1, 2, 2, 3]);

          await b.cancel();
          expect(await stream.first, 3);
          expect(effects, [1, 1, 2, 2, 3, 3]);
          await subject.close();
        },
      );

      test(
        'per-subscription doOnEach preserves ReplaySubject history',
        () async {
          final subject = ReplaySubject<int>(sync: true)
            ..add(1)
            ..add(2);
          final effects = <StreamNotification<int>>[];
          final stream = subject.doOnEach(
            effects.add,
            execution: perSubscription,
          );
          final aValues = <int>[];
          final bValues = <int>[];
          final a = stream.listen(aValues.add);
          await pumpEventQueue();
          final b = stream.listen(bValues.add);
          await pumpEventQueue();
          expect(aValues, [1, 2]);
          expect(bValues, [1, 2]);
          expect(effects, [
            StreamNotification.data(1),
            StreamNotification.data(2),
            StreamNotification.data(1),
            StreamNotification.data(2),
          ]);

          await a.cancel();
          await b.cancel();
          await subject.close();
        },
      );

      test(
        'per-subscription doOnListen and doOnCancel follow each listener',
        () async {
          final controller = StreamController<int>.broadcast(sync: true);
          var listens = 0;
          var cancels = 0;
          final stream = controller.stream
              .doOnListen(() => listens++, execution: perSubscription)
              .doOnCancel(() => cancels++, execution: perSubscription);
          final a = stream.listen(null);
          final b = stream.listen(null);
          expect(listens, 2);
          await a.cancel();
          expect(cancels, 1);
          await b.cancel();
          expect(cancels, 2);
          final c = stream.listen(null);
          expect(listens, 3);
          await c.cancel();
          expect(cancels, 3);
          await controller.close();
        },
      );

      test(
        'per-subscription doOnError and doOnDone run for each listener',
        () async {
          final controller = StreamController<int>.broadcast(sync: true);
          var errors = 0;
          var dones = 0;
          final exception = StateError('test');
          final stream = controller.stream.doOnError((e, s) {
            expect(e, same(exception));
            errors++;
          }, execution: perSubscription).doOnDone(() => dones++,
              execution: perSubscription);
          final a = expectLater(
            stream,
            emitsInOrder([emitsError(exception), emitsDone]),
          );
          final b = expectLater(
            stream,
            emitsInOrder([emitsError(exception), emitsDone]),
          );
          controller.addError(exception);
          await controller.close();
          await Future.wait([a, b]);
          expect(errors, 2);
          expect(dones, 2);
        },
      );

      test(
          'per-subscription transformer notifies pause/resume and keeps inputs active',
          () async {
        final controller = StreamController<int>.broadcast(sync: true);
        var pauses = 0;
        var resumes = 0;
        final effects = <int>[];
        final aValues = <int>[];
        final bValues = <int>[];
        final stream = controller.stream.transform(
          DoStreamTransformer<int>(
            execution: perSubscription,
            onData: effects.add,
            onPause: () => pauses++,
            onResume: () => resumes++,
          ),
        );
        final a = stream.listen(aValues.add);
        final b = stream.listen(bValues.add);

        a.pause();
        await pumpEventQueue();
        expect(pauses, 1);
        controller.add(1);
        await pumpEventQueue();
        expect(effects, [1, 1]);
        expect(aValues, isEmpty);
        expect(bValues, [1]);

        a.resume();
        await pumpEventQueue();
        expect(resumes, 1);
        expect(aValues, [1]);
        expect(bValues, [1]);

        await a.cancel();
        await b.cancel();
        await controller.close();
      });

      test(
        'per-subscription doOnPause extension forwards the execution mode',
        () async {
          final controller = StreamController<int>.broadcast();
          var pauses = 0;
          final a = controller.stream
              .doOnPause(() => pauses++, execution: perSubscription)
              .listen(null);
          a.pause();
          await pumpEventQueue();
          expect(pauses, 1);
          await a.cancel();
          await controller.close();
        },
      );

      test(
        'per-subscription doOnResume extension forwards the execution mode',
        () async {
          final controller = StreamController<int>.broadcast();
          var resumes = 0;
          final a = controller.stream
              .doOnResume(() => resumes++, execution: perSubscription)
              .listen(null);
          a.pause();
          await pumpEventQueue();
          a.resume();
          await pumpEventQueue();
          expect(resumes, 1);
          await a.cancel();
          await controller.close();
        },
      );

      test(
        'non-broadcast input remains single-subscription in either mode',
        () async {
          for (final execution in DoStreamExecution.values) {
            final stream = Stream.fromIterable([1, 2])
                .doOnData((_) {}, execution: execution);
            expect(stream.isBroadcast, isFalse);
            expect(await stream.toList(), [1, 2]);
            expect(() => stream.listen(null), throwsStateError);
          }
        },
      );
    });

    test('doOnData nullable', () {
      nullableTest<String?>(
        (s) => s.doOnData((d) {}),
      );
    });
  });
}
