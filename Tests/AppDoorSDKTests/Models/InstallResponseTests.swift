//
//  InstallResponseTests.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

@testable import AppDoorSDK
import XCTest

final class InstallResponseTests: XCTestCase {

    private let decoder = JSONDecoder()

    // MARK: - Tolerant deepLinkData decoding

    func testOrganicInstallWithEmptyDeepLinkDataObjectDecodesToNil() throws {
        // Older Core servers return `deepLinkData: {}` for organic installs.
        // That must decode as nil, not fail the whole response.
        let json = """
        {"installId":"c7cb4810-c9e4-4570-acd6-f38d40082801","attributed":false,
         "confidenceScore":0,"matchedFactors":[],"deepLinkData":{}}
        """.data(using: .utf8)!

        let response = try decoder.decode(InstallResponse.self, from: json)

        XCTAssertFalse(response.attributed)
        XCTAssertNil(response.deepLinkData)
    }

    func testOrganicInstallWithNullDeepLinkDataDecodesToNil() throws {
        let json = """
        {"installId":"c7cb4810-c9e4-4570-acd6-f38d40082801","attributed":false,
         "confidenceScore":0,"matchedFactors":[],"deepLinkData":null}
        """.data(using: .utf8)!

        let response = try decoder.decode(InstallResponse.self, from: json)

        XCTAssertNil(response.deepLinkData)
    }

    func testOrganicInstallWithMissingDeepLinkDataDecodesToNil() throws {
        let json = """
        {"installId":"c7cb4810-c9e4-4570-acd6-f38d40082801","attributed":false,
         "confidenceScore":0,"matchedFactors":[]}
        """.data(using: .utf8)!

        let response = try decoder.decode(InstallResponse.self, from: json)

        XCTAssertNil(response.deepLinkData)
    }

    func testAttributedInstallWithFullDeepLinkDataDecodesNormally() throws {
        let json = """
        {"installId":"id","attributed":true,"confidenceScore":95,
         "matchedFactors":["referrer"],
         "deepLinkData":{"shortCode":"abc123","deepLinkPath":"/product/1",
                         "customParameters":{"referral_code":"AB12CD34"}}}
        """.data(using: .utf8)!

        let response = try decoder.decode(InstallResponse.self, from: json)

        XCTAssertTrue(response.attributed)
        XCTAssertEqual(response.deepLinkData?.shortCode, "abc123")
        XCTAssertEqual(response.deepLinkData?.deepLinkPath, "/product/1")
        XCTAssertEqual(response.deepLinkData?.customParameters?["referral_code"], "AB12CD34")
    }

    // MARK: - Memberwise init

    func testMemberwiseInit() {
        let response = InstallResponse(
            installId: "id",
            attributed: true,
            confidenceScore: 80,
            matchedFactors: ["ip"],
            deepLinkData: DeepLinkData(shortCode: "xyz789")
        )

        XCTAssertEqual(response.installId, "id")
        XCTAssertEqual(response.deepLinkData?.shortCode, "xyz789")
    }

    // MARK: - Install source

    func testInstallSourceDecodes() throws {
        let json = """
        {"installId":"id","attributed":false,"confidenceScore":0,"matchedFactors":[],"deepLinkData":null,
         "installSource":{"source":"meta","method":"play_referrer","pending":false,
           "campaignId":"120210000000000001","campaignName":"12월 설치","adSetId":"120210000000000002","adSetName":null,
           "adId":"120210000000000003","adName":null,"keywordId":null,"gclid":null,"publisherPlatform":"instagram",
           "utm":{"source":"apps.facebook.com","medium":null,"campaign":"fb4a","term":null,"content":null},
           "linkId":null,"linkCode":null,"linkKind":null,"clickId":null,"clickedAt":null,"someFutureField":1}}
        """.data(using: .utf8)!

        let source = try XCTUnwrap(try decoder.decode(InstallResponse.self, from: json).installSource)

        XCTAssertEqual(source.source, InstallSource.meta)
        XCTAssertEqual(source.campaignId, "120210000000000001")
        XCTAssertEqual(source.campaignName, "12월 설치")
        XCTAssertEqual(source.publisherPlatform, "instagram")
        XCTAssertEqual(source.utm?.campaign, "fb4a")
        XCTAssertFalse(source.pending)
        XCTAssertNil(source.engagement) // no engagement field → nil
    }

