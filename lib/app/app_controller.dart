import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/composer_draft_store.dart';
import '../data/cover_album_cache.dart';
import '../data/cover_album_repository.dart';
import '../data/cover_upload_queue.dart';
import '../data/home_cover_cache.dart';
import '../data/home_cover_repository.dart';
import '../data/local_settings_store.dart';
import '../data/local_snapshot_cache.dart';
import '../data/media_cache.dart';
import '../data/models/app_notification.dart';
import '../data/signed_url_cache.dart';
import '../data/write_outbox.dart';
import '../features/home/cover_album_controller.dart';
import '../features/home/home_snapshot_cache.dart';
import '../features/home/home_cover.dart';
import '../features/notifications/local_notification_service.dart';
import '../features/notifications/notification_preferences_sync.dart';
import 'app_strings.dart';
import 'language_config.dart';
import 'supabase_config.dart';

export 'language_config.dart' show AppLanguage;

enum AppThemePreference { system, light, dark }

enum AppAuthStatus {
  initializing,
  unauthenticated,
  otpSent,
  phoneOtpSent,
  authenticated,
}

enum HomeCoverStatus {
  /// Nothing to show: no shared cover and no local preview.
  empty,

  /// A photo is only on this device, not yet published to the couple space.
  localPreview,

  /// Bytes are being uploaded to Storage.
  uploading,

  /// Upload finished; the cloud pointer is being swapped or bytes downloaded.
  syncing,

  /// The bytes on screen match the server's current cover.
  synced,

  /// The last attempt failed. Existing bytes may still be on screen.
  failed,
}

class AppController extends ChangeNotifier {
  AppController({
    HomeCoverRepository? homeCoverRepository,
    HomeCoverCache? homeCoverCache,
    LocalSettingsStore? localSettings,
    CoverAlbumController? coverAlbum,
  }) : _homeCoverRepository =
           homeCoverRepository ?? SupabaseHomeCoverRepository(),
       _homeCoverCache = homeCoverCache ?? FileHomeCoverCache(),
       _localSettings = localSettings ?? const SharedPreferencesLocalSettings(),
       coverAlbum =
           coverAlbum ??
           CoverAlbumController(
             repository: SupabaseCoverAlbumRepository(),
             cache: FileCoverAlbumCache(),
             queueStore: FileCoverUploadQueueStore(),
           );

  /// Shared cover album state for the home hero carousel.
  final CoverAlbumController coverAlbum;

  static final RegExp _passwordPattern = RegExp(
    r'^(?=.*[A-Za-z])(?=.*\d)(?=.*[^A-Za-z\d]).{6,12}$',
  );
  static const String defaultDisplayNamePlaceholder = '新的用户';
  static const String genderUnset = 'unset';
  static const String genderMale = 'male';
  static const String genderFemale = 'female';

  AppLanguage _language = AppLanguage.zhCn;
  AppThemePreference _themePreference = AppThemePreference.system;
  bool _notificationPreviewEnabled = false;
  bool _hasPassword = false;
  bool _supabaseReady = false;
  String? _supabaseFailureReason;
  AppAuthStatus _authStatus = AppAuthStatus.initializing;
  String? _pendingEmail;
  String? _pendingPhone;
  String? _authErrorCode;
  bool _authBusy = false;
  String? _accountDeletionErrorCode;
  bool _accountDeletionBusy = false;
  String? _pendingBindingEmail;
  String? _pendingBindingPhone;
  String? _bindingErrorCode;
  bool _bindingBusy = false;
  String? _recoveryEmail;
  DateTime? _recoveryEmailVerifiedAt;
  String? _recoveryEmailPending;
  DateTime? _recoveryEmailOtpExpiresAt;
  String? _loadedPreferencesUserId;
  String? _displayName;
  String? _gender;
  DateTime? _birthday;
  bool _cycleSharingEnabled = false;
  String? _selfProfileId;
  String? _currentSpaceId;
  int _memberCount = 0;
  String? _partnerDisplayName;
  final HomeCoverRepository _homeCoverRepository;
  final HomeCoverCache _homeCoverCache;
  final LocalSettingsStore _localSettings;
  Uint8List? _homeCoverBytes;
  String? _homeCoverObjectPath;
  int _homeCoverVersion = 0;
  HomeCoverStatus _homeCoverStatus = HomeCoverStatus.empty;
  HomeCoverErrorKind? _homeCoverError;
  bool _homeCoverBusy = false;
  bool _homeCoverShowsCachedBytes = false;
  bool _homeCoverHasUnpublishedBytes = false;
  String? _homeCoverSpaceId;
  bool _petalAnimationEnabled = true;
  bool _profileCheckInProgress = false;
  bool _profileLoadedForCurrentSession = false;
  bool _profileSaveInProgress = false;
  String? _profileErrorCode;
  StreamSubscription<AuthState>? _authStateSubscription;
  Future<void> _sessionSyncQueue = Future<void>.value();
  Future<void> Function()? _debugSignOutAction;
  Future<String?> Function()? _debugDeleteAccountAction;
  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeSafetyTimer;
  Timer? _pendingUploadRetry;
  Timer? _realtimeRejoinTimer;
  bool _realtimeSocketHooked = false;
  int _realtimeRejoinAttempts = 0;

  /// Deadline for a single startup HTTP call. Nothing on the boot path had one,
  /// so a stalled request could pin the splash screen indefinitely.
  static const Duration startupTimeout = Duration(seconds: 8);
  bool _bootstrapInFlight = false;
  Timer? _realtimeReloadDebounce;
  String? _realtimeSubscribedSpaceId;
  int _realtimeSafetyAttempts = 0;
  final LocalSnapshotCache _snapshotCache = SharedPreferencesSnapshotCache();
  int _notificationUnreadCount = 0;
  int _notificationRevision = 0;

