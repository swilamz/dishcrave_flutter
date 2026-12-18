import 'dart:async';

import 'package:dishcrave_flutter/post_engagement.dart';
import 'package:flutter_test/flutter_test.dart';

class _Edged<T> {
  _Edged() {
    controller = StreamController<T>.broadcast(
      sync: true,
      onListen: () => active++,
      onCancel: () => active--,
    );
  }

  late final StreamController<T> controller;
  var active = 0;
  void emit(T state) => controller.add(state);
}

class _Source implements PostEngagementDataSource {
  final totals = <String, _Edged<EngagementTotals?>>{};
  final likes = <(String, String), _Edged<bool>>{};
  final saves = <(String, String), _Edged<bool>>{};
  final countRequests = <String, Completer<EngagementTotals>>{};
  final likeWrites =
      <
        ({
          String post,
          String uid,
          bool value,
          Completer<EngagementTotals> done,
        })
      >[];
  final saveWrites =
      <({String post, String uid, bool value, Completer<void> done})>[];

  _Edged<EngagementTotals?> total(String post) =>
      totals.putIfAbsent(post, _Edged.new);
  _Edged<bool> like(String post, String uid) =>
      likes.putIfAbsent((post, uid), _Edged.new);
  _Edged<bool> save(String post, String uid) =>
      saves.putIfAbsent((post, uid), _Edged.new);

  @override
  Future<EngagementTotals> legacyTotals(String postId) =>
      countRequests.putIfAbsent(postId, Completer.new).future;

  @override
  Stream<EngagementTotals?> watchTotals(String postId) =>
      total(postId).controller.stream;

  @override
  Stream<bool> watchLike(String postId, String uid) =>
      like(postId, uid).controller.stream;

  @override
  Stream<bool> watchSave(String postId, String uid) =>
      save(postId, uid).controller.stream;

  @override
  Future<EngagementTotals> setLike(String postId, String uid, bool selected) {
    final done = Completer<EngagementTotals>();
    likeWrites.add((post: postId, uid: uid, value: selected, done: done));
    return done.future;
  }

  @override
  Future<void> setSave(String postId, String uid, bool selected) {
    final done = Completer<void>();
    saveWrites.add((post: postId, uid: uid, value: selected, done: done));
    return done.future;
  }
}

const uid = 'viewer';
const older = 'older-loaded-post';
const initial = (likes: 128, comments: 136, revision: 1);

Future<void> _tick() => Future<void>.delayed(Duration.zero);

