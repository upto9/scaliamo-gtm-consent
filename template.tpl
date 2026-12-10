___TERMS_OF_SERVICE___

By creating or modifying this file you agree to Google Tag Manager's Community
Template Gallery Developer Terms of Service available at
https://developers.google.com/tag-manager/gallery-tos (or such other URL as
Google may provide), as modified from time to time.


___INFO___

{
  "type": "TAG",
  "id": "cvt_temp_public_id",
  "version": 1,
  "securityGroups": [],
  "displayName": "Scaliamo Cookie Consent",
  "categories": [
    "UTILITY",
    "TAG_MANAGEMENT"
  ],
  "brand": {
    "id": "brand_dummy",
    "displayName": "Scaliamo"
  },
  "description": "Loads the Scaliamo Cookie Consent banner, sets Google Consent Mode v2 defaults to denied, updates them on the visitor's choice and pushes one dataLayer event per accepted category, to use as triggers.",
  "containerContexts": [
    "WEB"
  ]
}


___TEMPLATE_PARAMETERS___

[
  {
    "type": "TEXT",
    "name": "siteKey",
    "displayName": "Site key",
    "simpleValueType": true,
    "help": "The public key of the site, ck_…, shown in Cookie Consent, Installation tab of the site.",
    "alwaysInSummary": true,
    "valueValidators": [
      {
        "type": "NON_EMPTY"
      },
      {
        "type": "REGEX",
        "args": [
          "^ck_[0-9]{1,18}_[0-9a-f]{24}$"
        ]
      }
    ]
  },
  {
    "type": "TEXT",
    "name": "scriptVersion",
    "displayName": "Script version",
    "simpleValueType": true,
    "defaultValue": "1.9.0",
    "help": "The version of the banner script, shown in the Installation tab (1.9.0 or later: it reads the site key from its address and reloads the page when the visitor withdraws a consent).",
    "valueValidators": [
      {
        "type": "REGEX",
        "args": [
          "^(1\\.(9|[1-9][0-9]{1,2})|([2-9]|[1-9][0-9]{1,2})\\.[0-9]{1,3})\\.[0-9]{1,3}$"
        ]
      }
    ]
  },
  {
    "type": "SELECT",
    "name": "mode",
    "displayName": "Google Consent Mode",
    "macrosInSelect": false,
    "selectItems": [
      {
        "value": "basic",
        "displayValue": "Basic: Google tags fire only after the visitor accepts (use the category triggers)"
      },
      {
        "value": "advanced",
        "displayValue": "Advanced: Google tags fire at once, under denied, and wait for the update"
      }
    ],
    "simpleValueType": true,
    "defaultValue": "basic",
    "help": "Use the same mode as the site's settings in Cookie Consent (Settings tab)."
  },
  {
    "type": "TEXT",
    "name": "waitForUpdate",
    "displayName": "wait_for_update (milliseconds)",
    "simpleValueType": true,
    "defaultValue": "500",
    "enablingConditions": [
      {
        "paramName": "mode",
        "paramValue": "advanced",
        "type": "EQUALS"
      }
    ],
    "valueValidators": [
      {
        "type": "NUMBER"
      },
      {
        "type": "REGEX",
        "args": [
          "^[0-9]{1,4}$"
        ]
      }
    ]
  },
  {
    "type": "CHECKBOX",
    "name": "adsDataRedaction",
    "checkboxText": "Redact ads data while ad_storage is denied (ads_data_redaction)",
    "simpleValueType": true,
    "defaultValue": true
  },
  {
    "type": "CHECKBOX",
    "name": "urlPassthrough",
    "checkboxText": "Pass ad click information through URLs (url_passthrough)",
    "simpleValueType": true,
    "defaultValue": false
  },
  {
    "type": "CHECKBOX",
    "name": "uetDefault",
    "checkboxText": "Set the Microsoft UET default (ad_storage denied) before the UET tag",
    "simpleValueType": true,
    "defaultValue": false,
    "help": "For sites with Microsoft Advertising (UET). This sets the default only. The update after the visitor's choice is sent by the banner script when Microsoft UET is declared in the site's Services tab; otherwise, fire your UET tag on the scaliamo_consent_marketing trigger and have it send uetq.push('consent', 'update', {ad_storage: 'granted'})."
  }
]


