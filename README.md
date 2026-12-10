# Scaliamo Cookie Consent — Google Tag Manager template

A tag template for Google Tag Manager (web containers) that installs the
[Scaliamo](https://scaliamo.com) Cookie Consent banner and wires it to Google Consent Mode v2.

## What it does

1. Sets the Google Consent Mode v2 defaults: every type `denied` (`ad_storage`, `ad_user_data`,
   `ad_personalization`, `analytics_storage`, `functionality_storage`, `personalization_storage`),
   except `security_storage` (`granted`, strictly necessary). In advanced mode, it also sets
   `wait_for_update` (500 ms by default).
2. Sets `ads_data_redaction` (on by default) and `url_passthrough` (off by default).
3. Optionally sets the Microsoft UET default (`ad_storage: denied`) before the UET tag runs. The update
   after the choice comes from the banner script when Microsoft UET is declared in the site's Services
   tab; otherwise, have your UET tag send `uetq.push('consent', 'update', {ad_storage: 'granted'})` on the
   `scaliamo_consent_marketing` trigger.
4. Loads the banner script from `https://app.scaliamo.com/static/widget/consent/v<version>/consent.js`
   with your site key. If the script is already on the page, it only listens to it.
5. When the visitor's choice is known (page load with a stored choice, or a new choice), it updates
   the consent state and pushes to the `dataLayer`:
   - `scaliamo_consent_ready` (once per page) or `scaliamo_consent_update` (after each choice), with
     `scaliamo_consent: {decided, necessary, preferences, analytics, marketing}`;
   - `scaliamo_consent_preferences`, `scaliamo_consent_analytics`, `scaliamo_consent_marketing`:
     once per page for each category accepted, to use as Custom Event triggers;
   - `scaliamo_consent_withdrawn` (with `scaliamo_withdrawn`, the categories withdrawn) when the visitor
     withdraws a category accepted earlier.

A tag Tag Manager already ran cannot be stopped: the template sets `window.scaliamoConsentTagManager`,
and the banner script (1.9.0 and later) then reloads the page at every withdrawal. Nothing to add.

No identifier of the visitor is pushed to the `dataLayer`.

| Category of the banner | Google consent types granted |
|---|---|
| `analytics` | `analytics_storage` |
| `marketing` | `ad_storage`, `ad_user_data`, `ad_personalization` |
| `preferences` | `functionality_storage`, `personalization_storage` |

## Installation

1. In Tag Manager, add the template (Templates › Search Gallery › “Scaliamo Cookie Consent”).
2. New tag › Scaliamo Cookie Consent. Paste the site key (`ck_…`) and the script version shown in
   Cookie Consent, Installation tab of the site (1.9.0 or later).
3. Choose the same Consent Mode (basic or advanced) as in the site's settings.
4. Trigger: **Consent Initialization - All Pages**.
5. Basic mode: fire your Google and other tracking tags on the Custom Event triggers
   `scaliamo_consent_analytics` / `scaliamo_consent_marketing`. Advanced mode: keep your Google
   tags on their usual triggers; Consent Mode holds them under `denied` until the choice.
6. Remove the banner's script tag from your page's HTML if you had pasted it, and do **not**
   neutralise the Tag Manager container (`type="text/plain"`): this template must run first.
7. Publish the container, then the banner (Cookie Consent › Publication), and test in a private window.

More information: <https://scaliamo.com>. Questions and bug reports: use the Issues tab of this repository.

## Fail closed

An invalid site key or version, or a script that does not load: the defaults stay `denied` and no
category event is pushed.

## Licence

Apache 2.0 (see `LICENSE`).
