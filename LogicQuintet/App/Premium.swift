import Foundation
import StoreKit

/// One-time purchase (non-consumable in App Store Connect, id below):
/// no ads, hints without a video, and hosting games nearby (joining a friend's game stays free).
final class Premium {
    static let PRODUCT = "com.ariesrst.logicquintet.app.premium"
    private unowned let app: App
    private(set) var active: Bool
    private(set) var price: String?
    private var product: Product?
    /// a purchase or a restore is running: Apple's sheet opens a few seconds after the tap, and every extra tap would queue one more sheet
    private(set) var busy = false
    init(_ app: App) { self.app = app; active = app.store.get("premium") == "1"; AdManager.premium = active }

    func start() {
        Task { @MainActor in
            await load(); await refresh(false)
            for await r in Transaction.updates { if case .verified(let x) = r, x.productID == Premium.PRODUCT { apply(x.revocationDate == nil); await x.finish() } }
        }
    }
    @MainActor private func load() async { if let p = try? await Product.products(for: [Premium.PRODUCT]).first { product = p; price = p.displayPrice; app.changed() } }
    @MainActor private func refresh(_ manual: Bool) async {
        var own = false
        for await r in Transaction.currentEntitlements { if case .verified(let x) = r, x.productID == Premium.PRODUCT, x.revocationDate == nil { own = true } }
        apply(own)
        if manual { app.toast(own ? "⭐ " + app.t("premActive") : app.t("premNone")) }
    }
    /// "Restore purchase"
    func restore() {
        if busy { return }
        busy = true; app.changed()
        Task { @MainActor in try? await AppStore.sync(); await refresh(true); busy = false; app.changed() }
    }
    func buy() {
        if busy || active { return }
        busy = true; app.changed()
        Task { @MainActor in
            defer { busy = false; app.changed() }
            if product == nil { await load() }
            guard let p = product else { app.toast(app.t("premNA")); return }
            do {
                switch try await p.purchase() {
                case .success(.verified(let x)): apply(true); await x.finish(); app.snd("v"); app.toast("⭐ " + app.t("premThanks"))
                case .pending: app.toast(app.t("premPending"))
                default: break
                }
            } catch { app.toast(app.t("premNA")) }
        }
    }
    private func apply(_ v: Bool) {
        if active == v { return }
        active = v; AdManager.premium = v; app.store.put("premium", v ? "1" : nil); app.changed()
    }
}
