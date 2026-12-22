import { version } from "../package.json";

/** Echo distribution destinations. Configure them when Echo's own services are ready. */
const repository = import.meta.env.PUBLIC_ECHO_REPOSITORY || "";
const repo = /^[\w.-]+\/[\w.-]+$/.test(repository) && repository.toLowerCase() !== "sinhong2011/triwarden"
  ? `https://github.com/${repository}` : "";
const supportEmail = import.meta.env.PUBLIC_ECHO_SUPPORT_EMAIL || "";

export const SITE = {
  name: "Echo",
  repo,
  version,
  download: repo ? `${repo}/releases/latest` : "",
  api: repo ? `https://api.github.com/repos/${repository}` : "",
  latestDmg: repo ? `${repo}/releases/latest/download/Echo.dmg` : "",
  brew: import.meta.env.PUBLIC_ECHO_BREW_COMMAND || "",
  chromeStore: import.meta.env.PUBLIC_ECHO_CHROME_STORE || "",
  firefoxStore: import.meta.env.PUBLIC_ECHO_FIREFOX_STORE || "",
  security: repo ? `${repo}/blob/main/SECURITY.md` : "",
  privacyPath: "privacy/",
  securityPath: "security/",
  supportEmail,
  support: supportEmail ? `mailto:${supportEmail}` : "",
  googleFontsPrivacy: "https://policies.google.com/privacy",
  githubPrivacy: "https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement",
  filmLength: "1:00",
};

export const asset = (path: string) => `${import.meta.env.BASE_URL.replace(/\/$/, "")}/${path.replace(/^\//, "")}`;
