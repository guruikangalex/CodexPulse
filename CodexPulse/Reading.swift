import Foundation

let pulseKind = "CodexPulseUsage"
let pulseID = "local.codexpulse.monitor.widget"

struct Reading: Codable {
    let time:Double
    let quotaTime,remaining,reset:Double?
    let tps,cache,share:Double?
    let model,plan,signal:String
    let coverage:Double
    let history:[[Double]]
    let speedBase,speedCurrent,shareBase,shareCurrent:Double?

    static var file:URL {
        #if WIDGET
        let dir=FileManager.default.homeDirectoryForCurrentUser
        #else
        let dir=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers/\(pulseID)/Data")
        #endif
        return dir.appendingPathComponent("pulse.json")
    }
    static func read()->Reading? {
        guard let data=try? Data(contentsOf:file) else {return nil}
        return try? JSONDecoder().decode(Self.self,from:data)
    }
}
#if !WIDGET
extension Reading {
    init(_ s:Snapshot) {
        let p=s.periods[1], last=s.points.last
        time=s.now
        quotaTime=last?[0];remaining=last?[1];reset=last?[2]
        tps=p.metrics["speed"]?.raw;cache=p.metrics["cache"]?.raw;share=p.metrics["share"]?.raw
        plan=s.name;model=p.model;signal=p.signal.0;coverage=p.coverage
        speedBase=p.metrics["speed"]?.baseline;speedCurrent=p.metrics["speed"]?.current
        shareBase=p.metrics["share"]?.baseline;shareCurrent=p.metrics["share"]?.current
        var points=[[Double]]()
        for x in s.points where x[0]>=s.now-86400 {
            let a=[x[0],x[1],x[3]]
            if a[2]==0,let b=points.last,b[2]==0,a[0]-b[0]<300 {
                points[points.count-1]=a
            } else {points.append(a)}
        }
        history=points
    }
    func save() throws {
        let dst=Self.file
        try FileManager.default.createDirectory(at:dst.deletingLastPathComponent(),withIntermediateDirectories:true,
                                                 attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(self).write(to:dst,options:.atomic)
    }
}
#endif
