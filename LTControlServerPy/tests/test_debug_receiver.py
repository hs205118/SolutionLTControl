"""Regression tests for the debug receiver feature gate."""


def test_debug_receiver_is_disabled_by_default(client, app):
    """默认配置下，调试接收口必须保持关闭。"""
    with app.app_context():
        app.config['DEBUG_RECEIVER_ENABLED'] = False

    response = client.get('/api/debugReceiver/messages')
    data = response.get_json() or {}

    assert response.status_code == 410
    assert data['Success'] is False
    assert 'disabled' in data['Message'].lower()


def test_debug_receiver_can_be_enabled_explicitly(client, app):
    """显式开启后，接口才允许访问，便于本地联调和测试。"""
    with app.app_context():
        app.config['DEBUG_RECEIVER_ENABLED'] = True
        app.config['DEBUG_RECEIVER_ALLOWED_ORIGINS'] = ['https://example.test']

    response = client.get(
        '/api/debugReceiver/stream',
        headers={'Origin': 'https://example.test'},
        buffered=False,
    )

    assert response.status_code == 200
    assert response.headers['Access-Control-Allow-Origin'] == 'https://example.test'
    response.close()

    with app.app_context():
        app.config['DEBUG_RECEIVER_ENABLED'] = False
