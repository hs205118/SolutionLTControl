from app import create_app
from tests.conftest import TEST_CONFIG


def test_openapi_json_lists_api_routes(client):
    response = client.get('/openapi.json')

    assert response.status_code == 200
    data = response.get_json()
    assert data['openapi'] == '3.0.3'
    assert '/api/auth/login' in data['paths']
    assert '/api/dataSync/collection/upload' in data['paths']


def test_swagger_ui_page_is_available(client):
    response = client.get('/swagger')

    assert response.status_code == 200
    assert b'SwaggerUIBundle' in response.data


def test_api_docs_can_be_disabled():
    config = dict(TEST_CONFIG)
    config.update({
        'API_DOCS_ENABLED': False,
        'RELAY_TCP_PORT': 0,
        'DEBUG_RECEIVER_ENABLED': False,
        'DEBUG_RECEIVER_TCP_PORT': 0,
    })
    app = create_app(test_config=config)

    with app.test_client() as client:
        assert client.get('/swagger').status_code == 404
        assert client.get('/api/docs').status_code == 404
        assert client.get('/openapi.json').status_code == 404
