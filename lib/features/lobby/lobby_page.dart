import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../core/network/api_client.dart';
import '../../core/network/json_numbers.dart';
import 'lobby_repository.dart';
import '../../core/router/app_router.dart';
import '../../core/storage/secure_storage.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_dialog.dart';
import '../../core/widgets/common_notice_modal.dart';
import '../auth/auth_service.dart';
import '../auth/authenticated_session_host.dart';
import '../auth/no_bet_auto_logout_watcher.dart';
import 'desk_session_state.dart';
import 'models/lobby_dashboard_data.dart';
import 'models/lobby_round_result.dart';
import 'roadmap/roadmap_calculations.dart';
import 'roadmap/roadmap_models.dart';
import 'realtime/desk_betting_clock.dart';
import 'realtime/lobby_socket_service.dart';
import 'realtime/lobby_watch_set.dart';
import 'realtime/monotonic_clock.dart';
import 'supported_desk_ids.dart';
import 'widgets/lobby_dashboard_widgets.dart';
import '../preload/lobby_preload.dart';

class LobbyPage extends ConsumerStatefulWidget {
  const LobbyPage({super.key, this.showNotice = false});

  final bool showNotice;

  @override
  ConsumerState<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends ConsumerState<LobbyPage>
    with WidgetsBindingObserver {
  String _account = '';
  String _balance = '0';
  bool _trial = false;
  int _gameId = 0;
  bool _noticeShown = false;
  bool _kicking = false;
  String? _profileError;
  String? _statusError;
  String? _realtimeError;
  Map<int, DeskCountdown> _rounds = {};
  late final LobbySocketService _lobbySocket;
  late final LobbyWatchSet _watchSet;
  Set<int> _declaredLobbyDeskIds = const <int>{};
  late final MonotonicClock _monotonicClock = ref.read(monotonicClockProvider);
  late final DeskCountdownTicker _countdownTicker = DeskCountdownTicker(
    onTick: _tickCountdowns,
  );
  StreamSubscription<LobbyRoundResult>? _resultSubscription;
  StreamSubscription<LobbySocketStatus>? _socketStatusSubscription;
  StreamSubscription<String>? _protocolErrorSubscription;
  StreamSubscription<LobbyDeskUpdate>? _deskUpdateSubscription;
  final Map<int, DeskBettingClock> _clocks = {};
  final Map<int, int> _clockRevisions = {};
  final Set<int> _pendingSessionRefresh = {};
  bool _refreshingSessions = false;
  bool _syncingResults = false;
  bool _resyncRequested = false;
  bool _hasSeenSocketConnection = false;
  bool _socketWasLost = false;
  bool _roundStatusResyncPending = false;
  bool _countdownsPaused = false;
  late final ValueNotifier<bool> _progressMotion = ValueNotifier<bool>(
    !_countdownsPaused,
  );
  bool _openingDesk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lobbySocket = ref.read(lobbySocketServiceProvider);
    _watchSet = ref.read(lobbyWatchSetProvider.notifier);
    _resultSubscription = _lobbySocket.results.listen((result) {
      if (!mounted) return;
      ref.read(lobbyPreloadProvider.notifier).upsertResult(result);
      _requestDeskSessionRefresh(result.deskId);
    });
    _deskUpdateSubscription = _lobbySocket.deskUpdates.listen((update) {
      if (!mounted) return;
      final clock = _clocks[update.deskId] ?? const DeskBettingClock();
      if (update is LobbyDeskTimerUpdate) {
        final next = clock.applyTimer(
          update.remainingSeconds,
          allowIncrease: true,
        );
        if (next == null) return;
        _clocks[update.deskId] = next;
        _rememberRoundClock(
          update.deskId,
          status: next.status,
          seconds: next.remainingSeconds,
        );
        return;
      }
      if (update is LobbyDeskStatusUpdate) {
        final bettingStarted =
            clock.status != 'betting' && update.status == 'betting';
        final next = clock.applyStatus(update.status);
        _clocks[update.deskId] = next;
        _rememberRoundClock(
          update.deskId,
          status: next.status,
          seconds: next.remainingSeconds,
          bettingStarted: bettingStarted,
        );
      }
      if (update is LobbyDeskStatusUpdate ||
          update is LobbyDeskSessionFinished) {
        _requestDeskSessionRefresh(update.deskId);
      }
    });
    _socketStatusSubscription = _lobbySocket.statuses.listen((status) {
      if (!mounted) return;
      if (status.connected) {
        debugPrint(
          '[LobbySocket] t=${socketDiagnosticTimestamp()} '
          'lobby connected; synchronizing desk history',
        );
        _clearRealtimeError();
        unawaited(_synchronizeDeskResults());
        if (_hasSeenSocketConnection && _socketWasLost) {
          _socketWasLost = false;
          if (_countdownsPaused) {
            _roundStatusResyncPending = true;
          } else {
            unawaited(_resynchronizeRoundStatuses());
          }
        }
        _hasSeenSocketConnection = true;
      } else {
        if (status.error != null) {
          debugPrint(
            '[LobbySocket] t=${socketDiagnosticTimestamp()} '
            'lobby disconnected '
            'authenticationRejected=${status.authenticationFailed} '
            'error=${status.error}',
          );
          if (status.authenticationFailed) {
            setState(() => _realtimeError = '实时连接身份验证失败，请重新登录');
          } else if (ref.read(noBetAutoLogoutWatcherProvider).sessionActive) {
            setState(() => _realtimeError = '实时连接失败：${status.error}，正在尝试重新连接');
          } else {
            _clearRealtimeError();
          }
        } else {
          _clearRealtimeError();
        }
        if (_hasSeenSocketConnection) _socketWasLost = true;
      }
    });
    _protocolErrorSubscription = _lobbySocket.protocolErrors.listen((_) {
      if (mounted) {
        setState(() => _realtimeError = '收到无效的实时桌台结果');
      }
    });
    _loadMember();
  }

