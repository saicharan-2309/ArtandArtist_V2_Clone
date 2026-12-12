import 'dart:io' show File;
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Alignment;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../core/session.dart';
import '../core/widgets/app_photo.dart';
import '../features/profile/profile_data.dart' show Availability;
import '../features/profile/profile_fields.dart';
import 'catalog.dart';
import 'chat_media.dart';
import 'media_upload.dart';
import 'profiles.dart' show Reel, WorkImage;
import 'house.dart' show Association, CreditState, RoleEdit, ProjectEdit;
import 'models.dart';
import 'personal.dart';

/// Saves what the person does to the database when they're signed in.
///
/// Screens change straight away, as before; the write follows. If it
/// fails, they're told, and what's on screen stays until the next load.
/// In sample mode nothing is written.
class DbSync {
  DbSync(this._ref);

  final Ref _ref;

  SupabaseClient get _db => Supabase.instance.client;

  String? get _me => _ref.read(personalProvider)?.personId;

  void _run(
    String what,
    Future<void> Function(SupabaseClient db, String me) f,
  ) {
    final me = _me;
    if (me == null) return;
    f(_db, me).catchError((Object e) {
      debugPrint('Save failed ($what): $e');
      AppSession.say(failure(e));
    });
  }

  /// What to tell the person when a save fails.
  static String failure(Object e) =>
      _limited(e) ??
      _notAllowed(e) ??
      "Couldn't save that. Check your connection and try again.";

  /// The database's word filter (the content filter migration).
  static String? _notAllowed(Object e) =>
      e is PostgrestException && e.message.startsWith('not_allowed')
      ? "That wasn't saved: it has language that isn't allowed on Art and "
            'Artist. Edit it and try again.'
      : null;

  /// The database refuses bursts (see the lockdown migration).
  static String? _limited(Object e) =>
      e is PostgrestException && e.message.startsWith('rate_limited')
      ? "You're doing that a lot. Wait a minute and try again."
      : null;

  bool _isHouse(String id) => _ref.read(catalogProvider).isOrg(id);

  // Follows, saves, blocks ------------------------------------------------------

  void follow(String id, bool on) => _run('follow', (db, me) async {
    final col = _isHouse(id) ? 'house_id' : 'person_id';
    if (on) {
      await db.from('follows').insert({'follower_id': me, col: id});
    } else {
      await db.from('follows').delete().eq('follower_id', me).eq(col, id);
    }
  });

  /// What kind of thing a saved id is.
  String? _itemType(String id) {
    final c = _ref.read(catalogProvider);
    if (c.isOrg(id)) return 'house';
    if (c.canSee(id)) return 'person';
    if (c.projects.any((p) => p.id == id)) return 'project';
    if (c.opportunities.any((o) => o.id == id)) return 'role';
    if (c.events.any((e) => e.id == id)) return 'event';
    if (c.posts.any((p) => p.id == id)) return 'post';
    return null;
  }

  void save(String id, bool on) => _run('save', (db, me) async {
    final type = _itemType(id);
    if (type == null) return;
    if (on) {
      await db.from('saved_items').upsert({
        'person_id': me,
        'item_type': type,
        'item_id': id,
      }, ignoreDuplicates: true);
    } else {
      await db
          .from('saved_items')
          .delete()
          .eq('person_id', me)
          .eq('item_id', id);
    }
  });

  void block(String id, bool on) => _run('block', (db, me) async {
    if (_isHouse(id)) return; // Houses can be muted, not blocked.
    if (on) {
      await db.from('blocks').upsert({
        'blocker_id': me,
        'blocked_id': id,
      }, ignoreDuplicates: true);
    } else {
      await db
          .from('blocks')
          .delete()
          .eq('blocker_id', me)
          .eq('blocked_id', id);
    }
  });

  // Interest -----------------------------------------------------------------------

  void sendInterest(String roleId, String note) =>
      _run('interest', (db, me) async {
        await db.from('interests').upsert({
          'role_id': roleId,
          'person_id': me,
          'note': note.isEmpty ? null : note,
          'withdrawn': false,
        }, onConflict: 'role_id,person_id');
      });

