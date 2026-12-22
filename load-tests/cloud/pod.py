"""Render a bounded k6 Pod manifest. Pipe to kubectl create -f -."""
import json
import pathlib
import sys

phase = sys.argv[1]
if phase not in ('before', 'after'):
    sys.exit('Expected before or after')
script = pathlib.Path(__file__).with_name('catalog.js').read_text()
print(json.dumps({
    'apiVersion': 'v1', 'kind': 'Pod',
    'metadata': {'name': 'catalog-' + phase, 'namespace': 'sangel'},
    'spec': {
        'automountServiceAccountToken': False,
        'restartPolicy': 'Never',
        'activeDeadlineSeconds': 260,
        'containers': [{
            'name': 'k6', 'image': 'grafana/k6:1.6.1',
            'command': ['sh', '-c', "k6 run --quiet --log-format=raw - <<'JS'\n" + script + "\nJS"],
            'resources': {
                'requests': {'cpu': '100m', 'memory': '96Mi'},
                'limits': {'cpu': '500m', 'memory': '256Mi'},
            },
        }],
    },
}))
