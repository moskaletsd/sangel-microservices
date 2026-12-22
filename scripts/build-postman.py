"""Generate secret-free Postman 2.1 exports from the gateway contract."""
import json
import re
from pathlib import Path

import yaml

root = Path(__file__).resolve().parents[1]
spec = yaml.safe_load((root / 'api-gateway/openapi.yaml').read_text())
output = root / 'docs/postman'
variables = {'email', 'password', 'accessToken', 'refreshToken'}
groups = {
    'user-service': 'Вход, JWT и профиль пользователя.',
    'company-service': 'Компании, категории, скидки и услуги.',
    'order-service': 'Заявки, отзывы и избранное.',
    'analytics-service': 'Отчёты и административные операции.',
}
folders = {key: {'name': key, 'description': desc, 'item': []}
           for key, desc in groups.items()}
requests = {}


def resolve(obj):
    if '$ref' in obj:
        _, _, section, name = obj['$ref'].split('/')
        return spec['components'][section][name]
    return obj


def sample(obj):
    schema = resolve(obj)
    if 'example' in schema:
        return schema['example']
    if 'enum' in schema:
        return schema['enum'][0]
    if 'properties' in schema:
        return {key: sample(val) for key, val in schema['properties'].items()
                if not val.get('readOnly')}
    if schema.get('type') == 'array':
        return [sample(schema['items'])]
    return {'integer': 1, 'number': 1, 'boolean': True}.get(schema.get('type'), 'Пример')


def service(path):
    if path.startswith('/admin/'):
        return 'analytics-service'
    if path.startswith(('/auth/', '/profile')):
        return 'user-service'
    if re.search(r'/(requests|reviews|favorites)(/|$)', path):
        return 'order-service'
    return 'company-service'


def variable(match):
    variables.add(match[1])
    return '{{' + match[1] + '}}'


def export(name, data):
    (output / name).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')


for path, operations in spec['paths'].items():
    for method, op in operations.items():
        if method == 'parameters':
            continue
        url = re.sub(r'{(\w+)}', variable, path)
        protected = bool(op.get('security', spec['security']))
        query = [resolve(p) for p in operations.get('parameters', []) + op.get('parameters', [])]
        req = {
            'method': method.upper(),
            'description': op['summary'] + '. ' + ('Требуется JWT.' if protected else 'Публичный запрос.'),
            'url': {'raw': '{{baseUrl}}' + url, 'host': ['{{baseUrl}}'], 'path': url[1:].split('/'),
                    'query': [{'key': p['name'], 'value': str(sample(p['schema'])),
                               'disabled': not p.get('required'), 'description': p.get('description', '')}
                              for p in query if p['in'] == 'query']},
            'header': [],
        }
        if not protected:
            req['auth'] = {'type': 'noauth'}
        if 'requestBody' in op:
            body = sample(op['requestBody']['content']['application/json']['schema'])
            for field, key in [('password', 'password'), ('email', 'email'), ('refresh_token', 'refreshToken')]:
                if field in body:
                    body[field] = '{{' + key + '}}'
            req['body'] = {'mode': 'raw', 'raw': json.dumps(body, ensure_ascii=False, indent=2),
                           'options': {'raw': {'language': 'json'}}}
            req['header'].append({'key': 'Content-Type', 'value': 'application/json'})
        item = {'name': op['summary'], 'request': req, 'response': []}
        if path in ('/auth/login', '/auth/refresh'):
            item['event'] = [{'listen': 'test', 'script': {'type': 'text/javascript', 'exec': [
                'pm.test("Вход выполнен", () => pm.response.to.have.status(200));',
                'if (pm.response.code === 200) {',
                '  const tokens = pm.response.json().data.tokens || pm.response.json().data;',
                '  pm.environment.set("accessToken", tokens.access_token);',
                '  pm.environment.set("refreshToken", tokens.refresh_token);',
                '}',
            ]}}]
        if method == 'get' and path in ('/categories', '/services', '/companies', '/profile', '/auth/me'):
            denied = protected
            data = {'error': {'code': 401, 'message': 'No token provided'}} if denied else {'data': []}
            if path in ('/services', '/companies'):
                data = {'data': {'data': [], 'pagination': {'total': 0, 'page': 1, 'page_size': 20, 'total_pages': 0}}}
            item['response'].append({
                'name': '401 · Без токена' if denied else '200 · Пустой каталог',
                'originalRequest': dict(req, auth={'type': 'noauth'}),
                'status': 'Unauthorized' if denied else 'OK', 'code': 401 if denied else 200,
                'header': [{'key': 'Content-Type', 'value': 'application/json'}],
                'body': json.dumps(data, ensure_ascii=False, indent=2),
            })
        folders[service(path)]['item'].append(item)
        requests[method, path] = item