  AppLanguage get language => _language;
  AppThemePreference get themePreference => _themePreference;
  bool get notificationPreviewEnabled => _notificationPreviewEnabled;
  int get notificationUnreadCount => _notificationUnreadCount;
  int get notificationRevision => _notificationRevision;
  bool get hasPassword => _hasPassword;
  bool get supabaseReady => _supabaseReady;
  String? get supabaseFailureReason => _supabaseFailureReason;
  AppAuthStatus get authStatus => _authStatus;
  String? get pendingEmail => _pendingEmail;
  String? get pendingPhone => _pendingPhone;
  String? get authErrorCode => _authErrorCode;
  bool get authBusy => _authBusy;
  bool get accountDeletionBusy => _accountDeletionBusy;
  String? get accountDeletionErrorCode => _accountDeletionErrorCode;
  String? get pendingBindingEmail => _pendingBindingEmail;
  String? get pendingBindingPhone => _pendingBindingPhone;
  String? get bindingErrorCode => _bindingErrorCode;
  bool get bindingBusy => _bindingBusy;
  String? get recoveryEmail => _recoveryEmail;
  DateTime? get recoveryEmailVerifiedAt => _recoveryEmailVerifiedAt;
  String? get recoveryEmailPending => _recoveryEmailPending;
  DateTime? get recoveryEmailOtpExpiresAt => _recoveryEmailOtpExpiresAt;
  bool get hasVerifiedRecoveryEmail =>
      _recoveryEmail != null && _recoveryEmailVerifiedAt != null;
  bool get isAuthenticated => _authStatus == AppAuthStatus.authenticated;
  bool get signOutInProgress => _authBusy && isAuthenticated;
  String? get displayName => _displayName;
  String? get gender => _gender;
  DateTime? get birthday => _birthday;
  bool get cycleSharingEnabled => _cycleSharingEnabled;
  bool get canUseCycleRecords => gender == genderFemale && hasActiveCoupleSpace;
  String? get email {
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  String? get phone {
    try {
      return Supabase.instance.client.auth.currentUser?.phone;
    } catch (_) {
      return null;
    }
  }

  String? get selfProfileId => _selfProfileId;
  String? get currentSpaceId => _currentSpaceId;
  int get memberCount => _memberCount;
  String? get partnerDisplayName => _partnerDisplayName;

  Uint8List? get localCoverBytes => _homeCoverBytes;
  Uint8List? get homeCoverBytes => _homeCoverBytes;
  String? get homeCoverObjectPath => _homeCoverObjectPath;
  int get homeCoverVersion => _homeCoverVersion;
  HomeCoverStatus get homeCoverStatus => _homeCoverStatus;
  HomeCoverErrorKind? get homeCoverError => _homeCoverError;
  bool get homeCoverBusy => _homeCoverBusy;
  bool get homeCoverIsShared => _homeCoverStatus == HomeCoverStatus.synced;
  bool get homeCoverIsLocalPreview =>
      _homeCoverStatus == HomeCoverStatus.localPreview;
  bool get homeCoverShowsCachedBytes => _homeCoverShowsCachedBytes;
  bool get petalAnimationEnabled => _petalAnimationEnabled;

  bool get homeCoverCanRetry =>
      _homeCoverStatus == HomeCoverStatus.failed && !_homeCoverBusy;

  void setLocalCover(Uint8List? bytes) {
    if (identical(_homeCoverBytes, bytes)) return;
    _homeCoverBytes = bytes;
    _homeCoverHasUnpublishedBytes = bytes != null;
    _homeCoverShowsCachedBytes = false;
    _homeCoverError = null;
    _homeCoverStatus = bytes == null
        ? (_homeCoverObjectPath == null
              ? HomeCoverStatus.empty
              : HomeCoverStatus.syncing)
        : HomeCoverStatus.localPreview;
    notifyListeners();
  }

  /// Republishes bytes that never reached the server, re-pulls the shared
  /// cover, or reconnects when a cold start never learned the couple space.
  Future<HomeCoverErrorKind?> retryHomeCover() async {
    final bytes = _homeCoverBytes;
    if (_homeCoverHasUnpublishedBytes && bytes != null) {
      return publishHomeCover(bytes);
    }
    if (_currentSpaceId == null) {
      await loadPreferences(force: true);
    }
    if (_currentSpaceId == null) {
      await _restoreCachedCover();
      return _homeCoverError ?? HomeCoverErrorKind.offline;
    }
    await refreshHomeCover(force: true);
    return _homeCoverStatus == HomeCoverStatus.synced
        ? null
        : (_homeCoverError ?? HomeCoverErrorKind.server);
  }

  /// Re-checks the couple space when the app returns to the foreground.
  ///
  /// An offline cold start only knows the cached context, so this is where a
  /// restored connection turns the offline badge back into a synced state.
  Future<void> resumeHomeCover() async {
    if (!_supabaseReady || !isAuthenticated) return;
    if (_currentSpaceId == null) {
      await loadPreferences(force: true);
      if (_currentSpaceId == null) {
        await _restoreCachedCover();
      }
      return;
    }
    await refreshHomeCover(force: true);
    await coverAlbum.resume();
  }

  /// Flushes queued cover uploads when the network returns while the app is
  /// still open.
  ///
  /// The app ships no connectivity plugin, and before this the queue only
  /// retried on app resume or a realtime event, so an offline add could sit
  /// pending indefinitely with the screen unlocked. A light tick that only
  /// acts while something is queued keeps that recovery automatic.
  void _startPendingUploadRetry() {
    _pendingUploadRetry?.cancel();
    _pendingUploadRetry = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!coverAlbum.hasPendingUploads) return;
      unawaited(coverAlbum.retryPendingUploads());
    });
  }

  /// Attaches the cover album to the loaded space and reconciles it.
  ///
  /// Restore first (cold start shows the cached snapshot), then flush the
  /// persistent upload queue and pull the authoritative list.
  Future<void> _syncCoverAlbum() async {
    final spaceId = _currentSpaceId;
    final ownerId = _selfProfileId;
    if (spaceId == null || ownerId == null || ownerId.isEmpty) {
      if (coverAlbum.attachedSpaceId != null) {
        coverAlbum.detach();
      }
      return;
    }
    final reattached =
        coverAlbum.attachedSpaceId != spaceId ||
        coverAlbum.attachedOwnerId != ownerId;
    coverAlbum.attach(coupleSpaceId: spaceId, ownerId: ownerId);
    if (reattached) {
      await coverAlbum.restoreColdStart();
    }
    await coverAlbum.handleRemoteChange();
  }

  Future<void> loadLocalSettings() async {
    final stored = await _localSettings.readBool(petalAnimationSettingKey);
    if (stored == null || stored == _petalAnimationEnabled) return;
    _petalAnimationEnabled = stored;
    notifyListeners();
  }

  void setPetalAnimationEnabled(bool enabled) {
    if (_petalAnimationEnabled == enabled) return;
    _petalAnimationEnabled = enabled;
    notifyListeners();
    unawaited(_localSettings.writeBool(petalAnimationSettingKey, enabled));
  }

  /// Pulls the couple's current shared cover and the bytes for it.
  ///
  /// Safe to call on cold start, on resume and on every realtime event: it is
  /// skipped when offline or when nothing changed, unless [force] is set.
  Future<void> refreshHomeCover({bool force = false}) async {
    if (!_supabaseReady || !isAuthenticated) return;
    final spaceId = _currentSpaceId;
    if (spaceId == null) return;
    if (_homeCoverBusy && !force) return;

    _homeCoverSpaceId = spaceId;
    _homeCoverBusy = true;
    _homeCoverError = null;
    if (_homeCoverStatus != HomeCoverStatus.localPreview) {
      _homeCoverStatus = HomeCoverStatus.syncing;
      notifyListeners();
    }

    try {
      final cover = await _homeCoverRepository.fetchCover(spaceId);
      if (_currentSpaceId != spaceId) return;

      if (cover == null) {
        _homeCoverObjectPath = null;
        _homeCoverVersion = 0;
        if (!_homeCoverHasUnpublishedBytes) {
          _homeCoverBytes = null;
          _homeCoverShowsCachedBytes = false;
          _homeCoverStatus = HomeCoverStatus.empty;
          await _homeCoverCache.purgeSpace(spaceId);
        }
        notifyListeners();
        return;
      }

      _homeCoverObjectPath = cover.objectPath;
      _homeCoverVersion = cover.version;

      // A photo the user just picked and has not published yet wins over the
      // server copy, so a background refresh cannot silently throw it away.
      if (_homeCoverHasUnpublishedBytes) {
        notifyListeners();
        return;
      }

      if (!force &&
          _homeCoverBytes != null &&
          _homeCoverStatus == HomeCoverStatus.synced) {
        notifyListeners();
        return;
      }

      final cached = await _homeCoverCache.read(
        coupleSpaceId: spaceId,
        version: cover.version,
      );
      if (_currentSpaceId != spaceId) return;
      if (cached != null) {
        _homeCoverBytes = cached;
        _homeCoverShowsCachedBytes = true;
        _homeCoverStatus = HomeCoverStatus.synced;
        notifyListeners();
        await _rememberHomeCoverContext(spaceId, cover.version);
        return;
      }

      final bytes = await _homeCoverRepository.downloadCover(cover.objectPath);
      if (_currentSpaceId != spaceId) return;
      _homeCoverBytes = bytes;
      _homeCoverShowsCachedBytes = false;
      _homeCoverStatus = HomeCoverStatus.synced;
      notifyListeners();
      await _homeCoverCache.write(
        coupleSpaceId: spaceId,
        version: cover.version,
        bytes: bytes,
      );
      await _rememberHomeCoverContext(spaceId, cover.version);
    } on HomeCoverException catch (error) {
      if (_currentSpaceId != spaceId) return;
      _homeCoverError = error.kind;
      await _recoverCachedCover(spaceId);
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
    } catch (error) {
      if (_currentSpaceId != spaceId) return;
      debugPrint('[Cover] refresh failed: $error');
      _homeCoverError = HomeCoverErrorKind.server;
      await _recoverCachedCover(spaceId);
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
    } finally {
      if (_homeCoverSpaceId == spaceId) {
        _homeCoverBusy = false;
        notifyListeners();
      }
    }
  }

  /// Publishes [bytes] as the couple's shared cover.
  ///
  /// Returns null on success, otherwise the reason the publish failed. A failed
  /// publish never reports itself as synced.
  Future<HomeCoverErrorKind?> publishHomeCover(Uint8List bytes) async {
    final rejection = validateHomeCoverUpload(bytes);
    switch (rejection) {
      case CoverUploadRejection.empty:
        return HomeCoverErrorKind.unsupportedType;
      case CoverUploadRejection.tooLarge:
        _homeCoverError = HomeCoverErrorKind.tooLarge;
        _homeCoverStatus = HomeCoverStatus.failed;
        notifyListeners();
        return HomeCoverErrorKind.tooLarge;
      case CoverUploadRejection.unsupportedType:
        _homeCoverError = HomeCoverErrorKind.unsupportedType;
        _homeCoverStatus = HomeCoverStatus.failed;
        notifyListeners();
        return HomeCoverErrorKind.unsupportedType;
      case null:
        break;
    }

    final spaceId = _currentSpaceId;
    final userId = _selfProfileId;
    if (!_supabaseReady || spaceId == null || userId == null) {
      _homeCoverError = HomeCoverErrorKind.missingSpace;
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
      return HomeCoverErrorKind.missingSpace;
    }

    _homeCoverSpaceId = spaceId;
    _homeCoverBusy = true;
    _homeCoverError = null;
    _homeCoverBytes = bytes;
    // Kept until the server confirms, so an interrupted upload is retryable and
    // a background refresh cannot replace the photo the user just picked.
    _homeCoverHasUnpublishedBytes = true;
    _homeCoverShowsCachedBytes = false;
    _homeCoverStatus = HomeCoverStatus.uploading;
    notifyListeners();

    try {
      _homeCoverStatus = HomeCoverStatus.syncing;
      notifyListeners();
      final result = await _homeCoverRepository.publishCover(
        coupleSpaceId: spaceId,
        uploaderId: userId,
        bytes: bytes,
        type: sniffCoverImageType(bytes)!,
      );
      if (_currentSpaceId != spaceId) return HomeCoverErrorKind.missingSpace;
      final cover = result.cover;
      _homeCoverObjectPath = cover.objectPath;
      _homeCoverVersion = cover.version;
      if (!result.keptUpload) {
        // The partner replaced the cover while this upload was in flight; the
        // server row is authoritative, so show theirs rather than our bytes.
        _homeCoverHasUnpublishedBytes = false;
        await refreshHomeCover(force: true);
        return _homeCoverStatus == HomeCoverStatus.synced
            ? null
            : (_homeCoverError ?? HomeCoverErrorKind.server);
      }
      _homeCoverBytes = bytes;
      _homeCoverHasUnpublishedBytes = false;
      _homeCoverStatus = HomeCoverStatus.synced;
      notifyListeners();
      await _homeCoverCache.write(
        coupleSpaceId: spaceId,
        version: cover.version,
        bytes: bytes,
      );
      await _rememberHomeCoverContext(spaceId, cover.version);
      return null;
    } on HomeCoverException catch (error) {
      if (_currentSpaceId != spaceId) return error.kind;
      _homeCoverError = error.kind;
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
      return error.kind;
    } catch (error) {
      debugPrint('[Cover] publish failed: $error');
      if (_currentSpaceId != spaceId) return HomeCoverErrorKind.server;
      _homeCoverError = HomeCoverErrorKind.server;
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
      return HomeCoverErrorKind.server;
    } finally {
      if (_homeCoverSpaceId == spaceId) {
        _homeCoverBusy = false;
        notifyListeners();
      }
    }
  }

  /// Removes the couple's shared cover for both devices.
  Future<HomeCoverErrorKind?> clearHomeCover() async {
    final spaceId = _currentSpaceId;
    if (!_supabaseReady || spaceId == null) {
      _homeCoverBytes = null;
      _homeCoverObjectPath = null;
      _homeCoverVersion = 0;
      _homeCoverStatus = HomeCoverStatus.empty;
      notifyListeners();
      return null;
    }

    final previousPath = _homeCoverObjectPath;
    _homeCoverBusy = true;
    _homeCoverError = null;
    notifyListeners();
    try {
      await _homeCoverRepository.clearCover(spaceId);
      if (_currentSpaceId != spaceId) return null;
      _homeCoverBytes = null;
      _homeCoverHasUnpublishedBytes = false;
      _homeCoverObjectPath = null;
      _homeCoverVersion = 0;
      _homeCoverStatus = HomeCoverStatus.empty;
      _homeCoverShowsCachedBytes = false;
      notifyListeners();
      await _homeCoverCache.purgeSpace(spaceId);
      if (previousPath != null) {
        unawaited(_homeCoverRepository.deleteObjectQuietly(previousPath));
      }
      return null;
    } on HomeCoverException catch (error) {
      if (_currentSpaceId != spaceId) return error.kind;
      _homeCoverError = error.kind;
      _homeCoverStatus = HomeCoverStatus.failed;
      notifyListeners();
      return error.kind;
    } finally {
      if (_homeCoverSpaceId == spaceId) {
        _homeCoverBusy = false;
        notifyListeners();
      }
    }
  }

  /// Keeps a usable photo on screen when a cold start cannot reach the server:
  /// the newest cached version is shown, but the status stays [failed] so the
  /// UI never claims it is in sync.
  Future<void> _recoverCachedCover(String spaceId) async {
    if (_homeCoverBytes != null) {
      _homeCoverShowsCachedBytes = true;
      return;
    }
    final cached = await _homeCoverCache.readLatest(spaceId);
    if (_currentSpaceId != spaceId) return;
    if (cached == null) return;
    _homeCoverBytes = cached;
    _homeCoverShowsCachedBytes = true;
  }

  /// Restores the last confirmed cover when a cold start cannot learn which
  /// couple space this account belongs to.
  ///
  /// The photo is shown as [HomeCoverStatus.failed] with an offline reason, so
  /// refresh/retry still owns the transition back to "已同步".
  Future<void> _restoreCachedCover({String? ownerProfileId}) async {
    if (_homeCoverBytes != null) return;
    if (!_supabaseReady || !isAuthenticated || _currentSpaceId != null) return;
    final ownerId = ownerProfileId ?? _selfProfileId ?? _sessionUserId();
    if (ownerId == null || ownerId.isEmpty) return;
    final context = await _homeCoverCache.readContext(ownerProfileId: ownerId);
    if (context == null) return;
    final bytes =
        await _homeCoverCache.read(
          coupleSpaceId: context.coupleSpaceId,
          version: context.version,
        ) ??
        await _homeCoverCache.readLatest(context.coupleSpaceId);
    if (bytes == null) return;
    if (!isAuthenticated ||
        _currentSpaceId != null ||
        _homeCoverBytes != null) {
      return;
    }
    _selfProfileId = ownerId;
    _homeCoverSpaceId = context.coupleSpaceId;
    _homeCoverVersion = context.version;
    _homeCoverBytes = bytes;
    _homeCoverShowsCachedBytes = true;
    _homeCoverStatus = HomeCoverStatus.failed;
    _homeCoverError = HomeCoverErrorKind.offline;
    // The cover album keeps its own per-space cache. Restoring it here keeps
    // the rotating cover usable on an offline cold start, where the member
    // list (and therefore currentSpaceId) never loads.
    coverAlbum.attach(coupleSpaceId: context.coupleSpaceId, ownerId: ownerId);
    await coverAlbum.restoreColdStart();
    notifyListeners();
  }

  Future<void> _rememberHomeCoverContext(String spaceId, int version) async {
    final ownerId = _selfProfileId;
    if (ownerId == null || ownerId.isEmpty || version < 1) return;
    await _homeCoverCache.writeContext(
      HomeCoverContext(
        coupleSpaceId: spaceId,
        ownerProfileId: ownerId,
        version: version,
      ),
    );
  }

  String? _sessionUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  void _resetHomeCoverState({bool purgeCache = false}) {
    final spaceId = _homeCoverSpaceId;
    _homeCoverBytes = null;
    _homeCoverObjectPath = null;
    _homeCoverVersion = 0;
    _homeCoverStatus = HomeCoverStatus.empty;
    _homeCoverError = null;
    _homeCoverBusy = false;
    _homeCoverShowsCachedBytes = false;
    _homeCoverHasUnpublishedBytes = false;
    _homeCoverSpaceId = null;
    if (purgeCache && spaceId != null) {
      unawaited(_homeCoverCache.purgeSpace(spaceId));
    }
  }

  /// Keeps the private-media caches scoped to (account, couple space).
  ///
  /// Note photos and signed URLs must never survive a space switch or an
  /// account switch: a revoked member could otherwise keep painting photos
  /// whose access was taken away.
  void _syncMediaCacheScope() {
    final userId = _selfProfileId;
    final spaceId = _currentSpaceId;
    final scope = userId == null
        ? ''
        : spaceId == null
        ? 'u:$userId'
        : 'u:$userId/s:$spaceId';
    SignedUrlCache.shared.setScope(scope);
    unawaited(MediaCache.shared.setScope(scope));
  }

  bool get hasActiveCoupleSpace => _memberCount >= 2 && _currentSpaceId != null;
  bool get profileCheckInProgress => _profileCheckInProgress;
  bool get profileSaveInProgress => _profileSaveInProgress;
  String? get profileErrorCode => _profileErrorCode;
  bool get appReady =>
      _supabaseReady &&
      isAuthenticated &&
      _currentSpaceId != null &&
      !_profileCheckInProgress;
  bool get requiresProfileSetup =>
      isAuthenticated &&
      !_profileCheckInProgress &&
      _profileLoadedForCurrentSession &&
      (!_hasCompletedDisplayName(_displayName) ||
          !_hasCompletedGender(_gender));
  bool get requiresRegistrationCompletion =>
      isAuthenticated &&
      !_profileCheckInProgress &&
      _profileLoadedForCurrentSession &&
      !_hasPassword &&
      (!_hasCompletedDisplayName(_displayName) ||
          !_hasCompletedGender(_gender));

  Locale get locale => _language.locale;

  ThemeMode get themeMode => switch (_themePreference) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  @visibleForTesting
  static String? normalizeMainlandChinaPhoneForAuth(String phone) {
    final normalized = phone.trim();
    if (!RegExp(r'^1\d{10}$').hasMatch(normalized)) {
      return null;
    }
    return '+86$normalized';
  }

  static bool isValidPassword(String password) {
    return _passwordPattern.hasMatch(password.trim());
  }

  Future<void> bootstrap() async {
    // main() and the email sign-in flow both call bootstrap(); a second entry
    // used to re-run Supabase.initialize and demote a healthy session to
    // unauthenticated.
    if (_bootstrapInFlight) {
      debugPrint('[Startup] bootstrap() already in flight; ignoring duplicate');
      return;
    }
    _bootstrapInFlight = true;
    try {
      await _bootstrapInner();
    } finally {
      _bootstrapInFlight = false;
    }
  }

  Future<void> _bootstrapInner() async {
    _authBusy = false;
    _accountDeletionBusy = false;
    _accountDeletionErrorCode = null;
    _authErrorCode = null;
    _pendingEmail = null;
    _pendingPhone = null;
    _bindingBusy = false;
    _bindingErrorCode = null;
    _pendingBindingEmail = null;
    _pendingBindingPhone = null;
    _authStatus = AppAuthStatus.initializing;
    _supabaseReady = false;
    _supabaseFailureReason = null;
    notifyListeners();

    unawaited(loadLocalSettings());

    await _authStateSubscription?.cancel();
    _authStateSubscription = null;
    _sessionSyncQueue = Future<void>.value();

    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.anonKey,
      ).timeout(startupTimeout);
      _supabaseReady = true;
      debugPrint('[Supabase] Initialized with url=${SupabaseConfig.url}');
      _startPendingUploadRetry();
      _hookRealtimeReconnect();
    } catch (error) {
      _supabaseReady = false;
      _supabaseFailureReason = error is TimeoutException
          ? 'initialize_timeout'
          : 'initialize_failed';
      _authStatus = AppAuthStatus.unauthenticated;
      _authErrorCode = _supabaseFailureReason;
      debugPrint('[Supabase] Initialize failed: $error');
      notifyListeners();
      return;
    }

    _authStateSubscription = Supabase.instance.client.auth.onAuthStateChange
        .listen((data) {
          unawaited(_syncSession(data.session));
        });

    await _syncSession(Supabase.instance.client.auth.currentSession);
    debugPrint(
      '[Supabase] Bootstrap ready=$_supabaseReady auth=${_authStatus.name} reason=${_supabaseFailureReason ?? 'none'}',
    );
  }

  void setSupabaseBootstrapState({required bool ready, String? failureReason}) {
    if (_supabaseReady == ready && _supabaseFailureReason == failureReason) {
      return;
    }
    _supabaseReady = ready;
    _supabaseFailureReason = failureReason;
    notifyListeners();
  }

  void setLanguage(AppLanguage language) {
    if (_language == language) {
      return;
    }
    _language = language;
    notifyListeners();
    _persistProfile({'preferred_locale': language.languageCode});
  }

  void setThemePreference(AppThemePreference preference) {
    if (_themePreference == preference) {
      return;
    }
    _themePreference = preference;
    notifyListeners();
    _persistProfile({'theme_preference': preference.name});
  }

  void setNotificationPreviewEnabled(bool enabled) {
    if (_notificationPreviewEnabled == enabled) {
      return;
    }
    _notificationPreviewEnabled = enabled;
    notifyListeners();
    _persistProfile({'notification_preview_enabled': enabled});
  }

  Future<bool> sendEmailOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (!_looksLikeEmail(normalizedEmail)) {
      _setAuthError('invalid_email');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: normalizedEmail,
        shouldCreateUser: false,
      );
      _pendingEmail = normalizedEmail;
      _pendingPhone = null;
      _authStatus = AppAuthStatus.otpSent;
      _authErrorCode = null;
      return true;
    } catch (error) {
      debugPrint('[Auth] Send email OTP failed: $error');
      _authErrorCode = _isUserNotRegisteredError(error)
          ? 'user_not_registered'
          : 'otp_send_failed';
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> signUpWithEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (!_looksLikeEmail(normalizedEmail)) {
      _setAuthError('invalid_email');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: normalizedEmail,
        shouldCreateUser: true,
      );
      _pendingEmail = normalizedEmail;
      _pendingPhone = null;
      _authStatus = AppAuthStatus.otpSent;
      _authErrorCode = null;
      return true;
    } catch (error) {
      debugPrint('[Auth] Sign up with email failed: $error');
      _authErrorCode = _isUserAlreadyRegisteredError(error)
          ? 'user_already_registered'
          : 'signup_send_failed';
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> signInWithEmailPassword(String email, String password) {
    return _signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
  }

  Future<bool> signInWithPhonePassword(String phone, String password) {
    return _signInWithPassword(
      phone: normalizeMainlandChinaPhoneForAuth(phone),
      password: password,
    );
  }

  Future<bool> _signInWithPassword({
    String? email,
    String? phone,
    required String password,
  }) async {
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (email != null && !_looksLikeEmail(email)) {
      _setAuthError('invalid_email');
      return false;
    }
    if (email == null && (phone == null || phone.isEmpty)) {
      _setAuthError('invalid_phone');
      return false;
    }
    if (password.trim().isEmpty) {
      _setAuthError('invalid_credentials');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        phone: phone,
        password: password,
      );
      await _syncSession(
        response.session ?? Supabase.instance.client.auth.currentSession,
      );
      return isAuthenticated;
    } catch (error) {
      debugPrint('[Auth] Password sign in failed: $error');
      if (email != null && _isUserNotRegisteredError(error)) {
        _authErrorCode = 'user_not_registered';
      } else if (phone != null && _isUserNotRegisteredError(error)) {
        _authErrorCode = 'phone_user_not_registered';
      } else {
        _authErrorCode = 'invalid_credentials';
      }
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> sendPhoneOtpForSignIn(String phone) async {
    return _sendPhoneOtp(phone: phone, shouldCreateUser: false);
  }

  Future<bool> sendPhoneOtpForSignUp(String phone) async {
    return _sendPhoneOtp(phone: phone, shouldCreateUser: true);
  }

  Future<bool> _sendPhoneOtp({
    required String phone,
    required bool shouldCreateUser,
  }) async {
    final normalizedPhone = normalizeMainlandChinaPhoneForAuth(phone);
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (normalizedPhone == null) {
      _setAuthError('invalid_phone');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: normalizedPhone,
        shouldCreateUser: shouldCreateUser,
      );
      _pendingEmail = null;
      _pendingPhone = normalizedPhone;
      _authStatus = AppAuthStatus.phoneOtpSent;
      _authErrorCode = null;
      return true;
    } catch (error) {
      debugPrint('[Auth] Send phone OTP failed: $error');
      if (!shouldCreateUser && _isUserNotRegisteredError(error)) {
        _authErrorCode = 'phone_user_not_registered';
      } else if (shouldCreateUser && _isUserAlreadyRegisteredError(error)) {
        _authErrorCode = 'phone_user_already_registered';
      } else {
        _authErrorCode = shouldCreateUser
            ? 'phone_signup_send_failed'
            : 'phone_otp_send_failed';
      }
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> verifyEmailOtp(String token) async {
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (_pendingEmail == null) {
      _setAuthError('missing_pending_email');
      return false;
    }

    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      _setAuthError('invalid_token_length');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: _pendingEmail,
        token: normalizedToken,
        type: OtpType.email,
      );
      await _syncSession(
        response.session ?? Supabase.instance.client.auth.currentSession,
      );
      return isAuthenticated;
    } catch (error) {
      debugPrint('[Auth] Verify email OTP failed: $error');
      _authErrorCode = 'otp_verify_failed';
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> verifyPhoneOtp(String token) async {
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (_pendingPhone == null) {
      _setAuthError('missing_pending_phone');
      return false;
    }

    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      _setAuthError('invalid_token_length');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        phone: _pendingPhone,
        token: normalizedToken,
        type: OtpType.sms,
      );
      await _syncSession(
        response.session ?? Supabase.instance.client.auth.currentSession,
      );
      return isAuthenticated;
    } catch (error) {
      debugPrint('[Auth] Verify phone OTP failed: $error');
      _authErrorCode = 'otp_verify_failed';
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> completeVerifiedRegistration({
    required String password,
    required String displayName,
    required String gender,
  }) async {
    final normalizedDisplayName = displayName.trim();
    final normalizedGender = gender.trim();
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setAuthError('missing_verified_account');
      return false;
    }
    if (!isValidPassword(password)) {
      _setAuthError('invalid_password');
      return false;
    }
    if (!_isValidDisplayName(normalizedDisplayName)) {
      _setAuthError('invalid_display_name');
      return false;
    }
    if (!_isValidGender(normalizedGender)) {
      _setAuthError('invalid_gender');
      return false;
    }

    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      _setAuthError('missing_user');
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      await Supabase.instance.client
          .from('profiles')
          .update({
            'display_name': normalizedDisplayName,
            'gender': normalizedGender,
            'has_password': true,
          })
          .eq('id', userId);
      _displayName = normalizedDisplayName;
      _gender = normalizedGender;
      _hasPassword = true;
      _authErrorCode = null;
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Auth] Complete registration failed: $error');
      if (_isAuthSessionInvalid(error)) {
        _authErrorCode = 'session_expired';
        notifyListeners();
        await _handleExpiredSession();
      } else {
        _authErrorCode = 'password_setup_failed';
        notifyListeners();
      }
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<String?> updatePassword({required String password}) async {
    if (!_supabaseReady) {
      return 'initialize_failed';
    }
    if (!isAuthenticated) {
      return 'not_authenticated';
    }
    if (!isValidPassword(password)) {
      return 'invalid_password';
    }

    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      return 'missing_user';
    }

    _setAuthBusy(true);
    notifyListeners();

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      _hasPassword = true;
      notifyListeners();
      try {
        await Supabase.instance.client
            .from('profiles')
            .update({'has_password': true})
            .eq('id', userId);
      } catch (error) {
        debugPrint(
          '[Auth] Persist has_password failed after password update: $error',
        );
      }
      return null;
    } catch (error) {
      debugPrint('[Auth] Update password failed: $error');
      if (_isAuthSessionInvalid(error)) {
        await _handleExpiredSession();
        return 'session_expired';
      }
      return 'password_update_failed';
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> requestPhoneBindingOtp(String phone) async {
    final normalizedPhone = normalizeMainlandChinaPhoneForAuth(phone);
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (normalizedPhone == null) {
      _setBindingError('invalid_phone');
      return false;
    }
    if (_isSamePhoneCredential(normalizedPhone, this.phone)) {
      _setBindingError('same_credential');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(phone: normalizedPhone),
      );
      _pendingBindingPhone = normalizedPhone;
      _pendingBindingEmail = null;
      _bindingErrorCode = null;
      return true;
    } catch (error) {
      debugPrint('[Auth] Request phone binding failed: $error');
      _bindingErrorCode = _isCredentialConflictError(error)
          ? 'binding_target_in_use'
          : 'binding_phone_send_failed';
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> verifyPhoneBindingOtp(String token) async {
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (_pendingBindingPhone == null) {
      _setBindingError('missing_pending_phone');
      return false;
    }
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      _setBindingError('invalid_token_length');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        phone: _pendingBindingPhone,
        token: normalizedToken,
        type: OtpType.phoneChange,
      );
      _pendingBindingPhone = null;
      await _syncSession(
        response.session ?? Supabase.instance.client.auth.currentSession,
      );
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Auth] Verify phone binding failed: $error');
      _bindingErrorCode = _isCredentialConflictError(error)
          ? 'binding_target_in_use'
          : 'binding_verify_failed';
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> requestEmailBindingOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (!_looksLikeEmail(normalizedEmail)) {
      _setBindingError('invalid_email');
      return false;
    }
    if (_isSameEmailCredential(normalizedEmail, this.email)) {
      _setBindingError('same_credential');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(email: normalizedEmail),
      );
      _pendingBindingEmail = normalizedEmail;
      _pendingBindingPhone = null;
      _bindingErrorCode = null;
      return true;
    } catch (error) {
      debugPrint('[Auth] Request email binding failed: $error');
      _bindingErrorCode = _isCredentialConflictError(error)
          ? 'binding_target_in_use'
          : 'binding_email_send_failed';
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> verifyEmailBindingOtp(String token) async {
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (_pendingBindingEmail == null) {
      _setBindingError('missing_pending_email');
      return false;
    }
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      _setBindingError('invalid_token_length');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: _pendingBindingEmail,
        token: normalizedToken,
        type: OtpType.emailChange,
      );
      _pendingBindingEmail = null;
      await _syncSession(
        response.session ?? Supabase.instance.client.auth.currentSession,
      );
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Auth] Verify email binding failed: $error');
      _bindingErrorCode = _isCredentialConflictError(error)
          ? 'binding_target_in_use'
          : 'binding_verify_failed';
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> requestRecoveryEmailChange(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (!_looksLikeEmail(normalizedEmail)) {
      _setBindingError('invalid_email');
      return false;
    }
    if (_isSameEmailCredential(normalizedEmail, this.email) ||
        _isSameEmailCredential(normalizedEmail, _recoveryEmail)) {
      _setBindingError('same_recovery_email');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'send-recovery-email-otp',
        body: {'email': normalizedEmail},
      );
      final row = _firstRpcRow(response.data);
      _recoveryEmailPending =
          (row?['recovery_email_pending'] as String?) ?? normalizedEmail;
      _recoveryEmailOtpExpiresAt = _parseDateTime(row?['expires_at']);
      _bindingErrorCode = null;
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Auth] Request recovery email failed: $error');
      _bindingErrorCode = _recoveryEmailErrorCode(
        error,
        fallback: 'recovery_email_send_failed',
      );
      notifyListeners();
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> verifyRecoveryEmailChange(String token) async {
    if (!_supabaseReady) {
      _setBindingError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setBindingError('not_authenticated');
      return false;
    }
    if (_recoveryEmailPending == null) {
      _setBindingError('missing_pending_recovery_email');
      return false;
    }
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      _setBindingError('invalid_token_length');
      return false;
    }

    _setBindingBusy(true);
    _bindingErrorCode = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client.rpc(
        'verify_recovery_email_change',
        params: {'p_token': normalizedToken},
      );
      final row = _firstRpcRow(response);
      _recoveryEmail =
          (row?['recovery_email'] as String?) ?? _recoveryEmailPending;
      _recoveryEmailVerifiedAt =
          _parseDateTime(row?['recovery_email_verified_at']) ?? DateTime.now();
      _recoveryEmailPending = null;
      _recoveryEmailOtpExpiresAt = null;
      _bindingErrorCode = null;
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Auth] Verify recovery email failed: $error');
      _bindingErrorCode = _recoveryEmailErrorCode(
        error,
        fallback: 'recovery_email_verify_failed',
      );
      notifyListeners();
      return false;
    } finally {
      _setBindingBusy(false);
    }
  }

  Future<bool> signOut() async {
    if (!_supabaseReady) {
      _setAuthError('initialize_failed');
      return false;
    }
    if (_authBusy) {
      return false;
    }

    _setAuthBusy(true);
    _authErrorCode = null;
    notifyListeners();

    try {
      final signOutAction =
          _debugSignOutAction ??
          (() => Supabase.instance.client.auth.signOut());
      await signOutAction();
      await _syncSession(null);
      return true;
    } catch (error) {
      debugPrint('[Auth] Sign out failed: $error');
      _authErrorCode = 'sign_out_failed';
      notifyListeners();
      return false;
    } finally {
      _setAuthBusy(false);
    }
  }

  Future<bool> deleteAccount() async {
    if (!_supabaseReady) {
      _setAccountDeletionError('initialize_failed');
      return false;
    }
    if (!isAuthenticated) {
      _setAccountDeletionError('not_authenticated');
      return false;
    }
    if (_accountDeletionBusy) {
      return false;
    }

    _setAccountDeletionBusy(true);
    _accountDeletionErrorCode = null;
    notifyListeners();

    try {
      final errorCode = _debugDeleteAccountAction != null
          ? await _debugDeleteAccountAction!()
          : await _invokeDeleteAccountFunction();

      if (errorCode != null) {
        _accountDeletionErrorCode = errorCode;
        notifyListeners();
        return false;
      }

      try {
        await Supabase.instance.client.auth.signOut();
      } catch (error) {
        debugPrint('[Auth] Sign out after account deletion failed: $error');
      }
      // Account deletion is the one place where the account's local leftovers
      // genuinely have nowhere to go: the server row is gone, so replaying
      // would be a permanent failure. This is distinct from a plain sign-out,
      // which keeps the queue. The userId is captured before the state clears.
      final deletedUserId = _selfProfileId;
      if (deletedUserId != null) {
        unawaited(WriteOutbox.shared.discardAllForUser(deletedUserId));
      }
      await _syncSession(null);
      return true;
    } catch (error) {
      debugPrint('[Auth] Delete account failed: $error');
      _accountDeletionErrorCode = 'delete_account_failed';
      notifyListeners();
      return false;
    } finally {
      _setAccountDeletionBusy(false);
    }
  }

  void returnToEmailEntry() {
    _pendingEmail = null;
    _pendingPhone = null;
    _authErrorCode = null;
    if (_authStatus != AppAuthStatus.unauthenticated) {
      _authStatus = AppAuthStatus.unauthenticated;
      notifyListeners();
    } else {
      notifyListeners();
    }
  }

  void clearAccountDeletionError() {
    if (_accountDeletionErrorCode == null) return;
    _accountDeletionErrorCode = null;
    notifyListeners();
  }

  void returnToPhoneEntry() {
    _pendingEmail = null;
    _pendingPhone = null;
    _authErrorCode = null;
    if (_authStatus != AppAuthStatus.unauthenticated) {
      _authStatus = AppAuthStatus.unauthenticated;
      notifyListeners();
    } else {
      notifyListeners();
    }
  }

  void clearPendingAuthState() {
    _pendingEmail = null;
    _pendingPhone = null;
    _authErrorCode = null;
    if (_authStatus == AppAuthStatus.otpSent ||
        _authStatus == AppAuthStatus.phoneOtpSent) {
      _authStatus = AppAuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  void clearAuthError() {
    if (_authErrorCode == null) {
      return;
    }
    _authErrorCode = null;
    notifyListeners();
  }

  void clearBindingError() {
    if (_bindingErrorCode == null) {
      return;
    }
    _bindingErrorCode = null;
    notifyListeners();
  }

  void clearPendingBindingState() {
    _pendingBindingEmail = null;
    _pendingBindingPhone = null;
    _bindingErrorCode = null;
    notifyListeners();
  }

  void clearRecoveryEmailPendingForChange() {
    _recoveryEmailPending = null;
    _recoveryEmailOtpExpiresAt = null;
    _bindingErrorCode = null;
    notifyListeners();
  }

  Future<void> loadPreferences({bool force = false}) async {
    if (!_supabaseReady) {
      debugPrint(
        '[Supabase] Skipping loadPreferences because bootstrap is not ready (${_supabaseFailureReason ?? 'unknown'})',
      );
      return;
    }
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) {
        return;
      }
      if (!force && _loadedPreferencesUserId == userId) {
        return;
      }
      final client = Supabase.instance.client;
      Map<String, dynamic>? profile;
      for (var attempt = 0; attempt < 3; attempt++) {
        final response = await client
            .rpc('get_my_profile')
            .timeout(startupTimeout);
        final rows = switch (response) {
          final List<dynamic> r when r.isNotEmpty =>
            r.first as Map<String, dynamic>,
          final Map<String, dynamic> row => row,
          _ => null,
        };
        if (rows != null) {
          profile = rows;
          break;
        }
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      if (profile == null) {
        _profileLoadedForCurrentSession = false;
        throw StateError('session_not_found_profile');
      }

      String? currentSpaceId;
      var memberCount = 0;
      String? partnerDisplayName;
      currentSpaceId = await _loadOrCreateCurrentSpaceId(client, userId);
      if (currentSpaceId != null) {
        final memberships = await client
            .from('couple_memberships')
            .select('profile_id')
            .eq('couple_space_id', currentSpaceId)
            .eq('status', 'active')
            .timeout(startupTimeout);
        final activeMemberships = (memberships as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        memberCount = activeMemberships.length > 2
            ? 2
            : activeMemberships.length;
        String? partnerProfileId;
        for (final row in activeMemberships) {
          final profileId = row['profile_id'] as String?;
          if (profileId != null && profileId != userId) {
            partnerProfileId = profileId;
            break;
          }
        }
        if (partnerProfileId != null) {
          final partnerResponse = await client
              .rpc(
                'get_partner_public_profile',
                params: {'p_profile_id': partnerProfileId},
              )
              .timeout(startupTimeout);
          final partnerRow = switch (partnerResponse) {
            final List<dynamic> r when r.isNotEmpty =>
              r.first as Map<String, dynamic>,
            final Map<String, dynamic> row => row,
            _ => null,
          };
          partnerDisplayName = partnerRow?['display_name'] as String?;
        }
      }

      var changed = false;
      final previousSpaceId = _currentSpaceId;
      if (_selfProfileId != userId) {
        _selfProfileId = userId;
        _resetHomeCoverState(purgeCache: true);
        changed = true;
      }
      final displayName = profile['display_name'] as String?;
      if (_displayName != displayName) {
        _displayName = displayName;
        changed = true;
      }
      final gender = profile['gender'] as String?;
      if (_gender != gender) {
        _gender = gender;
        changed = true;
      }
      final birthday = _parseBirthday(profile['birthday']);
      if (_birthday != birthday) {
        _birthday = birthday;
        changed = true;
      }
      final cycleSharing = profile['cycle_sharing_enabled'] as bool?;
      if (cycleSharing != null && _cycleSharingEnabled != cycleSharing) {
        _cycleSharingEnabled = cycleSharing;
        changed = true;
      }
      if (_currentSpaceId != currentSpaceId) {
        debugPrint(
          '[Preferences] spaceId changed: '
          '${_currentSpaceId ?? "null"} → ${currentSpaceId ?? "null"}',
        );
        // A cover restored from the offline context belongs to this very space;
        // keep it on screen until the refresh below confirms the version.
        final recoveredForCurrentSpace =
            _homeCoverBytes != null &&
            _homeCoverShowsCachedBytes &&
            _homeCoverSpaceId == currentSpaceId;
        _currentSpaceId = currentSpaceId;
        _syncMediaCacheScope();
        if (!recoveredForCurrentSpace) {
          _resetHomeCoverState(purgeCache: true);
        }
        changed = true;
      }
      if (previousSpaceId != currentSpaceId || currentSpaceId == null) {
        // Unpairing releases everything; switching spaces must not leave the
        // previous couple's photo available to an offline cold start.
        await _homeCoverCache.retainSpace(currentSpaceId);
        if (previousSpaceId != null && previousSpaceId != currentSpaceId) {
          unawaited(coverAlbum.purgeSpaceData(previousSpaceId));
        }
      }
      if (_memberCount != memberCount) {
        debugPrint(
          '[Preferences] memberCount changed: '
          '$_memberCount → $memberCount',
        );
        _memberCount = memberCount;
        changed = true;
      }
      if (_partnerDisplayName != partnerDisplayName) {
        _partnerDisplayName = partnerDisplayName;
        changed = true;
      }
      final locale = profile['preferred_locale'] as String?;
      if (locale != null) {
        final lang = AppLanguage.fromCode(locale);
        if (_language != lang) {
          _language = lang;
          changed = true;
        }
      }
      final theme = profile['theme_preference'] as String?;
      if (theme != null) {
        final pref = switch (theme) {
          'light' => AppThemePreference.light,
          'dark' => AppThemePreference.dark,
          _ => AppThemePreference.system,
        };
        if (_themePreference != pref) {
          _themePreference = pref;
          changed = true;
        }
      }
      final notif = profile['notification_preview_enabled'] as bool?;
      if (notif != null && _notificationPreviewEnabled != notif) {
        _notificationPreviewEnabled = notif;
        changed = true;
      }
      final hasPassword = profile['has_password'] as bool? ?? false;
      if (_hasPassword != hasPassword) {
        _hasPassword = hasPassword;
        changed = true;
      }
      final recoveryEmail = profile['recovery_email'] as String?;
      if (_recoveryEmail != recoveryEmail) {
        _recoveryEmail = recoveryEmail;
        changed = true;
      }
      final recoveryEmailVerifiedAt = _parseDateTime(
        profile['recovery_email_verified_at'],
      );
      if (_recoveryEmailVerifiedAt != recoveryEmailVerifiedAt) {
        _recoveryEmailVerifiedAt = recoveryEmailVerifiedAt;
        changed = true;
      }
      final recoveryEmailPending = profile['recovery_email_pending'] as String?;
      if (_recoveryEmailPending != recoveryEmailPending) {
        _recoveryEmailPending = recoveryEmailPending;
        changed = true;
      }
      _loadedPreferencesUserId = userId;
      _profileLoadedForCurrentSession = true;
      // 订阅 Realtime（如果空间 ID 变化或首次加载）
      _subscribeToRealtime();
      unawaited(refreshNotificationUnreadCount());
      unawaited(syncNotificationPreferences());
      unawaited(refreshHomeCover());
      unawaited(_syncCoverAlbum());
      if (changed) notifyListeners();
    } catch (error) {
      if (_isAuthSessionInvalid(error)) {
        rethrow;
      }
      // Supabase not initialized or query failed; keep defaults.
    }
  }

  Future<void> refreshNotificationUnreadCount() async {
    if (!_supabaseReady || _currentSpaceId == null || _selfProfileId == null) {
      if (_notificationUnreadCount != 0) {
        _notificationUnreadCount = 0;
        _notificationRevision++;
        notifyListeners();
      }
      return;
    }
    try {
      final response = await Supabase.instance.client
          .from('notifications')
          .select('id')
          .eq('couple_space_id', _currentSpaceId!)
          .eq('recipient_profile_id', _selfProfileId!)
          .isFilter('read_at', null)
          .isFilter('deleted_at', null)
          .count(CountOption.exact);
      final count = response.count;
      if (count != _notificationUnreadCount) {
        _notificationUnreadCount = count;
        _notificationRevision++;
        notifyListeners();
      }
    } catch (error) {
      // The notification tables may not exist until the additive migration is
      // applied; keep the app usable and show an empty bell instead of crashing.
      debugPrint('[Notifications] unread count skipped: $error');
    }
  }

  Future<void> syncNotificationPreferences() async {
    final selfId = _selfProfileId;
    if (selfId == null || !_supabaseReady) return;
    try {
      await NotificationPreferencesSync().pull(profileId: selfId);
    } catch (error) {
      debugPrint('[Notifications] preference sync skipped: $error');
    }
  }

  Future<void> markNotificationRead(String notificationId) async {
    final spaceId = _currentSpaceId;
    final selfId = _selfProfileId;
    if (!_supabaseReady || spaceId == null || selfId == null) return;
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', notificationId)
          .eq('recipient_profile_id', selfId);
      await refreshNotificationUnreadCount();
    } catch (error) {
      debugPrint('[Notifications] mark read from intent failed: $error');
    }
  }

  Future<void> _showSystemNotification(AppNotification notification) async {
    final service = LocalNotificationService.instance;
    if (!service.initialized) return;
    // The server already suppresses self notifications; this is a second guard
    // so a malformed/replayed row can never alert the actor on their own phone.
    if (notification.actorProfileId == _selfProfileId) return;
    final strings = AppStrings.forAppLanguage(_language);
    final actorName =
        _partnerDisplayName ??
        (strings.isChinese ? strings.partnerFallbackName : 'Partner');
    await service.show(
      notification: notification,
      actorName: actorName,
      strings: strings,
    );
  }

  Future<bool> saveProfileSetup({
    required String displayName,
    required String gender,
    DateTime? birthday,
  }) async {
    final normalizedDisplayName = displayName.trim();
    final normalizedGender = gender.trim();
    final normalizedBirthday = birthday == null
        ? null
        : DateUtils.dateOnly(birthday);
    if (!_supabaseReady) {
      _setProfileError('initialize_failed');
      return false;
    }
    if (!_isValidDisplayName(normalizedDisplayName)) {
      _setProfileError('invalid_display_name');
      return false;
    }
    if (!_isValidGender(normalizedGender)) {
      _setProfileError('invalid_gender');
      return false;
    }

    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      _setProfileError('missing_user');
      return false;
    }

    _profileSaveInProgress = true;
    _profileErrorCode = null;
    notifyListeners();

    try {
      await Supabase.instance.client
          .from('profiles')
          .update({
            'display_name': normalizedDisplayName,
            'gender': normalizedGender,
            'birthday': _formatBirthdayForStorage(normalizedBirthday),
          })
          .eq('id', userId);
      _displayName = normalizedDisplayName;
      _gender = normalizedGender;
      _birthday = normalizedBirthday;
      _profileErrorCode = null;
      notifyListeners();
      return true;
    } catch (error) {
      debugPrint('[Profile] Save setup failed: $error');
      if (_isAuthSessionInvalid(error)) {
        _profileErrorCode = 'session_expired';
        notifyListeners();
        await _handleExpiredSession();
      } else {
        _profileErrorCode = 'save_failed';
        notifyListeners();
      }
      return false;
    } finally {
      _profileSaveInProgress = false;
      notifyListeners();
    }
  }

  Future<bool> saveDisplayName(String value) {
    return saveProfileSetup(
      displayName: value,
      gender: _gender ?? genderUnset,
      birthday: _birthday,
    );
  }

  /// The realtime client reopens its socket after a network drop but does not
  /// rejoin channels, so postgres_changes silently stops arriving. Hook the
  /// socket's open event and re-register the space channel.
  void _hookRealtimeReconnect() {
    if (_realtimeSocketHooked) return;
    _realtimeSocketHooked = true;
    Supabase.instance.client.realtime.onOpen(_handleRealtimeSocketOpen);
  }

  void _handleRealtimeSocketOpen() {
    final spaceId = _currentSpaceId;
    if (!_supabaseReady || spaceId == null || _realtimeChannel == null) return;
    _realtimeRejoinAttempts = 0;
    debugPrint('[Realtime] Socket reopened; rejoining space=$spaceId');
    _scheduleRealtimeRejoin(spaceId);
  }

  void _scheduleRealtimeRejoin(String spaceId) {
    if (_realtimeRejoinAttempts >= 5) return;
    if (_realtimeRejoinTimer?.isActive ?? false) return;
    _realtimeRejoinAttempts += 1;
    _realtimeRejoinTimer = Timer(const Duration(seconds: 3), () {
      if (!_supabaseReady || _currentSpaceId != spaceId) return;
      if (_realtimeChannel == null) return;
      _subscribeToRealtime();
    });
  }

  /// 订阅 Supabase Realtime，监听当前空间的数据变化。
  /// 当关系状态或空间内容发生变更时，
  /// 自动调用 loadPreferences 刷新数据并 notifyListeners。
  ///
  /// 包含一个安全重试机制：订阅建立后，如果空间仍处于 pending_partner
  /// 状态且成员数 < 2，延迟 3 秒后主动刷新一次。这可以捕获 Realtime
  /// 连接抖动或事件丢失的边缘情况（例如通道重连期间漏掉的事件）。
  void _subscribeToRealtime() {
    final spaceId = _currentSpaceId;
    if (spaceId == null || !_supabaseReady) return;
    // Re-subscribing the same space dropped and rebuilt the websocket on every
    // preferences reload; keep the live channel when nothing changed.
    if (_realtimeSubscribedSpaceId == spaceId && _realtimeChannel != null) {
      debugPrint('[Realtime] Already subscribed to space=$spaceId');
      return;
    }
    if (_memberCount >= 2) _realtimeSafetyAttempts = 0;
    _unsubscribeFromRealtime();

    debugPrint(
      '[Realtime] Subscribing to space=$spaceId '
      'memberCount=$_memberCount',
    );

    final client = Supabase.instance.client;

    _realtimeChannel = client
        .channel('public:space:$spaceId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_spaces',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: spaceId,
          ),
          callback: (payload) {
            debugPrint(
              '[Realtime] couple_spaces event=${payload.eventType} '
              'new=${payload.newRecord}',
            );
            _onRealtimeDataChanged();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_memberships',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (payload) {
            debugPrint(
              '[Realtime] couple_memberships event=${payload.eventType} '
              'new=${payload.newRecord}',
            );
            _onRealtimeDataChanged();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_space_exit_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (payload) {
            debugPrint(
              '[Realtime] couple_space_exit_requests '
              'event=${payload.eventType}',
            );
            _onRealtimeDataChanged();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'calendar_events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (_) => _onRealtimeDataChanged(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'plans',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (_) => _onRealtimeDataChanged(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notes',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (_) => _onRealtimeDataChanged(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'anniversaries',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (_) => _onRealtimeDataChanged(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_profile_id',
            value: _selfProfileId!,
          ),
          callback: (payload) {
            _notificationRevision++;
            unawaited(refreshNotificationUnreadCount());
            if (payload.eventType == PostgresChangeEvent.insert) {
              unawaited(
                _showSystemNotification(
                  AppNotification.fromJson(payload.newRecord),
                ),
              );
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'cycle_records',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (_) => _onRealtimeDataChanged(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_covers',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (payload) {
            debugPrint('[Realtime] couple_covers event=${payload.eventType}');
            unawaited(refreshHomeCover(force: true));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_cover_photos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_space_id',
            value: spaceId,
          ),
          callback: (payload) {
            debugPrint(
              '[Realtime] couple_cover_photos event=${payload.eventType}',
            );
            unawaited(coverAlbum.handleRemoteChange());
          },
        )
        .subscribe((status, error) {
          debugPrint(
            '[Realtime] Channel public:space:$spaceId '
            'status=$status error=$error',
          );
          if (status == RealtimeSubscribeStatus.subscribed) {
            _realtimeRejoinAttempts = 0;
            return;
          }
          final lost =
              status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut;
          if (lost && _currentSpaceId == spaceId && _realtimeChannel != null) {
            _scheduleRealtimeRejoin(spaceId);
          }
        });

    // 安全重试：订阅建立后，如果空间仍处于 pending_partner 且成员数 < 2，
    // 延迟后主动拉取一次最新状态。这覆盖了以下边缘场景：
    // - 通道重连期间漏掉的 postgres_changes 事件
    // - 订阅完全建立前对方已完成操作
    _realtimeSubscribedSpaceId = spaceId;
    _scheduleSafetyRetry(spaceId);
  }

  /// 在 Realtime 订阅建立后调度一次延迟刷新。
  /// 仅当空间仍处于待配对状态（成员数 < 2）时才执行。
  void _scheduleSafetyRetry(String spaceId) {
    _realtimeSafetyTimer?.cancel();
    // Without a cap this chain re-armed itself forever while a space stayed
    // pending, issuing a full preferences reload every three seconds.
    if (_realtimeSafetyAttempts >= 3) return;
    _realtimeSafetyAttempts += 1;
    _realtimeSafetyTimer = Timer(const Duration(seconds: 3), () {
      if (_currentSpaceId != spaceId) return; // 空间已变化
      if (_memberCount >= 2) return; // 已经是双人态，无需重试
      debugPrint(
        '[Realtime] Safety retry: space=$spaceId still pending '
        '(memberCount=$_memberCount), force-reloading preferences',
      );
      _loadedPreferencesUserId = null;
      loadPreferences(force: true);
    });
  }

  void _unsubscribeFromRealtime() {
    _realtimeSubscribedSpaceId = null;
    _realtimeSafetyTimer?.cancel();
    _realtimeSafetyTimer = null;
    _realtimeRejoinTimer?.cancel();
    _realtimeRejoinTimer = null;
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
  }

  void _onRealtimeDataChanged() {
    debugPrint(
      '[Realtime] Data changed, scheduling one coalesced preferences refresh '
      '(currentSpaceId=$_currentSpaceId memberCount=$_memberCount)',
    );
    // Every write in the space used to trigger its own full reload, so one note
    // plus its images could cost four serial round trips and a websocket
    // rebuild per event. One debounce collapses a burst into a single refresh.
    _realtimeReloadDebounce?.cancel();
    _realtimeReloadDebounce = Timer(const Duration(milliseconds: 700), () {
      if (!_supabaseReady) return;
      _loadedPreferencesUserId = null;
      unawaited(loadPreferences(force: true));
    });
  }

  /// 刷新当前用户的空间和成员状态。
  /// 在接受邀请成功后调用，确保 AppController 持有的
  /// currentSpaceId、memberCount、partnerDisplayName 等字段同步更新。
  Future<void> refreshAfterInviteAccepted() async {
    _loadedPreferencesUserId = null;
    await loadPreferences(force: true);
  }

  /// 供页面下拉刷新调用，强制重新加载所有数据。
  Future<void> refreshAllData() async {
    _loadedPreferencesUserId = null;
    await loadPreferences(force: true);
  }

  Future<bool> setCycleSharingEnabled(bool enabled) async {
    if (_cycleSharingEnabled == enabled) {
      return true;
    }
    if (!_supabaseReady) {
      return false;
    }
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      return false;
    }

    final previousValue = _cycleSharingEnabled;
    _cycleSharingEnabled = enabled;
    notifyListeners();

    try {
      await Supabase.instance.client
          .from('profiles')
          .update({'cycle_sharing_enabled': enabled})
          .eq('id', userId);
      await Supabase.instance.client
          .from('cycle_records')
          .update({'shared_with_partner': enabled})
          .eq('owner_profile_id', userId)
          .filter('deleted_at', 'is', null);
      return true;
    } catch (error) {
      debugPrint('[Profile] Save cycle sharing failed: $error');
      _cycleSharingEnabled = previousValue;
      notifyListeners();
      return false;
    }
  }

  void clearProfileError() {
    if (_profileErrorCode == null) {
      return;
    }
    _profileErrorCode = null;
    notifyListeners();
  }

  void _persistProfile(Map<String, dynamic> data) {
    if (!_supabaseReady) {
      debugPrint(
        '[Supabase] Skipping profile persistence because bootstrap is not ready (${_supabaseFailureReason ?? 'unknown'})',
      );
      return;
    }
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      Supabase.instance.client
          .from('profiles')
          .update(data)
          .eq('id', userId)
          .then((_) {}, onError: (_) {});
    } catch (_) {
      // Supabase not initialized; skip persistence.
    }
  }

  Future<void> _syncSession(
    Session? session, {
    bool forceBlockingProfileCheck = false,
  }) {
    _sessionSyncQueue = _sessionSyncQueue
        .catchError((Object _, StackTrace _) {})
        .then(
          (_) => _applySessionSnapshot(
            userId: session?.user.id,
            forceBlockingProfileCheck: forceBlockingProfileCheck,
            reloadProfile: loadPreferences,
          ),
        );
    return _sessionSyncQueue;
  }

  Future<void> _applySessionSnapshot({
    required String? userId,
    required Future<void> Function({bool force}) reloadProfile,
    bool forceBlockingProfileCheck = false,
  }) async {
    if (userId == null) {
      _clearAuthenticatedState();
      return;
    }

    // The session already proves which account this is; the profile row only
    // adds display data. Knowing the owner this early lets a cover confirmed
    // before the profile load still record its offline context.
    _selfProfileId ??= userId;

    final shouldBlockForProfileCheck =
        forceBlockingProfileCheck ||
        _authStatus != AppAuthStatus.authenticated ||
        _loadedPreferencesUserId != userId;

    var shouldNotify = false;
    if (_authStatus != AppAuthStatus.authenticated) {
      _authStatus = AppAuthStatus.authenticated;
      shouldNotify = true;
    }
    if (_pendingEmail != null) {
      _pendingEmail = null;
      shouldNotify = true;
    }
    if (_pendingPhone != null) {
      _pendingPhone = null;
      shouldNotify = true;
    }
    if (_authErrorCode != null) {
      _authErrorCode = null;
      shouldNotify = true;
    }
    if (_pendingBindingEmail != null) {
      _pendingBindingEmail = null;
      shouldNotify = true;
    }
    if (_pendingBindingPhone != null) {
      _pendingBindingPhone = null;
      shouldNotify = true;
    }
    if (_bindingErrorCode != null) {
      _bindingErrorCode = null;
      shouldNotify = true;
    }
    if (_profileErrorCode != null) {
      _profileErrorCode = null;
      shouldNotify = true;
    }

    if (!shouldBlockForProfileCheck) {
      if (_profileCheckInProgress) {
        _profileCheckInProgress = false;
        shouldNotify = true;
      }
      if (shouldNotify) {
        notifyListeners();
      }
      return;
    }

    if (!_profileCheckInProgress) {
      _profileCheckInProgress = true;
    }
    if (_profileLoadedForCurrentSession) {
      _profileLoadedForCurrentSession = false;
    }

    // The shell only needs a valid session to paint; display data can land a
    // beat later. Release the gate at two seconds so a slow profile call cannot
    // hold the user on the splash screen, and let the refresh finish behind it.
    final gateWatchdog = Timer(const Duration(seconds: 2), () {
      if (!_profileCheckInProgress) return;
      debugPrint('[Startup] Profile gate released by watchdog');
      _profileCheckInProgress = false;
      notifyListeners();
    });
    try {
      await reloadProfile(force: true);
    } catch (error) {
      debugPrint('[Auth] Profile reload failed: $error');
      if (_isAuthSessionInvalid(error)) {
        gateWatchdog.cancel();
        await _handleExpiredSession();
        return;
      }
    } finally {
      gateWatchdog.cancel();
    }
    // Offline cold start: the profile call failed, so the space is unknown but
    // the last confirmed cover can still be shown with an offline badge.
    // Not awaited — the session snapshot must not block on disk IO.
    if (_loadedPreferencesUserId != userId && _currentSpaceId == null) {
      unawaited(_restoreCachedCover(ownerProfileId: userId));
    }
    if (_profileCheckInProgress) {
      _profileCheckInProgress = false;
      notifyListeners();
    }
  }

  @visibleForTesting
  void debugSeedLoadedProfile({
    required String? userId,
    String? displayName,
    String? gender,
    DateTime? birthday,
    bool hasPassword = false,
    bool cycleSharingEnabled = false,
    String? currentSpaceId,
    int memberCount = 0,
    String? partnerDisplayName,
  }) {
    _loadedPreferencesUserId = userId;
    _selfProfileId = userId;
    _profileLoadedForCurrentSession = userId != null;
    _displayName = displayName;
    _gender = gender;
    _birthday = birthday;
    _hasPassword = hasPassword;
    _cycleSharingEnabled = cycleSharingEnabled;
    _currentSpaceId = currentSpaceId;
    _memberCount = memberCount;
    _partnerDisplayName = partnerDisplayName;
    _syncMediaCacheScope();
  }

  @visibleForTesting
  Future<void> debugSyncSessionUser(
    String? userId, {
    Future<void> Function({bool force})? onReloadProfile,
    bool forceBlockingProfileCheck = false,
  }) {
    return _applySessionSnapshot(
      userId: userId,
      forceBlockingProfileCheck: forceBlockingProfileCheck,
      reloadProfile: onReloadProfile ?? ({bool force = false}) async {},
    );
  }

  @visibleForTesting
  Future<void> debugClearSessionForTest() {
    return _applySessionSnapshot(
      userId: null,
      reloadProfile: ({bool force = false}) async {},
    );
  }

  @visibleForTesting
  void debugSetSignOutAction(Future<void> Function()? action) {
    _debugSignOutAction = action;
  }

  @visibleForTesting
  void debugSetDeleteAccountAction(Future<String?> Function()? action) {
    _debugDeleteAccountAction = action;
  }

  @visibleForTesting
  void debugSetAccountDeletionErrorForTest(String? errorCode) {
    _accountDeletionErrorCode = errorCode;
    notifyListeners();
  }

  /// 清理已登录态数据，将 authStatus 设为 unauthenticated。
  /// 供 userId == null 和 auth session invalid 两条路径共用。
  void _clearAuthenticatedState() {
    // Local-first snapshots belong to one account. Drop them before the identity
    // fields below are cleared, otherwise a re-login on a shared device could
    // paint the previous person's plans and notes for a moment.
    final cachedUserId = _selfProfileId;
    final cachedSpaceId = _currentSpaceId;
    if (cachedUserId != null) {
      unawaited(_snapshotCache.clearUser(cachedUserId));
      // Signing out ends the session; it must NOT discard unsent text the user
      // wrote offline. The outbox keeps every queued row, and `flush` filters by
      // userId, so the next account can never replay or read them.
      // Discarding is an explicit, separate action (`discardAllForUser`).
      unawaited(HomeSnapshotCache.shared.clearUser(cachedUserId));
      unawaited(ComposerDraftStore.shared.clearForUser(cachedUserId));
      if (cachedSpaceId != null) {
        unawaited(
          _snapshotCache.clearSpace(
            userId: cachedUserId,
            spaceId: cachedSpaceId,
          ),
        );
      }
    }
    _unsubscribeFromRealtime();
    // Signed photo URLs and decoded bytes are account-scoped too: purge them
    // here so another person signing in on a shared device never sees the
    // previous person's pictures from the media cache.
    SignedUrlCache.shared.clear();
    MediaCache.shared.clearDecodedCache();
    unawaited(MediaCache.shared.purgeAll());
    _authStatus = AppAuthStatus.unauthenticated;
    _pendingEmail = null;
    _pendingPhone = null;
    _authErrorCode = null;
    _accountDeletionErrorCode = null;
    _accountDeletionBusy = false;
    _pendingBindingEmail = null;
    _pendingBindingPhone = null;
    _bindingErrorCode = null;
    _bindingBusy = false;
    _recoveryEmail = null;
    _recoveryEmailVerifiedAt = null;
    _recoveryEmailPending = null;
    _recoveryEmailOtpExpiresAt = null;
    _loadedPreferencesUserId = null;
    _profileLoadedForCurrentSession = false;
    _displayName = null;
    _gender = null;
    _birthday = null;
    _hasPassword = false;
    _cycleSharingEnabled = false;
    _selfProfileId = null;
    _currentSpaceId = null;
    _syncMediaCacheScope();
    _memberCount = 0;
    _partnerDisplayName = null;
    _notificationUnreadCount = 0;
    _notificationRevision++;
    LocalNotificationService.instance.clearShown();
    _resetHomeCoverState(purgeCache: true);
    // Also drops the offline context and any space this session never knew.
    // Fire-and-forget: sign-out must not block on disk work.
    unawaited(_homeCoverCache.purgeAll());
    coverAlbum.detach();
    unawaited(coverAlbum.purgeAllData());
    _profileCheckInProgress = false;
    _profileSaveInProgress = false;
    _profileErrorCode = null;
    _language = AppLanguage.zhCn;
    _themePreference = AppThemePreference.system;
    _notificationPreviewEnabled = false;
    notifyListeners();
  }

  /// 内部会话过期处理：清理本地状态，不走 signOut() / _syncSession 队列。
  Future<void> _handleExpiredSession() async {
    debugPrint('[Auth] Session expired, clearing local state');
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // 忽略 Supabase auth.signOut() 的异常
    }
    _clearAuthenticatedState();
  }

  void _setAuthBusy(bool busy) {
    if (_authBusy == busy) {
      return;
    }
    _authBusy = busy;
    notifyListeners();
  }

  void _setAuthError(String errorCode) {
    _authErrorCode = errorCode;
    notifyListeners();
  }

  void _setBindingBusy(bool busy) {
    if (_bindingBusy == busy) {
      return;
    }
    _bindingBusy = busy;
    notifyListeners();
  }

  void _setBindingError(String errorCode) {
    _bindingErrorCode = errorCode;
    notifyListeners();
  }

  void _setAccountDeletionBusy(bool busy) {
    if (_accountDeletionBusy == busy) {
      return;
    }
    _accountDeletionBusy = busy;
    notifyListeners();
  }

  void _setAccountDeletionError(String errorCode) {
    _accountDeletionErrorCode = errorCode;
    notifyListeners();
  }

  Future<String?> _invokeDeleteAccountFunction() async {
    try {
      await Supabase.instance.client.functions.invoke('delete-account');
      return null;
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['code'] is String) {
        return details['code'] as String;
      }
      return error.status == 409
          ? 'active_couple_space_required_exit'
          : 'delete_account_failed';
    }
  }

  void _setProfileError(String errorCode) {
    _profileErrorCode = errorCode;
    notifyListeners();
  }

  bool _looksLikeEmail(String value) {
    final atIndex = value.indexOf('@');
    return atIndex > 0 && atIndex < value.length - 1;
  }

  Map<String, dynamic>? _firstRpcRow(dynamic response) {
    return switch (response) {
      final List<dynamic> rows when rows.isNotEmpty =>
        rows.first as Map<String, dynamic>,
      final Map<String, dynamic> row => row,
      _ => null,
    };
  }

  DateTime? _parseDateTime(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  String _recoveryEmailErrorCode(Object error, {required String fallback}) {
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['code'] is String) {
        return details['code'] as String;
      }
    }
    final message = error.toString().toLowerCase();
    if (message.contains('invalid_email')) return 'invalid_email';
    if (message.contains('same_recovery_email')) {
      return 'same_recovery_email';
    }
    if (message.contains('recovery_email_in_use') ||
        message.contains('unique') ||
        message.contains('duplicate')) {
      return 'recovery_email_in_use';
    }
    if (message.contains('missing_pending_recovery_email')) {
      return 'missing_pending_recovery_email';
    }
    if (message.contains('expired')) return 'recovery_email_token_expired';
    if (message.contains('invalid_token')) return 'invalid_token_length';
    if (message.contains('not_authenticated')) return 'not_authenticated';
    return fallback;
  }

  bool _isSameEmailCredential(String target, String? current) {
    final normalizedCurrent = current?.trim().toLowerCase();
    return normalizedCurrent != null &&
        normalizedCurrent.isNotEmpty &&
        normalizedCurrent == target.toLowerCase();
  }

  bool _isSamePhoneCredential(String target, String? current) {
    final normalizedCurrent = _normalizeStoredPhoneForComparison(current);
    return normalizedCurrent != null && normalizedCurrent == target;
  }

  String? _normalizeStoredPhoneForComparison(String? phone) {
    final normalized = phone?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    final mainlandWithPlus = RegExp(r'^\+86(1\d{10})$').firstMatch(normalized);
    if (mainlandWithPlus != null) {
      return '+86${mainlandWithPlus.group(1)}';
    }
    final mainlandWithoutPlus = RegExp(r'^86(1\d{10})$').firstMatch(normalized);
    if (mainlandWithoutPlus != null) {
      return '+86${mainlandWithoutPlus.group(1)}';
    }
    return normalizeMainlandChinaPhoneForAuth(normalized);
  }

  Future<String?> _loadOrCreateCurrentSpaceId(
    SupabaseClient client,
    String userId,
  ) async {
    final membership = await _loadCurrentMembership(client, userId);
    final existingSpaceId = membership?['couple_space_id'] as String?;
    if (existingSpaceId != null && existingSpaceId.isNotEmpty) {
      return existingSpaceId;
    }

    try {
      final response = await client.rpc('create_couple_space');
      final createdSpaceId = switch (response) {
        final String id when id.isNotEmpty => id,
        final Map<String, dynamic> row => row['id'] as String?,
        final List<dynamic> rows when rows.isNotEmpty =>
          (rows.first as Map<String, dynamic>)['id'] as String?,
        _ => null,
      };
      if (createdSpaceId != null && createdSpaceId.isNotEmpty) {
        return createdSpaceId;
      }
    } catch (error) {
      debugPrint('[Space] create_couple_space failed: $error');
    }

    final refetchedMembership = await _loadCurrentMembership(client, userId);
    return refetchedMembership?['couple_space_id'] as String?;
  }

  Future<Map<String, dynamic>?> _loadCurrentMembership(
    SupabaseClient client,
    String userId,
  ) {
    return client
        .from('couple_memberships')
        .select('couple_space_id')
        .eq('profile_id', userId)
        .eq('status', 'active')
        .maybeSingle();
  }

  bool _isUserNotRegisteredError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('signups not allowed for otp') ||
        message.contains('user not found') ||
        message.contains('not registered');
  }

  bool _isUserAlreadyRegisteredError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('already registered') ||
        message.contains('already been registered') ||
        message.contains('user already exists');
  }

  bool _isCredentialConflictError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('already registered') ||
        message.contains('already been registered') ||
        message.contains('already exists') ||
        message.contains('already taken') ||
        message.contains('duplicate') ||
        message.contains('unique') ||
        message.contains('conflict') ||
        message.contains('belongs to another');
  }

  bool _isAuthSessionInvalid(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('jwt expired') ||
        message.contains('pgrst303') ||
        message.contains('invalid_grant') ||
        message.contains('session_not_found') ||
        message.contains('error finding refresh token') ||
        message.contains('authretryablefetchexception') ||
        (message.contains('refresh token') &&
            !message.contains('network') &&
            !message.contains('timeout') &&
            !message.contains('timed out')) ||
        (message.contains('unauthorized') && message.contains('jwt'));
  }

  bool _isValidDisplayName(String value) {
    final length = value.characters.length;
    return length >= 1 &&
        length <= 40 &&
        value != defaultDisplayNamePlaceholder;
  }

  bool _isValidGender(String value) {
    return value == genderMale || value == genderFemale;
  }

  bool _hasCompletedDisplayName(String? value) {
    final normalizedValue = value?.trim();
    if (normalizedValue == null || normalizedValue.isEmpty) {
      return false;
    }
    return normalizedValue != defaultDisplayNamePlaceholder;
  }

  bool _hasCompletedGender(String? value) {
    return value == genderMale || value == genderFemale;
  }

  DateTime? _parseBirthday(dynamic value) {
    if (value is! String || value.trim().isEmpty) {
      return null;
    }
    return DateUtils.dateOnly(DateTime.parse(value));
  }

  String? _formatBirthdayForStorage(DateTime? value) {
    if (value == null) {
      return null;
    }
    final normalized = DateUtils.dateOnly(value);
    final month = normalized.month.toString().padLeft(2, '0');
    final day = normalized.day.toString().padLeft(2, '0');
    return '${normalized.year}-$month-$day';
  }

  @visibleForTesting
  void debugSetAuthState({
    required AppAuthStatus status,
    bool supabaseReady = false,
    String? pendingEmail,
    String? pendingPhone,
    String? authErrorCode,
    String? pendingBindingEmail,
    String? pendingBindingPhone,
    String? bindingErrorCode,
    bool bindingBusy = false,
    String? displayName,
    String? gender,
    DateTime? birthday,
    bool hasPassword = false,
    bool cycleSharingEnabled = false,
    String? recoveryEmail,
    DateTime? recoveryEmailVerifiedAt,
    String? recoveryEmailPending,
    DateTime? recoveryEmailOtpExpiresAt,
    String? selfProfileId,
    String? currentSpaceId,
    int memberCount = 0,
    String? partnerDisplayName,
    bool profileCheckInProgress = false,
    String? profileErrorCode,
  }) {
    _authStatus = status;
    _supabaseReady = supabaseReady;
    _pendingEmail = pendingEmail;
    _pendingPhone = pendingPhone;
    _authErrorCode = authErrorCode;
    _pendingBindingEmail = pendingBindingEmail;
    _pendingBindingPhone = pendingBindingPhone;
    _bindingErrorCode = bindingErrorCode;
    _bindingBusy = bindingBusy;
    _displayName = displayName;
    _gender = gender;
    _birthday = birthday;
    _hasPassword = hasPassword;
    _cycleSharingEnabled = cycleSharingEnabled;
    _recoveryEmail = recoveryEmail;
    _recoveryEmailVerifiedAt = recoveryEmailVerifiedAt;
    _recoveryEmailPending = recoveryEmailPending;
    _recoveryEmailOtpExpiresAt = recoveryEmailOtpExpiresAt;
    _selfProfileId = selfProfileId;
    _currentSpaceId = currentSpaceId;
    _syncMediaCacheScope();
    _memberCount = memberCount;
    _partnerDisplayName = partnerDisplayName;
    _profileCheckInProgress = profileCheckInProgress;
    _profileLoadedForCurrentSession =
        status == AppAuthStatus.authenticated && !profileCheckInProgress;
    _profileErrorCode = profileErrorCode;
    notifyListeners();
  }

  @override
  void dispose() {
    _pendingUploadRetry?.cancel();
    _realtimeRejoinTimer?.cancel();
    _unsubscribeFromRealtime();
    _authStateSubscription?.cancel();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in context');
    return scope!.notifier!;
  }

  static AppController read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<AppScope>();
    final scope = element?.widget as AppScope?;
    assert(scope != null, 'AppScope not found in context');
    return scope!.notifier!;
  }
}
