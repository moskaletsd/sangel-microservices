import http from 'k6/http';
import { check } from 'k6';
import exec from 'k6/execution';
import { Rate } from 'k6/metrics';
import { profiles } from './profiles.js';

const profile = __ENV.PROFILE || 'smoke';
const origin = (__ENV.BASE_URL || 'http://api-gateway:3000').replace(/\/$/, '');
if (!Object.prototype.hasOwnProperty.call(profiles, profile)) throw Error('Unknown PROFILE');
if (!/^http:\/\/(api-gateway:3000|localhost:13010|127\.0\.0\.1:13010)$/.test(origin)) {
  throw Error('Use only the disposable Compose project');
}
const intensive = ['load', 'stress'].includes(profile);
if (intensive && __ENV.ISOLATED !== '1') throw Error('Confirm the isolated test quota with ISOLATED=1');

const page = d => Array.isArray(d?.data) && Number.isInteger(d?.pagination?.total);
const hasToken = d => typeof d?.tokens?.access_token === 'string' && d.tokens.access_token.length > 0;
const routes = {
  categories: { path: '/categories', valid: Array.isArray },
  companies: { path: '/companies', valid: page },
  services: { path: '/services', valid: page },
  profile: { path: '/profile', role: 'user', valid: d => Number.isInteger(d?.id) },
  requests: { path: '/me/requests', role: 'user', valid: page },
  activity: {
    path: '/admin/reports/activity?period=week', role: 'admin',
    valid: d => Number.isInteger(d?.totals?.requests) && Array.isArray(d?.top_companies),
  },
  login: { method: 'POST', path: '/auth/login', valid: hasToken },
  update: { method: 'PUT', path: '/profile', role: 'user', valid: d => d?.middle_name === 'K6' },
};
const endpoints = Object.keys(routes);
// Interleave 15 reads, 2 logins and 3 updates per 20 scheduled iterations.
const mix = [
  'categories', 'services', 'login', 'requests', 'companies',
  'services', 'update', 'categories', 'profile', 'services',
  'companies', 'activity', 'login', 'update', 'requests',
  'profile', 'companies', 'services', 'update', 'categories',
];
const errors = new Rate('api_errors');
const thresholds = {
  api_errors: [intensive ? 'rate<0.01' : 'rate==0'],
  http_req_failed: [intensive ? 'rate<0.01' : 'rate==0'],
};
if (profile !== 'smoke') thresholds.dropped_iterations = ['count==0'];
if (profile === 'load') thresholds['http_reqs{phase:work}'] = ['rate>=9.9'];
for (const endpoint of endpoints) {
  const tag = '{endpoint:' + endpoint + '}';
  const share = mix.filter(id => id === endpoint).length / mix.length;
  thresholds['http_reqs' + tag] = profile === 'load'
    ? ['rate>=' + (9.9 * share).toFixed(3)] : ['count>0'];
  thresholds['api_errors' + tag] = [intensive ? 'rate<0.01' : 'rate==0'];
  if (profile === 'load') {
    thresholds['http_req_duration' + tag] = endpoint === 'login'
      ? ['p(95)<=800', 'p(99)<=1500'] : ['p(95)<=500', 'p(99)<=1000'];
  }
}

export const options = {
  scenarios: { [profile]: { ...profiles[profile], gracefulStop: '6s' } },
  thresholds,
  summaryTrendStats: ['avg', 'med', 'p(95)', 'p(99)', 'max'],
  maxRedirects: 0,
};

function request(endpoint, token, email, phase = 'work') {
  const route = routes[endpoint];
  const method = route.method || 'GET';
  const tags = { phase, endpoint: phase === 'work' ? endpoint : 'setup', name: method + ' ' + route.path };
  const headers = { Accept: 'application/json' };
  if (route.role) headers.Authorization = 'Bearer ' + token;
  let body = null;
  if (method !== 'GET') {
    headers['Content-Type'] = 'application/json';
    body = JSON.stringify(endpoint === 'login'
      ? { email, password: __ENV.TEST_PASSWORD } : { middle_name: 'K6' });
  }
  const res = http.request(method, origin + '/api/v1' + route.path, body, {
    tags, headers, timeout: '5s', responseCallback: http.expectedStatuses(200),
  });
  let data;
  if (res.status === 200) {
    try { data = res.json().data; } catch (_) { /* Invalid JSON fails the contract check. */ }
  }
  const ok = check(res, {
    [endpoint + ' HTTP 200']: r => r.status === 200,
    [endpoint + ' JSON']: () => route.valid(data),
  }, tags);
  if (phase === 'work') errors.add(!ok, tags);
  if (!ok) console.error(endpoint + ': HTTP ' + res.status + ', check failed');
  return ok ? data : null;
}

export function setup() {
  const emails = [__ENV.USER_EMAIL, __ENV.ADMIN_EMAIL];
  if (!__ENV.TEST_PASSWORD || !emails.every(s => s?.endsWith('@example.test'))) {
    throw Error('Use the disposable accounts created by scripts/seed.mjs');
  }
  const tokens = emails.map(email => request('login', null, email, 'setup')?.tokens.access_token);
  if (tokens.some(t => !t)) throw Error('Test login failed');
  return { user: tokens[0], admin: tokens[1] };
}

export default function (tokens) {
  const sequence = profile === 'smoke' ? endpoints : mix;
  const endpoint = sequence[exec.scenario.iterationInTest % sequence.length];
  request(endpoint, tokens[routes[endpoint].role], __ENV.USER_EMAIL);
}
