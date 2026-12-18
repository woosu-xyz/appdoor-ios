//
//  InstallSource.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation

/// Where this install came from, per person — classified by the AppDoor server
/// from fixed signals only: an AppDoor link click (click id carried through the
/// iOS clipboard / Play Install Referrer), the Google Play Install Referrer, and
/// Apple's AdServices token. Fingerprint matches never set it.
///
/// Same shape on Android. Contract: docs/install-source.md in the AppDoor repo.
/// Values are strings so a newer server can add a source without breaking older SDKs.
public struct InstallSource: Codable, Equatable {
    /// invite · appdoor_link · meta · google_ads · naver_gfa · apple_search_ads ·
    /// play_organic · play_other · unknown (constants below)
    public let source: String

    /// Which signal decided it: link_click · play_referrer · meta_referrer · apple_ads · none
    public let method: String

    /// Apple's attribution record wasn't ready at install time; the server asks
    /// again within seconds. Call `AppDoor.shared.refreshInstallSource()` later.
    public let pending: Bool

    /// click = tapped the link / ad, then installed · view = only saw the ad
    /// (Meta view-through, Apple Search Ads impression) · nil = unknown or organic
    public let engagement: String?

    /// Meta: campaign · Apple Search Ads: campaignId
    public let campaignId: String?
    public let campaignName: String?
    /// Meta: ad set · Apple Search Ads: adGroupId
    public let adSetId: String?
    public let adSetName: String?
    /// Meta: ad · Apple Search Ads: adId
    public let adId: String?
    public let adName: String?
    /// Apple Search Ads keyword id
    public let keywordId: String?
    /// Google Ads click id from the Play referrer
    public let gclid: String?
    /// Meta placement platform (facebook, instagram, …)
    public let publisherPlatform: String?
    /// UTM of the link click or the Play referrer
    public let utm: UTMParameters?

    /// Set for invite / appdoor_link
    public let linkId: String?
    /// Short code of the link (link.nelloom.app/<linkCode>)
    public let linkCode: String?
    /// The link's kind as its creator set it: invite · campaign · share
    public let linkKind: String?
    public let clickId: String?
    /// ISO-8601 time of the link click / ad tap
    public let clickedAt: String?

    /// Apple Search Ads: Apple's `conversionType` as is — `Download` (first
    /// download) · `Redownload` (deleted, then downloaded again) · `PreOrder`.
    /// Count new installs with `Download`.
    public let conversionType: String?
    /// Apple Search Ads: Apple's `claimType` as is — `Click` · `Impression`
    /// (`engagement` is this reduced to click · view)
    public let claimType: String?
    /// Apple Search Ads: Apple's `countryOrRegion` — the campaign's country or region (e.g. KR)
    public let countryOrRegion: String?
    /// The App Store environment the iOS app reported (`AppTransaction.environment`
    /// raw value): Production · Sandbox (TestFlight, development builds) · Xcode.
    /// Anything but Production is a test install and is never `apple_search_ads`.
    /// Nil when not reported (SDK before 2.2, Android, couldn't read).
    public let appStoreEnvironment: String?

    // MARK: - Source names

    public static let invite = "invite"
    public static let appdoorLink = "appdoor_link"
    public static let meta = "meta"
    public static let googleAds = "google_ads"
    public static let naverGfa = "naver_gfa"
    public static let appleSearchAds = "apple_search_ads"
    public static let playOrganic = "play_organic"
    public static let playOther = "play_other"
    public static let unknown = "unknown"

    // MARK: - Methods

    public static let methodLinkClick = "link_click"
    public static let methodPlayReferrer = "play_referrer"
    public static let methodMetaReferrer = "meta_referrer"
    public static let methodAppleAds = "apple_ads"
    public static let methodNone = "none"

    // MARK: - Engagement

