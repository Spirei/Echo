import { defineConfig } from 'wxt';

// One source, three targets: Chrome/Edge/Brave (MV3 service worker), Firefox (MV3 event page) and Safari
// (bundled into EchoSafari.appex by Xcode). The version is the release tag's, passed in as ECHO_VERSION
// (scripts/build-safari-extension.sh, Publish browser extension); without it, package.json carries the current Echo version.
// Locales: `locales/*.json` → `_locales/*/messages.json` via `@wxt-dev/i18n` (browser UI language; en source of truth).
export default defineConfig({
  modules: ['@wxt-dev/module-solid', '@wxt-dev/i18n/module'],
  manifestVersion: 3,
  // Name the zips after the manifest version used for the build.
  zip: {
    artifactTemplate: '{{name}}-{{version}}-{{browser}}{{modeSuffix}}.zip',
    sourcesTemplate: '{{name}}-{{version}}-sources{{modeSuffix}}.zip',
  },
  manifest: ({ browser }) => ({
    ...(process.env.ECHO_VERSION && { version: process.env.ECHO_VERSION }),
    default_locale: 'en',
    name: '__MSG_extName__',
    description: '__MSG_extDescription__',
    icons: { 48: 'icon-48.png', 96: 'icon-96.png', 128: 'icon-128.png' },
    permissions: ['nativeMessaging', 'contextMenus', 'storage'],
    commands: {
      'fill-login': {
        suggested_key: { default: 'Ctrl+Shift+L', mac: 'Command+Shift+L' },
        description: '__MSG_cmdFillLogin__',
      },
    },
    // Stable unpacked Echo identity. Keep in sync with NativeHost.chromeExtensionID.
    ...(browser === 'chrome' && {
      key: 'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAw27VD3mzs4dx5frZoDzUDk6GDVz9u3//AR5Ds0Ad2jQpGswd4upN2AQk+1fTDB07dpZyraKajiagXypr9SeZIRZfm4AEowyssUAONPI9JobpzOqxwmLfO8ElTQ1APKgBHHixeoyUl3inFT60flfw/0WrgE7vb1mA8ooNJ4SEw7s/dRzOV8ZDJ2h5dzl34ozKhCzmaPtnaKtNEZVkkWU5ljSGA7QQ6T4T38t4bvoSt+NVEl11pjhFxvMlD3cYB8XxEsi3G5LrEtgc+UP6x8mUTbkHKTvwiv3MR4F7T2o7w8l9tc/1UhcmyZ8FOEEcRpoxRA4vzTZQhkzi+0+a1zpmPwIDAQAB',
    }),
    ...(browser === 'firefox' && {
      browser_specific_settings: {
        gecko: {
          // Permanent once published on addons.mozilla.org, and the host manifest's allowed_extensions must match it.
          id: 'echo@spire.local',
          // data_collection_permissions only exists from Firefox 140; older versions would reject the manifest.
          strict_min_version: '140.0',
          // The extension itself collects nothing; page URLs only go to the local app.
          data_collection_permissions: { required: ['none'] },
        },
      },
    }),
  }),
});
