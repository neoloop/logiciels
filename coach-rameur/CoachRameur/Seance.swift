import AVFoundation
import SwiftUI

enum Source: Equatable { case camera, video(URL), demo }

/// Une séance en cours : reçoit les postures, met à jour l'écran et fait parler le coach.
@MainActor
final class Seance: ObservableObject {
    let source: Source
    @Published var coups: [Coup] = []
    @Published var posture: Posture?
    @Published var coteGauche = true
    @Published var aspect = 16.0 / 9
    @Published var consigne: String?
    @Published var critere: Critere?
    @Published var info: String?
    @Published var image: CGImage?
    @Published var trace: [(t: Double, v: Double)] = []
    @Published var miroir = false
    @Published var probleme: String?
    @Published var finie = false
    @Published var voixActive = UserDefaults.standard.object(forKey: "voix") as? Bool ?? true {
        didSet { UserDefaults.standard.set(voixActive, forKey: "voix"); voix.active = voixActive }
    }

    private(set) var camera: Camera?
    private let voix = Voix()
    private var analyseur = Analyseur()
    private let coach = Coach()
    private var finConsigne = 0.0
    private var pret = false
    private var souci: Etat?, souciDepuis = 0.0, souciDit = -99.0
    private var minuterie: Timer?
    private var tache: Task<Void, Never>?

    init(source: Source) {
        self.source = source
        voix.active = voixActive
        if source == .camera { camera = Camera() }
    }

    func demarrer() {
        UIApplication.shared.isIdleTimerDisabled = true
        switch source {
        case .camera: tache = Task { await ouvrirCamera() }
        case .video(let url): tache = Task { await lireVideo(url) }
        case .demo: lancerDemo()
        }
    }

    func terminer() {
        guard !finie else { return }
        tache?.cancel(); minuterie?.invalidate(); camera?.arreter(); voix.taire()
        UIApplication.shared.isIdleTimerDisabled = false
        if case .video(let url) = source { try? FileManager.default.removeItem(at: url) }
        if source != .demo, coups.count >= 3 {
            Historique.ajouter(SeancePassee(date: Date(), score: scoreMoyen, coups: coups.count))
        }
        finie = true
    }

    var scoreMoyen: Int {
        coups.isEmpty ? 0 : Int((Double(coups.map(\.score).reduce(0, +)) / Double(coups.count)).rounded())
    }

    // MARK: Sources

    private func ouvrirCamera() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            probleme = "La caméra n’est pas autorisée. Active-la dans Réglages › Coach rameur."
            return
        }
        guard !finie, let camera else { return }
        camera.surPosture = { [weak self] p, t, a in
            MainActor.assumeIsolated { self?.recevoir(p, t: t, aspect: a) }
        }
        camera.surObjectif = { [weak self] d in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.miroir = d.position == .front
                self.analyseur = Analyseur()
                self.info = d.position == .front ? "Caméra avant" : d.deviceType == .builtInUltraWideCamera ? "Ultra grand-angle" : "Caméra arrière"
            }
        }
        guard camera.demarrer() else { probleme = "Aucune caméra utilisable sur cet appareil."; return }
        voix.dire("C’est parti. Installe-toi de profil.")
    }

    private func lireVideo(_ url: URL) async {
        voix.active = false // l'analyse va plus vite que la vidéo : pas de conseils parlés
        do {
            try await LecteurVideo.lire(url) { [weak self] r in
                guard let self, !self.finie else { return }
                self.image = r.image
                self.info = "Analyse : \(Int(r.progression * 100)) %"
                self.recevoir(r.posture, t: r.t, aspect: r.aspect)
            }
            terminer()
        } catch {
            if !finie { probleme = "Cette vidéo ne peut pas être lue." }
        }
    }

    /// Un rameur simulé passe par le vrai moteur : deux défauts, chacun suivi de sa correction.
    private func lancerDemo() {
        info = "Démo avec un rameur simulé"
        func etape(_ n: Int) -> Simulation {
            n < 7 ? .faute(.bras) : n < 13 ? Simulation() : n < 20 ? .faute(.rythme) : Simulation()
        }
        let ips = 30.0
        var t = 0.0, debut = 0.0, n = 0
        let m = Timer(timeInterval: 1 / ips, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                t += 1 / ips
                if t - debut >= etape(n).duree { debut += etape(n).duree; n += 1 }
                if n >= 26 { self.terminer(); return }
                self.recevoir(etape(n).posture(t - debut), t: t, aspect: 16 / 9)
            }
        }
        RunLoop.main.add(m, forMode: .common)
        minuterie = m
    }

    // MARK: Analyse

    private func recevoir(_ p: Posture?, t: Double, aspect: Double) {
        guard !finie else { return }
        let r = analyseur.analyser(p, t: t, aspect: aspect)
        self.aspect = aspect
        posture = r.etat == .ok ? p : nil
        coteGauche = r.coteGauche

        if let m = r.mesure {
            souci = nil
            trace.append((t, m.poignee))
            trace.removeAll { $0.t < t - 10 }
            if !pret {
                pret = true
                if source == .camera { voix.dire("Je te vois bien. Tu peux ramer.") }
                montrer("Je te vois bien, tu peux ramer", critere: nil, jusque: t + 4)
            }
        } else {
            signaler(r.etat, t: t)
        }
        if let c = r.coup {
            coups.append(c)
            info = source == .camera ? nil : info
            if let m = coach.ecouter(c) {
                voix.dire(m.texte.long)
                montrer(m.texte.court, critere: m.critere, jusque: t + 6)
            }
        }
        if consigne != nil, t > finConsigne { consigne = nil; critere = nil }
    }

    private func montrer(_ texte: String, critere: Critere?, jusque: Double) {
        consigne = texte; self.critere = critere; finConsigne = jusque
    }

    /// Un problème de cadrage n'est signalé que s'il dure.
    private func signaler(_ e: Etat, t: Double) {
        if souci == nil { souciDepuis = t }
        souci = e
        guard t - souciDepuis > 1.5 else { return }
        let texte = switch e {
        case .absent: "Je ne te vois pas. Place-toi de profil devant l’iPhone."
        case .face: "L’iPhone doit te voir bien de profil."
        case .partiel(let quoi): "Je ne vois pas bien \(quoi). Recule un peu l’iPhone."
        case .ok: ""
        }
        montrer(texte, critere: nil, jusque: t + 1)
        if t - souciDit > 10 { souciDit = t; voix.dire(texte) }
    }
}
