import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../config.dart';
import '../utils/artist_names.dart';

/// Owns the single SQLite connection the whole app reads/writes through --
/// tracks, playlists, playlist membership, and search history all live here.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _fileName = 'brager.db';
  static const _version = 1;

  Database? _db;
  Future<Database>? _opening;

  /// Concurrent first-callers (several repository queries firing at once
  /// on startup, none awaited yet) must share one in-flight `_open()` --
  /// `_db ??= await _open()` checked `_db == null` synchronously for each
  /// caller before any of them finished opening, so multiple calls raced
  /// into `_ensureSchema()` at once and its "add column if missing" checks
  /// (PRAGMA table_info) saw the same missing column simultaneously,
  /// letting more than one ALTER TABLE fire and the loser crash with
  /// "duplicate column name".
  Future<Database> get database async {
    if (_db != null) return _db!;
    return _opening ??= _open().then((db) => _db = db);
  }

  Future<Database> _open() async {
    // On web there's no filesystem; the name just keys the IndexedDB store.
    final path = kIsWeb
        ? _fileName
        : p.join((await getApplicationSupportDirectory()).path, _fileName);
    if (kIsWeb && !await databaseExists(path)) {
      await _restoreWebSnapshot(path);
    }

    final db = await openDatabase(
      path,
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
    );
    // Schema has grown ad hoc during development without version bumps, so
    // self-heal on every open rather than relying on onUpgrade -- cheap and
    // idempotent, and fixes installs whose on-disk schema predates a column.
    await _ensureSchema(db);
    return db;
  }

  /// Web only: replaces this browser's library with the desktop snapshot on
  /// the server (see kWebLibrarySnapshot). False if there's no snapshot.
  Future<bool> restoreWebSnapshot() async {
    final db = await database;
    await db.close();
    _db = null;
    _opening = null;
    final restored = await _restoreWebSnapshot(_fileName);
    await database;
    return restored;
  }

  Future<bool> _restoreWebSnapshot(String path) async {
    final Uint8List bytes;
    try {
      final response = await Dio().get<List<int>>(
        Uri.base.resolve(kWebLibrarySnapshot).toString(),
        options: Options(responseType: ResponseType.bytes),
      );
      bytes = Uint8List.fromList(response.data!);
    } catch (_) {
      return false;
    }
    await databaseFactory.writeDatabaseBytes(path, bytes);

    // The desktop library points at the homelab server directly; the web
    // build reaches it through the page's own address instead.
    final origin = Uri.base.origin;
    final db = await openDatabase(path);
    for (final (table, column) in const [
      ('tracks', 'audio_url'),
      ('tracks', 'thumbnail_path'),
      ('tracks', 'lyrics_path'),
      ('artists', 'photo_path'),
    ]) {
      await db.rawUpdate(
        'UPDATE $table SET $column = REPLACE($column, ?, ?)',
        [kHomelabServerUrl, origin],
      );
    }
    await db.rawUpdate(
      'UPDATE profile SET server_url = ?, '
      'avatar_path = CASE WHEN avatar_path IS NULL THEN NULL ELSE ? END',
      [origin, Uri.base.resolve(kWebLibraryAvatar).toString()],
    );
    await db.close();
    return true;
  }

  Future<void> _ensureSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS profile (
        id           INTEGER PRIMARY KEY CHECK (id = 1),
        display_name TEXT NOT NULL
      )
    ''');
    final profileRows = await db.query('profile', where: 'id = 1');
    if (profileRows.isEmpty) {
      await db.insert('profile', {'id': 1, 'display_name': 'admin', 'server_url': kDefaultServerUrl});
    }

    final profileColumns = await db.rawQuery("PRAGMA table_info('profile')");
    if (!profileColumns.any((c) => c['name'] == 'avatar_path')) {
      await db.execute('ALTER TABLE profile ADD COLUMN avatar_path TEXT');
    }
    if (!profileColumns.any((c) => c['name'] == 'server_url')) {
      await db.execute('ALTER TABLE profile ADD COLUMN server_url TEXT');
      await db.update('profile', {'server_url': kDefaultServerUrl}, where: 'id = 1');
    }
    if (!profileColumns.any((c) => c['name'] == 'google_id')) {
      await db.execute('ALTER TABLE profile ADD COLUMN google_id TEXT');
    }
    if (!profileColumns.any((c) => c['name'] == 'google_email')) {
      await db.execute('ALTER TABLE profile ADD COLUMN google_email TEXT');
    }

    final playlistColumns = await db.rawQuery("PRAGMA table_info('playlists')");
    final hasLiked = playlistColumns.any((c) => c['name'] == 'liked');
    if (!hasLiked) {
      await db.execute('ALTER TABLE playlists ADD COLUMN liked INTEGER NOT NULL DEFAULT 1');
    }
    // Non-null only for a playlist saved from an artist page ("Save as
    // Playlist") -- named after the artist and locked against renaming or
    // manual add/remove, but new tracks synced in for this artist later
    // still get appended (TrackRepository._appendToArtistPlaylists).
    final hasSourceArtist = playlistColumns.any((c) => c['name'] == 'source_artist');
    if (!hasSourceArtist) {
      await db.execute('ALTER TABLE playlists ADD COLUMN source_artist TEXT');
    }
    // Non-null once this playlist is mirrored on the homelab server (orc's
    // /api/playlists) -- what makes it "public": visible to and editable
    // from every device that syncs, not just this one. Null covers both a
    // not-yet-uploaded local playlist and a locked artist-snapshot one
    // (source_artist != null), which deliberately never syncs.
    final hasServerId = playlistColumns.any((c) => c['name'] == 'server_id');
    if (!hasServerId) {
      await db.execute('ALTER TABLE playlists ADD COLUMN server_id TEXT');
    }
    // Server-set playlist artwork (orc playlist entry's `cover_path`, stored
    // as a full URL); pulled by PlaylistSyncService. Null = first track's art.
    final hasCoverUrl = playlistColumns.any((c) => c['name'] == 'cover_url');
    if (!hasCoverUrl) {
      await db.execute('ALTER TABLE playlists ADD COLUMN cover_url TEXT');
    }

    final trackColumns = await db.rawQuery("PRAGMA table_info('tracks')");
    final trackColumnNames = trackColumns.map((c) => c['name']).toSet();
    if (!trackColumnNames.contains('liked_at')) {
      await db.execute('ALTER TABLE tracks ADD COLUMN liked_at INTEGER');
      // Backfill so already-liked tracks don't vanish from a liked_at DESC sort.
      await db.execute(
        'UPDATE tracks SET liked_at = created_at WHERE liked = 1 AND liked_at IS NULL',
      );
    }
    if (!trackColumnNames.contains('play_count')) {
      await db.execute('ALTER TABLE tracks ADD COLUMN play_count INTEGER NOT NULL DEFAULT 0');
    }
    if (!trackColumnNames.contains('last_played_at')) {
      await db.execute('ALTER TABLE tracks ADD COLUMN last_played_at INTEGER');
    }
    if (!trackColumnNames.contains('slug')) {
      await db.execute('ALTER TABLE tracks ADD COLUMN slug TEXT');
      final existingIndex = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_tracks_slug'",
      );
      if (existingIndex.isEmpty) {
        await db.execute(
          'CREATE UNIQUE INDEX idx_tracks_slug ON tracks(slug) WHERE slug IS NOT NULL',
        );
      }
    }

    await _migrateLegacyBundledTracks(db);

    // Radio stations disabled for now -- sweeps out any already seeded on an
    // existing install too, not just stopping new ones. Cheap no-op once run.
    await db.delete('tracks', where: "song = 'RADIO'");

    // Real artist entities (photo/bio, synced from orc's /api/artists) --
    // separate from track_artists below, since a track's membership under
    // an artist name shouldn't depend on whether that artist's profile
    // metadata has synced yet.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS artists (
        name       TEXT PRIMARY KEY,
        photo_path TEXT,
        bio        TEXT,
        updated_at INTEGER
      )
    ''');

    // Join table: one row per (track, individual artist) pair, so a
    // composite credit like "Grimes & Lizzy Wizzy" shows up under both
    // artists' pages instead of only matching that exact joined string.
    // Deliberately not FK'd to artists.name -- see comment above.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS track_artists (
        track_id    INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
        artist_name TEXT NOT NULL,
        PRIMARY KEY (track_id, artist_name)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_artists_name ON track_artists(artist_name)',
    );
    await _backfillTrackArtists(db);
  }

  /// Populates track_artists for any track that doesn't have rows yet --
  /// covers both a fresh migration onto an existing install and any track
  /// inserted by a code path that predates this table (shouldn't happen
  /// going forward since TrackRepository maintains it on every
  /// insert/upsert, but cheap and idempotent to re-check on every open).
  Future<void> _backfillTrackArtists(Database db) async {
    final rows = await db.rawQuery('''
      SELECT id, artist FROM tracks
      WHERE id NOT IN (SELECT DISTINCT track_id FROM track_artists)
    ''');
    for (final row in rows) {
      final trackId = row['id'] as int;
      final names = splitArtists(row['artist'] as String);
      for (final name in names) {
        await db.insert(
          'track_artists',
          {'track_id': trackId, 'artist_name': name},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
  }

  /// The 6 tracks that used to ship bundled as Flutter assets now live on
  /// the homelab server instead (moved 2026-08-04). Existing installs still
  /// have rows pointing at the old `asset:///assets/audio/...` paths, which
  /// no longer resolve to anything once those files are gone from the APK --
  /// rewrite them in place (preserving liked/play_count/playlist membership)
  /// and give them a slug so a later server sync recognizes them instead of
  /// inserting duplicates. Guarded by `slug IS NULL` so it only ever touches
  /// a row once.
  Future<void> _migrateLegacyBundledTracks(Database db) async {
    const legacyTracks = [
      {'oldAudio': 'asset:///assets/audio/summertime_sadness.mp3', 'slug': 'summertime_sadness', 'audio': 'audio/summertime_sadness.mp3', 'thumb': 'images/summertime_sadness.jpg', 'lyrics': 'lyrics/summertime_sadness.lrc'},
      {'oldAudio': 'asset:///assets/audio/on_my_way.mp3', 'slug': 'on_my_way', 'audio': 'audio/on_my_way.mp3', 'thumb': 'images/on_my_way.jpg', 'lyrics': 'lyrics/on_my_way.lrc'},
      {'oldAudio': 'asset:///assets/audio/faded.mp3', 'slug': 'faded', 'audio': 'audio/faded.mp3', 'thumb': 'images/faded.jpg', 'lyrics': 'lyrics/faded.lrc'},
      {'oldAudio': 'asset:///assets/audio/grimes_genesis.m4a', 'slug': 'grimes_genesis', 'audio': 'audio/grimes_genesis.m4a', 'thumb': 'images/grimes_genesis.jpg', 'lyrics': 'lyrics/grimes_genesis.lrc'},
      {'oldAudio': 'asset:///assets/audio/grimes_lizzy_wizzy_delicate_weapon.m4a', 'slug': 'grimes_lizzy_wizzy_delicate_weapon', 'audio': 'audio/grimes_lizzy_wizzy_delicate_weapon.m4a', 'thumb': 'images/grimes_lizzy_wizzy_delicate_weapon.jpg', 'lyrics': 'lyrics/grimes_lizzy_wizzy_delicate_weapon.lrc'},
      {'oldAudio': 'asset:///assets/audio/sabrina_carpenter_espresso.m4a', 'slug': 'sabrina_carpenter_espresso', 'audio': 'audio/sabrina_carpenter_espresso.m4a', 'thumb': 'images/sabrina_carpenter_espresso.jpg', 'lyrics': 'lyrics/sabrina_carpenter_espresso.lrc'},
    ];

    for (final t in legacyTracks) {
      await db.update(
        'tracks',
        {
          'audio_url': '$kDefaultServerUrl/assets/${t['audio']}',
          'thumbnail_path': '$kDefaultServerUrl/assets/${t['thumb']}',
          'lyrics_path': '$kDefaultServerUrl/assets/${t['lyrics']}',
          'slug': t['slug'],
        },
        where: 'audio_url = ? AND slug IS NULL',
        whereArgs: [t['oldAudio']],
      );
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tracks (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        title           TEXT NOT NULL,
        artist          TEXT NOT NULL,
        song            TEXT NOT NULL,
        audio_url       TEXT NOT NULL,
        thumbnail_path  TEXT,
        lyrics_path     TEXT,
        liked           INTEGER NOT NULL DEFAULT 0,
        liked_at        INTEGER,
        play_count      INTEGER NOT NULL DEFAULT 0,
        last_played_at  INTEGER,
        slug            TEXT,
        created_at      INTEGER NOT NULL
      )
    ''');
    // Only enforced for rows that came from a server sync (slug IS NOT NULL)
    // -- locally-added tracks have no slug and are exempt.
    await db.execute('''
      CREATE UNIQUE INDEX idx_tracks_slug ON tracks(slug) WHERE slug IS NOT NULL
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        name          TEXT NOT NULL,
        likes         INTEGER NOT NULL DEFAULT 0,
        liked         INTEGER NOT NULL DEFAULT 1,
        source_artist TEXT,
        server_id     TEXT,
        cover_url     TEXT,
        created_at    INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_tracks (
        playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        track_id    INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
        position    INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, track_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE search_history (
        id         INTEGER PRIMARY KEY AUTOINCREMENT,
        query      TEXT NOT NULL UNIQUE,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE artists (
        name       TEXT PRIMARY KEY,
        photo_path TEXT,
        bio        TEXT,
        updated_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE track_artists (
        track_id    INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
        artist_name TEXT NOT NULL,
        PRIMARY KEY (track_id, artist_name)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_track_artists_name ON track_artists(artist_name)',
    );

    // Single-row table -- there's only ever one local profile. google_id /
    // google_email are populated once the user signs in with Google; both
    // stay NULL for a local-only profile, and signing out clears them again
    // without touching display_name/avatar_path/library data.
    await db.execute('''
      CREATE TABLE profile (
        id           INTEGER PRIMARY KEY CHECK (id = 1),
        display_name TEXT NOT NULL,
        avatar_path  TEXT,
        server_url   TEXT,
        google_id    TEXT,
        google_email TEXT
      )
    ''');

    await _seed(db);
  }

  /// One-time seed so a fresh install looks the same as the old
  /// mock_data.dart-backed app did.
  Future<void> _seed(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    Future<int> track({
      required String title,
      required String artist,
      required String song,
      required String audioUrl,
      String? thumbnailPath,
      String? lyricsPath,
      String? slug,
      bool liked = false,
      int? likedAt,
    }) {
      return db.insert('tracks', {
        'title': title,
        'artist': artist,
        'song': song,
        'audio_url': audioUrl,
        'thumbnail_path': thumbnailPath,
        'lyrics_path': lyricsPath,
        'slug': slug,
        'liked': liked ? 1 : 0,
        'liked_at': liked ? (likedAt ?? now) : null,
        'created_at': now,
      });
    }

    // These 6 used to ship as bundled Flutter assets; they now live on the
    // homelab server (see _migrateLegacyBundledTracks for the matching
    // migration on existing installs) -- slugged so a later server sync
    // recognizes them instead of duplicating.
    final summertimeSadness = await track(
      title: 'Summertime Sadness',
      artist: 'Lana Del Rey',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/summertime_sadness.mp3',
      thumbnailPath: '$kDefaultServerUrl/assets/images/summertime_sadness.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/summertime_sadness.lrc',
      slug: 'summertime_sadness',
      liked: true,
      likedAt: now - 1000,
    );
    final onMyWay = await track(
      title: 'On My Way',
      artist: 'Alan Walker & Sabrina Carpenter',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/on_my_way.mp3',
      thumbnailPath: '$kDefaultServerUrl/assets/images/on_my_way.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/on_my_way.lrc',
      slug: 'on_my_way',
      liked: true,
    );
    final faded = await track(
      title: 'Faded',
      artist: 'Alan Walker',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/faded.mp3',
      thumbnailPath: '$kDefaultServerUrl/assets/images/faded.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/faded.lrc',
      slug: 'faded',
    );
    final genesis = await track(
      title: 'Genesis',
      artist: 'Grimes',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/grimes_genesis.m4a',
      thumbnailPath: '$kDefaultServerUrl/assets/images/grimes_genesis.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/grimes_genesis.lrc',
      slug: 'grimes_genesis',
    );
    final delicateWeapon = await track(
      title: 'Delicate Weapon',
      artist: 'Grimes & Lizzy Wizzy',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/grimes_lizzy_wizzy_delicate_weapon.m4a',
      thumbnailPath: '$kDefaultServerUrl/assets/images/grimes_lizzy_wizzy_delicate_weapon.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/grimes_lizzy_wizzy_delicate_weapon.lrc',
      slug: 'grimes_lizzy_wizzy_delicate_weapon',
    );
    final espresso = await track(
      title: 'Espresso',
      artist: 'Sabrina Carpenter',
      song: 'SONG',
      audioUrl: '$kDefaultServerUrl/assets/audio/sabrina_carpenter_espresso.m4a',
      thumbnailPath: '$kDefaultServerUrl/assets/images/sabrina_carpenter_espresso.jpg',
      lyricsPath: '$kDefaultServerUrl/assets/lyrics/sabrina_carpenter_espresso.lrc',
      slug: 'sabrina_carpenter_espresso',
    );

    Future<void> playlist(String name, int likes, List<int> trackIds) async {
      final id = await db.insert('playlists', {
        'name': name,
        'likes': likes,
        'created_at': now,
      });
      for (var i = 0; i < trackIds.length; i++) {
        await db.insert('playlist_tracks', {
          'playlist_id': id,
          'track_id': trackIds[i],
          'position': i,
        });
      }
    }

    await playlist('Playlist #1', 7, [summertimeSadness, onMyWay, faded]);
    await playlist('Playlist #2', 4, [onMyWay]);
    await playlist('Study', 5, [
      summertimeSadness,
      onMyWay,
      faded,
      genesis,
      delicateWeapon,
      espresso,
    ]);

    for (final query in [
      'Lana Del Rey',
      '505',
      'Do you love me back',
      'لما قلبي يدق بغار عليك',
    ]) {
      await db.insert('search_history', {'query': query, 'created_at': now});
    }

    await db.insert('profile', {'id': 1, 'display_name': 'admin', 'server_url': kDefaultServerUrl});
  }
}