flow = {'name': 'E2E · Вход и просмотр каталога',
        'description': 'Задайте email и password тестового пользователя локально. Запустите папку по порядку.',
        'item': [requests['post', '/auth/login'], requests['get', '/profile'], requests['get', '/categories']]}
smoke = {'name': 'Cloud · Проверка API без учётных данных',
         'description': 'Выберите Sangel cloud и запустите папку целиком. Запросы не изменяют данные.',
         'item': []}
for path, code, check in [
    ('/categories', 200, 'pm.expect(pm.response.json().data).to.be.an("array");'),
    ('/profile', 401, 'pm.expect(pm.response.json().error.code).to.eql(401);'),
]:
    item = json.loads(json.dumps(requests['get', path]))
    item['request']['auth'] = {'type': 'noauth'}
    item['request']['description'] = f'Проверка без токена. Ожидается HTTP {code}.'
    item['name'] = f'GET {path} · {code}'
    item['event'] = [{'listen': 'test', 'script': {'type': 'text/javascript', 'exec': [
        f'pm.test("HTTP {code}", () => pm.response.to.have.status({code}));',
        'pm.test("Структура ответа", () => { ' + check + ' });',
    ]}}]
    smoke['item'].append(item)

export('Sangel.postman_collection.json', {
    'info': {'name': 'Sangel Marketplace API',
             'description': 'API маркетплейса охранных услуг. Для Yandex Cloud выберите Sangel cloud. Начните со списка категорий. Используйте учётные данные только локально или через HTTPS.',
             'schema': 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json'},
    'auth': {'type': 'bearer', 'bearer': [{'key': 'token', 'value': '{{accessToken}}', 'type': 'string'}]},
    'item': [smoke, flow, *folders.values()],
})
for name, origin in [('cloud', 'https://api.danmos.ru'), ('local', 'http://localhost:3000'), ('vps', 'http://72.56.22.182')]:
    values = {'baseUrl': origin + '/api/v1', **dict.fromkeys(sorted(variables), '')}
    export(name + '.postman_environment.json', {
        'name': 'Sangel ' + name, '_postman_variable_scope': 'environment',
        'values': [{'key': k, 'value': v, 'enabled': True} for k, v in values.items()],
    })


def render_reference():
    """Publish a readable copy of the collection without workspace access."""
    collection = json.loads((output / 'Sangel.postman_collection.json').read_text())
    lines = ['# Справочник коллекции Postman', '',
             'Страница сформирована из [экспорта Postman](postman/Sangel.postman_collection.json). '
             '[Настройка окружения и запуск](postman.md).', '']
    for group in collection['item']:
        lines.extend(['## ' + group['name'], '', group['description'], ''])
        for item in group['item']:
            req = item['request']
            lines.extend(['### ' + item['name'], '',
                          '`' + req['method'] + ' ' + req['url']['raw'] + '`', '',
                          req['description'], ''])
            if req['url']['query']:
                lines.extend(['Параметры запроса — ' + ', '.join(
                    '`' + p['key'] + '`' for p in req['url']['query']) + '.', ''])
            if 'body' in req:
                lines.extend(['```json', req['body']['raw'], '```', ''])
            for example in item['response']:
                lines.extend(['**' + example['name'] + '**', '',
                              '```json', example['body'], '```', ''])
    (output.parent / 'reference.md').write_text('\n'.join(lines).rstrip() + '\n')


render_reference()
