'use strict';

let sentry;

function initErrorReporting(service) {
  const dsn = process.env.SENTRY_DSN?.trim();
  if (!dsn) return;

  const sdk = require('@sentry/node');
  const client = sdk.init({
    dsn,
    environment: process.env.NODE_ENV || 'development',
    defaultIntegrations: false,
    dataCollection: {
      userInfo: false,
      cookies: false,
      httpHeaders: false,
      httpBodies: [],
      urlQueryParams: false,
      stackFrameVariables: false,
      frameContextLines: 0,
    },
    initialScope: { tags: { service } },
    beforeSend(event) {
      // Error messages can contain values from requests or database records.
      for (const exception of event.exception?.values ?? []) {
        exception.value = 'Unexpected service error';
      }
      delete event.message;
      delete event.extra;
      delete event.request;
      delete event.user;
      return event;
    },
  });
  if (client?.getDsn()) sentry = sdk;
}

function reportError(error) {
  return sentry?.captureException(error);
}

async function flushErrorReporting(timeout = 2000) {
  return sentry ? sentry.flush(timeout) : true;
}

module.exports = { initErrorReporting, reportError, flushErrorReporting };
