import AppKit

/// Bundled website marks are selected only for their known domains and subdomains.
enum WebsiteLogoLibrary {
    private static let domains: [String: String] = [
        "10jqka.com.cn": "tonghuashun", "115.com": "115",
        "1password.ca": "1password", "1password.com": "1password",
        "1password.eu": "1password", "adguard.com": "adguard",
        "adobe.com": "adobe", "adyen.com": "adyen",
        "airbnb.cn": "airbnb", "airbnb.com": "airbnb",
        "airtable.com": "airtable", "alibabacloud.com": "alibabacloud",
        "aliexpress.com": "aliexpress", "aliexpress.ru": "aliexpress",
        "aliexpress.us": "aliexpress", "alipay.com": "alipay",
        "alist.nn.ci": "alist", "alistgo.com": "alist",
        "aliyun.com": "alibabacloud", "amazon.co.jp": "amazon",
        "amazon.co.uk": "amazon", "amazon.com": "amazon",
        "americanexpress.com": "americanexpress", "amex.com": "americanexpress",
        "anthropic.com": "claude", "apple.com": "apple",
        "arc.net": "arc", "archiveofourown.org": "archiveofourown",
        "asana.com": "asana", "atlassian.com": "atlassian",
        "atlassian.net": "atlassian", "audiobookshelf.org": "audiobookshelf",
        "aws.amazon.com": "aws", "azure.com": "azure",
        "b23.tv": "bilibili", "backblaze.com": "backblaze",
        "baidu.com": "baidu", "bandcamp.com": "bandcamp",
        "bankofamerica.com": "bankofamerica", "bazarr.media": "bazarr",
        "behance.net": "behance", "bilibili.com": "bilibili",
        "binance.com": "binance", "binance.us": "binance",
        "bing.com": "bing", "bitbucket.org": "bitbucket",
        "bitwarden.com": "bitwarden", "bitwarden.eu": "bitwarden",
        "booking.com": "bookingdotcom", "box.com": "box",
        "brave.com": "brave", "brave.io": "brave",
        "bsky.app": "bluesky", "bsky.social": "bluesky",
        "bytedance.com": "bytedance", "caddyserver.com": "caddy",
        "calendar.google.com": "googlecalendar", "calendar.proton.me": "protoncalendar",
        "calibre-web.com": "calibreweb", "canva.com": "canva",
        "chase.com": "chase", "chatgpt.com": "chatgpt",
        "chrome.com": "googlechrome", "chrome.google.com": "googlechrome",
        "chromewebstore.google.com": "chromewebstore", "claude.ai": "claude",
        "clickup.com": "clickup", "cloud.google.com": "googlecloud",
        "cloud.tencent.com": "qcloud", "cloudflare.com": "cloudflare",
        "cloudflare.net": "cloudflare", "cloudflareaccess.com": "cloudflare",
        "cloudsmith.com": "cloudsmith", "codeberg.org": "codeberg",
        "codeium.com": "windsurf", "coinbase.com": "coinbase",
        "confluence.com": "confluence", "console.aws.amazon.com": "aws",
        "costco.com": "costco", "coursera.org": "coursera",
        "crunchyroll.com": "crunchyroll", "ctrip.com": "tripdotcom",
        "cursor.com": "cursor", "cursor.sh": "cursor",
        "dailymotion.com": "dailymotion", "dashlane.com": "dashlane",
        "datadoghq.com": "datadog", "deepseek.com": "deepseek",
        "deezer.com": "deezer", "deliveroo.co.uk": "deliveroo",
        "deliveroo.com": "deliveroo", "deluge-torrent.org": "deluge",
        "deviantart.com": "deviantart", "digitalocean.com": "digitalocean",
        "dingtalk.com": "dingtalk", "discord.com": "discord",
        "discord.gg": "discord", "disneyplus.com": "disneyplus",
        "docker.com": "docker", "docs.google.com": "googledocs",
        "docsify.js.org": "docsify", "doordash.com": "doordash",
        "douban.com": "douban", "douyin.com": "douyin",
        "dribbble.com": "dribbble", "drive.google.com": "googledrive",
        "drive.proton.me": "protondrive", "dropbox.com": "dropbox",
        "duckduckgo.com": "duckduckgo", "duolingo.com": "duolingo",
        "ea.com": "ea", "ebay.co.uk": "ebay",
        "ebay.com": "ebay", "ebay.de": "ebay",
        "edx.org": "edx", "emby.media": "emby",
        "epicgames.com": "epicgames", "etsy.com": "etsy",
        "evernote.com": "evernote", "expedia.com": "expedia",
        "expressvpn.com": "expressvpn", "facebook.com": "facebook",
        "fastmail.com": "fastmail", "fastmail.fm": "fastmail",
        "feishu.cn": "feishu", "figma.com": "figma",
        "filen.io": "filen", "firefox.com": "firefoxbrowser",
        "forgejo.org": "forgejo", "freepik.com": "freepik",
        "futuhk.com": "futu", "futunn.com": "futu",
        "geforcenow.com": "nvidia", "gemini.google.com": "googlegemini",
        "ghost.org": "ghost", "gifshow.com": "kuaishou",
        "gitbook.com": "gitbook", "gitea.com": "gitea",
        "gitea.io": "gitea", "gitee.com": "gitee",
        "github.com": "github", "githubcopilot.com": "githubcopilot",
        "gitkraken.com": "gitkraken", "gitlab.com": "gitlab",
        "gmail.com": "gmail", "godaddy.com": "godaddy",
        "gog.com": "gogdotcom", "goodreads.com": "goodreads",
        "google.co.jp": "google", "google.co.uk": "google",
        "google.com": "google", "google.com.hk": "google",
        "grafana.com": "grafana", "grafana.net": "grafana",
        "grammarly.com": "grammarly", "hbo.com": "hbo",
        "hbomax.com": "hbomax", "hetzner.com": "hetzner",
        "home-assistant.io": "homeassistant", "hostinger.com": "hostinger",
        "hotmail.com": "microsoftoutlook", "huawei.com": "huawei",
        "huaweicloud.com": "huawei", "huggingface.co": "huggingface",
        "hulu.com": "hulu", "icloud.com": "icloud",
        "iesdouyin.com": "douyin", "ikea.com": "ikea",
        "imdb.com": "imdb", "immich.app": "immich",
        "instacart.com": "instacart", "instagram.com": "instagram",
        "iqiyi.com": "iqiyi", "itch.io": "itchdotio",
        "jd.com": "jd", "jd.hk": "jd",
        "jellyfin.org": "jellyfin", "jetbrains.com": "jetbrains",
        "jira.com": "jira", "joinmastodon.org": "mastodon",
        "joplinapp.org": "joplin", "jupyter.org": "jupyter",
        "keepassxc.org": "keepassxc", "keepersecurity.com": "keeper",
        "khanacademy.org": "khanacademy", "kick.com": "kick",
        "kuaishou.com": "kuaishou", "larksuite.com": "lark",
        "lastpass.com": "lastpass", "lenovo.com": "lenovo",
        "letterboxd.com": "letterboxd", "lidarr.audio": "lidarr",
        "linear.app": "linear", "linear.com": "linear",
        "linkedin.com": "linkedin", "live.com": "microsoft",
        "longbridge.com": "longbridge", "longbridge.hk": "longbridge",
        "longportapp.com": "longbridge", "lyft.com": "lyft",
        "m365.cloud.microsoft": "microsoft365", "mail.google.com": "gmail",
        "mail.ru": "maildotru", "mailchimp.com": "mailchimp",
        "maps.app.goo.gl": "googlemaps", "maps.google.com": "googlemaps",
        "mastercard.com": "mastercard", "mastercard.us": "mastercard",
        "mastodon.online": "mastodon", "mastodon.social": "mastodon",
        "max.com": "hbomax", "medium.com": "medium",
        "meet.google.com": "googlemeet", "mega.io": "mega",
        "mega.nz": "mega", "meituan.com": "meituan",
        "meituan.net": "meituan", "mi.com": "xiaomi",
        "microsoft.com": "microsoft", "microsoft365.com": "microsoft365",
        "microsoftedge.com": "edge", "microsoftonline.com": "microsoft",
        "mistral.ai": "mistralai", "monzo.com": "monzo",
        "mozilla.org": "mozillafirefox", "mullvad.net": "mullvad",
        "music.126.net": "neteasecloudmusic", "music.163.com": "neteasecloudmusic",
        "music.apple.com": "applemusic", "n26.com": "n26",
        "namecheap.com": "namecheap", "navidrome.org": "navidrome",
        "netflix.com": "netflix", "netlify.com": "netlify",
        "nextcloud.com": "nextcloud", "nextdns.io": "nextdns",
        "nginx.com": "nginx", "nginx.org": "nginx",
        "nordvpn.com": "nordvpn", "notion.com": "notion",
        "notion.so": "notion", "npmjs.com": "npm",
        "npmjs.org": "npm", "nvidia.com": "nvidia",
        "obsidian.md": "obsidian", "office.com": "microsoft",
        "office365.com": "microsoft", "ollama.com": "ollama",
        "onedrive.com": "microsoftonedrive", "onedrive.live.com": "microsoftonedrive",
        "openai.com": "chatgpt", "openlist.team": "openlist",
        "openrouter.ai": "openrouter", "openwrt.org": "openwrt",
        "opera.com": "opera", "opnsense.org": "opnsense",
        "oppo.com": "oppo", "oracle.com": "oracle",
        "outlook.com": "microsoftoutlook", "outlook.live.com": "microsoftoutlook",
        "outlook.office.com": "microsoftoutlook", "ovh.com": "ovh",
        "ovhcloud.com": "ovh", "owncloud.com": "owncloud",
        "owncloud.org": "owncloud", "pan.baidu.com": "baidupan",
        "paperless-ngx.com": "paperlessngx", "paramountplus.com": "paramountplus",
        "pass.proton.me": "protonpass", "patreon.com": "patreon",
        "payoneer.com": "payoneer", "paypal.com": "paypal",
        "pcloud.com": "pcloud", "perplexity.ai": "perplexity",
        "pfsense.org": "pfsense", "photos.google.com": "googlephotos",
        "pi-hole.net": "pihole", "pin.it": "pinterest",
        "pinduoduo.com": "pinduoduo", "pinterest.com": "pinterest",
        "play.google.com": "googleplay", "playstation.com": "playstation",
        "plex.tv": "plex", "pocketcasts.com": "pocketcasts",
        "poe.com": "poe", "portainer.io": "portainer",
        "portal.azure.com": "azure", "postman.com": "postman",
        "primevideo.com": "primevideo", "prometheus.io": "prometheus",
        "proton.me": "protonmail", "protonmail.com": "protonmail",
        "protonpass.com": "protonpass", "protonvpn.com": "protonvpn",
        "prowlarr.com": "prowlarr", "proxmox.com": "proxmox",
        "pypi.org": "pypi", "qbittorrent.org": "qbittorrent",
        "qcloud.com": "qcloud", "qnap.com": "qnap",
        "qq.com": "qq", "quora.com": "quora",
        "qzone.qq.com": "qzone", "radarr.video": "radarr",
        "read.douban.com": "doubanread", "readarr.com": "readarr",
        "reddit.com": "reddit", "replit.com": "replit",
        "revolut.com": "revolut", "riotgames.com": "riotgames",
        "robinhood.com": "robinhood", "roblox.com": "roblox",
        "rottentomatoes.com": "rottentomatoes", "rubygems.org": "rubygems",
        "sentry.io": "sentry", "shopify.com": "shopify",
        "skype.com": "skype", "slack.com": "slack",
        "snapchat.com": "snapchat", "sogou.com": "sogou",
        "sonarr.tv": "sonarr", "soundcloud.com": "soundcloud",
        "sourceforge.net": "sourceforge", "spotify.com": "spotify",
        "squarespace.com": "squarespace", "sspai.com": "sspai",
        "stackoverflow.com": "stackoverflow", "steamcommunity.com": "steam",
        "steampowered.com": "steam", "stripe.com": "stripe",
        "substack.com": "substack", "synology.com": "synology",
        "t.me": "telegram", "tailscale.com": "tailscale",
        "taobao.com": "taobao", "target.com": "target",
        "teams.microsoft.com": "microsoftteams", "telegram.org": "telegram",
        "tencentcloud.com": "qcloud", "threads.com": "threads",
        "threads.net": "threads", "ticktick.com": "ticktick",
        "tidal.com": "tidal", "tiktok.com": "tiktok",
        "tinder.com": "tinder", "todoist.com": "todoist",
        "tradingview.com": "tradingview", "traefik.io": "traefikproxy",
        "trakt.tv": "trakt", "transferwise.com": "wise",
        "transmissionbt.com": "transmission", "trello.com": "trello",
        "trip.com": "tripdotcom", "tumblr.com": "tumblr",
        "tuta.com": "tuta", "tutanota.com": "tuta",
        "twitch.tv": "twitch", "twitter.com": "x",
        "uber.com": "uber", "ubereats.com": "uber",
        "ubiquiti.com": "ubiquiti", "ubisoft.com": "ubisoft",
        "udemy.com": "udemy", "ui.com": "ubiquiti",
        "unsplash.com": "unsplash", "v.qq.com": "tencentvideo",
        "v0.app": "v0", "v0.dev": "v0",
        "v2ex.com": "v2ex", "vault.bitwarden.eu": "bitwarden",
        "vaultwarden.org": "vaultwarden", "vercel.com": "vercel",
        "vimeo.com": "vimeo", "visa.com": "visa",
        "visa.com.cn": "visa", "vivaldi.com": "vivaldi",
        "vivo.com": "vivo", "vpn.proton.me": "protonvpn",
        "vultr.com": "vultr", "wallet.google.com": "googlewallet",
        "wasabi.com": "wasabi", "webflow.com": "webflow",
        "webmoney.ru": "webmoney", "wechat.com": "wechat",
        "weibo.cn": "sinaweibo", "weibo.com": "sinaweibo",
        "weixin.qq.com": "wechat", "westernunion.com": "westernunion",
        "whatsapp.com": "whatsapp", "wikipedia.org": "wikipedia",
        "windsurf.com": "windsurf", "wireguard.com": "wireguard",
        "wise.com": "wise", "wix.com": "wix",
        "wordpress.com": "wordpress", "wordpress.org": "wordpress",
        "x.com": "x", "xbox.com": "xbox",
        "xiaohongshu.com": "xiaohongshu", "xiaomi.com": "xiaomi",
        "xiaoyuzhoufm.com": "xiaoyuzhou", "ximalaya.com": "ximalaya",
        "yahoo.com": "yahoo", "yangkeduo.com": "pinduoduo",
        "youku.com": "youku", "youtu.be": "youtube",
        "youtube.com": "youtube", "yun.baidu.com": "baidupan",
        "zerotier.com": "zerotier", "zhihu.com": "zhihu",
        "zoho.com": "zoho", "zoho.eu": "zoho",
        "zoom.com": "zoom", "zoom.us": "zoom"
    ]

