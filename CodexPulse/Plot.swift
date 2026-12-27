import SwiftUI

struct Dot {
    var t,y:Double
    var split:Bool
    var count:Int=0
}
struct Trend: View {
    let data:Snapshot
    let kind,span:Int
    let small:Bool
    @State private var hover:CGPoint?
    var color:Color {colors[kind]}
    var duration:Double {Double([1,7,30][span])*86400}
    var start:Double {data.now-duration}
    var dots:[Dot] {
        if kind==0 {
            return data.points.compactMap { v in
                guard v[0]>=start else{return nil}
                return Dot(t:v[0],y:v[1],split:v[3]>0)
            }
        }
        return data.series.compactMap {v in
            guard let t=v[0], t>=start, let y=v[kind] else{return nil}
            return Dot(t:t,y:y,split:false,count:Int(v[4] ?? 0))
        }
    }
    var body:some View {
        let list=dots
        let ys=list.map{$0.y}
        let top:Double = kind==1 ? max(60,ceil((ys.max() ?? 0)/10)*10) : 100
        let bottom:Double = kind==2 ? max(0,floor((ys.min() ?? 0)/5)*5-5) : 0
        let pad:Double = small ? 0 : 35
        VStack(spacing:4){
            GeometryReader { geo in
                let width=max(10,geo.size.width-pad-4)
                let height=max(10,geo.size.height-12)
                let pos:(Dot)->CGPoint = { d in
                    CGPoint(x:pad+(d.t-start)/duration*width,y:6+(top-d.y)/(top-bottom)*height)
                }
                ZStack(alignment:.topLeading){
                    Canvas { c,size in
                        for j in 0...2 {
                            let y=6+height*Double(j)/2
                            var p=Path()
                            p.move(to:CGPoint(x:pad,y:y));p.addLine(to:CGPoint(x:pad+width,y:y))
                            c.stroke(p,with:.color(.white.opacity(0.13)),style:StrokeStyle(lineWidth:0.8,dash:[3,4]))
                            if !small {
                                let val=top-(top-bottom)*Double(j)/2
                                let text=Text(number(val,val.rounded()==val ? 0:1)).font(.system(size:10)).foregroundColor(muted)
                                c.draw(text,at:CGPoint(x:pad-7,y:y),anchor:.trailing)
                            }
                        }
                        var group:[Dot]=[]
                        func plot(_ g:[Dot]) {
                            guard let first=g.first,let last=g.last else{return}
                            var p=Path()
                            p.move(to:pos(first))
                            for i in g.indices.dropFirst() {
                                let a=pos(g[i-1]),b=pos(g[i])
                                if kind==0 {p.addLine(to:CGPoint(x:b.x,y:a.y))}
                                p.addLine(to:b)
                            }
                            var fill=p
                            fill.addLine(to:CGPoint(x:pos(last).x,y:height+6))
                            fill.addLine(to:CGPoint(x:pos(first).x,y:height+6));fill.closeSubpath()
                            c.fill(fill,with:.linearGradient(Gradient(colors:[color.opacity(0.23),color.opacity(0.015)]),
                                                             startPoint:.zero,endPoint:CGPoint(x:0,y:height+6)))
                            c.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:small ? 1.65:2,lineJoin:.round))
                            if g.count==1 { c.fill(Path(ellipseIn:CGRect(x:pos(first).x-2,y:pos(first).y-2,width:4,height:4)),with:.color(color)) }
                        }
                        for d in list {
                            if let prev=group.last,d.split || d.t-prev.t > (kind==0 ? 43200:1800) {
                                plot(group);group=[]
                                if d.split {
                                    var p=Path()
                                    p.move(to:CGPoint(x:pos(d).x,y:6));p.addLine(to:CGPoint(x:pos(d).x,y:height+6))
                                    c.stroke(p,with:.color(gold.opacity(0.65)),style:StrokeStyle(lineWidth:1,dash:[3,3]))
                                }
                            }
                            group.append(d)
                        }
                        plot(group)
                        if let last=list.last {
                            let b=pos(last)
                            c.fill(Path(ellipseIn:CGRect(x:b.x-4,y:b.y-4,width:8,height:8)),with:.color(color))
                            c.fill(Path(ellipseIn:CGRect(x:b.x-1.6,y:b.y-1.6,width:3.2,height:3.2)),with:.color(.white))
                        }
                    }
                    if list.isEmpty {
                        Text("这段时间没有记录").foregroundColor(muted).frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else if let h=hover,let d=list.min(by:{abs(pos($0).x-h.x)<abs(pos($1).x-h.x)}) {
                        let x=pos(d).x
                        Rectangle().fill(.white.opacity(0.5)).frame(width:1,height:height).offset(x:x,y:5)
                        let extra=d.count==0 ? "" : "  ·  \(d.count) 次"
                        Text(dateText(d.t)+"   "+number(d.y,kind==0 ? 0:2,kind==1 ? " TPS":"%")+extra)
                            .font(.system(size:11,weight:.medium)).monospacedDigit().fixedSize()
                            .padding(.horizontal,7).padding(.vertical,5)
                            .background(Color.black.opacity(0.91),in:RoundedRectangle(cornerRadius:6))
                            .offset(x:min(max(0,x-(small ? 58:93)),max(0,geo.size.width-(small ? 132:212))),y:2)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {case .active(let p):hover=p;case .ended:hover=nil}
                }
            }
            HStack(spacing:0){
                ForEach(0...(small ? 2:4),id:\.self){ j in
                    if j>0 {Spacer()}
                    Text(dateText(start+duration*Double(j)/(small ? 2:4),span==0 ? "HH:mm":"MM/dd"))
                }
            }.padding(.leading,pad).font(.system(size:10)).monospacedDigit().foregroundColor(muted)
        }
    }
}
