# 修改时间：2026-06-17  修改原因：补充数据同步接口输入健壮性回归测试
"""
数据同步接口健壮性测试：
- Records 必须是数组
- 上传批次过大时返回明确 JSON 错误
- PageSize 非法时返回 400 而不是 500
"""

from tests.conftest import register_and_login
from extensions import db
from models.data import (
    DataCollectionPacket,
    DataCollectionRecord,
    DataInspectionPacket,
    DataInspectionPoint,
    DataInspectionRecord,
    RawDataCollectionPacket,
    RawDataCollectionRecord,
)


def _auth_header(token: str) -> dict:
    return {'Authorization': f'Bearer {token}'}


class TestDataSyncRobustness:
    def test_record_packets_round_trip_after_second_device_login(self, client, app):
        # 时间：2026-07-16 详细注释：新增 Record+Packet 跨设备同步回归链路；
        # 影响普通采集上传、服务端子表入库和另一次登录后的分表下载，
        # 关键原因是要用数量与外键逐条比对锁定“父记录存在但只剩一条子数据”回归。
        password = 'PacketSync1234!'
        with app.app_context():
            user_code, first_token = register_and_login(client, pwd=password)

        record_uid = f'{user_code}-record'
        packet_uids = [f'{record_uid}-packet-{index}' for index in range(3)]
        uploaded = client.post(
            '/api/dataSync/collection/upload',
            json={
                'DeviceId': 'first-device',
                'Records': [{
                    'UId': record_uid,
                    'Version': 1,
                    'DataStatus': 1,
                    'MtCode': 7,
                    'MtName': 'Round trip meter',
                    'Packets': [
                        {
                            'UId': uid,
                            'Version': 1,
                            'Value': index + 0.5,
                            'DecimalPlaces': 1,
                        }
                        for index, uid in enumerate(packet_uids)
                    ],
                }],
            },
            headers=_auth_header(first_token),
        )
        assert uploaded.status_code == 200
        assert uploaded.get_json()['SuccessRecordUIds'][0]['UId'] == record_uid

        # 第二次登录代表同一账号的另一台设备，不复用首台设备的 token。
        second_login = client.post(
            '/api/auth/login',
            json={'UserCode': user_code, 'UserPwd': password},
        )
        second_token = second_login.get_json()['Token']
        records_response = client.post(
            '/api/dataSync/collectionRecords/download',
            json={'PageSize': 100},
            headers=_auth_header(second_token),
        )
        packets_response = client.post(
            '/api/dataSync/collectionPackets/download',
            json={'PageSize': 100},
            headers=_auth_header(second_token),
        )

        records = records_response.get_json()['Data']
        packets = packets_response.get_json()['Data']
        assert [item['UId'] for item in records] == [record_uid]
        assert {item['UId'] for item in packets} == set(packet_uids)
        assert {item['DataCollectionRecordUId'] for item in packets} == {record_uid}
        assert len(packets) == 3

        with app.app_context():
            assert DataCollectionRecord.query.filter_by(uid=record_uid).count() == 1
            assert DataCollectionPacket.query.filter_by(
                data_collection_record_uid=record_uid,
            ).count() == 3

    def test_report_cache_manifest_and_download_return_complete_user_reports(
            self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            db.session.add_all([
                RawDataCollectionRecord(
                    uid='cache-raw', user_code=user_code, data_status=1,
                    version=2, show_name='Raw report',
                ),
                RawDataCollectionPacket(
                    uid='cache-raw-packet', user_code=user_code,
                    raw_data_collection_record_uid='cache-raw', raw_data=b'abc',
                ),
                DataInspectionRecord(
                    uid='cache-inspection', user_code=user_code,
                    data_status=1, version=3, inspection_name='Inspection report',
                ),
                DataInspectionPoint(
                    uid='cache-point', user_code=user_code,
                    data_inspection_record_uid='cache-inspection',
                    point_name='Point A',
                ),
                DataInspectionPacket(
                    uid='cache-inspection-packet', user_code=user_code,
                    data_inspection_point_uid='cache-point', value=12.5,
                ),
            ])
            db.session.commit()

        manifest = client.post(
            '/api/dataSync/reportCache/manifest',
            json={}, headers=_auth_header(token),
        )
        manifest_data = manifest.get_json() or {}
        assert manifest.status_code == 200
        assert {
            (item['Category'], item['ServerId'], item['Version'])
            for item in manifest_data['Data']
        } == {
            ('liteCollection', 'cache-raw', '2'),
            ('inspection', 'cache-inspection', '3'),
        }

        download = client.post(
            '/api/dataSync/reportCache/download',
            json={'Items': [
                {'Category': 'liteCollection', 'ServerId': 'cache-raw'},
                {'Category': 'inspection', 'ServerId': 'cache-inspection'},
            ]},
            headers=_auth_header(token),
        )
        download_data = download.get_json() or {}
        assert download.status_code == 200
        by_category = {
            item['Summary']['Category']: item for item in download_data['Data']
        }
        assert by_category['liteCollection']['Detail']['Packets'][0]['UId'] == 'cache-raw-packet'
        inspection = by_category['inspection']['Detail']
        assert inspection['Points'][0]['UId'] == 'cache-point'
        assert inspection['Points'][0]['Packets'][0]['UId'] == 'cache-inspection-packet'

    def test_report_cache_delete_removes_server_records_and_children(
            self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            db.session.add_all([
                RawDataCollectionRecord(
                    uid='delete-cache-raw', user_code=user_code, data_status=1,
                ),
                RawDataCollectionPacket(
                    uid='delete-cache-raw-packet', user_code=user_code,
                    raw_data_collection_record_uid='delete-cache-raw',
                ),
                DataInspectionRecord(
                    uid='delete-cache-inspection', user_code=user_code,
                    data_status=1,
                ),
                DataInspectionPoint(
                    uid='delete-cache-point', user_code=user_code,
                    data_inspection_record_uid='delete-cache-inspection',
                ),
                DataInspectionPacket(
                    uid='delete-cache-packet', user_code=user_code,
                    data_inspection_point_uid='delete-cache-point',
                ),
            ])
            db.session.commit()

        response = client.post(
            '/api/dataSync/reportCache/delete',
            json={'Items': [
                {'Category': 'liteCollection', 'ServerId': 'delete-cache-raw'},
                {
                    'Category': 'inspection',
                    'ServerId': 'delete-cache-inspection',
                },
            ]},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data['TotalCount'] == 2

        with app.app_context():
            assert RawDataCollectionRecord.query.filter_by(
                uid='delete-cache-raw').first().is_deleted
            assert RawDataCollectionPacket.query.filter_by(
                uid='delete-cache-raw-packet').first().is_deleted
            assert DataInspectionRecord.query.filter_by(
                uid='delete-cache-inspection').first().is_deleted
            assert DataInspectionPoint.query.filter_by(
                uid='delete-cache-point').first().is_deleted
            assert DataInspectionPacket.query.filter_by(
                uid='delete-cache-packet').first().is_deleted

    def test_upload_records_must_be_array(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        response = client.post(
            '/api/dataSync/collection/upload',
            json={'Records': 'not-a-list'},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 400
        assert data.get('Success') is False
        assert 'Records' in data.get('Message', '')

    def test_upload_batch_too_large_returns_json_413(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        records = [{'UId': f'uid-{i}', 'Version': 1} for i in range(501)]
        response = client.post(
            '/api/dataSync/collection/upload',
            json={'Records': records},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 413
        assert data.get('Success') is False
        assert data.get('Code') == 'BATCH_TOO_LARGE'

    def test_download_invalid_page_size_returns_400(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        response = client.post(
            '/api/dataSync/collectionRecords/download',
            json={'PageSize': 'abc'},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 400
        assert data.get('Success') is False
        assert 'PageSize' in data.get('Message', '')

    def test_download_cursor_does_not_skip_same_timestamp_records(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)
            from datetime import datetime

            same_time = datetime(2026, 1, 1, 12, 0, 0)
            for uid in ('cursor-a', 'cursor-b', 'cursor-c'):
                db.session.add(DataCollectionRecord(
                    uid=uid,
                    user_code=user_code,
                    server_update_time=same_time,
                    data_status=1,
                    sync_status=1,
                    version=1,
                ))
            db.session.commit()

        first = client.post(
            '/api/dataSync/collectionRecords/download',
            json={'PageSize': 2},
            headers=_auth_header(token),
        )
        first_data = first.get_json() or {}
        assert first.status_code == 200
        assert [x['UId'] for x in first_data['Data']] == ['cursor-a', 'cursor-b']
        assert first_data['HasMore'] is True

        second = client.post(
            '/api/dataSync/collectionRecords/download',
            json={
                'PageSize': 2,
                'LastSyncTime': first_data['LastRecordTime'],
                'LastRecordUId': first_data['LastRecordUId'],
            },
            headers=_auth_header(token),
        )
        second_data = second.get_json() or {}
        assert second.status_code == 200
        assert [x['UId'] for x in second_data['Data']] == ['cursor-c']

    def test_inspection_photo_too_large_rejected(self, client, app):
        with app.app_context():
            _, token = register_and_login(client)

        oversized_photo = 'A' * (22 * 1024 * 1024)
        response = client.post(
            '/api/dataSync/inspection/upload',
            json={'Records': [{'UId': 'inspection-big-photo', 'Photo': oversized_photo}]},
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 413
        assert data.get('Code') == 'PHOTO_TOO_LARGE'

    def test_unsaved_inspection_upload_is_cached_not_persisted(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)

        response = client.post(
            '/api/dataSync/inspection/upload',
            json={
                'Records': [{
                    'UId': 'inspection-draft-cache',
                    'Version': 1,
                    'DataStatus': 0,
                    'InspectionName': 'Draft Inspection',
                    'Points': [{
                        'UId': 'inspection-draft-point',
                        'PointName': 'Point A',
                        'Packets': [{
                            'UId': 'inspection-draft-packet',
                            'Value': 12.3,
                            'ShowName': 'Draft Packet',
                        }],
                    }],
                }],
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data['CachedCount'] == 1
        assert data['NewCount'] == 0
        with app.app_context():
            assert DataInspectionRecord.query.filter_by(
                uid='inspection-draft-cache',
                user_code=user_code,
            ).first() is None

        saved = client.post(
            '/api/dataSync/inspection/upload',
            json={
                'Records': [{
                    'UId': 'inspection-draft-cache',
                    'Version': 2,
                    'DataStatus': 1,
                    'InspectionName': 'Saved Inspection',
                    'Points': [{
                        'UId': 'inspection-draft-point',
                        'PointName': 'Point A',
                    }],
                }],
            },
            headers=_auth_header(token),
        )
        saved_data = saved.get_json() or {}
        assert saved.status_code == 200
        assert saved_data['NewCount'] == 1
        with app.app_context():
            row = DataInspectionRecord.query.filter_by(
                uid='inspection-draft-cache',
                user_code=user_code,
            ).first()
            assert row is not None
            assert row.data_status == 1

    def test_upload_is_idempotent_and_higher_version_updates(self, client, app):
        with app.app_context():
            user_code, token = register_and_login(client)

        first = client.post(
            '/api/dataSync/collection/upload',
            json={'Records': [{'UId': 'idem-1', 'Version': 1, 'MtName': 'old'}]},
            headers=_auth_header(token),
        )
        first_data = first.get_json() or {}
        assert first.status_code == 200
        assert first_data['NewCount'] == 1

        duplicate = client.post(
            '/api/dataSync/collection/upload',
            json={'Records': [{'UId': 'idem-1', 'Version': 1, 'MtName': 'same'}]},
            headers=_auth_header(token),
        )
        duplicate_data = duplicate.get_json() or {}
        assert duplicate.status_code == 200
        assert duplicate_data['SkippedCount'] == 1

        newer = client.post(
            '/api/dataSync/collection/upload',
            json={'Records': [{'UId': 'idem-1', 'Version': 2, 'MtName': 'new'}]},
            headers=_auth_header(token),
        )
        newer_data = newer.get_json() or {}
        assert newer.status_code == 200
        assert newer_data['UpdatedCount'] == 1

        with app.app_context():
            row = DataCollectionRecord.query.filter_by(
                uid='idem-1',
                user_code=user_code,
            ).first()
            assert row.mt_name == 'new'
            assert row.version == 2

    def test_deleted_records_upload_marks_multiple_records_in_one_request(self, client, app):
        # 修改时间：2026-07-08  修改原因：删除同步上传改为批量事务提交，回归验证一次请求中的多条删除记录都能落库。
        with app.app_context():
            user_code, token = register_and_login(client)
            db.session.add_all([
                DataCollectionRecord(
                    uid='delete-batch-a',
                    user_code=user_code,
                    data_status=1,
                    sync_status=1,
                    version=1,
                ),
                DataCollectionRecord(
                    uid='delete-batch-b',
                    user_code=user_code,
                    data_status=1,
                    sync_status=1,
                    version=1,
                ),
            ])
            db.session.commit()

        response = client.post(
            '/api/dataSync/deletedRecords/upload',
            json={
                'Records': [
                    {'TableName': 'DataCollectionRecord', 'RecordUid': 'delete-batch-a'},
                    {'TableName': 'DataCollectionRecord', 'RecordUid': 'delete-batch-b'},
                ],
            },
            headers=_auth_header(token),
        )
        data = response.get_json() or {}
        assert response.status_code == 200
        assert data.get('Success') is True
        assert data.get('ErrorCount') == 0

        with app.app_context():
            rows = DataCollectionRecord.query.filter(
                DataCollectionRecord.uid.in_(('delete-batch-a', 'delete-batch-b'))
            ).all()
            assert len(rows) == 2
            assert all(row.is_deleted for row in rows)