    static func assetName(for host: String?) -> String? {
        guard let host else { return nil }
        var domain = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if domain.hasSuffix(".") { domain.removeLast() }
        while !domain.isEmpty {
            if let slug = domains[domain] { return "site-" + slug }
            guard let separator = domain.firstIndex(of: ".") else { return nil }
            domain = String(domain[domain.index(after: separator)...])
        }
        return nil
    }

    @MainActor private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    // Transparent brand marks need breathing room inside a circular backing. Full-bleed app
    // artwork keeps its own background, including images with pre-rounded transparent corners.
    @MainActor private static var markInsets: [String: Bool] = [:]

    @MainActor static func requiresMarkInset(for host: String?) -> Bool {
        guard let name = assetName(for: host) else { return false }
        return markInsets[name] ?? false
    }

    private static func isTransparentMark(_ bitmap: CGImage) -> Bool {
        let rep = NSBitmapImageRep(cgImage: bitmap)
        let w = rep.pixelsWide - 1
        let h = rep.pixelsHigh - 1
        guard w > 0, h > 0 else { return false }
        let corners = [(0, 0), (w, 0), (0, h), (w, h)]
        let edges = [(w / 2, 0), (0, h / 2), (w, h / 2), (w / 2, h)]
        func transparent(_ point: (Int, Int)) -> Bool {
            (rep.colorAt(x: point.0, y: point.1)?.alphaComponent ?? 1) < 0.1
        }
        return corners.allSatisfy(transparent) && edges.filter(transparent).count >= 2
    }

    @MainActor static func image(for host: String?) -> NSImage? {
        guard let name = assetName(for: host) else { return nil }
        if let image = cache.object(forKey: name as NSString) { return image }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "WebsiteLogos")
                ?? Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url),
              let image = IconStore.thumbnail(data, maxPixels: 256),
              let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        markInsets[name] = isTransparentMark(bitmap)
        cache.setObject(image, forKey: name as NSString, cost: bitmap.bytesPerRow * bitmap.height)
        return image
    }
}