___SANDBOXED_JS_FOR_WEB_TEMPLATE___

// Scaliamo Cookie Consent for Google Tag Manager. Fire it on "Consent Initialization - All Pages".
//
// 1. Google Consent Mode v2 defaults: every type denied except security_storage (necessary).
// 2. The banner script is loaded from app.scaliamo.com, the site key in its address.
// 3. On the visitor's choice (events consent:ready and consent:change of the script, read through
//    its public interface window.Consent), the consent state is updated and dataLayer events are
//    pushed: scaliamo_consent_ready / scaliamo_consent_update, then scaliamo_consent_<category>
//    for each category newly accepted. No identifier of the visitor is ever pushed.
// Fail closed: an invalid key, a script out of reach: the defaults stay denied.
// Withdrawal: a tag Tag Manager already ran cannot be stopped. This tag sets
// window.scaliamoConsentTagManager, and the script (1.9.0 and later) then reloads the page at every
// withdrawal: the page starts again without the withdrawn tags, with nothing for the site to add.

const setDefaultConsentState = require('setDefaultConsentState');
const updateConsentState = require('updateConsentState');
const gtagSet = require('gtagSet');
const injectScript = require('injectScript');
const callInWindow = require('callInWindow');
const copyFromWindow = require('copyFromWindow');
const setInWindow = require('setInWindow');
const createQueue = require('createQueue');
const encodeUriComponent = require('encodeUriComponent');
const getType = require('getType');
const makeInteger = require('makeInteger');
const logToConsole = require('logToConsole');

const ORIGIN = 'https://app.scaliamo.com';
const CATEGORIES = ['preferences', 'analytics', 'marketing'];
// The category each Google consent type follows (the script's own mapping, plus the two
// preference types it does not send).
const SIGNALS = [
  ['ad_storage', 'marketing'],
  ['ad_user_data', 'marketing'],
  ['ad_personalization', 'marketing'],
  ['analytics_storage', 'analytics'],
  ['functionality_storage', 'preferences'],
  ['personalization_storage', 'preferences']
];
const DIGITS = '0123456789';
const HEX = '0123456789abcdef';

function onlyOf(text, allowed) {
  if (text.length === 0) return false;
  for (let i = 0; i < text.length; i++) {
    if (allowed.indexOf(text.charAt(i)) < 0) return false;
  }
  return true;
}

function isSiteKey(value) {
  if (getType(value) !== 'string') return false;
  const parts = value.split('_');
  return parts.length === 3 && parts[0] === 'ck' && parts[1].length <= 18 &&
    onlyOf(parts[1], DIGITS) && parts[2].length === 24 && onlyOf(parts[2], HEX);
}

// A version the template can use: x.y.z, 1.9.0 or later (the reload at a withdrawal).
function isVersion(value) {
  if (getType(value) !== 'string') return false;
  const parts = value.split('.');
  if (parts.length !== 3) return false;
  for (let i = 0; i < 3; i++) {
    if (parts[i].length > 3 || !onlyOf(parts[i], DIGITS)) return false;
  }
  const major = makeInteger(parts[0]);
  return major > 1 || (major === 1 && makeInteger(parts[1]) >= 9);
}

// 1. Defaults, before anything else.
const defaults = {
  ad_storage: 'denied',
  ad_user_data: 'denied',
  ad_personalization: 'denied',
  analytics_storage: 'denied',
  functionality_storage: 'denied',
  personalization_storage: 'denied',
  security_storage: 'granted'
};
if (data.mode === 'advanced') {
  const wait = makeInteger(data.waitForUpdate);
  defaults.wait_for_update = wait >= 0 && wait <= 9999 ? wait : 500;
}
setDefaultConsentState(defaults);
setInWindow('scaliamoConsentTagManager', true, true);
gtagSet('ads_data_redaction', data.adsDataRedaction === true);
gtagSet('url_passthrough', data.urlPassthrough === true);

if (data.uetDefault === true) {
  // Microsoft's snippet: window.uetq = window.uetq || []; uetq.push('consent', 'default', {...}).
  // Only while uetq is still the queue: once UET has loaded, its default is already set.
  const uet = copyFromWindow('uetq');
  if (getType(uet) === 'undefined' || getType(uet) === 'array') {
    const uetPush = createQueue('uetq');
    uetPush('consent');
    uetPush('default');
    uetPush({ ad_storage: 'denied' });
  }
}