    func testMetaReferrerViewThroughDecodes() throws {
        let json = """
        {"installId":"id","attributed":false,"confidenceScore":0,"matchedFactors":[],"deepLinkData":null,
         "installSource":{"source":"meta","method":"meta_referrer","pending":false,"engagement":"view",
           "campaignId":"120210000000000001","campaignName":null,"adSetId":null,"adSetName":null,
           "adId":null,"adName":null,"keywordId":null,"gclid":null,"publisherPlatform":null,"utm":null,
           "linkId":null,"linkCode":null,"linkKind":null,"clickId":null,"clickedAt":"2026-12-06T09:00:00.000Z"}}
        """.data(using: .utf8)!

        let source = try XCTUnwrap(try decoder.decode(InstallResponse.self, from: json).installSource)

        XCTAssertEqual(source.method, InstallSource.methodMetaReferrer)
        XCTAssertEqual(source.engagement, InstallSource.engagementView)
        XCTAssertEqual(source.clickedAt, "2026-12-06T09:00:00.000Z")
    }

    func testAppleSearchAdsRawFieldsAndEnvironmentDecode() throws {
        let json = """
        {"installId":"id","attributed":false,"confidenceScore":0,"matchedFactors":[],"deepLinkData":null,
         "installSource":{"source":"apple_search_ads","method":"apple_ads","pending":false,"engagement":"click",
           "campaignId":"542370539","adSetId":"542317095","adId":"542317136","keywordId":"87675432",
           "conversionType":"Redownload","claimType":"Click","countryOrRegion":"KR","appStoreEnvironment":"Production"}}
        """.data(using: .utf8)!

        let source = try XCTUnwrap(try decoder.decode(InstallResponse.self, from: json).installSource)

        XCTAssertEqual(source.source, InstallSource.appleSearchAds)
        XCTAssertEqual(source.conversionType, "Redownload")
        XCTAssertEqual(source.claimType, "Click")
        XCTAssertEqual(source.countryOrRegion, "KR")
        XCTAssertEqual(source.appStoreEnvironment, "Production")
        // Round-trips through the cache
        let cached = try decoder.decode(InstallSource.self, from: JSONEncoder().encode(source))
        XCTAssertEqual(cached, source)
    }

    func testServerBefore22LeavesTheNewFieldsNil() throws {
        let json = """
        {"installId":"id","attributed":false,"confidenceScore":0,"matchedFactors":[],"deepLinkData":null,
         "installSource":{"source":"apple_search_ads","method":"apple_ads","pending":false,"campaignId":"1"}}
        """.data(using: .utf8)!

        let source = try XCTUnwrap(try decoder.decode(InstallResponse.self, from: json).installSource)

        XCTAssertNil(source.conversionType)
        XCTAssertNil(source.claimType)
        XCTAssertNil(source.countryOrRegion)
        XCTAssertNil(source.appStoreEnvironment)
    }

    func testUndecodableInstallSourceDoesNotFailTheInstall() throws {
        for bad in ["{}", "{\"source\":3}", "{\"source\":\"meta\",\"pending\":\"later\"}", "\"meta\""] {
            let json = """
            {"installId":"id","attributed":true,"confidenceScore":100,"matchedFactors":[],
             "deepLinkData":{"shortCode":"abc"},"installSource":\(bad)}
            """.data(using: .utf8)!

            let response = try decoder.decode(InstallResponse.self, from: json)

            XCTAssertEqual(response.installId, "id")
            XCTAssertEqual(response.deepLinkData?.shortCode, "abc")
            XCTAssertNil(response.installSource, bad)
        }
    }

    func testOlderServerHasNoInstallSource() throws {
        let json = """
        {"installId":"id","attributed":false,"confidenceScore":0,"matchedFactors":[],"deepLinkData":null}
        """.data(using: .utf8)!

        XCTAssertNil(try decoder.decode(InstallResponse.self, from: json).installSource)
    }
}
