import Foundation
setvbuf(stdout, nil, _IOLBF, 0)
func p(_ name: String, _ w: @escaping () -> Wire, _ k: Kind, _ fps: Int = 60, secs: Int = 60, _ a: Double = 30) {
    let t = Run(w(), k, fps: fps, auto: false).run(secs), r = Run(w(), k, fps: fps, auto: true).run(secs)
    let b = Double(secs)
    print(name, "today \(Int(t.fps(a,b))), \(t.age(a,b)) ms | rule \(Int(r.fps(a,b))), \(r.age(a,b)) ms, \(r.mbps(Int(a), secs-1))")
    for s in r.steps { print("    ", s.t, AutoBitrate.line(s.move, device: "x"), s.move.pause) }
}
for m in [20, 10, 5, 3, 2, 1] { p("home \(m)", { Shaped("down=\(m),delay=40") }, .balanced) }
p("home 20 lossy", { Shaped("down=20,delay=40,jitter=10,loss=2,seed=1") }, .balanced)
for m in [5, 3, 2, 1] { p("away \(m)", { Shaped("down=\(m),delay=40") }, .low) }
p("away 5 lossy", { Shaped("down=5,delay=40,jitter=10,loss=2,seed=1") }, .low)
p("saw .1", { Pipe { t in (t - 1).truncatingRemainder(dividingBy: 0.524) < 0.1 && t > 1 ? 0 : 100 } }, .balanced)
p("saw .25", { Pipe { t in (t - 1).truncatingRemainder(dividingBy: 1) < 0.25 && t > 1 ? 0 : 100 } }, .balanced)
p("gone 3", { Pipe { t in [(15.0,18.0),(33,36),(51,54)].contains { t >= $0.0 && t < $0.1 } ? 0 : 100 } }, .balanced, secs: 70)
p("50 5 50", { Pipe { t in t >= 20 && t < 50 ? 5 : 50 } }, .balanced, secs: 100, 22)
p("relay 5", { Pipe(relay: 262_144) { _ in 5 } }, .balanced)
p("relay 10", { Pipe(relay: 262_144) { _ in 10 } }, .balanced)
p("120 on 20", { Shaped("down=20,delay=40") }, .balanced, 120)
p("120 on 10", { Shaped("down=10,delay=40") }, .balanced, 120)