  void _clearRealtimeError() {
    if (_realtimeError == null) return;
    setState(() => _realtimeError = null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _pauseCountdowns();
    } else if (state == AppLifecycleState.resumed) {
      _resumeCountdowns();
      _declareLobbyWatch();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTicker.dispose();
    _progressMotion.dispose();
    unawaited(_resultSubscription?.cancel());
    unawaited(_socketStatusSubscription?.cancel());
    unawaited(_protocolErrorSubscription?.cancel());
    unawaited(_deskUpdateSubscription?.cancel());
    // Riverpod forbids provider writes during dispose/unmount.
    final ownedLobbyDeskIds = _declaredLobbyDeskIds;
    scheduleMicrotask(() => _watchSet.releaseLobbyDesks(ownedLobbyDeskIds));
    super.dispose();
  }

  int _captureSession() => ref.read(authServiceProvider).sessionGeneration;

  bool _isCurrentSession(int generation) =>
      ref.read(authServiceProvider).isCurrentSession(generation);

  Future<void> _requestSessionExit({
    required SessionExitReason reason,
    required int sessionGeneration,
  }) {
    return AuthenticatedSessionHost.requestExit(
      context,
      reason: reason,
      sessionGeneration: sessionGeneration,
    );
  }

  Future<void> _loadMember() async {
    final sessionGeneration = _captureSession();
    final storage = ref.read(secureStorageProvider);
    final account = await storage.getAccount() ?? '';
    final balance = await storage.getBalance();
    final trial = await storage.getTrialUser();
    if (!mounted || !_isCurrentSession(sessionGeneration)) return;
    setState(() {
      _account = account;
      _balance = balance;
      _trial = trial;
    });
    final kicked = await _syncLobby();
    if (!mounted || kicked || !_isCurrentSession(sessionGeneration)) return;
    await _loadMemberProfile();
    if (!mounted || !_isCurrentSession(sessionGeneration)) return;
    _declareLobbyWatch();
    if (!mounted) return;
    if (!widget.showNotice || _noticeShown) return;
    _noticeShown = true;
    final notice = ref
        .read(lobbyPreloadProvider)
        .setting('pc_popup_announcement');
    if (notice == null || notice.trim().isEmpty) return;
    await showCommonNoticeModal(context: context, message: notice.trim());
    if (mounted) context.go(AppRoutes.lobby);
  }

  Future<bool> _syncLobby() async {
    final sessionGeneration = _captureSession();
    final storage = ref.read(secureStorageProvider);
    final lobby = ref.read(lobbyRepositoryProvider);
    final token = await storage.getAuthToken();
    final csrf = await storage.getCsrfToken();
    if (!_isCurrentSession(sessionGeneration)) return false;
    if (token == null || token.isEmpty) return false;
    try {
      await lobby.verify(token);
    } on ApiException catch (error) {
      if (!_isCurrentSession(sessionGeneration)) return true;
      if (error.code == 'SESSION_SUPERSEDED') {
        await _kickSuperseded(error.supersededIp, sessionGeneration);
        return true;
      }
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _requestSessionExit(
          reason: SessionExitReason.authenticationExpired,
          sessionGeneration: sessionGeneration,
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
    if (!_isCurrentSession(sessionGeneration)) return false;
    try {
      await lobby.updateRoom(token: token, csrfToken: csrf, room: 'home');
    } on ApiException catch (error) {
      if (!_isCurrentSession(sessionGeneration)) return true;
      if (error.code == 'SESSION_SUPERSEDED') {
        await _kickSuperseded(error.supersededIp, sessionGeneration);
        return true;
      }
    } catch (_) {}
    await _loadRoundStatus(lobby, token);
    return false;
  }

  Future<void> _kickSuperseded(String? ip, int sessionGeneration) async {
    if (_kicking) return;
    if (!_isCurrentSession(sessionGeneration)) return;
    _kicking = true;
    final where = ip?.trim() ?? '';
    final message = where.isEmpty
        ? '此账号在其他处登录，你将被踢出系统'
        : '此账号在$where处登录，你将被踢出系统';
    if (mounted) {
      await showGoldDialog(
        context: context,
        kind: GoldDialogKind.error,
        title: '提示',
        message: message,
      );
    }
    if (!_isCurrentSession(sessionGeneration)) return;
    await _requestSessionExit(
      reason: SessionExitReason.superseded,
      sessionGeneration: sessionGeneration,
    );
  }

  void _declareLobbyWatch() {
    if (!mounted) return;
    final snapshot = ref.read(lobbyPreloadProvider);
    final deskIds = supportedLobbyDeskIds(snapshot);
    debugPrint(
      '[LobbySocket] t=${socketDiagnosticTimestamp()} '
      'lobby watch declared '
      'deskCount=${deskIds.length}',
    );
    _declaredLobbyDeskIds = deskIds;
    _watchSet.declareLobbyDesks(deskIds);
    if (_lobbySocket.connected) unawaited(_synchronizeDeskResults());
  }

  Future<void> _synchronizeDeskResults() async {
    if (_syncingResults) {
      _resyncRequested = true;
      return;
    }
    _syncingResults = true;
    final sessionGeneration = _captureSession();
    try {
      final storage = ref.read(secureStorageProvider);
      final token = await storage.getAuthToken();
      if (!_isCurrentSession(sessionGeneration)) return;
      if (token == null || token.isEmpty) return;
      final rawDesks = await ref.read(lobbyRepositoryProvider).getDesks(token);
      if (rawDesks == null) {
        throw const FormatException('桌台同步响应缺少 desks 列表');
      }

      final histories = <int, List<LobbyRoundResult>>{};
      final sessionIds = <int, int?>{};
      final lastRounds = <int, Object?>{};
      for (final rawDesk in rawDesks) {
        if (rawDesk is! Map) {
          throw const FormatException('桌台同步响应包含无效桌台');
        }
        final deskId = parseJsonInt(rawDesk['id']);
        if (deskId == null) {
          throw const FormatException('桌台同步响应缺少桌台 ID');
        }
        final rawResults = rawDesk['results'];
        if (rawResults is! List) {
          throw FormatException('桌台 $deskId 的 results 不是列表');
        }
        histories[deskId] = rawResults
            .map((result) => LobbyRoundResult.fromApi(deskId, result))
            .toList(growable: false);
        final session = rawDesk['session'];
        sessionIds[deskId] = session is Map
            ? parseJsonInt(session['id'])
            : null;
        lastRounds[deskId] = rawDesk['last_round'];
      }
      if (!mounted || !_isCurrentSession(sessionGeneration)) return;
      debugPrint(
        '[LobbySocket] desk history synchronized '
        'deskCount=${histories.length} '
        'resultCount=${histories.values.fold<int>(0, (sum, rows) => sum + rows.length)}',
      );
      ref
          .read(lobbyPreloadProvider.notifier)
          .synchronizeDeskResults(
            histories: histories,
            sessionIds: sessionIds,
            lastRounds: lastRounds,
          );
    } on ApiException catch (error) {
      debugPrint(
        '[LobbySocket] desk history API failed '
        'status=${error.statusCode} code=${error.code} message=${error.message}',
      );
      if (!_isCurrentSession(sessionGeneration)) {
        return;
      } else if (error.code == 'SESSION_SUPERSEDED') {
        await _kickSuperseded(error.supersededIp, sessionGeneration);
      } else if (error.statusCode == 401 || error.statusCode == 403) {
        await _requestSessionExit(
          reason: SessionExitReason.authenticationExpired,
          sessionGeneration: sessionGeneration,
        );
      } else if (mounted) {
        setState(() => _realtimeError = '桌台结果同步失败');
      }
    } on FormatException catch (error) {
      debugPrint('[LobbySocket] invalid desk history response: $error');
      if (mounted) setState(() => _realtimeError = '桌台结果同步失败');
    } on TimeoutException catch (error) {
      debugPrint(
        '[LobbySocket] desk history synchronization timed out: $error',
      );
      if (mounted) setState(() => _realtimeError = '桌台结果同步超时');
    } on http.ClientException catch (error) {
      debugPrint('[LobbySocket] desk history synchronization failed: $error');
      if (mounted) setState(() => _realtimeError = '无法连接服务器以同步桌台结果');
    } finally {
      _syncingResults = false;
      if (_resyncRequested && mounted) {
        _resyncRequested = false;
        unawaited(_synchronizeDeskResults());
      }
    }
  }

  void _requestDeskSessionRefresh(int deskId) {
    if (deskId <= 0) return;
    _pendingSessionRefresh.add(deskId);
    if (_refreshingSessions) return;
    unawaited(_refreshPendingDeskSessions());
  }

  Future<void> _refreshPendingDeskSessions() async {
    if (_refreshingSessions) return;
    _refreshingSessions = true;
    try {
      while (_pendingSessionRefresh.isNotEmpty && mounted) {
        final deskIds = Set<int>.of(_pendingSessionRefresh);
        _pendingSessionRefresh.clear();
        await _refreshDeskSessions(deskIds);
      }
    } finally {
      _refreshingSessions = false;
      if (_pendingSessionRefresh.isNotEmpty && mounted) {
        unawaited(_refreshPendingDeskSessions());
      }
    }
  }

  Future<void> _refreshDeskSessions(Set<int> deskIds) async {
    final sessionGeneration = _captureSession();
    final token = await ref.read(secureStorageProvider).getAuthToken();
    if (!_isCurrentSession(sessionGeneration)) return;
    if (token == null || token.isEmpty || deskIds.isEmpty) return;
    try {
      final rawDesks = await ref.read(lobbyRepositoryProvider).getDesks(token);
      if (rawDesks == null ||
          !mounted ||
          !_isCurrentSession(sessionGeneration)) {
        return;
      }
      final sessions = <int, Object?>{};
      final lastRounds = <int, Object?>{};
      for (final rawDesk in rawDesks) {
        if (rawDesk is! Map) continue;
        final deskId = parseJsonInt(rawDesk['id']);
        if (deskId == null || !deskIds.contains(deskId)) continue;
        sessions[deskId] = rawDesk['session'];
        lastRounds[deskId] = rawDesk['last_round'];
      }
      if (!mounted || sessions.isEmpty) return;
      ref
          .read(lobbyPreloadProvider.notifier)
          .updateDeskSessionFields(sessions: sessions, lastRounds: lastRounds);
    } on ApiException catch (error) {
      debugPrint(
        '[LobbySocket] desk session refresh failed '
        'status=${error.statusCode} message=${error.message}',
      );
      if (!_isCurrentSession(sessionGeneration)) return;
      if (error.code == 'SESSION_SUPERSEDED') {
        await _kickSuperseded(error.supersededIp, sessionGeneration);
      }
    } catch (error) {
      debugPrint('[LobbySocket] desk session refresh failed: $error');
    }
  }

  Future<void> _loadRoundStatus(LobbyRepository lobby, String token) async {
    final sessionGeneration = _captureSession();
    final desks = ref.read(lobbyPreloadProvider).desks;
    final next = Map<int, DeskCountdown>.of(_rounds);
    final revisions = <int, int>{};
    for (final row in desks) {
      final id = parseJsonInt(row['id']);
      if (id != null) revisions[id] = _clockRevisions[id] ?? 0;
    }
    var failed = false;
    await Future.wait(
      desks.map((row) async {
        final id = parseJsonInt(row['id']);
        if (id == null) return;
        try {
          final json = await lobby.lastRoundStatus(id, token);
          final data = json['data'];
          if (data is! Map) return;
          final lastRound = data['lastRound'];
          final status = lastRound is Map
              ? lastRound['status']?.toString()
              : null;
          if ((_clockRevisions[id] ?? 0) != revisions[id]) return;
          final remainingSeconds = parseJsonInt(data['remaining_seconds']) ?? 0;
          _clocks[id] = const DeskBettingClock().applyHttp(
            status: status ?? 'active',
            remainingSeconds: remainingSeconds,
          );
          final session = row['session'];
          final rowRound = row['last_round'];
          final previous = next[id];
          next[id] = DeskCountdown.synchronize(
            previous: previous,
            deskId: id,
            status: status,
            remainingSeconds: remainingSeconds,
            synchronizedAt: _monotonicClock.elapsed,
            configuredDuration:
                parseJsonInt(row['online_betting_count_down']) ?? 0,
            sessionId: session is Map ? parseJsonInt(session['id']) : null,
            roundId:
                (lastRound is Map ? parseJsonInt(lastRound['id']) : null) ??
                (rowRound is Map ? parseJsonInt(rowRound['id']) : null),
            bettingStarted:
                previous?.status != null &&
                previous?.status != 'betting' &&
                status == 'betting',
          );
        } on ApiException catch (error) {
          if (!_isCurrentSession(sessionGeneration)) return;
          if (error.code == 'SESSION_SUPERSEDED') {
            await _kickSuperseded(error.supersededIp, sessionGeneration);
            return;
          }
          failed = true;
        } catch (_) {
          failed = true;
        }
      }),
    );
    if (mounted) {
      setState(() {
        _rounds = next;
        _statusError = failed ? '桌台状态加载失败' : null;
      });
      _syncCountdownTicker();
    }
  }

  Future<void> _resynchronizeRoundStatuses() async {
    try {
      final token = await ref.read(secureStorageProvider).getAuthToken();
      if (!mounted || token == null || token.isEmpty) return;
      await _loadRoundStatus(ref.read(lobbyRepositoryProvider), token);
    } catch (error) {
      debugPrint('[LobbySocket] timer resynchronization failed: $error');
      if (mounted) setState(() => _statusError = '桌台状态加载失败');
    }
  }

  Future<void> _refreshLobby() async {
    final sessionGeneration = _captureSession();
    final snapshot = await ref
        .read(preloadLoaderProvider)
        .load(onProgress: (_, _) {});
    if (!mounted || !_isCurrentSession(sessionGeneration)) return;
    ref.read(lobbyPreloadProvider.notifier).replace(snapshot);
    _declareLobbyWatch();
    if (!mounted || !_isCurrentSession(sessionGeneration)) return;

    final token = await ref.read(secureStorageProvider).getAuthToken();
    if (!_isCurrentSession(sessionGeneration)) return;
    if (token != null && token.isNotEmpty) {
      await _loadRoundStatus(ref.read(lobbyRepositoryProvider), token);
      if (!_isCurrentSession(sessionGeneration)) return;
      await _loadMemberProfile();
    }
  }

  Future<void> _openGameTableDesk(int deskId) async {
    if (_openingDesk) return;
    _openingDesk = true;
    _pauseCountdowns();
    try {
      await context.pushNamed<void>(
        'gameTableDetail',
        pathParameters: {'deskId': '$deskId'},
      );
    } catch (error) {
      debugPrint('Lobby could not open desk $deskId: ${error.runtimeType}');
    } finally {
      _openingDesk = false;
      if (mounted) _resumeCountdowns();
    }
    if (!mounted) return;
    await _loadMemberProfile();
  }

  Future<void> _openSettings() async {
    _pauseCountdowns();
    try {
      await context.push(AppRoutes.settings);
    } finally {
      if (mounted) _resumeCountdowns();
    }
  }

  Future<void> _loadMemberProfile() async {
    final sessionGeneration = _captureSession();
    final storage = ref.read(secureStorageProvider);
    final token = await storage.getAuthToken();
    if (!_isCurrentSession(sessionGeneration)) return;
    if (token == null || token.isEmpty) return;

    try {
      final response = await ref
          .read(lobbyRepositoryProvider)
          .getProfile(token);
      if (!_isCurrentSession(sessionGeneration)) return;
      final data = response['data'];
      final profile = data is Map ? data['user'] : null;
      if (profile is! Map) {
        throw const FormatException('会员资料格式错误');
      }

      final account = profile['account']?.toString();
      final balance = profile['balance']?.toString();
      final trialValue = profile['trial_user_flg'];
      final trial =
          trialValue == true ||
          trialValue == 1 ||
          trialValue == '1' ||
          trialValue == 'true';
      if (account != null && account.isNotEmpty) {
        await storage.setAccount(account);
      }
      if (!_isCurrentSession(sessionGeneration)) return;
      if (balance != null && balance.isNotEmpty) {
        await storage.setBalance(balance);
      }
      if (!_isCurrentSession(sessionGeneration)) return;
      await storage.setTrialUser(trial);
      if (!mounted || !_isCurrentSession(sessionGeneration)) return;
      setState(() {
        _account = account ?? _account;
        _balance = balance ?? _balance;
        _trial = trial;
        _profileError = null;
      });
    } on ApiException catch (error) {
      if (!_isCurrentSession(sessionGeneration)) return;
      if (error.code == 'SESSION_SUPERSEDED') {
        await _kickSuperseded(error.supersededIp, sessionGeneration);
      } else if (mounted) {
        setState(() => _profileError = error.message);
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _profileError = error.message);
    } catch (_) {
      if (mounted) setState(() => _profileError = '会员资料加载失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(lobbyPreloadProvider);
    final games = _games(snapshot.games);
    final desks = _desks(
      snapshot.desks,
      games,
      _gameId,
      _rounds,
      _monotonicClock.elapsed,
    );
    final ticker = snapshot.setting('web_bet_announcement');
    final lobbyLoadFailed = snapshot.failures.any(
      (failure) =>
          failure == 'games' || failure == 'desks' || failure == 'settings',
    );

    return GoldenDarkBackground(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mediaQuery = MediaQuery.of(context);
          return MediaQuery(
            data: mediaQuery.copyWith(size: constraints.biggest),
            child: ColoredBox(
              color: Colors.transparent,
              child: Column(
                children: [
                  LobbyDashboardHeader(
                    account: _account,
                    balance: _balance,
                    onMenu: _openSettings,
                  ),
                  LobbyAnnouncementBanner(text: ticker),
                  LobbyGameCategoryTabs(
                    categories: games
                        .map(
                          (game) => LobbyGameCategory(
                            id: game.id,
                            name: game.name,
                            type: game.type,
                          ),
                        )
                        .toList(growable: false),
                    selectedId: _gameId,
                    onSelected: (id) => setState(() => _gameId = id),
                  ),
                  if (_profileError != null)
                    LobbyStateMessage(
                      message: _profileError!,
                      error: true,
                      onRetry: () => _loadMemberProfile(),
                    ),
                  if (_statusError != null)
                    LobbyStateMessage(
                      message: _statusError!,
                      error: true,
                      onRetry: () => _refreshLobby(),
                    ),
                  if (_realtimeError != null)
                    LobbyStateMessage(
                      message: _realtimeError!,
                      error: true,
                      onRetry: () {
                        _declareLobbyWatch();
                        _watchSet.requestSync();
                      },
                    ),
                  if (lobbyLoadFailed && desks.isNotEmpty)
                    LobbyStateMessage(
                      message: '部分大厅数据加载失败，请重试',
                      error: true,
                      onRetry: () => _refreshLobby(),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refreshLobby,
                      color: CasinoColors.gold,
                      backgroundColor: const Color(0xFF211B12),
                      child: LayoutBuilder(
                        builder: (context, viewportConstraints) {
                          final viewportSize = MediaQuery.sizeOf(context);
                          final tabletSectionWidth =
                              lobbyIsTabletViewport(viewportSize)
                              ? lobbyTabletSectionWidth(
                                  availableWidth: viewportConstraints.maxWidth,
                                  viewportHeight: viewportConstraints.maxHeight,
                                  compact: lobbyUsesCompactTabletChrome(
                                    viewportSize,
                                  ),
                                )
                              : null;
                          if (desks.isEmpty) {
                            return ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              children: [
                                const SizedBox(height: 100),
                                LobbyStateMessage(
                                  message: lobbyLoadFailed
                                      ? '大厅数据加载失败'
                                      : games.isEmpty
                                      ? '暂无游戏分类'
                                      : '暂无可用台桌',
                                  error: lobbyLoadFailed,
                                  onRetry: lobbyLoadFailed
                                      ? _refreshLobby
                                      : null,
                                ),
                              ],
                            );
                          }
                          return ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 12),
                            itemCount: desks.length,
                            separatorBuilder: (_, _) => const SizedBox.shrink(),
                            itemBuilder: (context, index) {
                              final desk = desks[index];
                              final section = LobbyGameTableSection(
                                desk: _dashboardData(desk),
                                isTrial: _trial,
                                progressFor: _deskProgress,
                                progressMotion: _progressMotion,
                                onEnter: () {
                                  if (desk.opensTableDetail) {
                                    unawaited(_openGameTableDesk(desk.id));
                                  } else {
                                    showGoldDialog(
                                      context: context,
                                      kind: GoldDialogKind.info,
                                      title: desk.name,
                                      message: '该游戏暂不支持移动端牌桌',
                                    );
                                  }
                                },
                              );
                              if (tabletSectionWidth == null) return section;
                              return Align(
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: tabletSectionWidth,
                                  child: section,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  LobbyDeskDashboardData _dashboardData(_DeskItem desk) {
    final results = desk.results
        .map((result) => RoadmapResult(key: result.key))
        .toList(growable: false);
    final statistics = desk.baccarat
        ? [
            LobbyOutcomeStat(
              label: '庄',
              count: desk.count('banker'),
              color: RoadmapMarkerColor.red,
            ),
            LobbyOutcomeStat(
              label: '闲',
              count: desk.count('player'),
              color: RoadmapMarkerColor.blue,
            ),
            LobbyOutcomeStat(
              label: '和',
              count: desk.count('tie'),
              color: RoadmapMarkerColor.green,
            ),
          ]
        : [
            LobbyOutcomeStat(
              label: '龙',
              count: desk.count('dragon'),
              color: RoadmapMarkerColor.red,
            ),
            LobbyOutcomeStat(
              label: '虎',
              count: desk.count('tiger'),
              color: RoadmapMarkerColor.blue,
            ),
            LobbyOutcomeStat(
              label: '和',
              count: desk.count('tie'),
              color: RoadmapMarkerColor.green,
            ),
          ];
    return LobbyDeskDashboardData(
      id: desk.id,
      name: desk.name,
      gameName: desk.gameName,
      gameType: desk.gameType,
      status: desk.status,
      statusLabel: desk.statusLabel,
      minBet: desk.minBet,
      maxBet: desk.maxBet,
      resultCount: desk.resultCount,
      shuffling: desk.shuffling,
      remainingSeconds: desk.remainingSeconds,
      bettingSeconds: desk.bettingSeconds,
      statistics: List.unmodifiable(statistics),
      markerRoad: calculateMarkerRoad(results),
      bigRoad: calculateBigRoad(results),
      bigEyeRoad: calculateBigEyeRoad(results),
      smallRoad: calculateSmallRoad(results),
      cockroachRoad: calculateCockroachRoad(results),
      secondBigRoad: calculateSecondBigRoad(results),
    );
  }

  void _rememberRoundClock(
    int deskId, {
    required String? status,
    required int seconds,
    bool bettingStarted = false,
  }) {
    if (!mounted || deskId <= 0) return;
    Map<String, dynamic>? desk;
    for (final row in ref.read(lobbyPreloadProvider).desks) {
      if (parseJsonInt(row['id']) == deskId) {
        desk = row;
        break;
      }
    }
    final session = desk?['session'];
    final round = desk?['last_round'];
    _clockRevisions[deskId] = (_clockRevisions[deskId] ?? 0) + 1;
    setState(() {
      _rounds[deskId] = DeskCountdown.synchronize(
        previous: _rounds[deskId],
        deskId: deskId,
        status: status,
        remainingSeconds: seconds,
        synchronizedAt: _monotonicClock.elapsed,
        configuredDuration:
            parseJsonInt(desk?['online_betting_count_down']) ?? 0,
        sessionId: session is Map ? parseJsonInt(session['id']) : null,
        roundId: round is Map ? parseJsonInt(round['id']) : null,
        bettingStarted: bettingStarted,
      );
    });
    _syncCountdownTicker();
  }

  void _tickCountdowns() {
    if (!mounted || _countdownsPaused) return;
    if (!_rounds.values.any(
      (clock) => clock.status == 'betting' && clock.synchronizedRemaining > 0,
    )) {
      _syncCountdownTicker();
      return;
    }
    setState(() {});
    _syncCountdownTicker();
  }

  void _syncCountdownTicker() {
    if (_countdownsPaused ||
        !_rounds.values.any(
          (clock) => clock.isActiveAt(_monotonicClock.elapsed),
        )) {
      _countdownTicker.stop();
    } else {
      _countdownTicker.start();
    }
  }

  double _deskProgress(int deskId) {
    final clock = _rounds[deskId];
    if (clock == null) return 0;
    return clock.progressFractionAt(_monotonicClock.elapsed);
  }

  void _syncProgressMotion() {
    final running = !_countdownsPaused;
    if (_progressMotion.value != running) {
      _progressMotion.value = running;
    }
  }

  void _pauseCountdowns() {
    _countdownsPaused = true;
    _countdownTicker.stop();
    _syncProgressMotion();
  }

  void _resumeCountdowns() {
    _countdownsPaused = false;
    _syncCountdownTicker();
    _syncProgressMotion();
    if (_roundStatusResyncPending) {
      _roundStatusResyncPending = false;
      unawaited(_resynchronizeRoundStatuses());
    }
  }
}

class _GameItem {
  const _GameItem({
    required this.id,
    required this.name,
    required this.type,
    required this.position,
  });

  final int id;
  final String name;
  final String type;
  final int position;
}

class _DeskItem {
  const _DeskItem({
    required this.id,
    required this.name,
    required this.gameName,
    required this.gameType,
    required this.gamePosition,
    required this.position,
    required this.minBet,
    required this.maxBet,
    required this.resultCount,
    required this.results,
    required this.status,
    required this.statusLabel,
    required this.shuffling,
    required this.remainingSeconds,
    required this.bettingSeconds,
  });

  final int id;
  final String name;
  final String gameName;
  final String gameType;
  final int gamePosition;
  final int position;
  final int minBet;
  final int maxBet;
  final int resultCount;
  final List<LobbyRoundResult> results;
  final String? status;
  final String statusLabel;
  final bool shuffling;
  final int remainingSeconds;
  final int bettingSeconds;

  List<String> get resultKeys =>
      results.map((result) => result.key).toList(growable: false);

  bool get baccarat => gameType.toUpperCase() == 'BACCARAT';

  bool get opensTableDetail {
    final type = gameType.toUpperCase();
    return type == 'BACCARAT' || type == 'LONGHU';
  }

  int count(String outcome) =>
      resultKeys.where((key) => key.split('|').contains(outcome)).length;
}

List<_GameItem> _games(List<Map<String, dynamic>> raw) {
  final games = <_GameItem>[];
  for (final row in raw) {
    final type = row['type']?.toString() ?? '';
    if (type.toUpperCase() == 'NIUNIU') continue;
    final id = parseJsonInt(row['id']);
    if (id == null) continue;
    games.add(
      _GameItem(
        id: id,
        name: row['name']?.toString() ?? '',
        type: type,
        position: parseJsonInt(row['position']) ?? 1 << 20,
      ),
    );
  }
  games.sort((a, b) => a.position.compareTo(b.position));
  return games;
}

List<_DeskItem> _desks(
  List<Map<String, dynamic>> raw,
  List<_GameItem> games,
  int gameId,
  Map<int, DeskCountdown> rounds,
  Duration now,
) {
  final gameById = {for (final game in games) game.id: game};
  String? selectedType;
  if (gameId != 0) {
    selectedType = gameById[gameId]?.type;
  }
  final desks = <_DeskItem>[];
  for (final row in raw) {
    final game = row['game'];
    final gameMap = game is Map ? Map<String, dynamic>.from(game) : null;
    final type = gameMap?['type']?.toString() ?? '';
    if (selectedType != null && type != selectedType) continue;
    final gameIdValue = parseJsonInt(row['game_id']);
    final known = gameIdValue == null ? null : gameById[gameIdValue];
    final id = parseJsonInt(row['id']);
    if (id == null) continue;
    final results = row['results'];
    final roundResults = <LobbyRoundResult>[];
    if (results is List) {
      for (final result in results) {
        try {
          roundResults.add(LobbyRoundResult.fromApi(id, result));
        } on FormatException catch (error) {
          debugPrint('Ignoring malformed result for desk $id: $error');
        }
      }
    }
    final lastRound = row['last_round'];
    final fallback = lastRound is Map ? lastRound['status']?.toString() : null;
    final live = rounds[id];
    final status = live?.status ?? fallback;
    final remainingSeconds = live?.remainingAt(now) ?? 0;
    desks.add(
      _DeskItem(
        id: id,
        name: row['name']?.toString() ?? '台桌',
        gameName: gameMap?['name']?.toString() ?? known?.name ?? '',
        gameType: type,
        gamePosition:
            parseJsonInt(gameMap?['position']) ?? known?.position ?? 1 << 20,
        position: parseJsonInt(row['position']) ?? 0,
        minBet: parseJsonInt(row['min_bet']) ?? 0,
        maxBet: parseJsonInt(row['max_bet']) ?? 0,
        resultCount: roundResults.length,
        results: List.unmodifiable(roundResults),
        status: status,
        statusLabel: _statusLabel(status, remainingSeconds),
        shuffling: deskIsShuffling(row),
        remainingSeconds: status == 'betting' ? remainingSeconds : 0,
        bettingSeconds: status == 'betting'
            ? live?.initialBettingDuration ?? 0
            : 0,
      ),
    );
  }
  desks.sort((a, b) {
    final byGame = a.gamePosition.compareTo(b.gamePosition);
    if (byGame != 0) return byGame;
    return a.position.compareTo(b.position);
  });
  return desks;
}

String _statusLabel(String? status, int seconds) {
  final label = switch (status) {
    'betting' => '开始下注',
    'dealing' => '停止下注',
    'finished' || 'active' => '等待开局',
    _ => '等待开局',
  };
  if (status == 'betting' && seconds > 0) return '$label $seconds';
  return label;
}
