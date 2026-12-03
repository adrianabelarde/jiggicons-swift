// Checks the bundled icons and the drawing code without Xcode:
//   swift run JiggiconsCheck
import AVFoundation
import Foundation
import SwiftUI
@testable import Jiggicons

var failures = 0
var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !condition() { failures += 1; print("✗", message) }
}

// Every bundled icon decodes, has all five styles, a motion for each, and its sounds.
expect(Jiggicons.all.count == 80, "80 free icons are bundled (found \(Jiggicons.all.count))")
for entry in Jiggicons.all {
    guard let icon = Jiggicons.icon(named: entry.id) else { expect(false, "\(entry.id) loads"); continue }
    expect(icon.availableVariants == JiggiconVariant.allCases, "\(entry.id) has five styles")
    for variant in JiggiconVariant.allCases {
        guard let drawing = icon.drawing(for: variant) else { continue }
        expect(icon.motion[drawing.motion] != nil, "\(entry.id) \(variant) has motion")
        if let key = drawing.sound { expect(Jiggicons.soundURL(key) != nil, "\(entry.id) \(variant) sound \(key) is bundled") }
        else { expect(false, "\(entry.id) \(variant) has a sound") }
        // Every layer the drawing moves has poses that end at rest.
        for layers in icon.motion.values {
            for poses in layers {
                let end = poses.pose(at: icon.ms / 1000, fps: icon.fps)
                expect(abs(end.x) < 1e-9 && abs(end.y) < 1e-9 && abs(end.sx - 1) < 1e-9 && abs(end.o - 1) < 1e-9,
                       "\(entry.id) ends at rest")
                // A turn ends on a whole turn, or 360/n for an n-fold symmetric shape.
                let symmetric = (1...12).contains { n in
                    let unit = 360 / Double(n)
                    return abs(end.r / unit - (end.r / unit).rounded()) < 1e-6
                }
                expect(symmetric, "\(entry.id) turns end on a symmetric angle (\(end.r))")
            }
        }
    }
}
expect(Jiggicons.icon(named: "shopping-bag") == nil, "paid icons are not bundled")

// Tonal: two solid shapes in the icon's colour, a light tint behind and full
// strength in front, no strokes; it moves like solid. (Its sound is solid's,
// placed by its own shapes, so a few icons have a tonal cue of their own.)
func paths(_ nodes: [Node]) -> [PathNode] {
    nodes.flatMap { node -> [PathNode] in
        switch node {
        case .group(let group): return paths(group.children)
        case .path(let path): return [path]
        }
    }
}
for entry in Jiggicons.all {
    guard let icon = Jiggicons.icon(named: entry.id), let tonal = icon.variants["tonal"],
          let solid = icon.variants["solid"] else { expect(false, "\(entry.id) has tonal and solid"); continue }
    let shapes = paths(tonal.nodes)
    expect(!shapes.isEmpty && shapes.allSatisfy { $0.stroke == nil }, "\(entry.id) tonal has no strokes")
    expect(shapes.allSatisfy { $0.fill == .current }, "\(entry.id) tonal is drawn in the icon's colour")
    expect(shapes.contains { $0.fillOpacity == 1 }, "\(entry.id) tonal has a full-strength shape")
    expect(shapes.allSatisfy { $0.fillOpacity == 1 || ($0.fillOpacity > 0.2 && $0.fillOpacity < 0.6) },
           "\(entry.id) tonal's light part is a tint")
    expect(tonal.motion == solid.motion, "\(entry.id) tonal moves like solid")
}
// The bell's tonal has a tinted clapper and crown behind its full-strength body.
if let bell = Jiggicons.icon(named: "bell"), let tonal = bell.variants["tonal"] {
    let shapes = paths(tonal.nodes)
    expect(shapes.filter { $0.fillOpacity < 1 }.count == 2 && shapes.filter { $0.fillOpacity == 1 }.count == 1,
           "the bell's tonal is two tinted shapes and one full-strength body")
}
// An icon without tonal (added with an older CLI) draws solid for it.
let older = #"{"id":"x","name":"X","category":"c","ms":100,"fps":60,"motion":{"outline":[{}],"solid":[{}]},"variants":{"#
    + #""outline":{"nodes":[{"d":"M0 0L1 1","stroke":"c","sw":1.5}],"gradients":[],"masks":[],"motion":"outline","sound":"x-1"},"#
    + #""solid":{"nodes":[{"d":"M0 0L1 0L1 1Z","fill":"c"}],"gradients":[],"masks":[],"motion":"solid","sound":"x-2"}}}"#
