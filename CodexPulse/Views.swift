import SwiftUI

struct Action:View {
    var icon:String
    var tip:String
    var active=false
    var run:()->Void
    @State var over=false
    init(_ icon:String,_ tip:String,_ active:Bool=false,_ run:@escaping ()->Void){
        self.icon=icon;self.tip=tip;self.active=active;self.run=run
    }
    var body:some View {
        Button(action:run){
            Image(systemName:icon).font(.system(size:13,weight:.medium))
                .foregroundStyle(active ? mint:(over ? mainColor:muted))
                .frame(width:25,height:25).contentShape(Rectangle())
                .background(Color.white.opacity(over ? 0.12:0),in:RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain).help(tip).accessibilityLabel(tip).onHover{over=$0}
    }
}
struct Switcher:View {
    let labels:[String]
    @Binding var value:Int
    var body:some View {
        HStack(spacing:1){
            ForEach(labels.indices,id:\.self){ idx in
                Button{value=idx}label:{
                    Text(labels[idx]).font(.system(size:11,weight:.medium)).fixedSize()
                        .foregroundStyle(value==idx ? mainColor:muted)
                        .padding(.horizontal,9).frame(height:23)
                        .background(Color.white.opacity(value==idx ? 0.14:0),in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(2).background(.black.opacity(0.22),in:RoundedRectangle(cornerRadius:8))
    }
}
struct PulseView:View {
    @ObservedObject var m:Monitor
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:5){
                Image(systemName:"waveform.path.ecg").font(.system(size:17,weight:.bold)).foregroundColor(mint)
                Text("Codex Pulse").font(.system(size:17,weight:.bold,design:.rounded))
                Text("  运行监测").font(.system(size:12,weight:.medium)).foregroundColor(muted)
                Spacer()
                Button("添加小组件"){m.onHelp()}.buttonStyle(.plain).foregroundStyle(mint).padding(.trailing,6)
                Action(m.notes ? "chart.bar":"info.circle",m.notes ? "返回面板":"指标与基线说明",m.notes){m.notes.toggle()}
                Action("arrow.clockwise",m.busy ? "读取中":"立即刷新",m.busy){m.refresh()}
            }.frame(height:27).padding(.bottom,13)
            if let s=m.snap {
                if m.notes {explain(s)} else {dashboard(s,s.periods[m.period])}
            } else {
                Spacer()
                if m.error.isEmpty {ProgressView().controlSize(.small)}
                Text(m.error.isEmpty ? "正在读取本机用量…":m.error).padding()
                Spacer()
            }
        }
        .padding(.horizontal,24).padding(.vertical,19)
        .frame(width:678,height:684,alignment:.top)
        .font(.system(size:12)).foregroundColor(mainColor)
        .background(
            ZStack{
                LinearGradient(colors:[Color(red:0.092,green:0.132,blue:0.196),Color(red:0.049,green:0.073,blue:0.119)],startPoint:.topLeading,endPoint:.bottomTrailing)
                RadialGradient(colors:[mint.opacity(0.085),.clear],center:.topLeading,startRadius:1,endRadius:320)
            }
        ).clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:21,style:.continuous).strokeBorder(.white.opacity(0.16)))
        .environment(\.colorScheme,.dark)
    }

