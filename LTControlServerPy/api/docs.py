import re

from flask import Blueprint, Response, abort, current_app, jsonify, request


api_docs_bp = Blueprint('api_docs', __name__)


def is_api_docs_enabled():
    try:
        from models.config import SystemConfig
        row = SystemConfig.query.filter_by(category='security_settings', key='api_docs_enabled').first()
        if row is not None:
            return str(row.value).lower() == 'true'
    except Exception:
        # Database may be unavailable during maintenance; retain the safe env default.
        pass
    return bool(current_app.config.get('API_DOCS_ENABLED', False))


@api_docs_bp.before_request
def require_docs_enabled():
    if not is_api_docs_enabled():
        abort(404)


def _converter_type(converter):
    name = converter.__class__.__name__.lower()
    if 'integer' in name:
        return {'type': 'integer'}
    if 'float' in name:
        return {'type': 'number', 'format': 'float'}
    return {'type': 'string'}


def _openapi_path(rule):
    return re.sub(r'<(?:[^:<>]+:)?([^<>]+)>', r'{\1}', rule.rule)


def _tag_for_path(path):
    parts = [part for part in path.split('/') if part]
    if len(parts) >= 2 and parts[0] == 'api':
        return parts[1]
    return parts[0] if parts else 'default'


def _operation_summary(rule, method):
    view = current_app.view_functions.get(rule.endpoint)
    doc = (getattr(view, '__doc__', '') or '').strip()
    if doc:
        return doc.splitlines()[0].strip()
    return f'{method} {rule.rule}'


def _request_body_for(method):
    if method not in {'POST', 'PUT', 'PATCH'}:
        return None
    return {
        'required': False,
        'content': {
            'application/json': {
                'schema': {
                    'type': 'object',
                    'additionalProperties': True,
                }
            }
        },
    }


def build_openapi_spec():
    paths = {}

    for rule in sorted(current_app.url_map.iter_rules(), key=lambda r: r.rule):
        if (
            rule.endpoint == 'static'
            or rule.endpoint.startswith('api_docs.')
            or not rule.rule.startswith('/api/')
        ):
            continue

        openapi_path = _openapi_path(rule)
        path_item = paths.setdefault(openapi_path, {})
        parameters = []
        for argument in sorted(rule.arguments):
            converter = rule._converters.get(argument)
            schema = _converter_type(converter) if converter is not None else {'type': 'string'}
            parameters.append({
                'name': argument,
                'in': 'path',
                'required': True,
                'schema': schema,
            })

        for method in sorted(rule.methods - {'HEAD', 'OPTIONS'}):
            operation = {
                'tags': [_tag_for_path(openapi_path)],
                'summary': _operation_summary(rule, method),
                'operationId': f'{rule.endpoint}_{method.lower()}'.replace('.', '_'),
                'parameters': parameters,
                'responses': {
                    '200': {
                        'description': 'OK',
                        'content': {
                            'application/json': {
                                'schema': {
                                    'type': 'object',
                                    'additionalProperties': True,
                                }
                            }
                        },
                    },
                    '401': {'description': 'Unauthorized'},
                    '500': {'description': 'Internal Server Error'},
                },
            }
            request_body = _request_body_for(method)
            if request_body:
                operation['requestBody'] = request_body
            path_item[method.lower()] = operation

    return {
        'openapi': '3.0.3',
        'info': {
            'title': current_app.config.get('API_DOCS_TITLE', 'LTControl Server API'),
            'version': current_app.config.get('APP_VERSION', '1.0.0'),
            'description': (
                'Generated from Flask routes. Schemas are generic unless they are '
                'documented in project markdown files.'
            ),
        },
        'servers': [{'url': request.url_root.rstrip('/')}],
        'components': {
            'securitySchemes': {
                'bearerAuth': {
                    'type': 'http',
                    'scheme': 'bearer',
                    'bearerFormat': 'JWT',
                }
            }
        },
        'security': [{'bearerAuth': []}],
        'paths': paths,
    }


@api_docs_bp.route('/openapi.json')
def openapi_json():
    return jsonify(build_openapi_spec())


@api_docs_bp.route('/swagger')
@api_docs_bp.route('/api/docs')
def swagger_ui():
    title = current_app.config.get('API_DOCS_TITLE', 'LTControl Server API')
    html = f"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{title}</title>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/swagger-ui-dist@5/swagger-ui.css">
  <style>
    body {{ margin: 0; background: #f7f7f7; }}
    .topbar {{ display: none; }}
  </style>
</head>
<body>
  <div id="swagger-ui"></div>
  <script src="https://cdn.jsdelivr.net/npm/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
  <script>
    window.onload = function() {{
      window.ui = SwaggerUIBundle({{
        url: "/openapi.json",
        dom_id: "#swagger-ui",
        deepLinking: true,
        displayRequestDuration: true,
        persistAuthorization: true
      }});
    }};
  </script>
</body>
</html>"""
    return Response(html, mimetype='text/html')


def register_api_docs(app):
    app.register_blueprint(api_docs_bp)
