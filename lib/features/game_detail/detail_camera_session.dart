import 'dart:async';

import 'camera_playback.dart';
import 'camera_views.dart';
import 'detail_orientation.dart';

/// Page-owned camera selection and landscape-video session.
///
/// The Detail page remains responsible for desk loading, setState, limits,
/// leftover fullscreen layout flags, navigation, and when a successful switch
/// commits. This object only tracks the camera picture and orientation lock.
class DetailCameraSession {
  DetailCameraSession({DetailOrientationLock? orientation})
    : orientation = orientation ?? DetailOrientationLock();

  final DetailOrientationLock orientation;

  DeskCameraView view = DeskCameraView.fullTable;
  bool menuOpen = false;
  bool landscapeVideo = false;

  bool get orientationLandscape => orientation.landscape;

  bool get shouldExitLandscapeBeforeLeave =>
      landscapeVideo || orientation.landscape;

  void toggleMenu() {
    menuOpen = !menuOpen;
  }

  /// Applies a camera-row label.
  ///
  /// Returns `true` when the label is `全屏` and the page should enter
  /// landscape video. Regular cameras change [view] and leave the menu open.
  bool selectOption(String label) {
    final next = cameraViewForLabel(label);
    if (next == null) return false;
    if (next == DeskCameraView.fullscreen) return true;
    view = next;
    return false;
  }

  CameraPlayback resolvePlayback({
    required Iterable<Map<String, dynamic>> cameras,
    required int deskId,
    required String apiBaseUrl,
  }) {
    final camera = cameraForDeskView(
      cameras: cameras,
      deskId: deskId,
      view: view,
    );
    if (camera == null) return const CameraPlayback.none();
    return resolveCameraPlayback(apiBaseUrl: apiBaseUrl, camera: camera);
  }

  /// Successful switch restores portrait before the page commits the new desk.
  void restorePortraitForSuccessfulSwitch() {
    if (orientation.landscape) unawaited(orientation.restorePortrait());
  }

  /// Successful switch resets the destination desk to the default camera.
  void resetAfterSuccessfulSwitch() {
    menuOpen = false;
    view = DeskCameraView.fullTable;
    landscapeVideo = false;
  }

  /// Marks landscape UI. Returns false when landscape video is already active.
  bool beginEnterLandscape() {
    if (landscapeVideo) return false;
    landscapeVideo = true;
    menuOpen = false;
    return true;
  }

  Future<void> lockLandscapeOrientation() => orientation.enterLandscape();

  /// Clears landscape UI flags. Matches the previous mounted check on exit.
  bool beginExitLandscape({required bool pageMounted}) {
    final leaving = landscapeVideo || orientation.landscape;
    if (pageMounted && leaving) {
      landscapeVideo = false;
      menuOpen = false;
      return true;
    }
    return false;
  }

  Future<void> restorePortraitIfLocked() async {
    if (orientation.landscape) await orientation.restorePortrait();
  }

  void restorePortraitOnDispose() {
    if (orientation.landscape) unawaited(orientation.restorePortrait());
  }
}
