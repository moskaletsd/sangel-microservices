"""Publish the gateway contract with the cloud origin on the static site."""
from pathlib import Path

import yaml


def on_post_build(config, **kwargs):
    target = Path(config['site_dir']) / 'openapi.yaml'
    spec = yaml.safe_load(target.read_text())
    spec['servers'] = [{'url': 'https://api.danmos.ru/api/v1', 'description': 'Yandex Cloud'}]
    target.write_text(yaml.safe_dump(spec, sort_keys=False, allow_unicode=True))