const dataLayerPush = createQueue('dataLayer');
// What was granted so far on this page: a category event fires once per page and acceptance.
const granted = { preferences: false, analytics: false, marketing: false };
let readySeen = false;

function choiceOf(categories) {
  const out = { necessary: true, preferences: false, analytics: false, marketing: false };
  if (getType(categories) !== 'object') return out;
  for (let i = 0; i < CATEGORIES.length; i++) {
    out[CATEGORIES[i]] = categories[CATEGORIES[i]] === true;
  }
  return out;
}

function apply(eventName, choice, decided) {
  if (decided) {
    const update = { security_storage: 'granted' };
    for (let i = 0; i < SIGNALS.length; i++) {
      update[SIGNALS[i][0]] = choice[SIGNALS[i][1]] ? 'granted' : 'denied';
    }
    updateConsentState(update);
  }
  dataLayerPush({
    event: eventName,
    scaliamo_consent: {
      decided: decided,
      necessary: true,
      preferences: choice.preferences,
      analytics: choice.analytics,
      marketing: choice.marketing
    }
  });
  const withdrawn = [];
  for (let i = 0; i < CATEGORIES.length; i++) {
    const id = CATEGORIES[i];
    if (choice[id] && !granted[id]) dataLayerPush({ event: 'scaliamo_consent_' + id });
    if (!choice[id] && granted[id]) withdrawn.push(id);
    granted[id] = choice[id];
  }
  // For the container's own use; the script reloads the page right after (scaliamoConsentTagManager).
  if (withdrawn.length) dataLayerPush({ event: 'scaliamo_consent_withdrawn', scaliamo_withdrawn: withdrawn });
}

// "ready" is pushed once per page, undecided or with the stored choice; an undecided one pushed
// first (script already on the page, choice not known yet) is completed by the decided one.
let readyDecided = false;

function onReady(current) {
  const decided = getType(current) === 'object' && getType(current.categories) === 'object';
  if (readyDecided || (readySeen && !decided)) return;
  readySeen = true;
  readyDecided = decided;
  apply('scaliamo_consent_ready', choiceOf(decided ? current.categories : null), decided);
}

function onChange(detail) {
  readySeen = true;
  readyDecided = true;
  apply('scaliamo_consent_update', choiceOf(getType(detail) === 'object' ? detail.categories : null), true);
}

// The script on the page reloads it at a withdrawal under this template (1.9.0 and later). Checked
// at every subscription: an older script in the page's HTML may have won the race with the
// injected one, which then stops at once and leaves the older one in window.Consent.
function compatible() {
  const consent = copyFromWindow('Consent');
  return getType(consent) === 'object' && getType(consent.capabilities) === 'object' &&
    consent.capabilities.tag_manager_reload === true;
}

function refuseOlder() {
  // No category event is ever pushed: the tags never fire. Remove the old script from the HTML.
  logToConsole('Scaliamo Cookie Consent: the banner script in the page is older than 1.9.0; no category event. Remove it from the HTML.');
}

function subscribe(already) {
  if (!compatible()) {
    refuseOlder();
    return false;
  }
  callInWindow('Consent.on', 'consent:change', onChange);
  callInWindow('Consent.on', 'consent:ready', onReady);
  // The script may have answered already (installed in the page too): its current choice, or,
  // without one, an undecided "ready" (its own may have gone before this tag listened).
  const current = callInWindow('Consent.get');
  if (getType(current) === 'object' || already) onReady(current);
  return true;
}

// 2. The banner script. Already on the page (installed in its HTML): only listen to it.
const existing = copyFromWindow('Consent');
if (getType(existing) === 'object') {
  if (subscribe(true)) data.gtmOnSuccess();
  else data.gtmOnFailure();
} else if (!isSiteKey(data.siteKey) || !isVersion(data.scriptVersion)) {
  logToConsole('Scaliamo Cookie Consent: invalid site key or script version; consent stays denied.');
  data.gtmOnFailure();
} else {
  const url = ORIGIN + '/static/widget/consent/v' + data.scriptVersion + '/consent.js?site=' +
    encodeUriComponent(data.siteKey);
  injectScript(url, function () {
    subscribe(false);
  }, function () {
    logToConsole('Scaliamo Cookie Consent: the banner script did not load; consent stays denied.');
  }, 'scaliamo-consent');
  // The tag is done once the defaults are set; the choice comes later, by events.
  data.gtmOnSuccess();
}