    public static let engagementClick = "click"
    public static let engagementView = "view"

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case source, method, pending, engagement
        case campaignId, campaignName, adSetId, adSetName, adId, adName
        case keywordId, gclid, publisherPlatform, utm
        case linkId, linkCode, linkKind, clickId, clickedAt
        case conversionType, claimType, countryOrRegion, appStoreEnvironment
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(String.self, forKey: .source)
        method = try c.decodeIfPresent(String.self, forKey: .method) ?? "none"
        pending = try c.decodeIfPresent(Bool.self, forKey: .pending) ?? false
        engagement = try c.decodeIfPresent(String.self, forKey: .engagement)
        campaignId = try c.decodeIfPresent(String.self, forKey: .campaignId)
        campaignName = try c.decodeIfPresent(String.self, forKey: .campaignName)
        adSetId = try c.decodeIfPresent(String.self, forKey: .adSetId)
        adSetName = try c.decodeIfPresent(String.self, forKey: .adSetName)
        adId = try c.decodeIfPresent(String.self, forKey: .adId)
        adName = try c.decodeIfPresent(String.self, forKey: .adName)
        keywordId = try c.decodeIfPresent(String.self, forKey: .keywordId)
        gclid = try c.decodeIfPresent(String.self, forKey: .gclid)
        publisherPlatform = try c.decodeIfPresent(String.self, forKey: .publisherPlatform)
        utm = try c.decodeIfPresent(UTMParameters.self, forKey: .utm)
        linkId = try c.decodeIfPresent(String.self, forKey: .linkId)
        linkCode = try c.decodeIfPresent(String.self, forKey: .linkCode)
        linkKind = try c.decodeIfPresent(String.self, forKey: .linkKind)
        clickId = try c.decodeIfPresent(String.self, forKey: .clickId)
        clickedAt = try c.decodeIfPresent(String.self, forKey: .clickedAt)
        conversionType = try c.decodeIfPresent(String.self, forKey: .conversionType)
        claimType = try c.decodeIfPresent(String.self, forKey: .claimType)
        countryOrRegion = try c.decodeIfPresent(String.self, forKey: .countryOrRegion)
        appStoreEnvironment = try c.decodeIfPresent(String.self, forKey: .appStoreEnvironment)
    }

    public init(
        source: String,
        method: String = "none",
        pending: Bool = false,
        engagement: String? = nil,
        campaignId: String? = nil,
        campaignName: String? = nil,
        adSetId: String? = nil,
        adSetName: String? = nil,
        adId: String? = nil,
        adName: String? = nil,
        keywordId: String? = nil,
        gclid: String? = nil,
        publisherPlatform: String? = nil,
        utm: UTMParameters? = nil,
        linkId: String? = nil,
        linkCode: String? = nil,
        linkKind: String? = nil,
        clickId: String? = nil,
        clickedAt: String? = nil,
        conversionType: String? = nil,
        claimType: String? = nil,
        countryOrRegion: String? = nil,
        appStoreEnvironment: String? = nil
    ) {
        self.source = source
        self.method = method
        self.pending = pending
        self.engagement = engagement
        self.campaignId = campaignId
        self.campaignName = campaignName
        self.adSetId = adSetId
        self.adSetName = adSetName
        self.adId = adId
        self.adName = adName
        self.keywordId = keywordId
        self.gclid = gclid
        self.publisherPlatform = publisherPlatform
        self.utm = utm
        self.linkId = linkId
        self.linkCode = linkCode
        self.linkKind = linkKind
        self.clickId = clickId
        self.clickedAt = clickedAt
        self.conversionType = conversionType
        self.claimType = claimType
        self.countryOrRegion = countryOrRegion
        self.appStoreEnvironment = appStoreEnvironment
    }
}

/// Body of POST /api/sdk/v1/install/{installId}/apple-ads-token — the AdServices
/// token the first launch couldn't read, delivered on a later launch
struct DeferredAppleAdsToken: Encodable {
    let adServicesToken: String
    let appStoreEnvironment: String?

    enum CodingKeys: String, CodingKey {
        case adServicesToken, appStoreEnvironment
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(adServicesToken, forKey: .adServicesToken)
        try c.encodeIfPresent(appStoreEnvironment, forKey: .appStoreEnvironment)
    }
}

/// Response of POST /api/sdk/v1/install/{installId}/apple-ads-token
struct DeferredAppleAdsTokenResponse: Decodable {
    let installId: String
    let installSource: InstallSource?
    /// Apple had no answer yet (or the token was refused) — send a fresh token on a later launch
    let retry: Bool

    enum CodingKeys: String, CodingKey {
        case installId, installSource, retry
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        installId = try c.decode(String.self, forKey: .installId)
        installSource = try? c.decodeIfPresent(InstallSource.self, forKey: .installSource)
        retry = try c.decodeIfPresent(Bool.self, forKey: .retry) ?? false
    }
}

/// Body of POST /api/sdk/v1/install/{installId}/app-store-environment — the App
/// Store environment the first launch couldn't read, or why it still can't be read
struct DeferredAppStoreEnvironment: Encodable {
    let appStoreEnvironment: String?
    let appStoreEnvironmentError: String?

    init(_ read: AppStoreEnvironmentRead) {
        appStoreEnvironment = read.environment
        appStoreEnvironmentError = read.environment == nil ? read.failure : nil
    }

    enum CodingKeys: String, CodingKey {
        case appStoreEnvironment, appStoreEnvironmentError
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(appStoreEnvironment, forKey: .appStoreEnvironment)
        try c.encodeIfPresent(appStoreEnvironmentError, forKey: .appStoreEnvironmentError)
    }
}

/// Response of POST /api/sdk/v1/install/{installId}/app-store-environment
struct DeferredAppStoreEnvironmentResponse: Decodable {
    let installId: String
    let installSource: InstallSource?
    /// The environment the server holds for this install — nil while it doesn't know it
    let appStoreEnvironment: String?

    enum CodingKeys: String, CodingKey {
        case installId, installSource, appStoreEnvironment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        installId = try c.decode(String.self, forKey: .installId)
        installSource = try? c.decodeIfPresent(InstallSource.self, forKey: .installSource)
        appStoreEnvironment = try? c.decodeIfPresent(String.self, forKey: .appStoreEnvironment)
    }
}

/// Response of GET /api/sdk/v1/install/{installId}/source
struct InstallSourceResponse: Decodable {
    let installId: String
    let installSource: InstallSource?

    enum CodingKeys: String, CodingKey {
        case installId, installSource
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        installId = try c.decode(String.self, forKey: .installId)
        installSource = try? c.decodeIfPresent(InstallSource.self, forKey: .installSource)
    }
}
