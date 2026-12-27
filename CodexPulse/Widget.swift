import SwiftUI
import WidgetKit

struct PulseEntry:TimelineEntry {
    var date:Date
    let data:Reading?
}
struct Provider:TimelineProvider {
    func placeholder(in context:Context)->PulseEntry {PulseEntry(date:Date(),data:nil)}
    func getSnapshot(in context:Context,completion:@escaping(PulseEntry)->Void) {
        completion(PulseEntry(date:Date(),data:Reading.read()))
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<PulseEntry>)->Void) {
        let now=Date(),r=Reading.read()
        var entries=[PulseEntry(date:now,data:r)]
        if let reset=r?.reset,reset>now.timeIntervalSince1970,reset<now.timeIntervalSince1970+3600 {
            entries.append(PulseEntry(date:Date(timeIntervalSince1970:reset),data:r))
        }
        completion(Timeline(entries:entries,policy:.after(now.addingTimeInterval(900))))
    }
}

struct PulseCurve:Shape {
    let history:[[Double]]
    let now:Double
    func path(in rect:CGRect)->Path {
        var p=Path()
        var last:CGPoint?
        for dot in history where dot.count==3 {
            let x=rect.minX+rect.width*(1-(now-dot[0])/86400)
            let y=rect.minY+1+(rect.height-2)*(1-dot[1]/100)
            let point=CGPoint(x:x,y:y)
            if dot[2]==0,let prev=last,point.x-prev.x<rect.width/2 {
                p.addLine(to:CGPoint(x:x,y:prev.y));p.addLine(to:point)
            } else {p.move(to:point);p.addLine(to:CGPoint(x:x+0.25,y:y))}
            last=point
        }
        return p
    }
}
struct WidgetFace:View {
    var entry:PulseEntry
    var family:WidgetFamily
    private var small:Bool {family == .systemSmall}
    private var large:Bool {family == .systemLarge}
    @Environment(\.widgetRenderingMode) var mode
    private var accent:Color {mode == .fullColor ? Color(red:0.29,green:0.89,blue:0.75):.primary}
    func fmt(_ x:Double?,_ n:Int=1,_ suffix:String="")->String {
        guard let x=x else{return "—"}
        return String(format:"%.*f",n,x)+suffix
    }
    func metric(_ title:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:1){
            Text(title).font(.system(size:10)).foregroundStyle(.secondary)
            Text(value).font(.system(size:small ? 14:18,weight:.semibold,design:.rounded))
        }
    }
    func row(_ label:String,_ value:Double?,_ base:Double?,_ unit:String)->some View {
        HStack{
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(fmt(value,2,unit)).fontWeight(.semibold)
            Text("基线 "+fmt(base,2,unit)).frame(width:102,alignment:.trailing).foregroundStyle(.secondary)
        }.font(.system(size:12))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:large ? 10:4){
            HStack(spacing:4) {
                Image(systemName:"waveform.path.ecg").foregroundStyle(accent).widgetAccentable()
                Text(small ? "Pulse":"Codex Pulse").fontWeight(.semibold)
                Spacer()
                if let r=entry.data {
                    if !small {Text(r.plan+" · 24h").foregroundStyle(.secondary)}
                    Text(Date(timeIntervalSince1970:r.time),style:.time).font(.system(size:10)).foregroundStyle(.secondary)
                }
            }.font(.system(size:12))
            if let r=entry.data {
                let remains=(r.reset ?? 0)>entry.date.timeIntervalSince1970 ? r.remaining:nil
                HStack(alignment:.firstTextBaseline,spacing:6) {
                    Text(fmt(remains,0,"%")).font(.system(size:large ? 38:26,weight:.bold,design:.rounded)).foregroundStyle(accent).widgetAccentable()
                    Text("周剩余").font(.system(size:11))
                    if !small, let reset=r.reset,remains != nil {
                        Spacer()
                        Text(Date(timeIntervalSince1970:reset),format:.dateTime.month(.twoDigits).day().hour().minute())
                            .foregroundStyle(.secondary)
                        Text("重置").foregroundStyle(.secondary)
                    }
                }.font(.system(size:11))
                ZStack{
                    VStack{ForEach(0..<3,id:\.self){i in
                        if i>0 {Spacer(minLength:0)}
                        Rectangle().fill(.secondary.opacity(0.17)).frame(height:0.7)
                    }}
                    PulseCurve(history:r.history,now:r.time)
                        .stroke(accent,style:StrokeStyle(lineWidth:1.8,lineCap:.round,lineJoin:.round))
                }.frame(minHeight:14,maxHeight:.infinity)
                HStack{
                    metric("TPS",fmt(r.tps))
                    Spacer()
                    metric("缓存命中",fmt(r.cache,small ? 1:2,"%"))
                    if !small {Spacer();metric("推理占比",fmt(r.share,1,"%"))}
                }
                if large {
                    Divider()
                    HStack {
                        Text(r.signal).fontWeight(.medium)
                        Spacer()
                        Text("可比 "+fmt(r.coverage,0,"%")).foregroundStyle(.secondary)
                    }.font(.system(size:13))
                    row("生成 TPS",r.speedCurrent,r.speedBase,"")
                    row("推理占比",r.shareCurrent,r.shareBase,"%")
                    HStack{
                        Text(r.model)
                        Spacer()
                        if let q=r.quotaTime {
                            Text("额度读数 "+Date(timeIntervalSince1970:q).formatted(.dateTime.month(.twoDigits).day().hour().minute()))
                        }
                    }.font(.system(size:10)).foregroundStyle(.secondary)
                }
            } else {
                Spacer()
                Text("周额度 · TPS").font(.headline)
                Text("点按打开主面板，同步本机用量。").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
    }
}
#if WIDGET
struct LiveFace:View {
    @Environment(\.widgetFamily) var family
    @Environment(\.showsWidgetContainerBackground) var background
    @Environment(\.widgetRenderingMode) var mode
    let entry:PulseEntry
    var body:some View {
        WidgetFace(entry:entry,family:family)
            .environment(\.colorScheme,background && mode == .fullColor ? .dark:scheme)
            .containerBackground(for:.widget) {
                LinearGradient(colors:[Color(red:0.068,green:0.18,blue:0.22),Color(red:0.05,green:0.07,blue:0.13)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }.widgetURL(URL(string:"codexpulse://dashboard"))
    }
    @Environment(\.colorScheme) var scheme
}
@main struct UsageWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:pulseKind,provider:Provider()){LiveFace(entry:$0)}
            .configurationDisplayName("Codex Pulse")
            .description("查看 Codex 周额度、生成速度、缓存命中率和推理用量。")
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
    }
}
#endif