    func info(_ s:Snapshot)->String {
        if !m.error.isEmpty{return m.error}
        if !m.widgetError.isEmpty{return m.widgetError}
        if !s.warning.isEmpty{return s.warning}
        return ""
    }
    func quota(_ s:Snapshot)->some View {
        let last=s.points.last
        let valid=(last?[2] ?? 0)>s.now
        return HStack(alignment:.center,spacing:10) {
            Text(valid ? number(last?[1],0,"%"):"—")
                .font(.system(size:35,weight:.semibold,design:.rounded))
                .monospacedDigit().foregroundColor(mint)
            VStack(alignment:.leading,spacing:3) {
                Text("\(s.name)  ·  周额度剩余").font(.system(size:12,weight:.medium))
                Text(valid ? dateText(last![2])+" 重置":"等待新的额度读数").font(.system(size:11)).foregroundColor(muted)
            }
            Spacer()
            if let l=last {
                VStack(alignment:.trailing,spacing:3){
                    Text("最近读数  "+dateText(l[0])).foregroundColor(muted)
                    Text("虚线表示额度窗口变化").foregroundColor(gold)
                }.font(.system(size:11))
            } else if let l=last {
                Text(dateText(l[0],s.now-l[0]>86400 ? "MM/dd":"HH:mm")+" 读数").foregroundColor(muted).font(.system(size:10))
            }
        }
    }
    func dashboard(_ s:Snapshot,_ p:Period)->some View {
        VStack(alignment:.leading,spacing:0){
            HStack{
                Switcher(labels:graphs,value:$m.graph)
                Spacer()
                Switcher(labels:m.graph==0 ? ["24 小时","7 天","30 天"]:["24 小时","7 天"],value:$m.range)
            }
            .onChange(of:m.graph){ if m.graph>0 && m.range==2 {m.range=1}}
            Group{
                if m.graph==0 {quota(s)}
                else {
                    let val=s.series.last(where:{$0[m.graph] != nil})
                    HStack(alignment:.center){
                        Text(number(val?[m.graph] ?? nil,2,m.graph==1 ? "":"%")).font(.system(size:29,weight:.semibold,design:.rounded)).foregroundColor(colors[m.graph])
                        Text("最近一组 · "+(val == nil ? "无记录":dateText(val![0]!)))
                        Spacer()
                        Text("每 15 分钟汇总 · 悬停读数").foregroundColor(muted)
                    }
                }
            }.frame(height:53).padding(.top,4)
            Trend(data:s,kind:m.graph,span:m.graph==0 ? m.range:min(m.range,1),small:false).frame(height:116)
            Rectangle().fill(line).frame(height:1).padding(.vertical,13)
            HStack{
                VStack(alignment:.leading,spacing:4){
                    Text("历史基线对照").font(.system(size:16,weight:.semibold))
                    Text("\(p.model)   ·   \(p.count) 次请求   ·   \(tokens(p.total)) Token").foregroundColor(muted).font(.system(size:11))
                }
                Spacer()
                Switcher(labels:periodNames,value:$m.period)
            }
            compare(p).padding(.top,11)
            HStack(spacing:0){
                Text("可比 \(p.matched) / \(p.count) 次（\(number(p.coverage,0))%）")
                Spacer()
                Text("历史 \(p.days) 天 · \(p.histThreads) 个会话 · \(p.histCount) 次")
            }.font(.system(size:11)).foregroundColor(muted).padding(.top,8)
            HStack(spacing:4){
                Text("未匹配的长输入（≥ 256k）\(p.unpairedLong) 次")
                Spacer()
                Text("其他模型 \(p.otherModels) 次 · 未混入对照")
            }.font(.system(size:11)).foregroundColor(muted).padding(.top,6)
            Spacer(minLength:5)
            VStack(alignment:.leading,spacing:5){
                HStack(spacing:6){
                    Circle().fill(p.signal.2).frame(width:7,height:7)
                    Text(p.signal.0).font(.system(size:13,weight:.semibold)).foregroundColor(p.signal.2)
                    Text("·  "+p.signal.1).font(.system(size:11))
                }
                Text(p.count==0 ? "此时段暂无请求。":"最大会话占 \(number(100*Double(p.top)/Double(max(1,p.count)),0))%，共 \(p.threads) 个近期会话。用量变化不能证明回答质量下降。")
                    .font(.system(size:11)).foregroundColor(muted)
            }.padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:57,alignment:.leading)
                .background(p.signal.2.opacity(0.075),in:RoundedRectangle(cornerRadius:10))
            HStack{
                Text(info(s).isEmpty ? "本机读取  "+dateText(s.now,"HH:mm:ss")+"   ·   主面板每分钟刷新   ·   有效计时 \(p.speedN) 次":info(s))
                Spacer()
                Button("查看口径与限制  ›"){m.notes=true}.buttonStyle(.plain).foregroundColor(mint)
            }.font(.system(size:11)).foregroundColor(muted).padding(.top,12)
        }
    }
    func compare(_ p:Period)->some View {
        let keys=["speed","wait","cache","reason","share"]
        let titles=["生成速度 · TPS","首事件等待 · 秒","缓存命中率","推理 Token / 次","推理占输出比例"]
        let widths:[CGFloat]=[150,98,102,106,98,76]
        return VStack(spacing:0){
            Rectangle().fill(line).frame(height:1)
            HStack(spacing:0){
                ForEach(0..<6,id:\.self){i in
                    Text(["指标","全量","可比样本","历史基线","差值","可比次数"][i])
                        .frame(width:widths[i],alignment:i==0 ? .leading:.trailing)
                }
            }.foregroundColor(muted).font(.system(size:11)).frame(height:27)
            Rectangle().fill(line).frame(height:1)
            ForEach(keys.indices,id:\.self){i in
                let metric=p.metrics[keys[i]]!
                let pct=i==2 || i==4
                let unit=pct ? "%":""
                let prec=i==3 ? 1:2
                let delta=metric.current.flatMap {a in metric.baseline.map{a-$0}}
                let values=[titles[i],number(metric.raw,prec,unit),number(metric.current,prec,unit),number(metric.baseline,prec,unit),
                            (delta.map{$0>0 ? "+":""} ?? "")+number(delta,prec,pct ? " pp":""),String(metric.n)]
                HStack(spacing:0){
                    ForEach(0..<6,id:\.self){j in
                        Text(values[j]).monospacedDigit().foregroundColor(j==2 ? mint:(j>2 ? muted:mainColor))
                            .frame(width:widths[j],alignment:j==0 ? .leading:.trailing)
                    }
                }.frame(height:26).help("可比样本 \(metric.n) 次 · 对应历史 \(metric.baseN) 次")
            }
            Rectangle().fill(line).frame(height:1)
        }
    }
    func explain(_ s:Snapshot)->some View {
        let p=s.periods[m.period]
        return VStack{
            VStack(alignment:.leading,spacing:11){
                Text("读懂这份对照").font(.system(size:21,weight:.semibold))
                note("当前范围","\(dateText(p.start)) 至 \(dateText(s.now))，使用最近活跃的 \(p.model)。上方曲线时间段可独立选择。系统小组件显示近 24 小时全量指标与周额度最新读数。")
                note("基线怎样选","取所选时段开始前 7 天，排除与近期重叠的同一轮任务。按模型、推理强度、输入规模（64k、128k、256k、512k 分界）和轮内请求次序（1–10、11–100、其后）分组。每组近期至少 5 次，历史至少 20 次且涉及 2 个会话。")
                note("全量、可比样本与历史基线","全量使用本时段所有有效记录。两列可比结果分别计算各组指标，按近期各组有效请求次数加权平均。各指标单独检查样本门槛。差值为可比样本减历史基线，pp 代表百分点。空缺用 — 表示。")
                note("生成 TPS 与等待","用 CC Switch 的同会话、模型、输入、缓存及输出数量匹配计时。生成 TPS = 输出 Token ÷（总耗时 − 首事件等待秒数），含推理。两项用中位数，仅保留有效计时。日志事件、工具及网络可能影响估值。")
                note("缓存与推理","缓存命中率 = 缓存读取量 ÷ 输入量。每次推理量取推理 Token 中位数，推理占比 = 推理量之和 ÷ 输出量之和。趋势按 15 分钟分组，点位取组内末次请求时间。")
                note("怎样理解提示","可比推理记录不足 50 次或历史不足 2 天时只提示样本不足。每次推理量下降超过 25%、推理占比下降超过 3 个百分点，两者同时发生才标为偏低。这是经验阈值，无法检验正确率或识别后台路由。")
                note("周额度与隐私","取 Codex 10080 分钟窗口的 100% 减已用值，跨窗口断开。读数随请求出现，空档内没有实时采样。未区分账号。仅在本机读取 Codex 会话与 CC Switch，索引不保存对话正文或密钥。")
                Button("‹  返回趋势与基线"){m.notes=false}.buttonStyle(.plain).foregroundColor(mint)
            }.padding(.trailing,10).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    func note(_ t:String,_ desc:String)->some View {
        VStack(alignment:.leading,spacing:3){
            Text(t).fontWeight(.semibold).foregroundColor(mint)
            Text(desc).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }
    }
}
