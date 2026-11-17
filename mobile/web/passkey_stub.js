// Clerk's Flutter package brings in a passkeys plugin whose web part
// expects a PasskeyAuthenticator script. The app doesn't use passkeys, so
// this placeholder satisfies its start-up check instead of loading outside
// code; using a passkey would fail politely.
window.PasskeyAuthenticator = {
  init: function () {},
  register: function () { return Promise.reject(new Error('Passkeys are not used')); },
  login: function () { return Promise.reject(new Error('Passkeys are not used')); },
  cancelCurrentAuthenticatorOperation: function () {},
  hasPasskeySupport: function () { return false; },
  isUserVerifyingPlatformAuthenticatorAvailable: function () { return Promise.resolve(false); },
  isConditionalMediationAvailable: function () { return Promise.resolve(false); },
};
