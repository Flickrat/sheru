import Foundation
import UIKit
import AppTrackingTransparency
import WortiseSDK

@_silgen_name("Sheru_Wortise_SendMessage")
private func SheruWortiseSendMessage(_ obj: UnsafePointer<CChar>, _ method: UnsafePointer<CChar>, _ msg: UnsafePointer<CChar>)

@objc final class SheruWortiseController: NSObject {
    static let shared = SheruWortiseController()

    private var unityReceiver: String = "[SheruBhai Rich Life Manager]"
    private var bannerAd: WABannerAd?
    private var interstitialAd: WAInterstitialAd?
    private var rewardedAd: WARewardedAd?
    private var appOpenAd: WAAppOpenAd?
    private var nativeAd: WANativeAd?
    private var nativeAdLoader: WANativeAdLoader?

    private var interstitialId: String = ""
    private var rewardedId: String = ""
    private var appOpenId: String = ""
    private var bannerId: String = ""
    private var nativeId: String = ""
    private var adsDisabledForVip: Bool = false
    private var bannerShouldBeVisible: Bool = false
    private var bannerLoaded: Bool = false

    private func notifyUnity(_ method: String, _ message: String = "") {
        unityReceiver.withCString { objPtr in
            method.withCString { methodPtr in
                message.withCString { msgPtr in
                    SheruWortiseSendMessage(objPtr, methodPtr, msgPtr)
                }
            }
        }
    }

    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? scene.windows.first?.rootViewController
        else { return nil }

        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }

    func configurePrivacy(childDirected: Bool, maxRatingIndex: Int) {
        WAAdSettings.childDirected = childDirected
        switch maxRatingIndex {
        case 0: WAAdSettings.maxAdContentRating = .g
        case 1: WAAdSettings.maxAdContentRating = .pg
        case 2: WAAdSettings.maxAdContentRating = .t
        default: WAAdSettings.maxAdContentRating = .ma
        }
    }

    func initialize(appId: String,
                    bannerId: String,
                    interstitialId: String,
                    rewardedId: String,
                    appOpenId: String,
                    nativeId: String,
                    receiver: String,
                    vipActive: Bool) {
        self.unityReceiver = receiver
        self.bannerId = bannerId
        self.interstitialId = interstitialId
        self.rewardedId = rewardedId
        self.appOpenId = appOpenId
        self.nativeId = nativeId
        self.adsDisabledForVip = vipActive

        DispatchQueue.main.async {
            let startWortise = {
                WortiseAds.shared.initialize(assetKey: appId) {
                    DispatchQueue.main.async {
                        if let vc = self.topViewController() {
                            WAConsentManager.shared.request(ifRequired: vc) { _ in
                                self.preloadConfiguredUnits()
                                self.notifyUnity("OnWortiseInitialized", "ok")
                            }
                        } else {
                            self.preloadConfiguredUnits()
                            self.notifyUnity("OnWortiseInitialized", "ok")
                        }
                    }
                }
            }

            if #available(iOS 14.5, *) {
                ATTrackingManager.requestTrackingAuthorization { _ in
                    DispatchQueue.main.async {
                        startWortise()
                    }
                }
            } else {
                startWortise()
            }
        }
    }

    func requestConsentDialog() {
        DispatchQueue.main.async {
            guard let vc = self.topViewController() else { return }
            WAConsentManager.shared.request(vc) { _ in
                self.notifyUnity("OnWortiseConsentUpdated", "ok")
            }
        }
    }

    func setVipAdFree(_ disabled: Bool) {
        DispatchQueue.main.async {
            self.adsDisabledForVip = disabled
            if disabled {
                self.destroyBanner()
                self.interstitialAd?.destroy()
                self.interstitialAd = nil
                self.appOpenAd?.destroy()
                self.appOpenAd = nil
                self.nativeAd?.destroy()
                self.nativeAd = nil
                self.nativeAdLoader?.destroy()
                self.nativeAdLoader = nil
            } else {
                self.preloadConfiguredUnits()
            }
        }
    }

    private func preloadConfiguredUnits() {
        if !rewardedId.isEmpty {
            loadRewarded()
        }
        guard !adsDisabledForVip else { return }
        if !interstitialId.isEmpty { loadInterstitial() }
        if !appOpenId.isEmpty { loadAppOpen() }
        if !nativeId.isEmpty { loadNative() }
    }

    // MARK: - Banner
    func showBanner() {
        DispatchQueue.main.async {
            self.bannerShouldBeVisible = true
            guard !self.adsDisabledForVip, !self.bannerId.isEmpty, let vc = self.topViewController() else { return }
            if let existing = self.bannerAd {
                let showNow = self.bannerLoaded
                existing.isHidden = !showNow
                existing.isUserInteractionEnabled = showNow
                return
            }
            let banner = WABannerAd(frame: CGRect(x: 0, y: 0, width: 320, height: 50))
            banner.adUnitId = self.bannerId
            banner.adSize = WAAdSize.height50
            banner.rootViewController = vc
            banner.delegate = self
            banner.autoRefreshTime = 60.0
            banner.translatesAutoresizingMaskIntoConstraints = false
            // Stay hidden and non-interactive until a real ad actually loads so empty views never block UI touches
            banner.isHidden = true
            banner.isUserInteractionEnabled = false
            vc.view.addSubview(banner)

            NSLayoutConstraint.activate([
                banner.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor),
                banner.topAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.topAnchor, constant: 6),
                banner.widthAnchor.constraint(equalToConstant: 320),
                banner.heightAnchor.constraint(equalToConstant: 50)
            ])
            banner.loadAd()
            self.bannerAd = banner
        }
    }

    func hideBanner() {
        DispatchQueue.main.async {
            self.bannerShouldBeVisible = false
            self.bannerAd?.isHidden = true
            self.bannerAd?.isUserInteractionEnabled = false
        }
    }

    func destroyBanner() {
        DispatchQueue.main.async {
            self.bannerShouldBeVisible = false
            self.bannerLoaded = false
            self.bannerAd?.destroy()
            self.bannerAd?.removeFromSuperview()
            self.bannerAd = nil
        }
    }

    // MARK: - Interstitial
    func loadInterstitial() {
        DispatchQueue.main.async {
            guard !self.adsDisabledForVip, !self.interstitialId.isEmpty else { return }
            self.interstitialAd?.destroy()
            let ad = WAInterstitialAd(adUnitId: self.interstitialId)
            ad.delegate = self
            ad.loadAd()
            self.interstitialAd = ad
        }
    }

    func showInterstitial() {
        DispatchQueue.main.async {
            guard !self.adsDisabledForVip, let vc = self.topViewController(), let ad = self.interstitialAd, ad.isAvailable else {
                self.loadInterstitial()
                return
            }
            ad.showAd(from: vc)
        }
    }

    // MARK: - Rewarded
    func loadRewarded() {
        DispatchQueue.main.async {
            guard !self.rewardedId.isEmpty else { return }
            self.rewardedAd?.destroy()
            let ad = WARewardedAd(adUnitId: self.rewardedId)
            ad.delegate = self
            ad.loadAd()
            self.rewardedAd = ad
        }
    }

    func showRewarded() {
        DispatchQueue.main.async {
            guard let vc = self.topViewController(), let ad = self.rewardedAd, ad.isAvailable else {
                self.loadRewarded()
                self.notifyUnity("OnWortiseRewardFailed", "not_ready")
                return
            }
            ad.showAd(from: vc)
        }
    }

    // MARK: - App Open
    func loadAppOpen() {
        DispatchQueue.main.async {
            guard !self.adsDisabledForVip, !self.appOpenId.isEmpty else { return }
            self.appOpenAd?.destroy()
            let ad = WAAppOpenAd(adUnitId: self.appOpenId)
            ad.delegate = self
            ad.loadAd()
            self.appOpenAd = ad
        }
    }

    func showAppOpen() {
        DispatchQueue.main.async {
            guard !self.adsDisabledForVip, let vc = self.topViewController(), let ad = self.appOpenAd, ad.isAvailable else {
                self.loadAppOpen()
                return
            }
            ad.showAd(from: vc)
        }
    }

    // MARK: - Native
    func loadNative() {
        DispatchQueue.main.async {
            guard !self.adsDisabledForVip, !self.nativeId.isEmpty else { return }
            self.nativeAd?.destroy()
            self.nativeAd = nil
            self.nativeAdLoader?.destroy()
            let loader = WANativeAdLoader(adUnitId: self.nativeId, delegate: self)
            loader.rootViewController = self.topViewController()
            loader.loadAd()
            self.nativeAdLoader = loader
        }
    }
}