  void withdrawInterest(String roleId) => _run('withdraw', (db, me) async {
    await db
        .from('interests')
        .update({'withdrawn': true})
        .eq('role_id', roleId)
        .eq('person_id', me);
  });

  /// "Messaged" / "Not now" on interest someone sent.
  void reviewInterest(String id, String? status) =>
      _run('review', (db, me) async {
        await db
            .from('interests')
            .update({
              'review': switch (status) {
                'messaged' => 'messaged',
                'notNow' => 'not_now',
                _ => null,
              },
            })
            .eq('id', id);
      });

  // Conversations ------------------------------------------------------------------

  /// Things created on this device, by the id the screens use: done once
  /// the database has them, with the database's id. Writes that refer to
  /// one wait for it.
  final _ids = <String, Future<String>>{};

  Future<String> _real(String id) => _ids[id] ?? Future.value(id);

  /// The database's id for [id], once it has one (see [_ids]).
  Future<String> realId(String id) => _real(id);

  /// Temporary id → the database's, once known.
  final _aliases = <String, String>{};

  /// Whether [a] and [b] name the same thing: one may be the temporary id
  /// of the other.
  bool same(String a, String? b) =>
      b != null && (a == b || _aliases[a] == b || _aliases[b] == a);

  Future<String?> _realOrNull(String? id) async =>
      id == null ? null : _real(id);

  /// Starts creating [id] in the database; screens carry on meanwhile.
  void _create(String what, String id, Future<String> Function(String me) f) {
    final me = _me;
    if (me == null) return;
    _ids[id] = f(me).catchError((Object e) {
      debugPrint('Save failed ($what): $e');
      AppSession.say(failure(e));
      throw e;
    })..ignore(); // Reported here; writes waiting on it fail too.
  }

  /// Starts (or finds) the thread in the database for a thread the screen
  /// already shows as [localId].
  void startConversation(String localId, String withId, Conversation c) {
    final me = _me;
    if (me == null) return;
    final house = _isHouse(withId);
    _ids[localId] =
        Future(
            () async => _db.rpc<String>(
              'start_conversation',
              params: {
                'with_person': house ? null : withId,
                'with_house': house ? await _real(withId) : null,
                'as_house': await _realOrNull(c.asId),
                'kind': c.context.kind.name,
                'label': c.context.label,
                'detail': c.context.detail,
                'ref_id': c.context.refId,
                'media_path': await _path(c.media),
              },
            ),
          ).then((real) => _aliases[localId] = real).catchError((Object e) {
            debugPrint('Save failed (start conversation): $e');
            AppSession.say(
              e is PostgrestException &&
                      e.message.contains('only takes messages')
                  ? 'This person only takes messages from some people.'
                  : _limited(e) ??
                        "Couldn't start the conversation. Try again.",
            );
            throw e;
          })
          ..ignore();
  }

  /// [id] is made on the phone, so a reply to it can be sent at once.
  void sendMessage(
    String conversationId,
    String? asHouse,
    String text, {
    required String id,
    String? replyTo,
  }) => _run('message', (db, me) async {
    final conversation = await _real(conversationId);
    await db.from('messages').insert({
      'id': id,
      'conversation_id': conversation,
      'sender_id': me,
      'as_house_id': await _realOrNull(asHouse),
      'body': text,
      'reply_to': ?replyTo,
    });
  });

