import AppTrackingTransparency
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

/// AdMob. The TestFlight build is the same as the one for the App Store, so the ads are on from the start (do not tap your own ads).
enum AdManager {
    static let ADS_ENABLED = true
    /// Bought "premium": no banners, no interstitials, rewards granted without a video.
    static var premium = false
    #if DEBUG
    // Google's official test units
    static let BANNER = "ca-app-pub-3940256099942544/2435281174"
    private static let INTERSTITIAL = "ca-app-pub-3940256099942544/4411468910", REWARDED = "ca-app-pub-3940256099942544/1712485313"
    #else
    static let BANNER = "ca-app-pub-9638598348702189/6384802600"
    private static let INTERSTITIAL = "ca-app-pub-9638598348702189/6791996716", REWARDED = "ca-app-pub-9638598348702189/1755292451"
    #endif
    private static let GAP: TimeInterval = 150
    private(set) static var started = false
    private static var asked = false, inter: InterstitialAd?, rewarded: RewardedAd?, lastInter = Date.distantPast, delegate = FullScreen()
    static var showsBanner: Bool { ADS_ENABLED && started && !premium }

    static func topVC() -> UIViewController? {
        var vc = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
    /// consent (UMP, required for EEA/UK/CH), then Apple's tracking question, then the SDK
    static func start(_ app: App) {
        if !ADS_ENABLED || premium || asked || Shots.active { return }
        asked = true
        Task { @MainActor in
            do { try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()); if let vc = topVC() { try await ConsentForm.loadAndPresentIfRequired(from: vc) } } catch {}
            if ATTrackingManager.trackingAuthorizationStatus == .notDetermined { _ = await ATTrackingManager.requestTrackingAuthorization() }
            if !ConsentInformation.shared.canRequestAds || started { return }
            started = true; _ = await MobileAds.shared.start(); loadInter(); loadRewarded(); app.changed()
        }
    }
    private static func loadInter() { InterstitialAd.load(with: INTERSTITIAL, request: Request()) { ad, _ in inter = ad } }
    private static func loadRewarded() { RewardedAd.load(with: REWARDED, request: Request()) { ad, _ in rewarded = ad } }

    /// Interstitial after a finished game only, capped by time. Always calls done.
    static func showInterstitial(_ done: @escaping () -> Void) {
        guard showsBanner, Date().timeIntervalSince(lastInter) >= GAP else { done(); return }
        guard let ad = inter, let vc = topVC() else { loadInter(); done(); return }
        lastInter = Date(); inter = nil; delegate.closed = { _ in loadInter(); done() }
        ad.fullScreenContentDelegate = delegate; ad.present(from: vc)
    }
    /// Rewarded ad for hints. If ads are off or not loaded, the reward is granted directly.
    static func showRewarded(_ earned: @escaping () -> Void) {
        guard showsBanner else { earned(); return }
        guard let ad = rewarded, let vc = topVC() else { loadRewarded(); earned(); return }
        var ok = false; rewarded = nil; delegate.closed = { failed in loadRewarded(); if ok || failed { earned() } }
        ad.fullScreenContentDelegate = delegate; ad.present(from: vc) { ok = true }
    }
    /// the "privacy options" form lets a player change the decision about personalised ads later
    static var privacyRequired: Bool { ADS_ENABLED && ConsentInformation.shared.privacyOptionsRequirementStatus == .required }
    static func showPrivacy() { if let vc = topVC() { Task { @MainActor in try? await ConsentForm.presentPrivacyOptionsForm(from: vc) } } }
}
private final class FullScreen: NSObject, FullScreenContentDelegate {
    var closed: (Bool) -> Void = { _ in }
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { closed(false) }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { closed(true) }
}
/// Banner for menu-type screens only (never during a game). Shows nothing while ads are off.
/// The place is kept while the ad loads (so that buttons do not jump under a finger) and is given back when there is no ad.
struct AdBanner: View {
    @ObservedObject var app: App
    @State private var none = false
    var body: some View { if AdManager.showsBanner && !none { Banner { none = true }.frame(width: 320, height: 50).frame(maxWidth: .infinity).padding(.vertical, 6) } }
    private struct Banner: UIViewRepresentable {
        let failed: () -> Void
        func makeCoordinator() -> Watch { Watch(failed) }
        func makeUIView(context: Context) -> BannerView { let v = BannerView(adSize: AdSizeBanner); v.adUnitID = AdManager.BANNER; v.rootViewController = AdManager.topVC(); v.delegate = context.coordinator; v.load(Request()); return v }
        func updateUIView(_ v: BannerView, context: Context) {}
    }
    private final class Watch: NSObject, BannerViewDelegate {
        let failed: () -> Void; private var shown = false
        init(_ f: @escaping () -> Void) { failed = f }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) { shown = true }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) { if !shown { failed() } }
    }
}
