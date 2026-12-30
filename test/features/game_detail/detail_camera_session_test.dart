import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/camera_views.dart';
import 'package:newsworld/features/game_detail/detail_camera_session.dart';

const _cameras = <Map<String, dynamic>>[
  {
    'id': 11,
    'desk_id': 4,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/desk4-full/index.m3u8',
  },
  {
    'id': 1,
    'desk_id': null,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/hall-1/index.m3u8',
  },
];

void main() {
  test('camera session starts on the full-table view with the menu closed', () {
    final session = DetailCameraSession();

    expect(session.view, DeskCameraView.fullTable);
    expect(session.menuOpen, isFalse);
    expect(session.landscapeVideo, isFalse);
    expect(
      session
          .resolvePlayback(
            cameras: _cameras,
            deskId: 4,
            apiBaseUrl: 'https://api.example.test/api',
          )
          .identity,
      contains('desk4-full'),
    );
  });

  test('selecting an alternate camera keeps the menu state unchanged', () {
    final session = DetailCameraSession()..toggleMenu();

    expect(session.selectOption('全景1'), isFalse);
    expect(session.view, DeskCameraView.panorama1);
    expect(session.menuOpen, isTrue);
    expect(
      session
          .resolvePlayback(
            cameras: _cameras,
            deskId: 4,
            apiBaseUrl: 'https://api.example.test/api',
          )
          .identity,
      contains('hall-1'),
    );
  });

  test('fullscreen selection asks the page to enter landscape without changing the feed', () {
    final session = DetailCameraSession()..selectOption('全景1');

    expect(session.selectOption('全屏'), isTrue);
    expect(session.view, DeskCameraView.panorama1);
    expect(
      session
          .resolvePlayback(
            cameras: _cameras,
            deskId: 4,
            apiBaseUrl: 'https://api.example.test/api',
          )
          .identity,
      contains('hall-1'),
    );
  });

  test('entering and leaving landscape updates the session flags', () {
    final session = DetailCameraSession()..toggleMenu();

    expect(session.beginEnterLandscape(), isTrue);
    expect(session.landscapeVideo, isTrue);
    expect(session.menuOpen, isFalse);
    expect(session.beginEnterLandscape(), isFalse);

    expect(session.beginExitLandscape(pageMounted: true), isTrue);
    expect(session.landscapeVideo, isFalse);
    expect(session.menuOpen, isFalse);
  });

  test('successful desk change resets the camera session', () {
    final session = DetailCameraSession()
      ..toggleMenu()
      ..selectOption('全景1')
      ..beginEnterLandscape();

    session.resetAfterSuccessfulSwitch();

    expect(session.view, DeskCameraView.fullTable);
    expect(session.menuOpen, isFalse);
    expect(session.landscapeVideo, isFalse);
    expect(
      session
          .resolvePlayback(
            cameras: _cameras,
            deskId: 4,
            apiBaseUrl: 'https://api.example.test/api',
          )
          .identity,
      contains('desk4-full'),
    );
  });

  test('a camera session is unchanged until the page commits a successful switch', () {
    final session = DetailCameraSession()..selectOption('全景1');

    expect(session.view, DeskCameraView.panorama1);
    expect(
      session
          .resolvePlayback(
            cameras: _cameras,
            deskId: 4,
            apiBaseUrl: 'https://api.example.test/api',
          )
          .identity,
      contains('hall-1'),
    );
  });
}
