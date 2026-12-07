# ChatGPT plan provider prototype

Separate from the existing API-key provider. This package models the documented
open-source OAuth request and one-shot callback parsing. It sends no network
requests and stores no credentials. Tests use synthetic fixture values.

Before connecting to the app: prove the loopback callback with a system browser
on a signed iPhone build; generate fresh state, nonce and PKCE with the OS RNG;
validate the signed ID token against the official JWKS; consent-check the returned
scope; then vault credentials in device-only Keychain and test one Responses
stream against a permitted model. Deny cross-origin redirects and never feed
credentials to a tool or the app's existing provider fallback. Eligible requests
use the ChatGPT plan allowance; account-level credit use must stay off for a
no-extra-credit test. This package is not a working provider yet.

Docs: https://developers.openai.com/siwc/token-sharing-open-source
