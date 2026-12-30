import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/camera_views.dart';

void main() {
  test('scanner and manual desks get their own camera option rows', () {
    expect(cameraOptionLabels('scanner'), ['全景1', '全景2', '全台', '全屏']);
    expect(cameraOptionLabels(''), ['全景1', '全景2', '全台', '全屏']);
    expect(cameraOptionLabels('manual'), ['全景1', '全景2', '牌面', '全台', '全屏']);
  });

  test('camera options match camera number and desk, not list order', () {
    final cameras = [
      {
        'id': 9,
        'desk_id': 11,
        'camera_no': '02',
        'url': 'https://desk.example/face',
      },
      {
        'id': 1,
        'desk_id': null,
        'camera_no': '2',
        'url': 'https://hall.example/panorama-2',
      },
      {
        'id': 8,
        'desk_id': 11,
        'camera_no': '01',
        'url': 'https://desk.example/table',
      },
      {
        'id': 4,
        'desk_id': null,
        'camera_no': '01',
        'url': 'https://hall.example/panorama-1-later',
      },
      {
        'id': 2,
        'desk_id': null,
        'camera_no': '01',
        'url': 'https://hall.example/panorama-1',
      },
      {'id': 3, 'desk_id': null, 'camera_no': '03', 'url': ''},
      {
        'id': 30,
        'desk_id': 1,
        'camera_no': '01',
        'url': 'https://other-desk.example/table',
      },
    ];

    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 11,
        view: DeskCameraView.panorama1,
      )?.url,
      'https://hall.example/panorama-1',
    );
    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 11,
        view: DeskCameraView.panorama2,
      )?.url,
      'https://hall.example/panorama-2',
    );
    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 11,
        view: DeskCameraView.cardFace,
      )?.url,
      'https://desk.example/face',
    );
    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 11,
        view: DeskCameraView.fullTable,
      )?.url,
      'https://desk.example/table',
    );
    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 1,
        view: DeskCameraView.fullTable,
      )?.cameraId,
      30,
    );
    expect(
      cameraForDeskView(
        cameras: cameras,
        deskId: 11,
        view: DeskCameraView.fullscreen,
      ),
      isNull,
    );
  });
}
