/// A closed UID stays blocked for the life of this process, including callbacks
/// that are still waiting on I/O when the account is removed.
final closingAccountsOnDevice = <String>{};
final _pending = <String, Set<Future<void>>>{};

Future<void> writeAccountData(
  String? uid,
  Future<void> Function() write,
) async {
  if (uid == null) return write();
  if (closingAccountsOnDevice.contains(uid)) return;
  final writes = _pending.putIfAbsent(uid, () => {});
  final work = Future.sync(write);
  writes.add(work);
  try {
    await work;
  } finally {
    writes.remove(work);
    if (writes.isEmpty) _pending.remove(uid);
  }
}

Future<void> stopAccountWrites(String uid) async {
  closingAccountsOnDevice.add(uid);
  // Cleanup still runs if a platform save failed. Its caller receives the error.
  await Future.wait([
    for (final task in _pending[uid] ?? <Future<void>>{})
      task.catchError((Object _) {}),
  ]);
}
