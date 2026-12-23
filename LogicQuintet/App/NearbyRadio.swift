import Foundation
import MultipeerConnectivity
import UIKit

/// MultipeerConnectivity over Wi-Fi / Bluetooth: no internet, no server. Works between iPhones only.
/// Every connection gets a new peer and session: a used session often refuses to connect again.
final class NearbyRadio: NSObject, Radio, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    private static let service = "ar-lquintet"
    private unowned let app: App
    private weak var to: RadioEvents?
    private var peer: MCPeerID!, session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser?, browser: MCNearbyServiceBrowser?
    private var peers = [String: MCPeerID](), asks = [String: (Bool, MCSession?) -> Void]()
    /// the phone we are connected to
    private var other: MCPeerID?
    private var pending = false

    init(_ app: App, _ to: RadioEvents) { self.app = app; self.to = to; super.init(); renew() }
    private func renew() {
        session?.delegate = nil; session?.disconnect()
        peer = MCPeerID(displayName: app.phone.isEmpty ? "iPhone" : app.phone); session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required); session.delegate = self
        other = nil; pending = false; peers = [:]; asks = [:]
    }
    private func key(_ p: MCPeerID) -> String { "\(p.hash)" }

    func host(_ name: String) {
        stopLooking(); renew()
        // the info goes over Bonjour as a TXT record: short ASCII keys, values under 255 bytes
        let a = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: ["g": name], serviceType: NearbyRadio.service)
        a.delegate = self; advertiser = a; a.startAdvertisingPeer()
    }
    func search() { stopLooking(); renew(); let b = MCNearbyServiceBrowser(peer: peer, serviceType: NearbyRadio.service); b.delegate = self; browser = b; b.startBrowsingForPeers() }
    func connect(_ id: String, _ name: String) {
        guard let p = peers[id], let b = browser ?? lastBrowser else { to?.onRefused(); return }
        let code = String(format: "%04d", Int.random(in: 0...9999)); pending = true
        b.invitePeer(p, to: session, withContext: Data(code.utf8), timeout: 40); to?.onAsk(id, name, code)
        let s = session
        DispatchQueue.main.asyncAfter(deadline: .now() + 42) { [weak self] in if let q = self, q.pending, q.session === s { q.pending = false; q.to?.onRefused() } }
    }
    /// the browser must live until its invitation is answered
    private var lastBrowser: MCNearbyServiceBrowser?
    func answer(_ id: String, _ accept: Bool) { let h = asks.removeValue(forKey: id); pending = accept && h != nil; h?(accept, accept ? session : nil) }
    func send(_ data: Data) { if let p = other { try? session.send(data, toPeers: [p], with: .reliable) } }
    func stopLooking() { advertiser?.stopAdvertisingPeer(); advertiser = nil; if let b = browser { b.stopBrowsingForPeers(); lastBrowser = b }; browser = nil }
    func stop() { stopLooking(); renew() }

    // all callbacks come on a private queue
    func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo info: [String: String]?) { DispatchQueue.main.async { if b === self.browser, let g = info?["g"] { self.peers[self.key(p)] = p; self.to?.onFound(self.key(p), g) } } }
    func browser(_ b: MCNearbyServiceBrowser, lostPeer p: MCPeerID) { DispatchQueue.main.async { if b === self.browser { self.to?.onGone(self.key(p)) } } }
    func browser(_ b: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) { DispatchQueue.main.async { self.to?.onFail() } }
    func advertiser(_ a: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) { DispatchQueue.main.async { self.to?.onFail() } }
    func advertiser(_ a: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer p: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            if a !== self.advertiser { invitationHandler(false, nil); return }
            self.asks[self.key(p)] = invitationHandler; self.to?.onAsk(self.key(p), p.displayName, String(decoding: context ?? Data(), as: UTF8.self))
        }
    }
    func session(_ s: MCSession, peer p: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            if s !== self.session { return }
            if state == .connected { self.other = p; self.pending = false; self.to?.onConnected() }
            if state == .notConnected {
                if self.other == p { self.other = nil; self.to?.onDisconnected() } else if self.pending { self.pending = false; self.to?.onRefused() }
            }
        }
    }
    func session(_ s: MCSession, didReceive data: Data, fromPeer p: MCPeerID) { DispatchQueue.main.async { if s === self.session && p == self.other { self.to?.onText(data) } } }
    func session(_ s: MCSession, didReceive stream: InputStream, withName n: String, fromPeer p: MCPeerID) {}
    func session(_ s: MCSession, didStartReceivingResourceWithName n: String, fromPeer p: MCPeerID, with progress: Progress) {}
    func session(_ s: MCSession, didFinishReceivingResourceWithName n: String, fromPeer p: MCPeerID, at url: URL?, withError error: Error?) {}
    func session(_ s: MCSession, didReceiveCertificate c: [Any]?, fromPeer p: MCPeerID, certificateHandler: @escaping (Bool) -> Void) { certificateHandler(true) }
}