extension SheruWortiseController: WABannerDelegate {
    func didLoad(bannerAd: WABannerAd) {
        DispatchQueue.main.async {
            self.bannerLoaded = true
            let showNow = self.bannerShouldBeVisible && !self.adsDisabledForVip
            bannerAd.isHidden = !showNow
            bannerAd.isUserInteractionEnabled = showNow
        }
    }

    func didFailToLoad(bannerAd: WABannerAd, error: WAAdError) {
        DispatchQueue.main.async {
            self.bannerLoaded = false
            bannerAd.isHidden = true
            bannerAd.isUserInteractionEnabled = false
        }
    }
}

extension SheruWortiseController: WAInterstitialDelegate {
    func didDismiss(interstitialAd: WAInterstitialAd) {
        loadInterstitial()
    }
}

extension SheruWortiseController: WARewardedDelegate {
    func didComplete(rewardedAd: WARewardedAd, reward: WAReward) {
        notifyUnity("OnWortiseRewardEarned", "\(reward.amount)")
    }

    func didDismiss(rewardedAd: WARewardedAd) {
        loadRewarded()
    }
}

extension SheruWortiseController: WAAppOpenDelegate {
    func didDismiss(appOpenAd: WAAppOpenAd) {
        loadAppOpen()
    }
}

