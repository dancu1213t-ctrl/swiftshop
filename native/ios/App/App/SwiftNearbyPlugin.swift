import Foundation
import UIKit
import Capacitor
import MultipeerConnectivity
import NearbyInteraction

final class SwiftShopBridgeController: CAPBridgeViewController {
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The web UI already supplies its safe-area spacing and solid headers.
        // Avoid iOS 26's additional white scroll-edge wash over that content.
        if #available(iOS 26.0, *) {
            webView?.scrollView.topEdgeEffect.isHidden = true
        }
    }

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(SwiftNearbyPlugin())
    }
}

/// Discovery is opt-in and foreground-only. No balances or authentication secrets cross this link.
@objc(SwiftNearbyPlugin)
public final class SwiftNearbyPlugin: CAPPlugin, CAPBridgedPlugin, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate, MCSessionDelegate, NISessionDelegate {
    public let identifier = "SwiftNearbyPlugin"
    public let jsName = "SwiftNearby"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "capabilities", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "connect", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "accept", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise)
    ]
    private let service = "swiftpay-near"
    private var localPeer: MCPeerID?
    private var link: MCSession?
    private var browser: MCNearbyServiceBrowser?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var ranging: NISession?
    private var peerToken: NIDiscoveryToken?
    private var peers: [String: (MCPeerID, String)] = [:]
    private var selected: MCPeerID?
    private var invitation: ((Bool, MCSession?) -> Void)?
    private var invitationId: String?
    private var timeout: DispatchWorkItem?
    private var invitationTimeout: DispatchWorkItem?
    private var mode = ""
    private var receiveCode: String?
    private var incomingCode: String?
    private var closeSamples = 0
    private var emittedCode = false
    private var didBump = false
    private var lastDistanceEvent: TimeInterval = 0

    public override func load() {
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }
    deinit { NotificationCenter.default.removeObserver(self) }
    @objc private func background() { tearDown(); emit(["kind": "disconnected", "message": "Nearby paused when SwiftShop went into the background."]) }
    private func emit(_ data: [String: Any]) { notifyListeners("nearby", data: data) }
    @objc func capabilities(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            let supported = NISession.isSupported
            call.resolve(["supported": supported, "reason": supported ? "" : "This iPhone does not support precise nearby connection. Use QR or phone instead."])
        }
    }
    @objc func start(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.tearDown()
            guard UIApplication.shared.applicationState == .active, NISession.isSupported else { call.reject("Keep SwiftShop open on a compatible iPhone."); return }
            let direction = call.getString("mode") ?? ""
            guard direction == "send" || direction == "receive" else { call.reject("Invalid nearby mode."); return }
            if direction == "receive" {
                guard let code = call.getString("token"), code.range(of: "^[0-9a-f-]{72}$", options: .regularExpression) != nil else { call.reject("Invalid receive code."); return }
                self.receiveCode = code
            }
            self.mode = direction
            let local = MCPeerID(displayName: UUID().uuidString)
            self.localPeer = local
            let session = MCSession(peer: local, securityIdentity: nil, encryptionPreference: .required)
            session.delegate = self; self.link = session
            if direction == "receive" {
                let name = String((call.getString("name") ?? "SwiftPay receiver").prefix(60))
                let ad = MCNearbyServiceAdvertiser(peer: local, discoveryInfo: ["name": name, "v": "1"], serviceType: self.service)
                ad.delegate = self; self.advertiser = ad; ad.startAdvertisingPeer()
            } else {
                let search = MCNearbyServiceBrowser(peer: local, serviceType: self.service)
                search.delegate = self; self.browser = search; search.startBrowsingForPeers()
            }
            let task = DispatchWorkItem { [weak self] in self?.tearDown(); self?.emit(["kind": "error", "message": "Nearby connection expired. Start again."]) }
            self.timeout = task; DispatchQueue.main.asyncAfter(deadline: .now()+120, execute: task)
            call.resolve()
        }
    }
    @objc func connect(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard self.mode == "send", self.selected == nil, let id = call.getString("id"), let peer = self.peers[id]?.0, let link = self.link, let browser = self.browser else { call.reject("That nearby phone is no longer available."); return }
            self.selected = peer
            browser.invitePeer(peer, to: link, withContext: Data("swiftpay-v1".utf8), timeout: 20)
            call.resolve()
        }
    }
    @objc func accept(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard call.getString("id") == self.invitationId, let handler = self.invitation, let link = self.link else { call.reject("Connection request expired."); return }
            self.invitationTimeout?.cancel(); self.invitationTimeout = nil
            self.invitation = nil; self.invitationId = nil; handler(true, link); self.advertiser?.stopAdvertisingPeer(); call.resolve()
        }
    }
    @objc func stop(_ call: CAPPluginCall) { DispatchQueue.main.async { self.tearDown(); call.resolve() } }
    private func tearDown() {
        timeout?.cancel(); timeout = nil; invitationTimeout?.cancel(); invitationTimeout = nil
        invitation?(false, nil); invitation = nil; invitationId = nil
        browser?.stopBrowsingForPeers(); browser?.delegate = nil; browser = nil
        advertiser?.stopAdvertisingPeer(); advertiser?.delegate = nil; advertiser = nil
        link?.delegate = nil; link?.disconnect(); link = nil
        ranging?.delegate = nil; ranging?.invalidate(); ranging = nil
        localPeer = nil; selected = nil; peerToken = nil; peers.removeAll(); receiveCode = nil; incomingCode = nil
        closeSamples = 0; emittedCode = false; didBump = false; lastDistanceEvent = 0; mode = ""
    }
    private func publishPeers() { emit(["kind": "peers", "peers": peers.keys.sorted().map { ["id": $0, "name": peers[$0]!.1] }]) }
    public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            guard browser === self.browser, info?["v"] == "1", self.peers.count < 8 else { return }
            self.peers[peerID.displayName] = (peerID, String((info?["name"] ?? "Nearby phone").prefix(60))); self.publishPeers()
        }
    }
    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { guard browser === self.browser else { return }; self.peers.removeValue(forKey: peerID.displayName); self.publishPeers() }
    }
    public func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { guard browser === self.browser else { return }; self.tearDown(); self.emit(["kind": "error", "message": "Allow Local Network access in Settings, and check Wi-Fi and Bluetooth."]) }
    }
    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { guard advertiser === self.advertiser else { return }; self.tearDown(); self.emit(["kind": "error", "message": "Could not advertise. Check Local Network permission and your connection."]) }
    }
    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            guard advertiser === self.advertiser, self.selected == nil, context == Data("swiftpay-v1".utf8) else { invitationHandler(false,nil); return }
            self.selected = peerID; self.invitation = invitationHandler; let id = UUID().uuidString; self.invitationId = id
            self.emit(["kind": "invitation", "id": id])
            let task = DispatchWorkItem { [weak self] in guard let self = self, self.invitationId == id else { return }; self.tearDown(); self.emit(["kind": "error", "message": "Connection request expired."]) }
            self.invitationTimeout = task; DispatchQueue.main.asyncAfter(deadline: .now()+20, execute: task)
        }
    }
    private func sendPacket(_ value: [String:String]) throws {
        guard let peer = selected, let link = link, link.connectedPeers.contains(peer) else { throw NSError(domain:"SwiftNearby",code:1) }
        try link.send(JSONSerialization.data(withJSONObject:value), toPeers:[peer], with:.reliable)
    }
    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard session === self.link, peerID == self.selected else { return }
            if state == .connected {
                self.browser?.stopBrowsingForPeers(); self.advertiser?.stopAdvertisingPeer()
                let ni = self.ranging ?? NISession(); ni.delegate = self; ni.delegateQueue = .main; self.ranging = ni
                do {
                    guard let token = ni.discoveryToken else { throw NSError(domain:"SwiftNearby",code:2) }
                    let data = try NSKeyedArchiver.archivedData(withRootObject:token, requiringSecureCoding:true)
                    try self.sendPacket(["type":"ranging","value":data.base64EncodedString()])
                    if let peer = self.peerToken { ni.run(NINearbyPeerConfiguration(peerToken:peer)) }
                } catch { self.tearDown(); self.emit(["kind":"error","message":"Could not start secure nearby ranging."]) }
            } else if state == .notConnected { self.connectionEnded() }
        }
    }
    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            guard session === self.link, peerID == self.selected, data.count <= 8192, let packet = try? JSONSerialization.jsonObject(with:data) as? [String:String], let type = packet["type"], let value = packet["value"] else { return }
            if type == "ranging", let bytes = Data(base64Encoded:value), let token = try? NSKeyedUnarchiver.unarchivedObject(ofClass:NIDiscoveryToken.self,from:bytes) {
                // A connected peer may send its ranging token before our connected callback.
                if self.ranging == nil { let ni=NISession(); ni.delegate=self; ni.delegateQueue = .main; self.ranging=ni }
                self.peerToken = token; self.ranging?.run(NINearbyPeerConfiguration(peerToken:token))
            } else if type == "receive", self.mode == "send", value.range(of:"^[0-9a-f-]{72}$",options:.regularExpression) != nil { self.incomingCode=value; self.deliverIfClose() }
        }
    }
    private func connectionEnded() { let waiting = mode == "receive" && emittedCode; tearDown(); emit(["kind": waiting ? "waiting" : "disconnected"]) }
    private func deliverIfClose() {
        guard closeSamples >= 3, !emittedCode else { return }
        if !didBump {
            didBump = true
            // Connection feedback only; never a payment confirmation.
            DispatchQueue.main.async {
                guard self.didBump, UIApplication.shared.applicationState == .active else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                    guard self.didBump, UIApplication.shared.applicationState == .active else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
            emit(["kind": "bump"])
        }
        if mode == "receive", let code = receiveCode { do { try sendPacket(["type":"receive","value":code]); emittedCode=true } catch { emit(["kind":"error","message":"Connection lost. Start again."]) } }
        else if mode == "send", let code=incomingCode { emittedCode=true; emit(["kind":"recipient","token":code]) }
    }
    public func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard session === ranging, let token=peerToken, let object=nearbyObjects.first(where:{$0.discoveryToken == token}), let distance=object.distance, distance.isFinite else { closeSamples=0; return }
        closeSamples = distance >= 0 && distance <= 0.5 ? closeSamples+1 : 0
        if Date().timeIntervalSince1970-lastDistanceEvent > 0.5 { lastDistanceEvent=Date().timeIntervalSince1970; emit(["kind":"distance","meters":Double(distance)]) }
        deliverIfClose()
    }
    public func sessionWasSuspended(_ session:NISession) { guard session === ranging else { return }; tearDown(); emit(["kind":"error","message":"Nearby was interrupted. Start again with both apps open."]) }
    public func session(_ session:NISession,didInvalidateWith error:Error) { guard session === ranging else { return }; tearDown(); emit(["kind":"error","message":"Nearby unavailable. Check Nearby Interactions permission in Settings or use QR."]) }
    public func session(_ session:NISession,didRemove nearbyObjects:[NINearbyObject],reason:NINearbyObject.RemovalReason) { guard session === ranging else { return }; connectionEnded() }
    public func session(_ session:MCSession,didReceive stream:InputStream,withName streamName:String,fromPeer peerID:MCPeerID) { stream.close() }
    public func session(_ session:MCSession,didStartReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,with progress:Progress) { progress.cancel() }
    public func session(_ session:MCSession,didFinishReceivingResourceWithName resourceName:String,fromPeer peerID:MCPeerID,at localURL:URL?,withError error:Error?) {}
}