___WEB_PERMISSIONS___

[
  {
    "instance": {
      "key": {
        "publicId": "logging",
        "versionId": "1"
      },
      "param": [
        {
          "key": "environments",
          "value": {
            "type": 1,
            "string": "debug"
          }
        }
      ]
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "inject_script",
        "versionId": "1"
      },
      "param": [
        {
          "key": "urls",
          "value": {
            "type": 2,
            "listItem": [
              {
                "type": 1,
                "string": "https://app.scaliamo.com/static/widget/consent/*"
              }
            ]
          }
        }
      ]
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "access_globals",
        "versionId": "1"
      },
      "param": [
        {
          "key": "keys",
          "value": {
            "type": 2,
            "listItem": [
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "dataLayer"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false}
                ]
              },
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "uetq"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false}
                ]
              },
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "scaliamoConsentTagManager"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false}
                ]
              },
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "Consent"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false},
                  {"type": 8, "boolean": false}
                ]
              },
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "Consent.on"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false},
                  {"type": 8, "boolean": true}
                ]
              },
              {
                "type": 3,
                "mapKey": [
                  {"type": 1, "string": "key"},
                  {"type": 1, "string": "read"},
                  {"type": 1, "string": "write"},
                  {"type": 1, "string": "execute"}
                ],
                "mapValue": [
                  {"type": 1, "string": "Consent.get"},
                  {"type": 8, "boolean": true},
                  {"type": 8, "boolean": false},
                  {"type": 8, "boolean": true}
                ]
              }
            ]
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "access_consent",
        "versionId": "1"
      },
      "param": [
        {
          "key": "consentTypes",
          "value": {
            "type": 2,
            "listItem": [
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "ad_storage"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "ad_user_data"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "ad_personalization"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "analytics_storage"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "functionality_storage"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "personalization_storage"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              },
              {
                "type": 3,
                "mapKey": [{"type": 1, "string": "consentType"}, {"type": 1, "string": "read"}, {"type": 1, "string": "write"}],
                "mapValue": [{"type": 1, "string": "security_storage"}, {"type": 8, "boolean": false}, {"type": 8, "boolean": true}]
              }
            ]
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  },
  {
    "instance": {
      "key": {
        "publicId": "write_data_layer",
        "versionId": "1"
      },
      "param": [
        {
          "key": "keyPatterns",
          "value": {
            "type": 2,
            "listItem": [
              {"type": 1, "string": "ads_data_redaction"},
              {"type": 1, "string": "url_passthrough"}
            ]
          }
        }
      ]
    },
    "clientAnnotations": {
      "isEditedByUser": true
    },
    "isRequired": true
  }
]


___TESTS___

scenarios:
- name: Defaults denied and script loaded with the site key
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic', adsDataRedaction: true, urlPassthrough: false};
    mock('copyFromWindow', (key) => undefined);
    let injected;
    mock('injectScript', (url, onSuccess, onFailure, token) => { injected = url; });
    runCode(mockData);
    assertApi('setDefaultConsentState').wasCalledWith({
      ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied',
      analytics_storage: 'denied', functionality_storage: 'denied',
      personalization_storage: 'denied', security_storage: 'granted'
    });
    assertApi('gtagSet').wasCalledWith('ads_data_redaction', true);
    assertApi('gtagSet').wasCalledWith('url_passthrough', false);
    assertThat(injected).isEqualTo('https://app.scaliamo.com/static/widget/consent/v1.9.0/consent.js?site=ck_12_0123456789abcdef01234567');
    assertApi('updateConsentState').wasNotCalled();
    assertApi('setInWindow').wasCalledWith('scaliamoConsentTagManager', true, true);
    assertApi('gtmOnSuccess').wasCalled();
- name: Advanced mode waits for the update
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'advanced', waitForUpdate: '500'};
    mock('copyFromWindow', (key) => undefined);
    mock('injectScript', () => {});
    runCode(mockData);
    assertApi('setDefaultConsentState').wasCalledWith({
      ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied',
      analytics_storage: 'denied', functionality_storage: 'denied',
      personalization_storage: 'denied', security_storage: 'granted', wait_for_update: 500
    });