if let icon = try? JSONDecoder().decode(JiggiconData.self, from: Data(older.utf8)) {
    expect(icon.availableVariants == [.outline, .solid], "an older icon lists only the styles it has")
    expect(icon.soundKey(for: .tonal) == "x-2", "tonal falls back to solid, not outline")
    expect(icon.soundKey(for: .glass) == "x-1", "other missing styles fall back to the first one")
} else { expect(false, "an icon without tonal decodes") }

// Icons added with `npx jiggicons add <icon> --format swift`: point
// JIGGICONS_ADDED at the folder the CLI wrote and name the icon in
// JIGGICONS_ADDED_ICON to check that it is found, drawn and heard.
if let folder = ProcessInfo.processInfo.environment["JIGGICONS_ADDED"],
   let name = ProcessInfo.processInfo.environment["JIGGICONS_ADDED_ICON"] {
    expect(Jiggicons.icon(named: name) == nil, "\(name) is not found before its folder is registered")
    Jiggicons.register(folder: URL(fileURLWithPath: folder))
    if let icon = Jiggicons.icon(named: name) {
        expect(icon.availableVariants == JiggiconVariant.allCases, "added \(name) has five styles")
        for variant in JiggiconVariant.allCases {
            guard let drawing = icon.drawing(for: variant) else { continue }
            expect(icon.motion[drawing.motion] != nil, "added \(name) \(variant) has motion")
            if let key = drawing.sound, let url = Jiggicons.soundURL(key) {
                let player = try? AVAudioPlayer(contentsOf: url)
                expect((player?.duration ?? 0) > 0.05, "added \(name) \(variant) sound \(url.lastPathComponent) plays")
            } else { expect(false, "added \(name) \(variant) has a sound file") }
        }
        print("Added icon \(name) loads from \(folder).")
    } else { expect(false, "added \(name) loads from \(folder)") }
}

// Path data.
let square = try PathData.parse("M1 1L3 1L3 3L1 3Z")
expect(square.boundingBox == CGRect(x: 1, y: 1, width: 2, height: 2), "a square path has the right bounds")
let curve = try PathData.parse("M0 0C0 -2 4 -2 4 0")
expect(abs(curve.boundingBoxOfPath.minY + 1.5) < 1e-9, "a cubic bulges to its true extreme")
expect((try? PathData.parse("M0 0Q1 1 2 2")) == nil, "only M, L, C and Z are accepted")

// Poses: the bell swings about its crown and the crown stays put.
if let bell = Jiggicons.icon(named: "bell"), let layers = bell.motion["outline"] {
    let swing = layers[0].pose(at: 0.12, fps: bell.fps)
    expect(abs(swing.r) > 5, "the bell swings (\(swing.r)°)")
    let crown = CGPoint(x: 12, y: 3.2).applying(swing.transform(about: CGPoint(x: 12, y: 3.2)))
    expect(abs(crown.x - 12) < 1e-9 && abs(crown.y - 3.2) < 1e-9, "rotation keeps its origin in place")
}

// Every bundled cue decodes, with the length its motion implies.
let sounds = Bundle.module.urls(forResourcesWithExtension: "m4a", subdirectory: "sounds") ?? []
expect(sounds.count == 228, "228 cues are bundled (found \(sounds.count))")
for url in sounds {
    let player = try? AVAudioPlayer(contentsOf: url)
    expect((player?.duration ?? 0) > 0.1 && (player?.duration ?? 9) < 2.5, "\(url.lastPathComponent) decodes (\(player?.duration ?? 0) s)")
    expect(player?.numberOfChannels == 2, "\(url.lastPathComponent) is stereo")
}

// Quick repeated taps play softer.
expect(JiggiconsAudio.gain(forInterval: 0.05) < 0.5 && JiggiconsAudio.gain(forInterval: 1) == 1, "quick taps are softer")

print(failures == 0 ? "✓ \(checks) checks passed" : "✗ \(failures) of \(checks) checks failed")
exit(failures == 0 ? 0 : 1)