extension SheruWortiseController: WANativeDelegate {
    func didLoad(nativeAd: WANativeAd) {
        self.nativeAd?.destroy()
        self.nativeAd = nativeAd
        notifyUnity("OnWortiseNativeLoaded", nativeId)
    }
}

// MARK: - C Exports for Unity DllImport("__Internal")
@_cdecl("Sheru_Wortise_ConfigurePrivacy")
public func Sheru_Wortise_ConfigurePrivacy(_ childDirected: Bool, _ maxRatingIndex: Int32) {
    SheruWortiseController.shared.configurePrivacy(childDirected: childDirected, maxRatingIndex: Int(maxRatingIndex))
}

@_cdecl("Sheru_Wortise_Initialize")
public func Sheru_Wortise_Initialize(
    _ appId: UnsafePointer<CChar>?,
    _ bannerId: UnsafePointer<CChar>?,
    _ interstitialId: UnsafePointer<CChar>?,
    _ rewardedId: UnsafePointer<CChar>?,
    _ appOpenId: UnsafePointer<CChar>?,
    _ nativeId: UnsafePointer<CChar>?,
    _ receiver: UnsafePointer<CChar>?,
    _ vipActive: Bool) {
    SheruWortiseController.shared.initialize(
        appId: appId.map { String(cString: $0) } ?? "",
        bannerId: bannerId.map { String(cString: $0) } ?? "",
        interstitialId: interstitialId.map { String(cString: $0) } ?? "",
        rewardedId: rewardedId.map { String(cString: $0) } ?? "",
        appOpenId: appOpenId.map { String(cString: $0) } ?? "",
        nativeId: nativeId.map { String(cString: $0) } ?? "",
        receiver: receiver.map { String(cString: $0) } ?? "[SheruBhai Rich Life Manager]",
        vipActive: vipActive
    )
}

@_cdecl("Sheru_Wortise_RequestConsent")
public func Sheru_Wortise_RequestConsent() {
    SheruWortiseController.shared.requestConsentDialog()
}

@_cdecl("Sheru_Wortise_SetVipAdFree")
public func Sheru_Wortise_SetVipAdFree(_ disabled: Bool) {
    SheruWortiseController.shared.setVipAdFree(disabled)
}

@_cdecl("Sheru_Wortise_ShowBanner")
public func Sheru_Wortise_ShowBanner() {
    SheruWortiseController.shared.showBanner()
}

@_cdecl("Sheru_Wortise_HideBanner")
public func Sheru_Wortise_HideBanner() {
    SheruWortiseController.shared.hideBanner()
}

@_cdecl("Sheru_Wortise_ShowInterstitial")
public func Sheru_Wortise_ShowInterstitial() {
    SheruWortiseController.shared.showInterstitial()
}

@_cdecl("Sheru_Wortise_ShowRewarded")
public func Sheru_Wortise_ShowRewarded() {
    SheruWortiseController.shared.showRewarded()
}

@_cdecl("Sheru_Wortise_ShowAppOpen")
public func Sheru_Wortise_ShowAppOpen() {
    SheruWortiseController.shared.showAppOpen()
}