- name: Invalid site key fails closed, no script
  code: |-
    const mockData = {siteKey: 'ck_1_x"><script>', scriptVersion: '1.9.0', mode: 'basic'};
    mock('copyFromWindow', (key) => undefined);
    runCode(mockData);
    assertApi('setDefaultConsentState').wasCalled();
    assertApi('injectScript').wasNotCalled();
    assertApi('gtmOnFailure').wasCalled();
- name: Invalid script version fails closed
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '../../x', mode: 'basic'};
    mock('copyFromWindow', (key) => undefined);
    runCode(mockData);
    assertApi('injectScript').wasNotCalled();
    assertApi('gtmOnFailure').wasCalled();
- name: Choice of the visitor updates consent and pushes category events
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'};
    const listeners = {};
    const pushed = [];
    let loaded = false;
    mock('copyFromWindow', (key) => key === 'Consent' && loaded ? {capabilities: {tag_manager_reload: true}} : undefined);
    mock('injectScript', (url, onSuccess) => { loaded = true; onSuccess(); });
    mock('createQueue', (key) => (value) => pushed.push(value));
    mock('callInWindow', (path, event, callback) => {
      if (path === 'Consent.on') listeners[event] = callback;
      return undefined;
    });
    runCode(mockData);
    listeners['consent:ready'](null);
    listeners['consent:change']({action: 'custom', categories: {necessary: true, preferences: false, analytics: true, marketing: false}, consent_id: 'x'});
    assertApi('updateConsentState').wasCalledWith({
      security_storage: 'granted', ad_storage: 'denied', ad_user_data: 'denied',
      ad_personalization: 'denied', analytics_storage: 'granted',
      functionality_storage: 'denied', personalization_storage: 'denied'
    });
    assertThat(pushed.length).isEqualTo(3);
    assertThat(pushed[0].event).isEqualTo('scaliamo_consent_ready');
    assertThat(pushed[0].scaliamo_consent.decided).isEqualTo(false);
    assertThat(pushed[1].event).isEqualTo('scaliamo_consent_update');
    assertThat(pushed[1].scaliamo_consent.analytics).isEqualTo(true);
    assertThat(pushed[1].scaliamo_consent.consent_id).isUndefined();
    assertThat(pushed[2].event).isEqualTo('scaliamo_consent_analytics');
- name: Returning visitor gets its choice on ready, category event once
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'};
    const listeners = {};
    const pushed = [];
    let loaded = false;
    mock('copyFromWindow', (key) => key === 'Consent' && loaded ? {capabilities: {tag_manager_reload: true}} : undefined);
    mock('injectScript', (url, onSuccess) => { loaded = true; onSuccess(); });
    mock('createQueue', (key) => (value) => pushed.push(value));
    mock('callInWindow', (path, event, callback) => {
      if (path === 'Consent.on') listeners[event] = callback;
      return undefined;
    });
    runCode(mockData);
    const choice = {consent_id: 'x', categories: {necessary: true, preferences: false, analytics: false, marketing: true}};
    listeners['consent:ready'](choice);
    listeners['consent:ready'](choice);
    assertThat(pushed.length).isEqualTo(2);
    assertThat(pushed[0].event).isEqualTo('scaliamo_consent_ready');
    assertThat(pushed[1].event).isEqualTo('scaliamo_consent_marketing');
    assertApi('updateConsentState').wasCalledWith({
      security_storage: 'granted', ad_storage: 'granted', ad_user_data: 'granted',
      ad_personalization: 'granted', analytics_storage: 'denied',
      functionality_storage: 'denied', personalization_storage: 'denied'
    });