  /// Uploads a photo, video or document into the chat's folder (its small
  /// copy first) and sends it, with [text] as its caption; returns where its
  /// file is. Unlike the other saves this one waits and throws, so the chat
  /// can show it sending and offer to try again; trying again skips what's
  /// already uploaded. [onProgress] says how far the file has got (0 to 1);
  /// [cancel] stops it.
  Future<String> sendMediaMessage(
    String conversationId,
    String? asHouse, {
    required String id,
    required PreparedMedia media,
    required String text,
    String? replyTo,
    void Function(double done)? onProgress,
    SendCancel? cancel,
  }) async {
    final me = _me;
    if (me == null) throw StateError('Not signed in');
    final conversation = await _real(conversationId);
    final folder = '$conversation/$me';
    final storage = _db.storage.from('chat');
    Future<void> put(String path, Future<String> Function() upload) async {
      try {
        await upload();
      } on StorageException catch (e) {
        // Uploaded on an earlier try.
        if (e.statusCode != '409' && !e.message.contains('exists')) rethrow;
      }
    }

    // Sent files never change, so they can be kept for good.
    const forever = '31536000';
    String? thumb;
    if (media.thumb case final bytes?) {
      thumb = '$folder/${id}_s.jpg';
      await put(
        thumb,
        () => storage.uploadBinary(
          thumb!,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            cacheControl: forever,
          ),
        ),
      );
    }
    cancel?.check();
    // The file itself goes by a signed upload link: the sign-in token lasts
    // a minute, and a video on a slow network takes longer than that to go
    // up (storage refuses an upload whose token ran out on the way).
    final path = '$folder/$id.${media.ext}';
    SignedUploadURLResponse? link;
    try {
      link = await storage.createSignedUploadUrl(path);
    } on StorageException catch (e) {
      if (!alreadyUploaded(e)) rethrow;
    }
    if (link != null) {
      cancel?.check();
      if (!kIsWeb && media.file != null) {
        await uploadToLink(
          Uri.parse(link.signedUrl),
          File(media.file!),
          contentType: media.contentType,
          apiKey: Env.supabasePublishableKey,
          cacheControl: forever,
          onProgress: onProgress,
          cancel: cancel,
        );
      } else {
        await put(
          path,
          () => storage.uploadBinaryToSignedUrl(
            path,
            link!.token,
            media.bytes!,
            FileOptions(contentType: media.contentType, cacheControl: forever),
          ),
        );
      }
    }
    onProgress?.call(1);
    cancel?.check();
    try {
      await _db.from('messages').insert({
        'id': id,
        'conversation_id': conversation,
        'sender_id': me,
        'as_house_id': await _realOrNull(asHouse),
        'body': text,
        'reply_to': ?replyTo,
        'media': media.toJson(path, thumb),
      });
    } on PostgrestException catch (e) {
      // Sent on an earlier try whose answer was lost.
      if (e.code != '23505') rethrow;
    }
    return path;
  }

  /// Takes back a message the viewer sent, for everyone.
  void unsendMessage(String id) => _run('unsend', (db, me) async {
    await db.rpc<void>('unsend_message', params: {'message_id': id});
  });

  /// Deletes a message for the viewer only.
  void hideMessage(String id) => _run('hide', (db, me) async {
    await db.from('message_hides').upsert({'person_id': me, 'message_id': id});
  });

  Future<void> _mySide(
    String conversationId,
    String? asHouse,
    Map<String, Object?> values,
  ) async {
    final me = _me!;
    final q = _db
        .from('conversation_parties')
        .update(values)
        .eq('conversation_id', await _real(conversationId));
    await (asHouse == null
        ? q.eq('person_id', me)
        : q.eq('house_id', await _real(asHouse)));
  }

  void markConversationRead(String conversationId, String? asHouse) =>
      _run('read', (db, me) async {
        // Read up to the newest message, by the server's clock: a phone or
        // computer whose clock runs a little behind would otherwise mark a
        // message that just arrived as still unread.
        var at = DateTime.now().toUtc();
        final newest = await db
            .from('messages')
            .select('created_at')
            .eq('conversation_id', await _real(conversationId))
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        final sent = DateTime.tryParse('${newest?['created_at']}')?.toUtc();
        if (sent != null && sent.isAfter(at)) at = sent;
        await _mySide(conversationId, asHouse, {
          'last_read_at': at.toIso8601String(),
        });
      });

  /// Deletes the chat on the viewer's side ("delete for me").
  void clearConversation(String conversationId, String? asHouse) =>
      _run('delete', (db, me) async {
        await _mySide(conversationId, asHouse, {
          'cleared_at': DateTime.now().toUtc().toIso8601String(),
        });
      });

  void muteConversation(String conversationId, String? asHouse, bool on) =>
      _run('mute', (db, me) async {
        await _mySide(conversationId, asHouse, {'muted': on});
      });

  // Notifications --------------------------------------------------------------------

  void readNotifications([String? id]) => _run('notifications', (db, me) async {
    final now = {'read_at': DateTime.now().toUtc().toIso8601String()};
    if (id != null) {
      await db.from('notifications').update(now).eq('id', id);
    } else {
      await db.from('notifications').update(now).isFilter('read_at', null);
    }
  });

  // Profile -----------------------------------------------------------------------------

  void saveProfile(Person p, String bio) => _run('profile', (db, me) async {
    final photo = p.chosenPhoto;
    await db
        .from('people')
        .update({
          'name': p.name,
          'headline': p.role,
          'city': p.city,
          'languages': p.languages,
          'bio': bio,
          if (photo != null) 'photo_path': await _path(photo),
        })
        .eq('id', me);
  });

  /// The showreel, when it's a link (uploaded video isn't hosted yet).
  void saveReel(Reel? reel) => _run('showreel', (db, me) async {
    final url = reel?.url;
    await db
        .from('people')
        .update({
          'reel': reel == null || url == null || url.isEmpty
              ? null
              : {
                  'title': reel.title,
                  'url': url,
                  'duration': reel.duration,
                  'cover': await _path(reel.cover),
                },
        })
        .eq('id', me);
  });

  void savePortfolio(List<WorkImage> work) => _run('portfolio', (db, me) async {
    await db
        .from('people')
        .update({
          'work_images': [
            for (final w in work)
              if (await _path(w.media) case final path?)
                {
                  'path': path,
                  'caption': w.caption,
                  'x': w.align.x,
                  'y': w.align.y,
                },
          ],
        })
        .eq('id', me);
  });

  void saveAvailability(Availability a) => _run('availability', (db, me) async {
    final from = a.from;
    await db
        .from('people')
        .update({
          'open_to_work': a.open,
          'available_from': from == null ? null : _date(from),
          'work_where': a.where,
        })
        .eq('id', me);
  });

  void saveProfileEdit(ProfileEdit e) =>
      _run('profile details', (db, me) async {
        await db.from('people').update(profileEditColumns(e)).eq('id', me);
      });

  // Posts, roles, projects, events, houses -----------------------------------------

  void createPost(Post p) => _create('post', p.id, (me) async {
    final house = _isHouse(p.authorId);
    await _db.from('posts').insert({
      'id': p.id,
      'author_id': house ? null : me,
      'author_house_id': house ? await _real(p.authorId) : null,
      'body': p.text,
      'project_label': p.project,
      'media': [
        for (final m in p.media)
          if (await _path(m) case final path?)
            {'path': path, 'kind': p.videoDuration == null ? 'image' : 'video'},
      ],
      'aspect': p.aspect,
      'video_duration': p.videoDuration,
    });
    return p.id;
  });

  void createRole(Opportunity o, {String? projectId}) => _create('role', o.id, (
    me,
  ) async {
    final c = _ref.read(catalogProvider);
    final project =
        projectId ??
        c.projects
            .where(
              (p) =>
                  p.title == o.project &&
                  (o.orgId == null || p.orgIds.contains(o.orgId)),
            )
            .firstOrNull
            ?.id;
    final closes = o.closesInDays;
    await _db.from('roles').insert({
      'id': o.id,
      'kind': o.kind.name,
      'title': o.role,
      'project_id': await _realOrNull(project),
      'project_label': o.project,
      'project_type': o.projectType,
      'house_id': await _realOrNull(o.orgId),
      'author_id': me,
      'city': o.city,
      'dates': o.dates,
      'compensation': o.compensation,
      'paid': o.paid,
      'stage': o.stage,
      'about': o.about,
      'media_path': await _path(o.media),
      'language': o.language,
      'looking_for': o.lookingFor,
      'questions': o.questions,
      'for_crafts': o.forCrafts,
      'highlight': o.highlight,
      'allow_dm': o.allowDM,
      'closes_on': closes == null
          ? null
          : _date(DateTime.now().add(Duration(days: closes))),
    });
    return o.id;
  });

  Future<void> _role(String id, Map<String, Object?> values) async =>
      _db.from('roles').update(values).eq('id', await _real(id));

  void setRolePrivate(String id, bool on) => _run(
    'role',
    (db, me) => _role(id, {'visibility': on ? 'private' : 'open'}),
  );

  void closeRole(String id, String reason) => _run(
    'role',
    (db, me) => _role(id, {
      'status': reason.startsWith('Filled') ? 'filled' : 'closed',
      'closed_reason': reason,
    }),
  );

  void reopenRole(String id) => _run(
    'role',
    (db, me) => _role(id, {'status': 'open', 'closed_reason': null}),
  );

  void editRole(String id, RoleEdit e) => _run(
    'role',
    (db, me) =>
        _role(id, {'city': ?e.city, 'dates': ?e.dates, 'about': ?e.about}),
  );

  void createProject(Project p) => _create('project', p.id, (me) async {
    // A project starts as the viewer's; a house project then moves to
    // the house.
    await _db.from('projects').insert({
      'id': p.id,
      'title': p.title,
      'year': p.year,
      'format': p.format,
      'stage': p.stage,
      'logline': p.logline,
      'poster_path': p.poster ? await _path(p.media) : null,
      'owner_id': me,
      'shared': p.shared,
    });
    if (p.orgIds.isNotEmpty) {
      await _db.from('project_houses').insert([
        for (final (i, h) in p.orgIds.indexed)
          {'project_id': p.id, 'house_id': await _real(h), 'is_lead': i == 0},
      ]);
      await _db.from('projects').update({'owner_id': null}).eq('id', p.id);
    }
    return p.id;
  });

  void editProject(String id, ProjectEdit e) => _run('project', (db, me) async {
    final release = e.releaseDate;
    await db
        .from('projects')
        .update({
          'public_title': ?e.title,
          'logline': ?e.logline,
          'stage': ?e.stage,
          if (e.media != null) 'poster_path': await _path(e.media),
          if (release != null) 'release_date': _date(release),
          'shared': ?e.shared,
        })
        .eq('id', await _real(id));
  });

  Future<Map<String, Object?>> _eventColumns(AppEvent e) async => {
    'type': e.type.name,
    'title': e.title,
    'city': e.city,
    'venue': e.venue,
    'online': e.online,
    'joining_url': e.joiningUrl,
    'link': e.link,
    'starts_at': e.start.toUtc().toIso8601String(),
    'ends_at': e.end?.toUtc().toIso8601String(),
    'summary': e.summary,
    if (e.hasCover) 'cover_path': await _path(e.media),
    'audience': e.audience,
    'capacity': e.capacity,
    'closed': e.closed,
    'cancelled': e.cancelled,
    'changed': e.changed,
  };

  void createEvent(AppEvent e) => _create('event', e.id, (me) async {
    final house = _isHouse(e.hostId);
    await _db.from('events').insert({
      'id': e.id,
      'host_person_id': house ? null : me,
      'host_house_id': house ? await _real(e.hostId) : null,
      'project_id': await _realOrNull(e.projectId),
      'speaker_ids': e.speakerIds,
      // Closing, cancelling and changes come after it exists.
      ...{...await _eventColumns(e)}
        ..remove('closed')
        ..remove('cancelled')
        ..remove('changed'),
    });
    return e.id;
  });

  void updateEvent(AppEvent e) => _run('event', (db, me) async {
    await db
        .from('events')
        .update(await _eventColumns(e))
        .eq('id', await _real(e.id));
  });

  /// The house gets its id from the database; until then the screens use
  /// [localId].
  void createHouse(
    String localId, {
    required String name,
    required String city,
    required String about,
    required String title,
    List<String> makes = const [],
    String? website,
  }) => _create(
    'house',
    localId,
    (me) => _db.rpc<String>(
      'create_house',
      params: {
        'house_name': name,
        'house_city': city,
        'house_about': about,
        'house_makes': makes,
        'house_website': website == null || website.isEmpty ? null : website,
        'my_title': title,
      },
    ),
  );

  /// A house's proof for verification: a photo of its registration or
  /// GST certificate, or a link to an official listing.
  void submitVerification(String house, {Media? document, String? link}) =>
      _run('verification', (db, me) async {
        // Official documents stay private, unlike photos.
        final path = await mediaUploader.pathFor(document, bucket: 'documents');
        final url = link?.trim();
        if (path == null && (url == null || url.isEmpty)) return;
        await db.from('house_verifications').insert({
          'house_id': await _real(house),
          'submitted_by': me,
          'document_path': path,
          'listing_url': url == null || url.isEmpty ? null : url,
        });
      });

  /// Stops acting for a house (an owner can't leave their own house).
  void leaveHouse(String house) => _run('house', (db, me) async {
    await db
        .from('house_members')
        .delete()
        .eq('house_id', await _real(house))
        .eq('person_id', me);
  });

  /// A house's page: only what changed is sent; a new logo is uploaded.
  void updateHouse(
    String id, {
    String? city,
    String? about,
    String? website,
    Media? logo,
  }) => _run('house', (db, me) async {
    await db
        .from('houses')
        .update({
          'city': ?city,
          'about': ?about,
          if (website != null) 'website': website.isEmpty ? null : website,
          if (logo != null) 'logo_path': await _path(logo),
        })
        .eq('id', await _real(id));
  });

  void setHouseAbout(String id, String about) => _run('house', (db, me) async {
    await db.from('houses').update({'about': about}).eq('id', await _real(id));
  });

  // Reports, reviews, likes, settings, data ---------------------------------------

  /// A report for Art and Artist to review. [details] may carry what the
  /// reporter chose to share from an encrypted chat.
  Future<void> report({
    required String subject,
    required String targetType,
    String? targetId,
    String? itemType,
    String? itemId,
    required String reason,
    String details = '',
  }) async {
    final me = _me;
    if (me == null) return;
    await _db.from('reports').insert({
      'reporter_id': me,
      'subject': subject,
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'details': details,
      'item_type': ?itemType,
      'item_id': itemId == null ? null : await _real(itemId),
    });
  }

  /// Deletes a post (theirs or their house's); its photos go with the
  /// nightly cleanup.
  void deletePost(String id) => _run('delete post', (db, me) async {
    await db.from('posts').delete().eq('id', await _real(id));
  });

  /// Stars alone ("Rate it") or with a written review.
  void saveReview(
    String projectId,
    double stars, {
    String? body,
    bool? spoiler,
  }) => _run('review', (db, me) async {
    // Change theirs if there is one (only these columns may change);
    // otherwise add it.
    final project = await _real(projectId);
    final values = {'stars': stars, 'body': ?body, 'spoiler': ?spoiler};
    final changed = await db
        .from('reviews')
        .update(values)
        .eq('project_id', project)
        .eq('person_id', me)
        .select('id');
    if (changed.isEmpty) {
      await db.from('reviews').insert({
        'project_id': project,
        'person_id': me,
        ...values,
      });
    }
  });

  void deleteReview(String projectId) => _run('review', (db, me) async {
    await db
        .from('reviews')
        .delete()
        .eq('project_id', await _real(projectId))
        .eq('person_id', me);
  });

  void like(String postId, bool on) => _run('like', (db, me) async {
    final post = await _real(postId);
    if (on) {
      await db.from('post_likes').upsert({
        'post_id': post,
        'person_id': me,
      }, ignoreDuplicates: true);
    } else {
      await db
          .from('post_likes')
          .delete()
          .eq('post_id', post)
          .eq('person_id', me);
    }
  });

  /// The person's settings, as person_settings columns.
  void saveSettings(Map<String, Object?> values) =>
      _run('settings', (db, me) async {
        await db.from('person_settings').upsert({
          'person_id': me,
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      });

  /// A house's notification settings for this member.
  void saveHouseSettings(String house, Map<String, Object?> values) =>
      _run('settings', (db, me) async {
        await db.from('house_member_settings').upsert({
          'house_id': await _real(house),
          'person_id': me,
          ...values,
        });
      });

  /// "Download your data": a request Art and Artist fulfils by email.
  Future<void> requestExport() => _db.rpc<void>('request_data_export');

  // Crew and credits ----------------------------------------------------------------

  void addAssociation(Association a) => _create('crew', a.id, (me) async {
    await _db.from('project_people').insert({
      'id': a.id,
      'project_id': await _real(a.projectId),
      'person_id': a.personId,
      'name': a.name,
      'phone': a.phone,
      'working_role': a.workingRole,
      'department': a.department,
    });
    // Added with a credit: issuing is its own step, and checks the house
    // may issue credits.
    if (a.credit == CreditState.proposed && a.creditLine != null) {
      await _db.rpc<void>(
        'issue_credit',
        params: {'record_id': a.id, 'line': a.creditLine},
      );
    }
    return a.id;
  });

  void issueCredit(String id, String line) => _run('credit', (db, me) async {
    await db.rpc<void>(
      'issue_credit',
      params: {'record_id': await _real(id), 'line': line},
    );
  });

  void removeAssociation(String id) => _run('crew', (db, me) async {
    await db.from('project_people').delete().eq('id', await _real(id));
  });

  void answerWaitingRecord(String id, {required bool mine}) =>
      _run('record', (db, me) async {
        await db.rpc<void>(
          'answer_waiting_record',
          params: {'record_id': id, 'mine': mine},
        );
      });

  void acceptCredit(String id) => _run('credit', (db, me) async {
    await db.rpc<void>('accept_credit', params: {'record_id': id});
  });

  /// [kind] is 'correction' (a pending credit) or 'amendment' (accepted).
  void askCreditChange(String id, String kind, String reason) =>
      _run('credit', (db, me) async {
        await db.rpc<String>(
          'ask_credit_change',
          params: {'record_id': id, 'request_kind': kind, 'why': reason},
        );
      });

  // Event requests ----------------------------------------------------------------------

  void requestPlace(String eventId, String email, String note) =>
      _run('request', (db, me) async {
        // Asks, or asks again after withdrawing.
        await db.rpc<void>(
          'request_place',
          params: {
            'event': await _real(eventId),
            'contact_email': email,
            'note': note,
          },
        );
      });

  void withdrawRequest(String eventId) => _run('request', (db, me) async {
    await db
        .from('event_requests')
        .update({'status': 'withdrawn'})
        .eq('event_id', await _real(eventId))
        .eq('person_id', me);
  });

  void confirmRequest(String id) => _run('request', (db, me) async {
    await db
        .from('event_requests')
        .update({'status': 'confirmed'})
        .eq('id', id);
  });

  void closePendingRequests(String eventId) => _run('request', (db, me) async {
    await db
        .from('event_requests')
        .update({'status': 'not_accommodated'})
        .eq('event_id', await _real(eventId))
        .eq('status', 'pending');
  });

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The storage path for a photo, uploading it first if it's on the
  /// phone.
  Future<String?> _path(Media? m) => mediaUploader.pathFor(m);
}

final dbSyncProvider = Provider<DbSync>((ref) => DbSync(ref));

final _random = Random.secure();

/// A fresh id in the database's format, so something made on the phone
/// keeps its id once saved.
String newId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// The people columns the profile editor owns.
Map<String, Object?> profileEditColumns(ProfileEdit e) => {
  'craft': e.craft,
  'other_crafts': e.otherCrafts,
  'specialisation': e.specialisation,
  'details': e.details,
  'detail_visibility': {
    for (final v in e.visibility.entries) v.key: v.value.name,
    for (final set in setsFor(e.crafts))
      for (final f in set.fields)
        if (e.details.containsKey(f.id)) f.id: e.visibilityOf(f).name,
  },
  'skills': [
    for (final s in e.skills) {'id': s.id, 'level': s.level, 'cert': s.cert},
  ],
  'links': [
    for (final l in e.links) {'label': l.label, 'url': l.url},
  ],
  'featured': [
    for (final f in e.featured)
      f.isProject
          ? {'project_id': f.projectId}
          : {'title': f.title, 'url': f.url},
  ],
  'experience': e.experience,
  'work_types': e.workTypes,
  'open_to_travel': e.openToTravel,
  'cover': {
    'kind': e.cover.kind,
    'index': e.cover.index,
    'project_id': e.cover.projectId,
    'higher': e.cover.higher,
    'focus_x': e.cover.focusX,
    'focus_y': e.cover.focusY,
    'subject': e.cover.subject,
  },
  'photo_focus': {'x': e.avatarAlign.x, 'y': e.avatarAlign.y},
};

/// The profile editor's state from the person's row.
ProfileEdit profileEditFrom(Map<String, dynamic> row) {
  List<Object?> list(Object? v) => v is List ? v : const [];
  Map<String, dynamic> map(Object? v) =>
      v is Map ? v.cast<String, dynamic>() : const {};
  return ProfileEdit(
    craft: row['craft'] as String? ?? '',
    otherCrafts: [for (final c in list(row['other_crafts'])) '$c'],
    specialisation: row['specialisation'] as String? ?? '',
    details: {
      for (final MapEntry(:key, :value) in map(row['details']).entries)
        if (value != null)
          // Lists come back untyped; the fields expect words or numbers.
          key: switch (value) {
            final List<Object?> l when l.every((x) => x is int) =>
              l.cast<int>(),
            final List<Object?> l => [for (final x in l) '$x'],
            final num n when n == n.roundToDouble() => n.toInt(),
            _ => value as Object,
          },
    },
    visibility: {
      for (final MapEntry(:key, :value) in map(
        row['detail_visibility'],
      ).entries)
        key: ?Visibility.values.where((v) => v.name == value).firstOrNull,
    },
    skills: [
      for (final s in list(row['skills']))
        if (s is Map && s['id'] is String)
          PickedSkill(
            s['id'] as String,
            level: s['level'] as String?,
            cert: s['cert'] as String?,
          ),
    ],
    links: [
      for (final l in list(row['links']))
        if (l is Map) ProfileLink('${l['label'] ?? ''}', '${l['url'] ?? ''}'),
    ],
    featured: [
      for (final (i, f) in list(row['featured']).indexed)
        if (f is Map && f['project_id'] is String)
          FeaturedWork.project('f$i', f['project_id'] as String)
        else if (f is Map)
          FeaturedWork.external(
            'f$i',
            '${f['title'] ?? ''}',
            '${f['url'] ?? ''}',
          ),
    ],
    experience: row['experience'] as String?,
    workTypes: [for (final w in list(row['work_types'])) '$w'],
    openToTravel: row['open_to_travel'] as bool? ?? false,
    cover: switch (row['cover']) {
      final Map<String, dynamic> c => CoverChoice(
        kind: c['kind'] as String? ?? 'auto',
        index: c['index'] as int?,
        projectId: c['project_id'] as String?,
        higher: c['higher'] as bool? ?? false,
        focusX: (c['focus_x'] as num?)?.toDouble() ?? 50,
        focusY: (c['focus_y'] as num?)?.toDouble() ?? 30,
        subject: (c['subject'] as num?)?.toDouble() ?? 22,
      ),
      _ => const CoverChoice(),
    },
    avatarAlign: switch (row['photo_focus']) {
      {'x': final num x, 'y': final num y} => Alignment(
        x.toDouble(),
        y.toDouble(),
      ),
      _ => Alignment.center,
    },
  );
}
