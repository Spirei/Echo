import AppKit

/// Bundled website marks are selected only for their known domains and subdomains.
enum WebsiteLogoLibrary {
    private static let domains: [String: String] = [
        "adguard.com": "adguard", "adobe.com": "adobe",
        "alibabacloud.com": "alibabacloud", "aliyun.com": "alibabacloud",
        "alipay.com": "alipay", "alistgo.com": "alist", "alist.nn.ci": "alist",
        "amazon.com": "amazon", "amazon.co.uk": "amazon", "amazon.co.jp": "amazon",
        "apple.com": "apple", "baidu.com": "baidu", "bilibili.com": "bilibili", "b23.tv": "bilibili",
        "bitwarden.com": "bitwarden", "chatgpt.com": "chatgpt", "openai.com": "chatgpt",
        "claude.ai": "claude", "anthropic.com": "claude", "cloudflare.com": "cloudflare",
        "discord.com": "discord", "discord.gg": "discord", "docker.com": "docker",
        "dropbox.com": "dropbox", "emby.media": "emby", "facebook.com": "facebook",
        "figma.com": "figma", "gitee.com": "gitee", "github.com": "github",
        "gitlab.com": "gitlab", "gmail.com": "gmail", "mail.google.com": "gmail",
        "google.com": "google", "google.co.uk": "google", "google.com.hk": "google", "google.co.jp": "google",
        "home-assistant.io": "homeassistant", "icloud.com": "icloud",
        "instagram.com": "instagram", "jellyfin.org": "jellyfin", "linkedin.com": "linkedin",
        "microsoft.com": "microsoft", "microsoftonline.com": "microsoft",
        "live.com": "microsoft", "outlook.com": "microsoft", "office.com": "microsoft",
        "office365.com": "microsoft", "netflix.com": "netflix", "notion.so": "notion",
        "notion.com": "notion", "paypal.com": "paypal", "pinterest.com": "pinterest",
        "plex.tv": "plex", "pocketcasts.com": "pocketcasts", "proton.me": "protonmail",
        "protonmail.com": "protonmail", "qnap.com": "qnap", "reddit.com": "reddit",
        "slack.com": "slack", "spotify.com": "spotify", "stackoverflow.com": "stackoverflow",
        "steamcommunity.com": "steam", "steampowered.com": "steam", "stripe.com": "stripe",
        "synology.com": "synology", "tailscale.com": "tailscale", "taobao.com": "taobao",
        "telegram.org": "telegram", "t.me": "telegram", "tiktok.com": "tiktok",
        "trakt.tv": "trakt", "twitch.tv": "twitch", "vimeo.com": "vimeo",
        "wechat.com": "wechat", "weixin.qq.com": "wechat", "whatsapp.com": "whatsapp",
        "wikipedia.org": "wikipedia", "x.com": "x", "twitter.com": "x",
        "xiaohongshu.com": "xiaohongshu", "yahoo.com": "yahoo", "youtube.com": "youtube",
        "youtu.be": "youtube", "zoom.us": "zoom", "zoom.com": "zoom"
    ]

    static func assetName(for host: String?) -> String? {
        guard let host else { return nil }
        var domain = host.lowercased()
        if domain.hasSuffix(".") { domain.removeLast() }
        while !domain.isEmpty {
            if let slug = domains[domain] { return "site-" + slug }
            guard let separator = domain.firstIndex(of: ".") else { return nil }
            domain = String(domain[domain.index(after: separator)...])
        }
        return nil
    }

    @MainActor private static let cache = NSCache<NSString, NSImage>()

    @MainActor static func image(for host: String?) -> NSImage? {
        guard let name = assetName(for: host) else { return nil }
        if let image = cache.object(forKey: name as NSString) { return image }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "WebsiteLogos")
                ?? Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}