- name: Script already on the page is only listened to, ready replayed
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'};
    const listeners = {};
    const pushed = [];
    mock('copyFromWindow', (key) => key === 'Consent' ? {capabilities: {tag_manager_reload: true}} : undefined);
    mock('createQueue', (key) => (value) => pushed.push(value));
    mock('callInWindow', (path, event, callback) => {
      if (path === 'Consent.on') listeners[event] = callback;
      return undefined;
    });
    runCode(mockData);
    assertApi('injectScript').wasNotCalled();
    assertApi('callInWindow').wasCalledWith('Consent.get');
    assertThat(pushed.length).isEqualTo(1);
    assertThat(pushed[0].event).isEqualTo('scaliamo_consent_ready');
    assertThat(pushed[0].scaliamo_consent.decided).isEqualTo(false);
    listeners['consent:ready']({consent_id: 'x', categories: {necessary: true, preferences: false, analytics: true, marketing: false}});
    listeners['consent:ready'](null);
    assertThat(pushed.length).isEqualTo(3);
    assertThat(pushed[1].scaliamo_consent.decided).isEqualTo(true);
    assertThat(pushed[2].event).isEqualTo('scaliamo_consent_analytics');
- name: Script older than 1.9.0 already on the page is not used
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'};
    mock('copyFromWindow', (key) => key === 'Consent' ? {} : undefined);
    runCode(mockData);
    assertApi('injectScript').wasNotCalled();
    assertApi('callInWindow').wasNotCalled();
    assertApi('setDefaultConsentState').wasCalled();
    assertApi('gtmOnFailure').wasCalled();
- name: An older script that won the race with the injected one is not used
  code: |-
    let loaded = false;
    mock('copyFromWindow', (key) => key === 'Consent' && loaded ? {} : undefined);
    mock('injectScript', (url, onSuccess) => { loaded = true; onSuccess(); });
    runCode({siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'});
    assertApi('injectScript').wasCalled();
    assertApi('callInWindow').wasNotCalled();
- name: Script versions before 1.9.0 are refused
  code: |-
    mock('copyFromWindow', (key) => undefined);
    runCode({siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.8.0', mode: 'basic'});
    assertApi('injectScript').wasNotCalled();
    assertApi('gtmOnFailure').wasCalled();
- name: Script versions 1.10.0 and 2.0.0 are accepted
  code: |-
    let injected = [];
    mock('copyFromWindow', (key) => undefined);
    mock('injectScript', (url) => { injected.push(url); });
    runCode({siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.10.0', mode: 'basic'});
    runCode({siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '2.0.0', mode: 'basic'});
    assertThat(injected.length).isEqualTo(2);
- name: Withdrawal pushes the withdrawn categories
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic'};
    const listeners = {};
    const pushed = [];
    let loaded = false;
    mock('copyFromWindow', (key) => key === 'Consent' && loaded ? {capabilities: {tag_manager_reload: true}} : undefined);
    mock('injectScript', (url, onSuccess) => { loaded = true; onSuccess(); });
    mock('createQueue', (key) => (value) => pushed.push(value));
    mock('callInWindow', (path, event, callback) => {
      if (path === 'Consent.on') listeners[event] = callback;
      return undefined;
    });
    runCode(mockData);
    listeners['consent:change']({categories: {necessary: true, preferences: true, analytics: true, marketing: true}});
    listeners['consent:change']({action: 'withdraw', categories: {necessary: true, preferences: true, analytics: false, marketing: false}});
    const last = pushed[pushed.length - 1];
    assertThat(last.event).isEqualTo('scaliamo_consent_withdrawn');
    assertThat(last.scaliamo_withdrawn).isEqualTo(['analytics', 'marketing']);
    assertApi('updateConsentState').wasCalledWith({
      security_storage: 'granted', ad_storage: 'denied', ad_user_data: 'denied',
      ad_personalization: 'denied', analytics_storage: 'denied',
      functionality_storage: 'granted', personalization_storage: 'granted'
    });
- name: UET default only while uetq is a queue
  code: |-
    const mockData = {siteKey: 'ck_12_0123456789abcdef01234567', scriptVersion: '1.9.0', mode: 'basic', uetDefault: true};
    const queued = [];
    mock('copyFromWindow', (key) => undefined);
    mock('injectScript', () => {});
    mock('createQueue', (key) => (value) => { if (key === 'uetq') queued.push(value); });
    runCode(mockData);
    assertThat(queued.length).isEqualTo(3);
    assertThat(queued[0]).isEqualTo('consent');
    assertThat(queued[1]).isEqualTo('default');
    assertThat(queued[2]).isEqualTo({ad_storage: 'denied'});


___NOTES___

Source and issues: https://github.com/upto9/scaliamo-gtm-consent. Product: https://scaliamo.com.
