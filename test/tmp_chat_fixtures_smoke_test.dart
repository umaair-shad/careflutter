// TEMPORARY verification harness — deleted after running.
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:caresaath/core/network/mock_interceptor.dart';
import 'package:caresaath/features/caregiver/data/caregiver_api.dart';
import 'package:caresaath/features/chat/data/chat_api.dart';
import 'package:caresaath/features/customer/data/customer_api.dart';
import 'package:caresaath/features/chat/domain/chat_models.dart';

const me = 'usr_self_01';

void main() {
  late ChatApi api;

  setUp(() {
    final dio = Dio(BaseOptions(baseUrl: 'https://mock.test/api/v1'));
    dio.interceptors.add(MockInterceptor(latency: Duration.zero));
    api = ChatApi(dio);
  });

  test('inbox', () async {
    final convos = await api.listConversations();
    expect(convos.length, 6);
    // Most-recent-first.
    for (var i = 1; i < convos.length; i++) {
      expect(
          convos[i - 1].lastActivityAt!.isAfter(convos[i].lastActivityAt!), isTrue,
          reason: 'inbox not sorted at $i');
    }
    for (final c in convos) {
      expect(c.counterpartUserId, isNotEmpty);
      expect(c.counterpartName, isNotEmpty);
      expect(c.caregiverId, isNotEmpty);
      expect(c.bookingIds, isNotEmpty);
      expect(c.lastMessage, isNotNull);
      expect(c.lastActivityAt, isNotNull);
    }
    final unread = convos.where((c) => c.unreadCount > 0).toList();
    expect(unread.length, 2);
    expect(unread.map((c) => c.counterpartUserId).toSet(),
        {'usr_cu_201', 'usr_cg_1001_u'});
    expect(convos.where((c) => c.isReadOnly).length, 1);
    expect(convos.firstWhere((c) => c.isReadOnly).counterpartUserId,
        'usr_cu_206');
    // Spread of ages for the inbox timestamps.
    final ages = convos
        .map((c) => DateTime.now().difference(c.lastActivityAt!).inMinutes)
        .toList();
    expect(ages.first, lessThan(30));
    expect(ages.last, greaterThan(7 * 24 * 60));
  });

  test('every thread parses and covers the UI states', () async {
    final convos = await api.listConversations();
    for (final c in convos) {
      final page = await api.conversationMessages(c.counterpartUserId, limit: 50);
      final msgs = page.items;
      expect(msgs.length, inInclusiveRange(15, 25),
          reason: '${c.counterpartName} has ${msgs.length} messages');
      expect(page.total, msgs.length);

      // newest-first
      for (var i = 1; i < msgs.length; i++) {
        expect(msgs[i - 1].createdAt!.isAfter(msgs[i].createdAt!), isTrue,
            reason: 'order broken in ${c.counterpartName} at $i');
      }

      final mine = msgs.where((m) => m.senderId == me).toList();
      final theirs = msgs.where((m) => m.senderId == c.counterpartUserId).toList();
      expect(mine, isNotEmpty, reason: 'no outgoing in ${c.counterpartName}');
      expect(theirs, isNotEmpty, reason: 'no incoming in ${c.counterpartName}');
      expect(mine.length + theirs.length, msgs.length,
          reason: 'stray sender in ${c.counterpartName}');

      // every message belongs to a booking on the conversation
      for (final m in msgs) {
        expect(c.bookingIds, contains(m.bookingId),
            reason: '${m.id} has a foreign bookingId');
        expect(m.id, isNotEmpty);
      }

      // at least three calendar days → day separators
      final days = msgs
          .map((m) => '${m.createdAt!.year}-${m.createdAt!.month}-${m.createdAt!.day}')
          .toSet();
      expect(days.length, greaterThanOrEqualTo(3),
          reason: '${c.counterpartName} spans ${days.length} days');

      // a run: same sender, same day, within 5 minutes
      var runs = 0;
      for (var i = 1; i < msgs.length; i++) {
        final a = msgs[i];
        final b = msgs[i - 1];
        if (a.senderId == b.senderId &&
            a.createdAt!.day == b.createdAt!.day &&
            b.createdAt!.difference(a.createdAt!).inMinutes <= 5) {
          runs++;
        }
      }
      expect(runs, greaterThanOrEqualTo(2),
          reason: '${c.counterpartName} has $runs grouped pairs');

      // ticks: a mix of read and unread on my own messages
      expect(mine.where((m) => m.readAt != null), isNotEmpty);
      expect(mine.where((m) => m.readAt == null), isNotEmpty,
          reason: 'no single-tick message in ${c.counterpartName}');

      // media + reactions + reply
      expect(msgs.where((m) => m.type == MessageType.image), isNotEmpty);
      expect(msgs.where((m) => m.type == MessageType.file), isNotEmpty);
      expect(msgs.where((m) => m.replyTo != null), isNotEmpty);
      expect(msgs.where((m) => m.reactions.isNotEmpty), isNotEmpty);
      for (final m in msgs.where((m) => m.type.isMedia && !m.isDeleted)) {
        expect(m.mimeType, isNotNull);
        expect(m.sizeBytes, greaterThan(0));
        expect(m.url, isNotNull);
      }
      for (final m in msgs.where((m) => m.reactions.isNotEmpty)) {
        for (final r in m.reactions) {
          expect(r.userId, isNotEmpty);
          expect(r.emoji, isNotEmpty);
          expect(r.createdAt, isNotNull);
        }
      }
      for (final m in msgs.where((m) => m.replyTo != null)) {
        expect(m.replyToId, m.replyTo!.id);
        expect(msgs.map((e) => e.id), contains(m.replyToId));
      }
    }

    // Thread-specific extras.
    final imran = (await api.conversationMessages('usr_cu_201')).items;
    expect(imran.where((m) => m.editedAt != null), isNotEmpty);
    expect(imran.where((m) => m.isDeleted), isNotEmpty);
    expect(imran.where((m) => m.type == MessageType.voice), isNotEmpty);
    final tomb = imran.firstWhere((m) => m.isDeleted);
    expect(tomb.body, isNull);
    expect(tomb.url, isNull);
    expect(imran.first.senderId, 'usr_cu_201'); // newest is incoming + unread
    expect(imran.first.readAt, isNull);
  });

  test('paging', () async {
    final p1 = await api.conversationMessages('usr_cu_201', page: 1, limit: 10);
    expect(p1.items.length, 10);
    expect(p1.page, 1);
    expect(p1.limit, 10);
    expect(p1.total, 22);
    final p3 = await api.conversationMessages('usr_cu_201', page: 3, limit: 10);
    expect(p3.items.length, 2);
  });

  test('booking-scoped thread', () async {
    final page = await api.bookingMessages('bk_501', limit: 50);
    expect(page.items, isNotEmpty);
    expect(page.items.every((m) => m.bookingId == 'bk_501'), isTrue);
  });

  test('mark read clears the unread pill', () async {
    final before = (await api.listConversations())
        .firstWhere((c) => c.counterpartUserId == 'usr_cu_201');
    expect(before.unreadCount, 2);
    final updated = await api.markConversationRead('usr_cu_201');
    expect(updated, greaterThan(0));
    final after = (await api.listConversations())
        .firstWhere((c) => c.counterpartUserId == 'usr_cu_201');
    expect(after.unreadCount, 0);
  });

  test('send echoes the body and persists in the thread', () async {
    final before = await api.conversationMessages('usr_cu_202', limit: 50);
    final sent = await api.sendMessage('bk_502', 'Theek hai, kal 10 baje.');
    expect(sent.body, 'Theek hai, kal 10 baje.');
    expect(sent.senderId, me);
    expect(sent.bookingId, 'bk_502');
    expect(sent.id, isNotEmpty);
    expect(DateTime.now().difference(sent.createdAt!).inSeconds, lessThan(5));
    final after = await api.conversationMessages('usr_cu_202', limit: 50);
    expect(after.items.length, before.items.length + 1);
    expect(after.items.first.id, sent.id);
    // The inbox preview follows the new message.
    final convo = (await api.listConversations())
        .firstWhere((c) => c.counterpartUserId == 'usr_cu_202');
    expect(convo.lastMessage!.id, sent.id);

    // Reply-to round trip.
    final reply = await api.sendMessage('bk_502', 'Yes, that one.',
        replyToId: sent.id);
    expect(reply.replyTo!.id, sent.id);
    expect(reply.replyTo!.body, 'Theek hai, kal 10 baje.');
  });

  test('reaction toggles and delete tombstones', () async {
    final first = (await api.conversationMessages('usr_cu_203')).items.first;
    final added = await api.reactToMessage(first.bookingId, first.id, '👍');
    expect(added.ok, isTrue);
    expect(added.action, 'added');
    var reloaded = (await api.conversationMessages('usr_cu_203'))
        .items
        .firstWhere((m) => m.id == first.id);
    expect(reloaded.reactions.where((r) => r.userId == me), isNotEmpty);
    final removed = await api.reactToMessage(first.bookingId, first.id, '👍');
    expect(removed.action, 'removed');

    final deleted = await api.deleteMessage(first.bookingId, first.id);
    expect(deleted.isDeleted, isTrue);
    expect(deleted.body, isNull);
    reloaded = (await api.conversationMessages('usr_cu_203'))
        .items
        .firstWhere((m) => m.id == first.id);
    expect(reloaded.isDeleted, isTrue);
  });

  test('the non-chat routes still work after the new branches', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://mock.test/api/v1'));
    dio.interceptors.add(MockInterceptor(latency: Duration.zero));
    final cg = CaregiverApi(dio);
    final cu = CustomerApi(dio);
    expect(await cg.markNotificationsRead(ids: ['nt_01', 'nt_02']), 2);
    expect((await cg.notifications(limit: 50)).items.length, 7);
    expect((await cg.listVisits(limit: 100)).items.length, 15);
    expect((await cg.listBookings(limit: 50)).total, 13);
    expect((await cg.earnings()).lifetimeVisits, 184);
    expect((await cu.listBookings(limit: 50)).items.length, 6);
    expect((await cu.searchCaregivers(limit: 30)).items.length, 7);
    expect((await cu.getVisit('vs_c01')).booking.patient.name, isNotEmpty);
    expect((await cu.listPayments(limit: 50)).items.length, 4);
    expect((await cg.setAvailableNow(false)).availableNow, isFalse);
  });

  test('unknown counterpart is empty, uploads still pass through', () async {
    final page = await api.conversationMessages('usr_nobody');
    expect(page.items, isEmpty);
    await expectLater(
      api.uploadMedia(
        'bk_501',
        PickedMedia(
            bytes: Uint8List.fromList(const [1, 2, 3]),
            filename: 'x.png',
            mimeType: 'image/png'),
      ),
      throwsA(isA<Object>()),
    );
  });
}
