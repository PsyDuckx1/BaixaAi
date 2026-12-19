package com.socialdownloader.app

import android.net.Uri

data class SanitizedUrlResult(
    val url: String,
    val platform: String,
)

object UrlSanitizer {
    private val urlRegex = Regex(
        """https?://[^\s<>"{}|\\^`\[\]]+""",
        RegexOption.IGNORE_CASE,
    )

    private val bareSocialUrlRegex = Regex(
        """(?:^|[\s(])((?:[a-z0-9-]+\.)?(?:tiktok\.com|instagram\.com|instagr\.am|x\.com|twitter\.com|youtu\.be|youtube\.com|reddit\.com|redd\.it)/[^\s<>"{}|\\^`\[\]]+)""",
        RegexOption.IGNORE_CASE,
    )

    private val trackingParams = setOf(
        "s",
        "t",
        "igsh",
        "igshid",
        "fbclid",
        "si",
        "ref",
        "ref_src",
        "ref_url",
        "feature",
        "is_from_webapp",
        "sender_device",
        "_r",
        "_t",
        "share_id",
        "rdid",
        "share_url",
        "pp",
        "context",
        "gclid",
        "yclid",
        "mc_cid",
        "mc_eid",
        "mibextid",
        "hvrq",
        "ig_rid",
        "ig_mid",
        "tt_from",
        "u_code",
        "preview_pb",
        "sharer_language",
        "share_item_id",
        "share_app_id",
        "social_sharing",
        "checksum",
        "sec_uid",
        "sec_user_id",
        "user_id",
        "timestamp",
    )

    private val trailingPunctuation = setOf(
        '.', ',', ';', ':', '!', '?', '\'', '"', '>', ']', '}',
    )

    fun extractUrl(rawInput: String): String? {
        val trimmed = rawInput.trim()
        if (trimmed.isEmpty()) return null

        var candidate = urlRegex.find(trimmed)?.value
        if (candidate == null) {
            val bareHostPath = bareSocialUrlRegex.find(trimmed)?.groupValues?.getOrNull(1)
            if (!bareHostPath.isNullOrEmpty()) {
                candidate = "https://$bareHostPath"
            }
        }
        if (candidate == null && !trimmed.contains(Regex("\\s")) && trimmed.contains('.')) {
            candidate = "https://$trimmed"
        }
        var value: String = candidate ?: return null
        while (value.isNotEmpty()) {
            val last = value.last()
            if (last in trailingPunctuation) {
                value = value.dropLast(1)
            } else if (last == ')' && value.count { it == '(' } < value.count { it == ')' }) {
                value = value.dropLast(1)
            } else {
                break
            }
        }

        return value.ifEmpty { null }
    }

    fun sanitize(rawInput: String): String? {
        val extracted = extractUrl(rawInput) ?: return null
        val uri = runCatching { Uri.parse(extracted) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        val host = uri.host ?: return null
        if (host.isEmpty() || (scheme != "http" && scheme != "https")) {
            return null
        }

        val builder = uri.buildUpon().scheme(scheme).clearQuery()
        for (paramName in uri.queryParameterNames) {
            val lower = paramName.lowercase()
            if (isTrackingParam(lower)) continue
            val values = uri.getQueryParameters(paramName)
            if (values.isEmpty()) {
                builder.appendQueryParameter(paramName, "")
            } else {
                for (value in values) {
                    builder.appendQueryParameter(paramName, value)
                }
            }
        }

        return builder.build().toString()
    }

    fun detectPlatform(url: String): String {
        val host = runCatching { Uri.parse(url).host?.lowercase() }.getOrNull() ?: return "Outro"
        if (host.isEmpty()) return "Outro"

        if (matchesDomain(host, listOf("x.com", "twitter.com", "t.co", "fxtwitter.com", "vxtwitter.com", "fixupx.com"))) {
            return "X/Twitter"
        }
        if (matchesDomain(host, listOf("instagram.com", "instagr.am", "ddinstagram.com"))) {
            return "Instagram"
        }
        if (matchesDomain(host, listOf("tiktok.com"))) {
            return "TikTok"
        }
        if (matchesDomain(host, listOf("reddit.com", "redd.it", "rxddit.com"))) {
            return "Reddit"
        }
        if (matchesDomain(host, listOf("youtube.com", "youtu.be"))) {
            return "YouTube"
        }

        return "Outro"
    }

    fun parse(rawInput: String): SanitizedUrlResult? {
        val cleanUrl = sanitize(rawInput) ?: return null
        return SanitizedUrlResult(
            url = cleanUrl,
            platform = detectPlatform(cleanUrl),
        )
    }

    private fun isTrackingParam(lowerKey: String): Boolean {
        return lowerKey.startsWith("utm_") || lowerKey in trackingParams
    }

    private fun matchesDomain(host: String, domains: List<String>): Boolean {
        return domains.any { domain -> host == domain || host.endsWith(".$domain") }
    }
}
