import SwiftUI
import AppKit

struct Measure: Decodable {
    let raw, current, baseline: Double?
    let n, baseN: Int
}
struct Period: Decodable {
    let start, latest: Double
    let model: String
    let count, speedN, matched, histCount, days, threads, histThreads, top, longCount, total, otherModels, unpairedLong: Int
    let metrics: [String:Measure]
    var coverage: Double { 100 * Double(matched) / Double(max(count,1)) }
    var signal: (String,String,Color) {
        guard let r=metrics["reason"], let s=metrics["share"],
              let a=r.current, let b=r.baseline, let x=s.current, let y=s.baseline,
              min(s.n,r.n)>=50, days>=2 else {
            return ("可比样本不足","等待更多同模型、同强度的历史请求",gold)
        }
        if a < b*0.75 && x < y-3 {
            return ("推理用量偏低","每次推理量与推理占比均下降，建议复测同一任务",gold)
        }
        if (a < b*0.75 || x < y-3) {
            return ("推理指标分化","两项推理指标没有同步大幅下降",gold)
        }
        return ("推理用量未见骤降","未同时观察到每次推理量和推理占比大幅下降",mint)
    }
}
struct Snapshot: Decodable {
    let now: Double
    let plan, warning: String
    let points: [[Double]]
    let series: [[Double?]]
    let periods: [Period]
    var name: String { plan == "prolite" ? "Pro Lite" : (plan.isEmpty ? "Codex" : plan.capitalized) }
}
let mint=Color(red:0.37,green:0.91,blue:0.79)
let sky=Color(red:0.46,green:0.75,blue:1)
let lilac=Color(red:0.76,green:0.68,blue:1)
let gold=Color(red:1,green:0.78,blue:0.46)
let muted=Color(red:0.65,green:0.72,blue:0.80)
let line=Color.white.opacity(0.13)
let mainColor=Color(red:0.95,green:0.97,blue:1)
let periodNames=["今天","近 24 小时","近 3 天"]
let graphs=["周额度剩余","生成 TPS","缓存命中率","推理占比"]
let colors=[mint,sky,lilac,gold]
func number(_ d:Double?,_ places:Int=1,_ unit:String="") -> String {
    guard let x=d, x.isFinite else{return "—"}
    return String(format:"%.*f",places,x)+unit
}
func dateText(_ ts:Double,_ format:String="MM/dd HH:mm")->String {
    let f=DateFormatter()
    f.locale=Locale(identifier:"en_US_POSIX")
    f.dateFormat=format
    return f.string(from:Date(timeIntervalSince1970:ts))
}
func tokens(_ n:Int)->String {
    if n>=100000000 {return number(Double(n)/1e8,2)+" 亿"}
    if n>=10000 {return number(Double(n)/1e4,1)+" 万"}
    return String(n)
}
class Monitor: ObservableObject {
    @Published var snap: Snapshot?
    @Published var busy=false
    @Published var error=""
    @Published var period=1
    @Published var graph=0
    @Published var range=0
    @Published var widgetError=""
    @Published var notes=false
    var onHelp:()->Void = {}
    var onChange:()->Void = {}
    func refresh() {
        if busy {return}
        busy=true
        DispatchQueue.global(qos:.utility).async {
            let task=Process(), pipe=Pipe()
            task.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
            let base=FileManager.default.temporaryDirectory
            let script=Bundle.main.url(forResource:"monitor",withExtension:"py")
            task.arguments=["-I","-B",script?.path ?? "monitor.py",base.appendingPathComponent("local.codexpulse.monitor").path]
            task.standardOutput=pipe
            task.standardError=FileHandle.nullDevice
            var value: Snapshot?
            do {
                try task.run()
                let bytes=pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                if task.terminationStatus==0 {
                    value=try JSONDecoder().decode(Snapshot.self,from:bytes)
                }
            } catch {}
            let result=value
            DispatchQueue.main.async {
                self.busy=false
                if let v=result {self.snap=v;self.error=""}
                else {self.error="读取失败，请检查 Python、日志及本地索引权限"}
                self.onChange()
            }
        }
    }
}