void main() {
  test('a returning card can paint cached reactions without a listener or cross-account leak', () {
    final source = _Source();
    final controller = PostEngagementController(source);
    addTearDown(controller.dispose);
    final entry = controller.acquire(older, uid);
    source.total(older).emit(initial);
    source.like(older, uid).emit(true);
    source.save(older, uid).emit(true);
    controller.release(entry);
    final cached = controller.cachedState(older, uid)!;
    expect(cached.likes, 128);
    expect(cached.liked, isTrue);
    expect(cached.saved, isTrue);
    expect(source.total(older).active, 0);
    expect(source.like(older, uid).active, 0);
    expect(controller.cachedState(older, 'another-viewer'), isNull);
    controller.clear();
    expect(controller.cachedState(older, uid), isNull);
  });
  test('older posts show exact counts and ignore a delayed legacy read after live summary arrives', () async {
    final source = _Source();
    final controller = PostEngagementController(source);
    addTearDown(controller.dispose);
    final entry = controller.acquire(older, uid);
    expect(entry.value.likes, isNull);
    expect(entry.value.comments, isNull);
    expect(entry.value.liked, isNull);
    expect(entry.value.saved, isNull);
    source.total(older).emit(null);
    expect(source.countRequests.keys, [older]);
    source.like(older, uid).emit(true);
    source.save(older, uid).emit(true);
    source.total(older).emit(initial);
    source.countRequests[older]!.complete((
      likes: 1,
      comments: 2,
      revision: -1,
    ));
    await _tick();
    expect(entry.value.likes, 128);
    expect(entry.value.comments, 136);
    expect(entry.value.liked, isTrue);
    expect(entry.value.saved, isTrue);
  });

  test('rapid like and unlike converge without counting the same optimistic write twice', () async {
    final source = _Source();
    final controller = PostEngagementController(source);
    addTearDown(controller.dispose);
    final entry = controller.acquire(older, uid);
    source.total(older).emit(initial);
    source.like(older, uid).emit(false);
    final pending = entry.toggleLike();
    expect(entry.value.likes, 129);
    expect(entry.value.liked, isTrue);
    expect(source.likeWrites.single.value, isTrue);
    source.total(older).emit((likes: 129, comments: 136, revision: 2));
    expect(entry.value.likes, 129);
    await entry.toggleLike();
    expect(entry.value.likes, 128);
    expect(entry.value.liked, isFalse);
    source.likeWrites.first.done.complete((
      likes: 129,
      comments: 136,
      revision: 2,
    ));
    await _tick();
    expect(source.likeWrites.last.value, isFalse);
    expect(source.likeWrites.last.uid, uid);
    expect(entry.value.likes, 128);
    source.likeWrites.last.done.complete((
      likes: 128,
      comments: 136,
      revision: 3,
    ));
    await pending;
    expect(entry.value.liked, isFalse);
    expect(entry.value.pendingLike, isFalse);
    expect(entry.value.failed, isFalse);
  });

  test('failed like and save restore scoped state while a subsequent save can succeed and unsave', () async {
    final source = _Source();
    final controller = PostEngagementController(source);
    addTearDown(controller.dispose);
    final entry = controller.acquire(older, uid);
    source.total(older).emit(initial);
    source.like(older, uid).emit(false);
    source.save(older, uid).emit(false);
    final like = entry.toggleLike();
    final save = entry.toggleSave();
    expect(entry.value.likes, 129);
    expect(entry.value.saved, isTrue);
    source.likeWrites.first.done.completeError(StateError('offline'));
    source.saveWrites.first.done.completeError(StateError('offline'));
    await Future.wait([like, save]);
    expect(entry.value.failed, isTrue);
    expect(entry.value.liked, isFalse);
    expect(entry.value.saved, isFalse);
    expect(entry.value.likes, 128);
    final retry = entry.toggleSave();
    source.saveWrites.last.done.complete();
    await retry;
    expect(entry.value.saved, isTrue);
    final unsave = entry.toggleSave();
    expect(source.saveWrites.last.value, isFalse);
    source.saveWrites.last.done.complete();
    await unsave;
    expect(entry.value.saved, isFalse);
  });

  test('cards share listeners and independent posts do not rebuild after a reaction', () {
    final source = _Source();
    final controller = PostEngagementController(source, maxLivePosts: 2);
    addTearDown(controller.dispose);
    final first = controller.acquire(older, uid);
    expect(controller.acquire(older, uid), same(first));
    expect(source.total(older).active, 1);
    final second = controller.acquire('second-post', uid);
    int updated = 0;
    second.addListener(() => updated++);
    source.total(older).emit(initial);
    expect(updated, 0);
    final third = controller.acquire('third-post', uid);
    expect(source.total(older).active, 0);
    expect(source.total('third-post').active, 1);
    controller.release(third);
    expect(source.total('third-post').active, 0);
    expect(source.total(older).active, 1);
    controller.release(first);
    expect(source.total(older).active, 1);
    controller.release(first);
    expect(source.total(older).active, 0);
  });

  test('account switching clears old private state and a stale acknowledgement cannot change the new account', () async {
    final source = _Source();
    final controller = PostEngagementController(source);
    addTearDown(controller.dispose);
    final old = controller.acquire(older, uid);
    source.total(older).emit(initial);
    source.save(older, uid).emit(true);
    source.like(older, uid).emit(false);
    final request = old.toggleLike();
    final next = controller.acquire(older, 'another-viewer');
    expect(next, isNot(same(old)));
    expect(source.like(older, uid).active, 0);
    expect(source.save(older, uid).active, 0);
    expect(old.value.saved, isNull);
    source.like(older, 'another-viewer').emit(false);
    source.save(older, 'another-viewer').emit(false);
    source.likeWrites.first.done.complete((
      likes: 129,
      comments: 136,
      revision: 2,
    ));
    await request;
    expect(next.value.liked, isFalse);
    expect(next.value.saved, isFalse);
    expect(next.value.likes, isNull);
    controller.release(old);
  });
}
